'use strict';
import * as fs from 'fs';
const io = require('pt.io');
const root = '/tmp/pt-v5';
const maxState = 1048576;
const queuedSeconds = 30;
const systemLanes = ['web','packages','releases'];

function valid(id) {
	return type(id) == 'string' && length(id) == 32 && !!match(id, /^[0-9a-f]+$/);
}

function load(lane) {
	assert(match(lane, /^[a-z][a-z-]{0,20}$/));
	const path = `${root}/job-${lane}.json`;
	const raw = io.read(path, maxState, true);
	const job = raw != null ? io.decode(raw) : null;
	if (raw != null)
		assert(valid(job?.id) && job.lane === lane && type(job.created) == 'int' &&
			job.state in ['queued','running','completed','failed'], 'Invalid worker record');
	return { path, raw, job };
}

function observe(job) {
	if (!job) return null;
	if (job.state == 'queued' && time() > job.created + queuedSeconds)
		return { ...job, state: 'start_unconfirmed', unknown: true };
	if (job.state == 'running') {
		const live = io.identity(job.pid);
		if (live !== job.instance) return { ...job, state: 'interrupted', unknown: true };
		if (time() > job.deadline) return { ...job, overdue: true, unknown: true };
	}
	return job;
}

function update(slot, job) {
	const data = io.stringify(job);
	assert(length(data) <= maxState, 'Worker result too large');
	io.publish(slot.path, data, slot.raw);
	return job;
}

function active(lane) { return observe(load(lane).job)?.state in ['queued','running']; }

// Derive a fixed label at admission, without retaining any request fields.
function mode(operation, input) {
	if (operation === 'check_updates') return input.force === '1' ? 'manual' : 'automatic';
	if (operation === 'engine_update' && input.target in ['rollback','switch']) return input.target;
	if (operation === 'argon_theme_update' && input.resume === '1') return 'resume';
	if (operation === 'apply_update' && input.reinstall === '1') return 'reinstall';
	if (operation === 'tweaker_git_update' && input.force === '1') return 'downgrade';
	return null;
}

// Discovery is not a job lookup. Never project IDs, requests, history or
// results. Those reads still require the exact operation and ID in status().
function summary(job) {
	if (!(job?.lane in systemLanes) || !(job.state in ['queued','running']) ||
		require('pt.operations')[job.operation]?.lane !== job.lane) return null;
	const phase = job.phase;
	const known = phase in ['podkop','engine','theme','tweaker','download','backup','install',
		'verify','config','css','rpcd','cache','restart'] ||
		(job.operation === 'argon_theme_update' && type(phase) === 'string' && require('pt.packages').owns(phase));
	return { operation:job.operation, state:job.state, elapsed:max(0,time()-job.created),
		mode:job.mode in ['manual','automatic','rollback','switch','resume','reinstall','downgrade'] ? job.mode : null,
		phase:known ? phase : null, overdue:!!job.overdue };
}

function activity() {
	for (let lane in systemLanes) {
		const job = observe(load(lane).job);
		if (job?.state in ['queued','running'])
			return assert(summary(job), 'Unrecognized system operation');
	}
	return require('pt.web').activity();
}

function status(lane, id, operation) {
	const job = load(lane).job;
	if (!valid(id) || job?.id !== id || type(operation) !== 'string' || job.operation !== operation)
		return { error: 'No matching job', unknown: true };
	const current = observe(job), live = summary(current);
	return live ? { ...current, ...live } : current;
}

function admit(lane, id, operation, input, launch) {
	assert(valid(id), 'Invalid job ID');
	const job = io.locked('admit', () => {
		const slot = load(lane);
		const last = observe(slot.job);
		if (last?.id === id || id in last?.recent) return { error: 'Already submitted', id };
		// A check reads installed packages and writes the caches invalidated
		// by updates. Reserve these operations together across LuCI tabs.
		if (lane in systemLanes) {
			const current = activity();
			if (current) return { error:'System operation in progress', activity:current };
		} else if (last?.state in ['running','queued']) return { error: 'Job in progress' };
		if (last?.unknown) {
			const stale = `${root}/request-${last.id}`;
			if (io.stat(stale)) assert(fs.unlink(stale));
		}
		const path = `${root}/request-${id}`;
		const raw = io.stringify(input);
		assert(length(raw) <= maxState, 'Worker input too large');
		io.exclusive(path, raw);
		let next;
		try {
			next = update(slot, { id, operation, lane, state: 'queued', created: time(), mode:mode(operation,input),
				recent: last ? slice([last.id, ...(last.recent ?? [])], 0, 32) : [] });
		} catch (e) {
			fs.unlink(path);
			die(e.message);
		}
		return next;
	});
	if (job.error) return job;
	// A lost launcher ACK does not authorize relaunch. Only a queued record can be claimed.
	const launched = launch ? launch(job) : system(['/bin/sh', '-c',
		`trap '' HUP; /usr/bin/ucode /usr/share/ucode/pt/worker.uc ${lane} ${id} </dev/null >/dev/null 2>&1 &`], 3000) == 0;
	return { ...job, accepted: !!launched, unknown: !launched };
}

function work(lane, id, operations) {
	assert(valid(id));
	const claimed = io.locked('admit', () => {
		const slot = load(lane), job = observe(slot.job);
		if (job?.id !== id || job.state != 'queued') return null;
		const op = assert(operations[job.operation]);
		assert(op.lane == lane);
		const pid = int(fs.readlink('/proc/self'));
		const instance = assert(io.identity(pid));
		return update(slot, { ...job, state: 'running', pid, instance, deadline: time() + op.timeout });
	});
	if (!claimed) return false;
	let result;
	try {
		const path = `${root}/request-${id}`;
		const raw = io.read(path, maxState);
		assert(fs.unlink(path));
		// Only the claimed worker can change its running record. Compare the
		// exact prior bytes; never take admit inside a package or CSS lock.
		// Progress is advisory and must not interrupt an installation.
		let prior = io.stringify(claimed);
		const progress = phase => {
			if (!prior) return;
			try {
				const next = io.stringify({ ...claimed, phase });
				io.publish(`${root}/job-${lane}.json`,next,prior);
				prior = next;
			} catch (e) { prior = null; }
		};
		const run = () => operations[claimed.operation].run(io.decode(raw), id, progress);
		// Native updates acquire the exclusive guard after download. Other
		// workers hold its shared side for the entire mutation, not just admission.
		result = claimed.operation in ['apply_update','tweaker_git_update'] ? run() : io.writer(run);
		assert(type(result) == 'object');
	} catch (e) {
		result = { error: e.message, unknown: true };
	}
	return io.locked('admit', () => {
		const slot = load(lane);
		assert(slot.job?.state == 'running' && slot.job.id === id && slot.job.instance === claimed.instance);
		if (length(io.stringify(result)) > maxState - 4096)
			result = { error: 'Result exceeds worker limit', unknown: true };
		return update(slot, { ...claimed, state: result.error ? 'failed' : 'completed', result });
	});
}

return { valid, status, admit, work, observe, active, activity };

'use strict';
import * as fs from 'fs';
const io = require('pt.io');
const root = '/tmp/pt-v5';
const maxState = 1048576;
const queuedSeconds = 30;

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

function status(lane, id, operation) {
	const job = load(lane).job;
	if (!valid(id) || job?.id !== id || type(operation) !== 'string' || job.operation !== operation)
		return { error: 'No matching job', unknown: true };
	return observe(job);
}

function active(lane) { return observe(load(lane).job)?.state in ['queued','running']; }

function admit(lane, id, operation, input, launch) {
	assert(valid(id), 'Invalid job ID');
	const job = io.locked('admit', () => {
		const slot = load(lane);
		const last = observe(slot.job);
		if (last?.id === id || id in last?.recent) return { error: 'Already submitted', id };
		if (last?.state in ['running','queued']) return { error: 'Job in progress' };
		if (lane in ['web','packages'] && (active(lane == 'web' ? 'packages' : 'web') || require('pt.web').holding()))
			return { error:'Web or package operation in progress' };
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
			next = update(slot, { id, operation, lane, state: 'queued', created: time(),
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
		const run = () => operations[claimed.operation].run(io.decode(raw), id);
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

return { valid, status, admit, work, observe, active };

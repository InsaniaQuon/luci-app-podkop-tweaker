'use strict';
import * as fs from 'fs';
import { connect } from 'ubus';
const io = require('pt.io'), svc = require('pt.service'), jobs = require('pt.jobs'), info = require('pt.version');
const path = '/tmp/pt-v5/restart.json', limit = 8192;

function clear(themeOnly) {
	for (let file in assert(fs.lsdir('/tmp'))) {
		if (!match(file,/^luci-indexcache\.[0-9a-f]+\.json$/)) continue;
		const name = '/tmp/' + file;
		assert(io.stat(name)?.type == 'file' && fs.unlink(name), 'Cannot clear LuCI menu cache');
	}
	for (let source in (themeOnly === true ? ['theme'] : ['theme','engine','podkop','tweaker'])) {
		const name = require('pt.system').cachePath(source);
		if (io.stat(name)) assert(fs.unlink(name), 'Cannot clear release cache');
	}
}

function record() {
	const raw = io.read(path,limit,true);
	return raw == null ? null : io.decode(raw);
}

function activity() {
	const old = record();
	if (!(old?.state in ['queued','restarting']) || time() - old.created >= 120) return null;
	return { operation:'luci_restart', state:old.state, elapsed:max(0,time()-old.created),
		phase:old.target in ['theme','tweaker','cache'] ? old.target : null };
}

function holding() { return !!activity(); }

function queue(id, target, version, revision) {
	assert(jobs.valid(id) && target in ['cache','theme','tweaker']);
	const before = svc.status('web');
	assert(before.instance && !holding(), 'Cannot identify current LuCI process or another restart is pending');
	const next = { id, target, expected_version:version, revision, created:time(), before:before.instance, state:'queued' };
	const raw = io.stringify(next);
	io.publish(path,raw,io.read(path,limit,true));
	const script = `trap '' HUP; (sleep 1; exec /usr/bin/ucode /usr/share/ucode/pt/restart.uc ${id}) </dev/null >/dev/null 2>&1 &`;
	assert(system(['/bin/sh','-c',script],3000) == 0, 'Web restart launch unconfirmed');
	return { success:true, applied:true, restart_id:id, new_version:version };
}

function restart(id) {
	assert(jobs.valid(id));
	const raw = io.read(path,limit), job = io.decode(raw);
	assert(job.id === id && job.state === 'queued' && time() - job.created < 120);
	const claim = io.stringify({ ...job, state:'restarting' });
	io.publish(path,claim,raw);
	const done = svc.command('web','restart');
	const next = { ...job, state:done.success ? 'applied' : 'failed', command_exit_code:done.code };
	if (!done.success) next.error = done.error;
	io.publish(path,io.stringify(next),claim);
	return !!done.success;
}

function confirm(id, expected, before, instance) {
	assert(jobs.valid(id) && before && instance && instance !== before && svc.status('web').instance === instance);
	const result = { id, target:'tweaker', state:'applied', before, instance, command_exit_code:0,
		expected_version:expected.version, revision:expected.revision, created:time() };
	io.publish(path,io.stringify(result),io.read(path,limit,true));
}

function status(id) {
	const job = record();
	if (!jobs.valid(id) || job?.id !== id || job.created > time() || time() - job.created > 900)
		return { error:'No matching web operation', unknown:true };
	if (job.state != 'applied' || job.command_exit_code !== 0) return job;
	if (job.target === 'tweaker') {
		const proof = io.decode(io.read('/etc/podkop-tweaker-v5/update.json',4096,true) ?? '{}');
		if (io.stat('/etc/podkop-tweaker-v5/pending.json') || proof.id !== id || proof.state !== 'verified')
			return { ...job, ready:false };
	}
	const web = svc.status('web');
	const restarted = !!web.instance && !!job.before && web.instance !== job.before;
	if (!restarted) return { ...job, restarted:false, ready:false };
	const bus = assert(connect(null,3));
	const live = bus.call('luci.podkopTweaker','identity',{});
	bus.disconnect();
	const installed = job.target == 'theme' ? require('pt.packages').inventory()['luci-theme-argon'] : null;
	const version = job.target == 'theme' ? installed?.version : info.version;
	const ready = version === job.expected_version && live?.version === info.version && live?.revision === info.revision &&
		(job.target == 'theme' ? !!installed?.healthy : job.revision === info.revision);
	return { ...job, installed_version:version, restarted, instance:web.instance, ready };
}

function flush(p) {
	return io.locked('web-update',() => {
		clear();
		return queue(p.restart_id,'cache',info.version,info.revision);
	});
}

return { clear, queue, restart, status, flush, holding, confirm, activity };

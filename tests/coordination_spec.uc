'use strict';
import * as fs from 'fs';
const io = require('pt.io'), jobs = require('pt.jobs'), web = require('pt.web'), svc = require('pt.service');
const check = loadfile('tests/checks.uc')(), reject = check.reject;
const root = io.directory('/tmp/pt-v5'), shared = '/var/lock/podkop-fragment.lock';
const file = '/tmp/live', other = file + '.pt-other';
io.exclusive(file,'source');
io.exclusive(other,'foreign');
reject(() => io.staged(file,'edit',(stage,publish) => {
	io.publish(stage,'swap','edit');
	publish('source');
}), 'Stage changed');
reject(() => io.staged(file,'next',(stage,publish) => {
	io.publish(file,'manual','source');
	publish('source');
}), 'Source changed');
assert(io.read(file,16) === 'manual' && io.read(other,16) === 'foreign' && length(fs.glob(file+'.pt-*')) === 1);
const guard = assert(fs.open(root+'/switch.lock','a+',0600));
assert(guard.lock('sn'));
let writes = 0;
io.writer(() => writes++);
reject(() => io.locked('switch',() => writes++),'Busy: switch');
assert(guard.lock('xn'));
reject(() => io.writer(() => writes++),'Busy: switch');
assert(guard.close() && writes === 1);
assert(fs.mkdir(shared,0700));
reject(() => io.locked('singbox',() => writes++),'Busy: singbox');
assert(fs.rmdir(shared));
reject(() => io.locked('singbox',() => die('validator failed')),'validator failed');
assert(!io.stat(shared) && io.locked('singbox',() => true));

const id = io.randomID(), input = { text:'fixture-only' };
let launches = 0, runs = 0;
const http = require('pt.api').job_status.run;
const systemInfo = require('pt.api').system_info.run;
const rpc = loadfile('usr/share/rpcd/ucode/podkop-tweaker')()['luci.podkopTweaker'].job.call;
const lookup = { operation:'clear_cache', id };
const submit = key => jobs.admit('web',key,lookup.operation,input,() => { launches++; return false; });
const ops = { clear_cache:{ lane:'web',timeout:30,run:p => {
	runs++;
	assert(p.text === input.text && !io.stat(root+'/request-'+id));
	return { success:true };
} } };
const lost = submit(id);
assert(!lost.accepted && lost.unknown && jobs.active('web') && http(lookup).state === 'queued' && !http(lookup).text);
assert(rpc({args:lookup}).state === 'queued');
assert(io.stat(root+'/request-'+id).mode === 0600);
assert(submit(id).error && jobs.admit('packages',io.randomID(),'install',{},() => true).error);
assert(jobs.work('web',id,ops).state === 'completed' && !jobs.work('web',id,ops));
const finished = io.read(root+'/job-web.json',8192);
for (let args in [{...lookup,operation:'apply_update'}, {...lookup,id:io.randomID()}, {operation:lookup.operation}]) {
	for (let reply in [http(args),rpc({args})])
		assert(reply.error === 'No matching job' && reply.unknown === true && !reply.result && !reply.id);
}
assert(http(lookup).result.success && rpc({args:lookup}).state === 'completed' && !rpc({args:lookup}).result);
assert(io.read(root+'/job-web.json',8192) === finished);
assert(launches === 1 && runs === 1);
const next = io.randomID();
submit(next);
const state = io.directory('/etc/podkop-tweaker-v5'), pending = state+'/pending.json';
io.exclusive(pending,'{}');
const paused = jobs.work('web',next,ops);
assert(paused.state === 'failed' && paused.result.unknown && runs === 1);
assert(fs.unlink(pending) && submit(id).error && launches === 2);
const stale = io.randomID(), record = root+'/job-web.json';
submit(stale);
const raw = io.read(record,8192);
io.publish(record,io.stringify({ ...io.decode(raw),created:time()-60 }),raw);
assert(http({...lookup,id:stale}).state === 'start_unconfirmed' && !jobs.work('web',stale,ops));
const failed = io.randomID();
submit(failed);
assert(!io.stat(root+'/request-'+stale));
ops.clear_cache.run = () => ({ large:check.bytes(1048576) });
assert(jobs.work('web',failed,ops).result.unknown && !jobs.active('web'));
reject(() => jobs.admit('web',io.randomID(),'flush',{large:check.bytes(1048576)},() => true),'input too large');
assert(!length(fs.glob(root+'/request-*')));

// A returning page and a rejected submission get only a display summary.
// The real status endpoints still correlate both fields during a live job.
const releases = io.randomID(), op = 'check_updates', args = {operation:op,id:releases};
const overview = () => systemInfo({activity:'1'}).activity;
assert(jobs.admit('releases',releases,op,{force:'1',text:'private fixture'},() => true).accepted);
assert(overview().state === 'queued' && overview().mode === 'manual');
const operations = { check_updates:{lane:'releases',timeout:210,run:(p,key,progress) => {
	progress('theme');
	const live = overview();
	assert(live.phase === 'theme' && live.state === 'running' && live.elapsed >= 0);
	for (let name in keys(live)) assert(name in ['phase','mode','elapsed','overdue','operation','state']);
	assert(index(io.stringify(live),'private fixture') < 0 && key === releases);
	for (let reply in [http(args),rpc({args})])
		assert(reply.phase === 'theme' && reply.elapsed >= 0 && reply.id === key && reply.operation === op);
	for (let lane, operation in {web:'argon_theme_update',packages:'engine_update',releases:op}) {
		const busy = jobs.admit(lane,io.randomID(),operation,{},() => die('Launched duplicate job'));
		assert(busy.error && busy.activity.operation === op && busy.activity.phase === 'theme' && !busy.activity.id);
	}
	progress('private fixture');
	assert(overview().phase == null);
	return {success:true};
} } };
assert(jobs.work('releases',releases,operations).result.success && overview() == null);
const install = io.randomID();
assert(jobs.admit('web',install,'argon_theme_update',{resume:'1'},() => true).accepted);
const returning = systemInfo({});
assert(length(returning) === 1 && returning.activity.mode === 'resume' && !returning.activity.id);
assert(jobs.admit('releases',io.randomID(),op,{},() => false).activity.operation === 'argon_theme_update');
assert(jobs.work('web',install,{argon_theme_update:{lane:'web',timeout:1200,run:() => ({success:true})}}).result.success);

// A restart result is ID- and generation-scoped, even on an equal-version reinstall.
const version = require('pt.version'), proof = state+'/update.json', restart = root+'/restart.json';
const job = {id,created:time(),target:'tweaker',expected_version:version.version,revision:version.revision,
	before:'42:100',state:'applied',command_exit_code:0};
io.exclusive(restart,io.stringify(job));
for (let state in ['queued','restarting']) {
	io.publish(restart,io.stringify({...job,state,target:'theme'}),io.read(restart,8192));
	assert(overview().operation === 'luci_restart' && overview().phase === 'theme' && !overview().id);
	assert(jobs.admit('releases',io.randomID(),op,{},() => false).activity.state === state);
}
io.publish(restart,io.stringify(job),io.read(restart,8192));
assert(overview() == null);
svc.status = () => ({instance:'42:101'});
assert(web.status(io.randomID()).unknown && web.status(id).ready === false);
io.exclusive(proof,io.stringify({id:next,state:'verified'}));
assert(web.status(id).ready === false);
io.publish(proof,io.stringify({id,state:'verified'}),io.read(proof,4096));
io.exclusive(pending,'{}');
assert(web.status(id).ready === false && fs.unlink(pending));
svc.status = () => ({instance:job.before});
assert(web.status(id).restarted === false);
for (let created in [time()-901,time()+60]) {
	io.publish(restart,io.stringify({...job,created}),io.read(restart,8192));
	assert(web.status(id).unknown);
}
print('PASS: staged conflicts, shared/exclusive barriers, lost job ACK, expiry, replay and restart evidence\n');

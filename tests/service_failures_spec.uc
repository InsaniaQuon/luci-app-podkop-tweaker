'use strict';
import * as fs from 'fs';
const io = require('pt.io'), api = require('pt.api'), service = require('pt.service');
const reject = loadfile('tests/checks.uc')().reject;
const path = '/etc/init.d/stubby', raw = '#!/bin/sh\nstart_service() {\n\tprocd_set_param user stubby  # stubby\n}';
const fixed = replace(raw,'user stubby','user root'), raced = replace(raw,'# stubby','# edited');
io.directory('/etc/init.d');
io.exclusive(path,raw,0755);
io.exclusive('/etc/config/stubby',"config stubby 'global'\n option manual '1'\n");
const inspect = api.stubby_init_check.run, fix = api.stubby_init_fix.run;
let mode = 'stopped', restarts = 0;
io.exec = args => {
	if (args[0] == 'pidof') return mode == 'stopped' ? {code:1,details:''} : {unknown:true};
	assert(args[0] === '/bin/sh' && args[1] === '-n' && io.read(args[2],1024) === fixed);
	if (mode == 'conflict') io.publish(path,raced,raw,0755);
	return {success:mode != 'invalid'};
};
service.restart = key => { assert(key == 'stubby'); restarts++; die('fixture interrupted'); };
const stopped = inspect();
assert(stopped.repair.available && stopped.runtime.state === 'stopped' && stopped.listeners.count === 0);
assert(stopped.config.state === 'manual' && !stopped.init.candidate);
mode = 'invalid';
const unknown = inspect();
assert(unknown.runtime.state === 'unknown' && unknown.listeners.state === 'unknown' && unknown.status === 'unknown');
reject(fix,'syntax check failed');
assert(io.read(path,1024) === raw);
mode = 'conflict';
reject(fix,'Source changed');
assert(!restarts && io.read(path,1024) === raced && !length(fs.glob(path+'.pt-*')));
io.publish(path,raw,raced,0755);
mode = 'apply';
const partial = fix();
assert(partial.applied && partial.unknown && !partial.success && partial.error === 'fixture interrupted');
assert(io.read(path,1024) === fixed && io.stat(path).mode === 0755);
assert(!inspect().repair.available && inspect().status === 'unknown' && fix().success && restarts === 1);

const podkop = '/etc/config/podkop', sing = '/etc/config/sing-box', live = '/tmp/live.json';
const uci = "config settings 'settings'\n option config_path '/tmp/live.json'\n";
const svc = "config sing-box 'main'\n option enabled '1'\n option user 'root'\n option conffile '/tmp/live.json'\n";
const json1 = '{"outbounds":[]}', json2 = '{"outbounds":[],"route":{"rules":[]}}';
io.exclusive(podkop,uci);
io.exclusive(sing,svc);
io.exclusive(live,json1);
io.exclusive(live+'.auto-backup','preserve');
io.exclusive('/etc/config/podkop-tweaker',"config settings 'settings'\n option show_argon_tab '0'\n");
function review(items) {
	const content = io.stringify({format:'podkop-tweaker-bundle',version:1,items});
	const checked = api.preflight_bundle.run({content});
	return { content, checked, revision:checked.revision };
}
const incoming = { 'singbox-uci':{content:svc+'# new\n'}, singbox:{content:json2} };
let validations = 0;
io.exec = args => {
	assert(args[0] === '/usr/bin/sing-box' && args[1] === 'check' && args[2] === '-c');
	assert(io.read(args[3],4096) in [json1,json2]);
	validations++;
	return mode === 'unknown' ? {unknown:true} : {success:true};
};
const failed = review({...incoming,podkop:{content:'not UCI'}});
assert(!failed.checked.ready && !failed.checked.checks.podkop.ok &&
	!failed.checked.checks['singbox-uci'].ok && !failed.checked.checks.singbox.ok);
assert(!api.import_bundle.run(failed).applied);
assert(!validations && io.read(sing,1024) === svc && io.read(live,1024) === json1);
io.directory('/tmp/.uci');
io.exclusive('/tmp/.uci/sing-box','pending');
reject(() => api.save_singbox_config.run({content:json2}),'Uncommitted edits');
assert(fs.unlink('/tmp/.uci/sing-box'));
mode = 'unknown';
reject(() => api.save_singbox_config.run({content:json2}),'Cannot run sing-box check');
assert(io.read(live+'.auto-backup',1024) === 'preserve' && io.read(live,1024) === json1);
mode = 'valid';
service.restart = key => {
	assert(key == 'singbox' && io.stat('/var/lock/podkop-fragment.lock'));
	restarts++;
	return {error:'synthetic restart failure',command_exit_code:1,details:'fixture diagnostics'};
};
const result = api.import_bundle.run(review({...incoming,argon:{settings:{}},fragment:{},
	tweaker:{content:"config settings 'settings'\n option show_argon_tab '1'\n"}}));
assert(result.partial && !result.complete && result.results.tweaker.ok && restarts === 2);
assert('argon' in result.skipped && 'fragment' in result.skipped && !io.stat('/etc/config/argon'));
for (let key in ['singbox','singbox-uci']) {
	const r = result.results[key];
	assert(!r.ok && r.applied && r.restart_required && r.details === 'fixture diagnostics' && r.restart.command_exit_code === 1);
}
assert(io.read(live,1024) === json2 && io.read(live+'.auto-backup',1024) === json1);
assert(io.read(sing+'.bundle-backup',1024) === svc && io.read(sing,1024) === incoming['singbox-uci'].content);
assert(!io.stat('/var/lock/podkop-fragment.lock') && !length(fs.glob('/tmp/pt.*')));

for (let key in ['podkop','stubby']) {
	const read = api[key+'_autostart'].run, toggle = api[key+'_autostart_toggle'].run;
	let result = {code:1,details:''}, actions = [];
	io.exec = args => {
		assert(args[0] === '/etc/init.d/'+key);
		push(actions,args[1]);
		return args[1] === 'enabled' ? result : {success:true,code:0};
	};
	assert(read().enabled === false);
	result = {code:1,details:'synthetic IO error'};
	assert(read().error);
	result = {unknown:true};
	const uncertain = toggle({action:'enable'});
	assert(uncertain.unknown && !exists(uncertain,'enabled'));
	result = {success:true,code:0};
	assert(toggle({action:'disable'}).unknown);
	assert(toggle({action:'enable'}).enabled === true);
	assert(join(',',actions) === 'enabled,enabled,enable,enabled,disable,enabled,enable,enabled');
}
print('PASS: Stubby runtime, repair conflicts, unsettled UCI, bundle dependencies, shared restart and autostart readback\n');

'use strict';
const io = require('pt.io'), c = require('pt.config'), s = require('pt.service');
const a = "# retain\r" + "\nconfig settings 'settings'\n option config_path '/etc/sing-box/custom.json'\n list nodes 'two\nlines'\n";
const b = replace(a, 'two', 'three');
const spec = { key: 'podkop', path: '/tmp/podkop', backup: '/tmp/saved', cap: 1048576 };
const settings = c.parse(a);
assert(settings.settings.nodes[0] == 'two\nlines');
assert(c.checkedPath(settings, { main: { conffile: '/etc/sing-box/custom.json' } }) == settings.settings.config_path);
function reject(fn) {
	let caught = false;
	try { fn(); } catch (e) { caught = true; }
	assert(caught);
}
reject(() => c.checkedPath(settings, { main: { conffile: '/etc/old.json' } }));
io.exclusive(spec.path, a);
assert(c.write(spec, a, { skip: true }).unchanged && !io.stat(spec.backup));
assert(c.write(spec, b, { restart: false }).applied);
assert(io.read(spec.backup, 1024) === a && io.read(spec.path, 1024) === b);
reject(() => c.write(spec, "config broken '", { restart: false }));
assert(c.write(spec, null, { restore: true, restart: false }).applied);
assert(io.read(spec.path, 1024) === a);
reject(() => c.write(spec, b, { restart: false, recheck: () => io.publish(spec.path, 'external', a) }));
assert(io.read(spec.path, 1024) == 'external');
const invalid = 'Backup skipped: previous configuration failed validation.';
assert(c.write(spec, b, { restart: false }).warning === invalid + ' Existing backup left unchanged.');
assert(io.read(spec.backup, 1024) === a);
const stub = c.describe('stubby');
const stubby = "config stubby 'global'\n";
io.exclusive(stub.path,'');
for (let old in ['', ' \t\n', 'invalid']) {
	io.publish(stub.path,old,io.read(stub.path,1024));
	const saved = c.write(stub,stubby,{restart:false});
	assert(saved.applied && saved.warning === (length(trim(old)) ? invalid : null) && !io.stat(stub.backup));
}
const next = replace(stubby,'global','other');
assert(c.write(stub,next,{restart:false}).applied && io.read(stub.backup,1024) === stubby);
io.publish(stub.path,'',next);
const first = c.write(stub,next,{restart:false});
assert(first.applied && !first.warning && io.read(stub.backup,1024) === stubby);
io.publish(stub.path,'invalid',next);
assert(c.write(stub,stubby,{restart:false}).warning === invalid + ' Existing backup left unchanged.');
assert(io.read(stub.backup,1024) === stubby);
const running = { running: true, pid: 1 };
assert(s.identify({ a: { instances: { one: running, two: running } } }, 'a').error);
assert(s.identify({}, 'a').running === false && s.identify(null, 'a').error);
for (let entry in [{}, {autostart:false}, {data:{fixture:1}}, {autostart:false,data:{}},
	{instances:{}}, {instances:{main:{running:false,exit_code:0}}}]) {
	const state = s.identify({stubby:entry},'stubby');
	assert(state.running === false && !state.error);
	const ack = s.evidence(state,{success:true,code:0});
	assert(ack.previous_identity_known && ack.previous_running === false);
	assert(!s.changed(ack,state) && !s.changed(ack,{running:true}) && s.changed(ack,{running:true,instance:'11:7'}));
}
for (let reply in [false, [], {other:{}}, {stubby:{},other:{}}])
	assert(s.identify(reply,'stubby').error);
for (let entry in [null, [], 0, 'bad', {running:false}, {data:[]}, {autostart:0}, {instance:{}},
	{instances:null}, {instances:[]}, {instances:0}, {instances:{main:null}}, {instances:{main:{running:0}}},
	{instances:{main:{running:false,pid:1}}}, {instances:{main:{running:true,pid:0}}},
	{instances:{main:{running:true,pid:'1'}}}, {instances:{main:{running:true}}}]) {
	const state = s.identify({stubby:entry},'stubby');
	assert(state.error && !exists(state,'running') && !s.evidence(state,{success:true,code:0}).previous_identity_known);
}
const before = s.evidence({ running: true, instance: '7:1' }, { success: true, code: 0 });
assert(!s.changed(before, { running: true, instance: '7:1' }));
assert(s.changed(before, { running: true, instance: '7:2' }));
assert(!s.changed(s.evidence({}, { code: 0 }), { running: true, instance: '7:2' }));
print('PASS: native multiline UCI, exact rollback, conflicting writer, restart proof\n');

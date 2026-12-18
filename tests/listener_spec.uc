'use strict';
const fs = require('fs'), io = require('pt.io'), bind = require('pt.bindings'), bus = require('ubus');
const reject = loadfile('tests/checks.uc')().reject;
const path = '/etc/config/podkop', empty = "config settings 'settings'\n";
const link = 'vless://a@one.test:443#blue', key = bind.key(link);
const full = empty + "config section 'main'\n option connection_type 'proxy'\n" +
	` option proxy_config_type 'url'\n option proxy_string '${link}'\n`;
const initial = bind.bytes({main:[
	{binding_id:'ab-0',binding_key:key,subscription_url:'https://feed.test/one'},
	{subscription_url:'https://feed.test/missing',proxy_name:'unresolved',paused:true}
]});
io.exclusive(path,full);
io.exclusive('/etc/config/podkop-tweaker',empty);
io.exclusive(bind.path,initial);
io.directory('/tmp/.uci');
const pending = '/tmp/.uci/podkop';
const boot = '00000000-0000-0000-0000-000000000001', readfile = fs.readfile;
fs.readfile = (name,limit) => name == '/proc/sys/kernel/random/boot_id' ? boot : readfile(name,limit);

// A single replaceable timer models uloop.timer.set(). Drive each listener
// until the service object disappears, then simulate procd respawning it.
let due, fire, event, disconnect, drive, ended, subscribed = 0, allow = true;
let session = {values:{}}, reads = 0, blockAt = 0;
const rollback = {values:{rollback:{timeout:time()+300,session:'fixture',token:'fixture'}}};
modules.uloop = {
	init:() => { due = fire = null; ended = false; },
	timer:(ms,fn) => {
		assert(ms === -1 && fire === null);
		fire = fn;
		return {set:delay => { due = delay; return true; }};
	},
	run:() => { drive(); assert(ended); },
	end:() => { ended = true; }
};
bus.connect = (socket,seconds) => seconds === 3 ? {
	call:(object,method,p) => {
		assert(object === 'session' && method === 'get' && p.keys[0] === 'rollback');
		return ++reads === blockAt ? rollback : session;
	},
	disconnect:() => {}
} : {
	subscriber:(notify,gone) => {
		event = notify;
		disconnect = gone;
		return {subscribe:name => { assert(name === 'service'); subscribed++; return allow; }};
	}
};
const sync = require('pt.sync'), commands = [];
global.system = (args,ms) => {
	assert(args[0] === '/usr/bin/ucode' && args[1] === '/usr/share/ucode/pt/automation.uc' && ms === 30000);
	push(commands,args[2]);
	// Execute the same locked inventory update as the seed/reconcile child.
	try { io.writer(() => sync.run(args[2] === 'seed')); }
	catch (e) {
		assert(e.message in ['Pending LuCI apply','Podkop changed'],e.message);
		return 75;
	}
	return 0;
};
function tick(ms, action) {
	assert(due === ms,`Expected ${ms} ms, got ${due}`);
	const count = length(commands);
	due = null;
	fire();
	assert(length(commands) === count+1 && commands[count] === action);
}
const change = {type:'config.change',data:{config:'podkop'}};
const start = {type:'instance.start',data:{service:'podkop'}};
session = {};
reject(sync.settled,'LuCI rollback unknown');
session = rollback;
drive = () => {
	for (let ms in [1,2000,4000,8000,16000,32000,60000,60000]) tick(ms,'seed');
	assert(bind.load().raw === initial);
	session = {values:{}};
	tick(60000,'seed');
	const seeded = bind.load();
	assert(seeded.state['.sync_inventory'].boot === boot);
	assert(seeded.state['.sync_inventory'].owners.main[key] === 'ab-0' && seeded.state.main[1].paused);
	event({type:'instance.start',data:{service:'stubby'}});
	event({type:'config.change',data:{config:'network'}});
	assert(due === null);

	io.publish(path,empty,full);
	io.exclusive(pending,'draft');
	const count = length(commands);
	event(change); event(start); event(change);
	assert(length(commands) === count);
	tick(500,'reconcile');
	assert(due === 2000 && bind.load().raw === seeded.raw);
	tick(2000,'reconcile');
	assert(due === 4000 && fs.unlink(pending));
	// A new event interrupts backoff. A rollback appearing between the
	// two checks still prevents the staged deletion from being published.
	event(start);
	blockAt = reads+2;
	tick(500,'reconcile');
	assert(due === 2000 && reads === blockAt && bind.load().raw === seeded.raw);
	assert(!length(fs.glob(bind.path+'.pt-*')));
	tick(2000,'reconcile');
	const state = bind.load().state;
	assert(due === null && state.main[0] === null && state.main[1].paused && state.main[1].proxy_name === 'unresolved');
	disconnect();
};
sync.listen();
assert(ended && subscribed === 1);
// A fresh listener must seed again, even if a previous generation had
// established ownership immediately before it lost the subscription.
io.publish(path,full,empty);
io.publish(bind.path,initial,bind.load().raw);
assert(io.writer(() => sync.run(true)) === 0);
io.publish(path,empty,full);
drive = () => {
	tick(1,'seed');
	assert(bind.load().state.main[0].binding_id === 'ab-0');
	event(change);
	tick(500,'reconcile');
	assert(due === null && bind.load().state.main[0].binding_id === 'ab-0');
	disconnect();
};
sync.listen();
assert(ended && subscribed === 2);
allow = false;
reject(sync.listen);
assert(subscribed === 3 && due === null);

const service = require('pt.service'), actions = [], enable = '/etc/rc.d/S98pt-subscription-sync';
io.directory('/etc/rc.d');
let running = false;
service.status = name => { assert(name === 'sync'); return {running}; };
service.command = (name,action) => {
	assert(name === 'sync');
	push(actions,action);
	if (action === 'enable') assert(fs.symlink('../init.d/pt-subscription-sync',enable));
	if (action === 'start') running = true;
	return {success:true};
};
assert(sync.enable() && sync.enable() && join(',',actions) === 'enable,start');
assert(fs.unlink(enable) && fs.symlink('../init.d/unrelated',enable));
reject(sync.enable,'Unexpected boot link');
assert(length(actions) === 2 && fs.readlink(enable) === '../init.d/unrelated');
print('PASS: service subscription, event coalescing, capped retries, rollback races, respawn seed and enable\n');

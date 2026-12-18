'use strict';
const bus = require('ubus'), io = require('pt.io'), info = require('pt.version');
const identity = io.identity, pid = 424242;
let started = 10, rpc = info;
io.identity = n => n === pid ? `${pid}:${started}` : identity(n);
bus.connect = () => ({
	call:(object,method,p) => {
		if (object === 'luci.podkopTweaker' && method === 'identity') return rpc;
		assert(object === 'service' && method === 'list' && p.name === 'uhttpd');
		return {uhttpd:{instances:{main:{running:true,pid}}}};
	},
	error:() => null, disconnect:() => {}
});
const http = loadfile('tests/http.uc')(), web = require('pt.web'), sys = require('pt.system');
const reject = loadfile('tests/checks.uc')().reject;
const status = id => http.get('restart_status',`id=${id}`).data;
const activity = () => http.get('system_info','activity=1').data.activity;
const sources = ['podkop','engine','theme','tweaker'], menu = '/tmp/luci-indexcache.01af.json';
io.directory('/tmp/pt-v5');
io.exclusive(menu+'.bak','foreign');
let launches = 0, restarts = 0;
for (let fail in [false,true]) {
	const id = io.randomID(), other = io.randomID();
	for (let source in sources) io.exclusive(sys.cachePath(source),'cached');
	io.exclusive(menu,'menu');
	global.system = (args, ms) => {
		assert(ms === 3000 && args[0] === '/bin/sh' && args[1] === '-c');
		assert(index(args[2],`/usr/share/ucode/pt/restart.uc ${id}`) >= 0);
		launches++;
		return 0;
	};
	io.exec = (args, seconds) => {
		assert(join(' ',args) === '/etc/init.d/uhttpd restart' && seconds === 90);
		assert(activity().state === 'restarting');
		restarts++;
		return fail ? {code:1,error:'restart failed'} : {success:true,code:0};
	};
	const result = http.job('clear_cache','web',id);
	assert(result.applied && result.success && result.restart_id === id && result.new_version === info.version);
	for (let source in sources) assert(!io.stat(sys.cachePath(source)));
	assert(!io.stat(menu) && io.read(menu+'.bak',32) === 'foreign');
	const queued = status(id);
	assert(queued.target === 'cache' && queued.state === 'queued' && !queued.ready && status(other).unknown);
	const busy = http.send('update_start',{body:`token=test%2Btoken&job_id=${other}`}).data;
	assert(busy.error && busy.activity.operation === 'luci_restart' && busy.activity.phase === 'cache');
	reject(() => web.restart(other));
	assert(io.writer(() => web.restart(id)) === !fail);
	reject(() => web.restart(id));
	assert(!activity());
	const done = status(id);
	if (fail) {
		assert(done.state === 'failed' && done.command_exit_code === 1 && !done.ready && done.error === 'restart failed');
		continue;
	}
	assert(done.state === 'applied' && done.command_exit_code === 0 && !done.restarted && !done.ready);
	started++;
	rpc = {version:info.version,revision:info.revision+1};
	const stale = status(id);
	assert(stale.restarted && !stale.ready);
	rpc = info;
	const ready = status(id);
	assert(ready.restarted && ready.ready && ready.instance !== ready.before && ready.installed_version === info.version);
}
assert(launches === 2 && restarts === 2);
print('PASS: explicit cache clearing, queued restart ownership, command exit, new uhttpd and LuCI identity\n');

'use strict';
const io = require('pt.io'), bus = require('ubus');
let running = false, started = 10, unavailable = false, failedQuery = false;
const queries = [];
bus.connect = () => ({
	call:(object,method,p) => {
		push(queries,`${object}.${method}:${p.name}`);
		if (unavailable) return null;
		return running ? { [p.name]:{instances:{main:{running:true,pid:42}}} } : { [p.name]:{} };
	},
	error:() => failedQuery ? 'Timeout' : null,
	disconnect:() => {}
});
io.identity = pid => `${pid}:${started}`;
const http = loadfile('tests/http.uc')(), get = http.get;
const active = '/tmp/custom.json', lock = '/var/lock/podkop-fragment.lock';
io.exclusive('/etc/config/sing-box',`config sing-box 'main'\n option conffile '${active}'\n`);
const files = {
	podkop:{path:'/etc/config/podkop', raw:`config settings 'settings'\n option config_path '${active}'\n`,
		backup:'podkop-auto-backup.conf', exported:'podkop-config-export.conf'},
	stubby:{path:'/etc/config/stubby', raw:"config stubby 'global'\n option manual '0'\n",
		backup:'stubby-backup.txt', exported:'stubby-config.txt'},
	singbox:{path:active, raw:'{"outbounds":[]}\n',backup:'singbox-backup.json',exported:'singbox-config.json'}
};
function attachment(action, name, bytes) {
	const r = get(action);
	assert(r.raw === bytes && index(r.headers,'application/octet-stream') >= 0,action);
	assert(`content-length: ${length(bytes)}` in split(r.headers,'\r\n'));
	assert(index(r.headers,`attachment; filename="${name}"`) >= 0 && index(r.headers,'x-pt-config-path:') < 0);
}
for (let key, file in files) {
	const prefix = key == 'podkop' ? '' : key+'_';
	const init = key == 'singbox' ? 'sing-box' : key;
	const process = key == 'stubby' ? 'stubby' : 'sing-box';
	const status = () => get(prefix+'service_status').data;
	const commands = [], checked = [];
	function toggle(action) {
		const result = http.send(key+'_service_toggle',{body:`token=test%2Btoken&action=${action}`}).data;
		assert(join(',',commands) === (action === 'restart' ? '' : action));
		pop(commands);
		return result;
	}
	let mode = 'ok';
	io.exec = (args, seconds) => {
		assert(!!io.stat(lock) === (key == 'singbox'));
		if (args[0] == '/usr/bin/sing-box') {
			assert(key == 'singbox' && args[1] == 'check' && args[2] == '-c' && seconds === 15);
			const raw = io.read(args[3],4096);
			push(checked,raw);
			return raw == '{}' ? {code:1,details:'rejected candidate'} : {success:true,code:0};
		}
		assert(args[0] === '/etc/init.d/'+init && length(args) === 2 && seconds === 90);
		push(commands,args[1]);
		if (mode == 'failed') return {error:'Command failed',code:7,details:'synthetic failure'};
		if (mode == 'lost') return {error:'Interrupted',unknown:true};
		if (mode == 'ok') {
			running = args[1] != 'stop';
			if (running) started++;
		}
		return {success:true,code:0};
	};
	running = false;
	failedQuery = true;
	assert(status().error && !exists(status(),'running'));
	failedQuery = false;
	assert(toggle('restart').details === 'Invalid service action');
	const start = toggle('start');
	assert(start.success && start.applied && start.requested === 'start' && start.command_accepted);
	assert(start.previous_running === false && start.previous_identity_known && start.running && start.instance === status().instance);
	const stop = toggle('stop');
	assert(stop.success && stop.requested === 'stop' && stop.previous_instance === start.instance && stop.running === false);
	for (let action in ['stop','start']) {
		const prior = action === 'stop';
		running = prior;
		mode = 'unchanged';
		const missed = toggle(action);
		assert(missed.unknown && !missed.success && !missed.applied && missed.command_exit_code === 0 && missed.running === prior);
		mode = 'failed';
		const failed = toggle(action);
		assert(!failed.success && !failed.unknown && failed.command_result_known && failed.command_exit_code === 7 &&
			failed.details === 'synthetic failure');
		mode = 'lost';
		const lost = toggle(action);
		assert(lost.unknown && !lost.command_result_known && !lost.success);
		unavailable = true;
		mode = 'ok';
		const blind = toggle(action);
		assert(blind.unknown && !blind.success && !blind.previous_identity_known && blind.command_exit_code === 0);
		unavailable = false;
	}
	const upload = raw => http.send('import_'+prefix+'config',{mime:http.multi,chunk:11,
		body:http.token + http.part('content_file',raw,true) + http.end}).data;
	const next = key == 'singbox' ? '{"outbounds":[], "route":{}}\r\n' : file.raw + '# imported\r\n';
	io.exclusive(file.path,file.raw);
	const before = status(), saved = upload(next);
	assert(saved.success && saved.applied && saved.restarting && saved.verification_required && saved.command_exit_code === 0);
	assert(saved.previous_instance === before.instance && status().instance !== before.instance);
	assert(io.read(file.path,4096) === next && io.read(file.path+'.auto-backup',4096) === file.raw);
	attachment('export_'+prefix+'config',file.exported,next);
	attachment('download_'+prefix+'backup',file.backup,file.raw);
	const invalid = upload(key == 'singbox' ? '{}' : 'invalid UCI');
	assert(invalid.error && !invalid.applied && length(commands) === 1);
	assert(io.read(file.path,4096) === next && io.read(file.path+'.auto-backup',4096) === file.raw);
	mode = 'failed';
	const partial = upload(file.raw);
	assert(partial.applied && !partial.success && partial.command_exit_code === 7 && partial.details === 'synthetic failure');
	assert(io.read(file.path,4096) === file.raw && io.read(file.path+'.auto-backup',4096) === next);
	assert(join(',',commands) === 'restart,restart' && !io.stat(lock));
	if (key == 'singbox') assert(io.stringify(checked) === io.stringify([next,file.raw,'{}',file.raw,next]));
	assert(length(queries) && !length(filter(queries,q => q !== 'service.list:'+process)));
	splice(queries,0,length(queries));
}
const sub = "config settings 'settings'\n# subscription backup\r\n";
io.exclusive('/etc/config/podkop.sub-backup',sub);
attachment('download_sub_backup','podkop-sub-backup.conf',sub);
const facts = get('backup_info').data;
assert(facts.config_path === active && facts.auto_backup_time && facts.auto_sub_backup_time &&
	facts.stubby_backup_time && facts.singbox_backup_time);
print('PASS: HTTP Start/Stop, procd evidence, single imports, validation, failed restarts and exact exports/backups\n');

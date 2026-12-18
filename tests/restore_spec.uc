'use strict';
import * as fs from 'fs';
const io = require('pt.io'), bind = require('pt.bindings'), config = require('pt.config'), bundle = require('pt.bundle');
const svc = require('pt.service'), sync = require('pt.sync'), schedule = require('pt.schedule'), hook = require('pt.hook');
const reject = loadfile('tests/checks.uc')().reject;
const app = '/etc/config/podkop-tweaker', pod = '/etc/config/podkop', sing = '/etc/config/sing-box', stub = '/etc/config/stubby';
const frag = 'wrapper-fragment', mask = 'wrapper-finalmask', option = 'outbound_wrapper_v1';
const a = 'vless://a@one.test:443#blue', b = 'vless://b@two.test:443#green', c = 'vless://c@three.test:443#amber';
const raw = `config settings 'settings'
 option config_path '/tmp/live.json'
 option dns_type 'udp'
 option dns_server '127.0.0.53'
config section 'main'
 option connection_type 'proxy'
 option proxy_config_type 'selector'
 list selector_proxy_links '${a}'
 list selector_proxy_links '${b}'
 list selector_proxy_links '${c}'
`;
const service = "config sing-box 'main'\n option conffile '/tmp/live.json'\n option enabled '1'\n option user 'root'\n";
const stubby = "config stubby 'global'\n list listen_address '127.0.0.53@53'\n";
const settings = "config settings 'settings'\n option show_argon_tab '0'\n # keep local\n option other 'unchanged'\n";
const saved = { tcp:true, record:false, delay:'123ms', rules:{'main:old':'fragment','main:green':'tlshello-6-98'} };
const current = { tcp:false, record:true, delay:'333ms', rules:{'main!:fa-0':'podkop-engine','main:amber':'fragment'} };
const state = { version:1, '.wrapper_aliases':{'main:old':'fa-0'}, '.sync_inventory':{boot:'foreign'},
	main:[null,{binding_id:'fa-0',binding_key:bind.key(a),subscription_url:'https://offline.test/feed',paused:true,custom:true}],
	gone:[{proxy_name:'old',subscription_url:'https://gone.test/expired'}] };
const encode = p => settings + ` option ${option} '${trim(io.stringify(p))}'\n`;
const read = () => require('pt.outbound').policy(config.disk('podkop-tweaker').sections.settings[option]);
const request = (items,selection) => ({ content:io.stringify({format:'podkop-tweaker-bundle',version:2,items}), items:selection });
function review(p) {
	const v = bundle.preflight(p);
	assert(v.ready,io.stringify(v));
	return { ...p, revision:v.revision, v };
}
function restore(p) {
	const result = bundle.restore(p);
	assert(result.complete,io.stringify(result));
	return result;
}
io.exclusive(app,encode(saved));
io.exclusive(pod,raw);
io.exclusive(sing,service);
io.exclusive(stub,stubby);
io.exclusive(bind.path,bind.bytes(state));
const initial = '{"outbounds":[]}';
io.exclusive('/tmp/live.json',initial);
let ready = false, calls = [], writes = [], scheduleError = false, changed = false;
hook.ready = () => ready;
sync.settled = () => true;
io.exec = args => {
	assert(args[0] === '/usr/bin/sing-box', 'Unexpected external command');
	if (args[1] === 'version') return { success:true,output:'sing-box version 1.14.9-pdk-r32\nTags: podkop_slim\nFeatures: dialer.finalmask\n' };
	assert(args[1] === 'check' && args[2] === '-c');
	return {success:true};
};
svc.restart = key => {
	assert(!io.stat('/var/lock/podkop-fragment.lock') || key === 'singbox');
	push(calls,key);
	return {success:true, command_exit_code:0, restarting:true, previous_identity_known:true,
		previous_running:true, previous_instance:'17:1'};
};
svc.status = key => {
	assert(key === 'stubby');
	push(calls,'observed');
	return { running:true, instance:'17:2' };
};
schedule.apply = s => {
	push(calls,'schedule');
	if (scheduleError) die('Synthetic schedule failure');
	assert(io.read('/tmp/next.json',512) === initial && !s.auto_update_interval);
};

// Export afresh each time: replaying a single archive cannot detect line growth.
const policyLine = `\toption ${option} '${trim(io.stringify(saved))}'`;
const tail = "  config appearance 'appearance'\n\toption mono_font_size '15'\n";
const prefix = settings + "\t \n# keep this gap\n";
function cycles(source, portable) {
	io.publish(app,source,io.read(app,4096));
	for (let i = 0; i < 3; i++) {
		const content = bundle.download({items:'tweaker'}).body;
		assert(io.decode(content).items.tweaker.content === portable, 'Unexpected portable settings bytes');
		restore(review({content,items:'tweaker'}));
		assert(io.read(app,4096) === source, 'Settings drifted across a fresh round trip');
	}
}
cycles(prefix + policyLine + '\n' + tail, prefix + tail);
cycles(prefix + policyLine + ' \t\r\n', prefix);
cycles(prefix + policyLine, prefix);
cycles(prefix + policyLine + '  # keep inline\n' + tail, prefix + '\t  # keep inline\n' + tail);

// Import changed portable settings without consuming the next section's indentation.
const imported = replace(settings,'unchanged','imported');
restore(review(request({tweaker:{content:imported+tail}},'tweaker')));
assert(io.read(app,4096) === imported + policyLine + '\n' + tail);
assert(io.decode(bundle.download({items:'tweaker'}).body).items.tweaker.content === imported + tail);
io.publish(app,encode(saved),io.read(app,4096));

// No live JSON, feed URL, device inventory or raw node link in a policy-only export.
const policies = bundle.download({items:frag+','+mask});
assert(!match(policies.body,/vless:|offline\.test|sync_inventory|outbounds/));
const defaults = io.decode(bundle.download({}).body).items;
assert(!defaults.singbox && !defaults['singbox-uci'] && defaults[frag] && defaults[mask]);
const full = io.decode(bundle.download({items:`tweaker,subs,podkop,${frag},${mask}`}).body);
assert(!config.parse(full.items.tweaker.content).settings[option]);
assert(full.items[frag].rules['main!:fa-0'] === 'fragment' && full.items[mask].rules['main:green'] === 'tlshello-6-98');
assert(full.items.subs.data['.wrapper_aliases']['main:old'] === 'fa-0' && !full.items.subs.data['.sync_inventory']);
assert(full.items.subs.data.main[1].paused === true);
io.publish(app,encode(current),encode(saved));
const only = review({content:policies.body,items:mask});
assert(!only.v.conflicts && index(only.v.checks[mask].warning,'Repair') >= 0);
restore(only);
let p = read();
assert(p.rules['main:green'] === 'tlshello-6-98' && p.rules['main:amber'] === 'fragment' &&
	!p.rules['main!:fa-0'] && p.delay === '333ms' && !length(calls));
assert(index(io.read(app,4096),'# keep local') >= 0);
io.publish(app,encode(current),io.read(app,4096));
ready = true;
const change = review({content:policies.body,items:frag});
assert(change.v.conflicts === 1 && change.v.services[frag] === 'podkop');
assert(!bundle.restore(change).applied && io.read(app,4096) === encode(current));
assert(!bundle.restore({...change,items:mask,replace:'1'}).applied);
io.publish(pod,raw+'# edit\n',raw);
assert(!bundle.restore({...change,replace:'1'}).applied && !length(calls));
io.publish(pod,raw,raw+'# edit\n');
restore({...change,replace:'1'});
p = read();
assert(p.tcp && !p.record && p.delay === '123ms' && p.rules['main!:fa-0'] === 'fragment' &&
	!p.rules['main:amber'] && join(',',calls) === 'podkop');

// A settings-only import preserves the policy. A mask-only restore requires
// the connection fingerprint even for a known subscription binding.
const tweaker = "config settings 'settings'\n option show_argon_tab '1'\n option keep 'new'\n";
restore(review(request({tweaker:{content:tweaker}},'tweaker')));
assert(read().rules['main!:fa-0'] === 'fragment' && config.disk('podkop-tweaker').sections.settings.keep === 'new');
const item = {rules:{'main!:fa-0':'tlshello-0-len'},identities:{'main!:fa-0':null}};
const noKey = review(request({[mask]:item},mask));
assert(noKey.v.checks[mask].warning && restore(noKey).results[mask].unchanged);
assert(read().rules['main!:fa-0'] === 'fragment');
item.identities['main!:fa-0'] = full.items[frag].identities['main!:fa-0'];
const check = review(request({[mask]:item},mask));
assert(check.v.conflicts === 1 && join(',',check.v.available) === mask);
restore({...check,replace:'1'});
assert(read().rules['main!:fa-0'] === 'tlshello-0-len' && config.disk('podkop-tweaker').sections.settings.keep === 'new');
const other = replace(raw,b,'vless://different@two.test:443#green');
io.publish(pod,other,raw);
const mismatch = review({content:policies.body,items:mask});
assert(mismatch.v.checks[mask].warning && restore(mismatch).results[mask].unchanged);
assert(!read().rules['main:green'] && read().rules['main!:fa-0'] === 'tlshello-0-len');
io.publish(pod,raw,other);

// Optional components, invalid syntax, mismatched future paths and a busy
// backup slot are known before publishing even the first selected file.
const selected = {tweaker:{content:settings},stubby:{content:stubby},podkop:{content:raw},
	subs:full.items.subs,[frag]:full.items[frag],[mask]:full.items[mask],
	'singbox-uci':{content:service},singbox:{content:initial}};
const before = io.read(app,4096);
const missing = review(request(selected));
assert(missing.v.checks.stubby.warning && !missing.v.services.stubby);
assert(restore(review(request(selected,'stubby'))).results.stubby.service === null);
assert(fs.unlink(stub+'.auto-backup'));
io.publish(stub,'',stubby);
const absent = restore(review(request(selected,'stubby'))).results.stubby;
assert(absent.ok && absent.warning_count === 1 && absent.warning === missing.v.checks.stubby.warning &&
	!io.stat(stub+'.auto-backup'));
io.publish(stub,'invalid',stubby);
const both = restore(review(request(selected,'stubby'))).results.stubby;
assert(both.ok && both.warning_count === 2 && index(both.warning,'Backup skipped: previous configuration failed validation.') === 0 &&
	index(both.warning,'Stubby is not installed') > 0 && !io.stat(stub+'.auto-backup'));
for (let version in [1,3,'2']) {
	const req = {content:io.stringify({format:full.format,version,items:{tweaker:{content:settings}}}),items:'tweaker'};
	assert(!bundle.preflight(req).ready);
	reject(() => bundle.restore(req),'Expected Bundle v2');
	assert(io.read(app,4096) === before);
}
for (let item in [{singbox:{content:'{"a":1,}'}},{stubby:{content:'invalid'}},
	{'singbox-uci':{content:replace(service,'live','next')}},{[mask]:{rules:{bad:'unknown'},identities:{bad:null}}},
	{subs:{data:{main:[{subscription_url:'bad'}]}}},{subs:{data:{main:[{paused:'false'}]}}},
	{tweaker:{content:encode(saved)}}]) {
	const req = request({...selected,...item});
	const fail = bundle.preflight(req);
	assert(!fail.ready && !bundle.restore({...req,revision:fail.revision,replace:'1'}).applied);
	assert(io.read(app,4096) === before && !io.stat(stub+'.auto-backup'));
}
assert(fs.mkdir('/tmp/live.json.auto-backup'));
assert(!bundle.preflight(request(selected)).ready && fs.rmdir('/tmp/live.json.auto-backup'));
assert(!bundle.preflight(request({...selected,podkop:{content:replace(raw,'/tmp/live.json',bind.path)},
	'singbox-uci':{content:replace(service,'/tmp/live.json',bind.path)}})).ready);
io.directory('/etc/init.d');
io.exclusive('/etc/init.d/stubby','fixture',0755);
assert(review(request({...selected,stubby:{content:replace(stubby,'@53','@54')}})).v.checks.podkop.warning);
selected.podkop.content = replace(raw,'live','next');
selected['singbox-uci'].content = replace(service,'live','next');
io.publish(stub,'',stubby);
const complete = review(request(selected));
assert(complete.v.services.singbox === 'podkop' && complete.v.conflicts === 1 && complete.v.checks.subs.warning);
const publish = io.publish;
io.publish = (path,bytes,prior,mode) => {
	if (path in [app,pod,bind.path,stub,sing,'/tmp/next.json']) push(writes,path);
	return publish(path,bytes,prior,mode);
};
calls = [];
svc.restart = key => {
	assert(!io.stat('/var/lock/podkop-fragment.lock') || key === 'singbox');
	push(calls,key);
	const name = key === 'podkop' ? 'sing-box' : key;
	return svc.evidence(svc.identify({[name]:{}},name),{success:true,code:0});
};
const firstBoot = restore({...complete,replace:'1'});
assert(firstBoot.restarts.stubby.previous_identity_known && firstBoot.restarts.stubby.previous_running === false);
assert(firstBoot.results.stubby.ok && !firstBoot.results.stubby.warning && !firstBoot.results.stubby.warning_count &&
	io.read(stub,4096) === stubby && !io.stat(stub+'.auto-backup'));
assert(join(',',writes) === join(',',[app,stub,pod,bind.path,app,sing,'/tmp/next.json']),io.stringify(writes));
assert(join(',',calls) === 'schedule,stubby,observed,podkop',io.stringify(calls));
assert(io.read(app+'.bundle-backup',4096) === before && io.read('/tmp/live.json',512) === initial);
const seeded = bind.load().state;
assert(seeded.main[1].custom && seeded.gone[0].subscription_url && seeded['.wrapper_aliases']['main:old'] === 'fa-0');
assert(seeded.main[1].paused === true);
assert(seeded['.sync_inventory'].owners.main[bind.key(a)] === 'fa-0' && seeded['.sync_inventory'].boot !== 'foreign');
scheduleError = true;
const partial = bundle.restore(review(request(selected,'subs')));
assert(partial.partial && partial.results.subs.applied && partial.results.subs.scheduling_required);
const deferred = bundle.finish({stubby:{service:'stubby',ok:true,applied:true},podkop:{service:'podkop',ok:true,applied:true}},
	key => { assert(key === 'stubby'); return {success:false,command_exit_code:1}; },true);
assert(deferred.partial && deferred.results.podkop.restart_required && index(deferred.restarts.podkop.error,'deferred') >= 0);
const unknown = bundle.finish({stubby:{service:'stubby',ok:true,applied:true},podkop:{service:'podkop',ok:true,applied:true}},
	key => {
		assert(key === 'stubby');
		return svc.evidence(svc.identify({stubby:{instances:null}},'stubby'),{success:true,code:0});
	},true);
assert(!unknown.restarts.stubby.previous_identity_known && unknown.results.podkop.restart_required &&
	index(unknown.restarts.podkop.error,'Stubby startup not confirmed') >= 0);

// An intervening external edit cannot produce a mixed export.
const readFile = io.read;
io.read = (path,cap,optional) => {
	if (path === bind.path && !changed) {
		changed = true;
		publish(pod,raw,selected.podkop.content);
	}
	return readFile(path,cap,optional);
};
reject(() => bundle.download({items:'podkop,subs'}),'changed while reading');
assert(changed && !io.stat('/var/lock/podkop-fragment.lock'));
print('PASS: stable UCI round trips, v2-only policy isolation, offline preflight, stale sources, future paths, inventory, scheduling and restart order\n');

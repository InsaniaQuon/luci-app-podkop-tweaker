'use strict';
import * as fs from 'fs';
const io = require('pt.io'), legacy = require('pt.legacy'), archive = require('pt.archive');
const rec = require('pt.recovery'), install = require('pt.install'), service = require('pt.service');
const config = require('pt.config'), hook = require('pt.hook'), bind = require('pt.bindings');
const schedule = require('pt.schedule'), web = require('pt.web');
const group = 'luci-app-podkop-tweaker';
const launcher = 'usr/bin/pt-auto-update', observer = 'etc/init.d/pt-subscription-sync';
const syncLink = '/etc/rc.d/S98pt-subscription-sync', oldLauncher = '#!/bin/sh\nlua /usr/lib/lua/pt-auto-update.lua\n';
const cron = '/etc/crontabs/root', wan = '/etc/hotplug.d/iface/99-pt-subs';
const init = '/etc/init.d/podkop', generator = '/usr/bin/podkop';
const empty = { type:'absent' };
const initHash = '81398850e3481bc6c75f10cc2885529d36b49b0c91c32caf57f54467cbc8cbc2';
const oldSync = 'a98990d8118a3d986332956cdd7b6978c76686ae9892742d186c2a0551e70fd8';

// A failed first install restores files, not their parent directories. Accept
// that residue only with a checked snapshot of an actually absent generation.
function restoredFresh() {
	const dir = io.stat(rec.home);
	if (!dir) return false;
	const error = 'Unverified prior installation: ' + rec.home;
	assert(dir.type === 'directory' && dir.uid === 0 && dir.mode === 0700 && !rec.pending() &&
		!io.stat(rec.home+'/bridge.json') && !io.stat(rec.home+'/update.json'), error);
	const proof = rec.read(rec.home+'/migration.json');
	assert(proof.type === 'file' && proof.mode === 0600 && length(proof.raw) <= 4096, error);
	const ref = io.decode(proof.raw);
	assert(ref.state === 'restored' && ref.slot === 'migration' && require('pt.jobs').valid(ref.id) &&
		ref.dir === rec.home+'/'+ref.id, error);
	const plan = rec.load(ref);
	assert(exists(plan.meta,'version') && plan.meta.version === null, error);
	let absent = false;
	for (let row in plan.rows) {
		if (row.observe) continue;
		if (row.path === install.indexPath) absent = row.before.type === 'absent' && row.after.type === 'file';
		assert(rec.same(rec.read(row.path),row.before), 'Changed after restore: ' + row.path);
	}
	return assert(absent, error);
}

function source() {
	const old = io.read('/'+legacy.ctrl,1048576,true);
	const native = io.stat(install.indexPath), module = io.stat('/usr/share/ucode/pt/version.uc');
	assert(!(old != null && (native || module)) && !!native === !!module,'Conflicting or incomplete installation');
	if (old != null) return legacy.identity(old);
	if (native) {
		const prior = install.installed('');
		install.check('',prior);
		return prior.data.version;
	}
	for (let path in ['/etc/config/podkop-tweaker','/etc/config/podkop-fragment',bind.path,
		'/usr/lib/lua/pt-subs-lib.lua','/usr/lib/lua/podkop-tweaker','/'+launcher,
		'/'+observer,syncLink,'/usr/share/luci/menu.d/luci-app-podkop-tweaker.json',
		'/etc/podkop-tweaker.token','/www/luci-static/resources/podkop-tweaker','/usr/share/rpcd/ucode/podkop-tweaker',
		'/usr/share/rpcd/acl.d/luci-app-podkop-tweaker.json','/usr/share/rpcd/acl.d/luci-app-podkop-tweaker-v5.json',
		'/etc/init.d/podkop-fragment','/usr/bin/podkop-fragment-patch.sh',wan])
		assert(!io.stat(path),'Unknown installation: ' + path);
	const retry = restoredFresh(), assets = '/www/luci-static/resources/pt';
	for (let path in ['/usr/share/ucode/pt','/www/luci-static/resources/view/pt',assets,assets+'/pages']) {
		const dir = io.stat(path);
		if (!dir) continue;
		assert(retry && dir.type === 'directory' && dir.uid === 0 && dir.mode === 0755,'Unknown installation: '+path);
		for (let name in assert(fs.lsdir(path)))
			assert(path === assets && name === 'pages','Unexpected file after restore: '+path+'/'+name);
	}
	return null;
}

function bridgeProof(version) {
	const facts = install.probe('bridge_status',group);
	assert(facts?.protocol === 1 && facts.version === version && facts.instance &&
		facts.instance === service.status('web').instance,'Live bridge not verified');
	return facts.instance;
}

function inventory(version,files) {
	if (version === null) return {};
	const owned = legacy.inventory(version,files,rec.read);
	const script = rec.read('/'+launcher), init = rec.read('/'+observer);
	if (script.type !== 'absent') {
		assert(script.raw === oldLauncher && script.mode === 0755, 'Unrecognized automatic launcher');
		owned[launcher] = script;
	}
	if (init.type !== 'absent') {
		assert(init.hash === oldSync && init.mode === 0755, 'Unrecognized sync init');
		owned[observer] = init;
	}
	return owned;
}

function toBridge(old, files) {
	const changes = [];
	for (let path, bytes in files) {
		let next = install.file(bytes,index(path,'usr/bin/') === 0 || index(path,'etc/init.d/') === 0 ? 0755 : 0644);
		const current = rec.read('/'+path);
		if (index(path,'etc/config/') === 0 && current.type === 'file') next = current;
		else if (old[path]) assert(rec.same(old[path],current));
		else assert(current.type === 'absent','Unknown legacy destination: ' + path);
		const row = install.change('/'+path,next);
		assert(rec.same(row.before,current),'Destination changed: '+path);
		row.observe = index(path,'etc/config/') === 0 && current.type === 'file';
		push(changes,row);
	}
	for (let path, current in old) {
		if (files[path] || path === launcher || path === observer) continue;
		const row = install.change('/'+path,empty);
		assert(rec.same(row.before,current),'Legacy file changed: ' + path);
		push(changes,row);
	}
	return changes;
}

function cleanInit(raw) {
	if (io.sha256(raw) === initHash) return raw;
	const rows = [];
	let count = 0;
	for (let line in split(raw,'\n')) {
		if (trim(line) in ['( sleep 5 && /usr/bin/podkop-fragment-patch.sh ) &',
			'( sleep 5 && /usr/bin/podkop-fragment-patch.sh ) </dev/null >/dev/null 2>&1 &']) count++;
		else push(rows,line);
	}
	const clean = join('\n',rows);
	assert(count && io.sha256(clean) === initHash,'Unsupported Podkop init or legacy hook');
	return clean;
}

function toNative(old,next) {
	const changes = install.plan('',null,next,old).changes;
	for (let path, current in old) {
		if (next.entries[path]) continue;
		const row = install.change('/'+path,empty);
		assert(rec.same(row.before,current),'Legacy file changed: ' + path);
		push(changes,row);
	}
	// Legacy Fragment settings remain private device data, never a new policy.
	const saved = install.change(init+'.orig',empty);
	assert(saved.before.type === 'absent' || saved.before.hash === initHash,'Unrecognized Podkop init backup');
	const initial = io.read(init,131072);
	const script = install.change(init,install.file(cleanInit(initial),0755));
	assert(script.before.hash === io.sha256(initial),'Podkop init changed during inspection');
	const delayed = install.change('/etc/rc.d/S99podkop-fragment',empty);
	const listener = install.change(syncLink,{ type:'link',dest:'../init.d/pt-subscription-sync' });
	for (let link in [delayed,listener])
		assert(link.before.type in ['absent','link'],'Unexpected boot entry: '+link.path);
	push(changes,script,saved,delayed,listener);
	const prior = io.read(generator,262144);
	const integrated = io.sha256(prior) === hook.previous;
	assert(integrated || io.sha256(prior) === hook.upstream,'Unsupported Podkop generator');
	const candidate = integrated ? hook.candidate(prior) : prior;
	io.temporary('/tmp',dir => {
		io.exclusive(dir+'/generator',candidate);
		assert(io.exec(['/bin/sh','-n',dir+'/generator'],5).success,'Generator syntax failed');
	});
	const row = install.change(generator,install.file(candidate,0755));
	assert(row.before.hash === io.sha256(prior),'Generator changed during inspection');
	push(changes,row);
	return changes;
}

function keep(changes,path) {
	if (length(filter(changes,row => row.path === path))) return;
	const current = rec.read(path);
	// A snapshot includes reference data the installer never owns. If an
	// external service edits it, do not overwrite it or block code recovery.
	push(changes,{ path,before:rec.facts(current),after:current,observe:true });
}

function snapshot(changes,live,ctx,slot) {
	const path = live.path;
	for (let p in ['/etc/config/podkop','/etc/config/stubby','/etc/config/sing-box','/etc/config/argon',
		'/etc/config/podkop-fragment','/etc/config/podkop-tweaker','/etc/config/pt-update.log',
		'/etc/config/podkop.sub-backup','/etc/init.d/stubby','/etc/podkop-tweaker.token',
		'/etc/podkop-tweaker.lock-epoch','/etc/podkop-tweaker-argon.backup','/www/luci-static/argon/css/cascade.css',
		generator,init,init+'.orig','/etc/rc.d/S99podkop-fragment',syncLink,'/'+observer,'/'+launcher,cron,wan]) keep(changes,p);
	for (let base in ['podkop','stubby','sing-box','argon','podkop-tweaker','podkop-fragment']) {
		config.settled(base);
		for (let suffix in ['.auto-backup','.bundle-backup']) keep(changes,'/etc/config/'+base+suffix);
	}
	for (let suffix in ['.auto-backup','.bundle-backup','.bak']) keep(changes,path+suffix);
	if (slot == 'migration') push(changes,ctx.seed);
	else keep(changes,bind.path);
	keep(changes,bind.path+'.bundle-backup');
	keep(changes,path);
}

function quiescent() {
	rec.idle();
	for (let pattern in ['/var/lock/podkop-tweaker-*.lock','/var/lock/podkop-fragment*.lock'])
		assert(!length(fs.glob(pattern)),'Existing Tweaker lock; retry after release');
	const state = io.read('/tmp/pt-argon-theme-job.json',131072,true);
	if (state) assert(io.decode(state).state in ['completed','failed'],'Pending theme worker');
	const webState = io.read('/tmp/pt-web-restart.json',8192,true);
	if (webState) {
		const w = io.decode(webState);
		assert(time()-w.started > 900 || w.state === 'failed' ||
			(w.state === 'applied' && w.previous_instance !== service.status('web').instance),'Pending 4.x web action');
	}
}

function drained() {
	for (let name in fs.lsdir('/proc')) {
		if (!match(name,/^[0-9]+$/)) continue;
		const cmd = fs.readfile('/proc/'+name+'/cmdline',16384);
		if (!cmd) continue;
		for (let part in ['pt-auto-update','podkop-fragment-patch.sh','subscription_sync.lua','theme_worker.lua',
			'/usr/bin/podkop\x00','pt/automation.uc','pt/generator.uc','pt/worker.uc'])
			assert(index(cmd,part) < 0,'Background Podkop or Tweaker command is active');
	}
}

function checks(version,slot) {
	assert(require('uloop') && require('pt.api') && io.stat('/usr/lib/rpcd/ucode.so')?.type === 'file',
		'Missing native LuCI or rpcd-mod-ucode support');
	for (let path in ['/bin/sync','/bin/kill','/usr/bin/ucode','/usr/bin/curl','/usr/bin/timeout','/usr/bin/dig'])
		assert(fs.stat(path)?.mode & 0111,'Required executable unavailable: ' + path);
	const live = config.active(), sync = service.status('sync'), box = service.status('singbox');
	assert(!sync.error && (!sync.running || sync.instance) && !box.error && (!box.running || box.instance),
		'Cannot confirm service identities');
	const before = assert(service.status('web').instance,'LuCI process identity unavailable');
	if (version) {
		assert(install.probe('app_version',group)?.version === version,'Disk and live versions disagree');
		if (slot == 'migration') bridgeProof(version);
	}
	assert(!io.stat('/var/run/rpcd/snapshot-files/podkop'),'Pending LuCI rollback');
	const settings = schedule.settings();
	assert(schedule.plan(io.read(cron,65536,true) ?? '',schedule.line(settings)).matches,'Review subscription cron entries');
	const current = io.read(wan,65536,true);
	assert(settings.auto_update_on_restart ? current === schedule.wan : current == null,'Review WAN hook');
	const seed = install.seed(!version);
	config.validate('singbox',live.raw);
	const integrated = io.sha256(io.read(generator,262144)) === hook.previous;
	const meta = { before, version, sync:sync.running, listener:sync.instance,
		box:box.instance, integrated };
	return { live,meta,state:seed.state,seed:seed.row };
}

// Exercise the installed CLI on a private candidate before switching the hook.
// Restarting Podkop here would transiently rewrite its UCI, DNS and crontab.
function generatorProof(ctx) {
	if (!ctx.meta.integrated) return;
	const live = ctx.live, policy = require('pt.outbound').view();
	const expected = {}, candidate = io.decode(live.raw);
	for (let row in policy.rows) if (row.wanted) {
		assert(row.eligible && row.tag && !expected[row.tag],'Unresolved wrapper selection');
		expected[row.tag] = row;
	}
	for (let item in candidate.outbounds) {
		const row = expected[item.tag];
		if (!row) continue;
		if (row.wanted === 'mask') {
			assert(row.exact && !row.fragment,'Existing mask does not match the saved assignment');
			delete item.finalmask;
		} else {
			assert(row.matches_fragment && !row.mask,'Existing fragment does not match the saved assignment');
			delete item.tls.fragment;
			delete item.tls.record_fragment;
			delete item.tls.fragment_fallback_delay;
		}
	}
	const path = live.path+'.pt-outbound.'+substr(io.randomID(),0,6);
	io.exclusive(path,io.stringify(candidate));
	let failure;
	try {
		const cmd = io.exec(['/usr/bin/ucode','/usr/share/ucode/pt/generator.uc','generate',path],30);
		assert(cmd.success,'Installed generator check failed');
		const raw = io.read(path,config.JSON_MAX), data = io.decode(raw);
		config.validate('singbox',raw);
		assert(require('pt.edit').equal(data,live.data,true),'Generated assignments differ from current configuration');
		assert(io.read(live.path,config.JSON_MAX) === live.raw,'Live sing-box configuration changed');
	} catch (e) { failure = e.message; }
	assert(fs.unlink(path),'Cannot remove generator check file');
	if (failure) die(failure);
}

function verifyNetwork(meta) {
	if (!meta.box) {
		assert(service.status('singbox').running === false,'Unexpected sing-box state');
		return;
	}
	const diag = require('pt.diagnostics');
	install.wait(() => {
		const status = service.status('singbox');
		assert(status.instance === meta.box,'Unconfirmed sing-box process');
		assert(diag.probe({name:'Via dnsmasq',host:'127.0.0.1',port:53},'google.com').status === 'ok','Local DNS did not answer');
		const check = diag.proxy();
		assert(check.results?.[0]?.status === 'OK','Local mixed proxy is not ready');
		return true;
	},5);
}

function verifyState(state) {
	const observed = bind.load().state;
	delete state['.sync_inventory'];
	delete observed['.sync_inventory'];
	state.version ??= 1;
	assert(require('pt.edit').equal(state,observed),'Subscription bindings or settings changed');
	const status = schedule.status();
	assert(status.cron.matches && (!status.cron.enabled || status.cron.running) &&
		status.launcher.matches && status.launcher.executable &&
		(!status.hotplug.enabled || status.hotplug.matches && status.hotplug.executable),'Automation not confirmed');
}

function activate(ctx,next,id) {
	const meta = ctx.meta;
	install.check('',install.installed(''));
	assert(io.exec(['/usr/bin/ucode','/usr/share/ucode/pt/automation.uc','install-seed',id],30).success,
		'Cannot seed subscription observer');
	install.listener(meta.listener);
	const current = install.start(next.data,meta.before);
	verifyNetwork(meta);
	assert(config.active().raw === ctx.live.raw,'Live sing-box configuration changed');
	verifyState(ctx.state);
	const policy = require('pt.outbound').view();
	assert(policy.mask.state != 'ERROR' && policy.fragment.state != 'ERROR','Wrapper assignments not confirmed');
	install.check('',next);
	return { instance:current, mask:policy.mask.applied, fragment:policy.fragment.applied };
}

function hop(slot,version,sourceFiles,bridge,next,id,dry) {
	assert(slot == 'bridge' ? legacy.route(version) == 'bridge' : legacy.route(version) in ['migration','fresh']);
	quiescent();
	const ctx = checks(version,slot), meta = ctx.meta, old = inventory(version,sourceFiles);
	const changes = slot == 'bridge' ? toBridge(old,bridge) : toNative(old,next);
	if (slot === 'bridge') toNative(old,next);
	snapshot(changes,ctx.live,ctx,slot);
	let size = 0;
	for (let change in changes) size += length(change.after.raw);
	install.space('/etc',32768+int(size*2/1024));
	install.space('/tmp',24576);
	if (dry) return { phase:slot, paths:length(changes), dry_run:true };
	const ref = rec.arm(changes,meta,slot,id);
	try {
		rec.block(ref);
		if (meta.sync) assert(service.command('sync','stop').success, 'Cannot stop old listener');
		assert(service.command('web','stop').success,'Cannot stop old web writers');
		assert(service.status('web').running === false && service.status('sync').running === false,'Services did not drain');
		install.wait(drained,10);
		for (let row in changes) assert(rec.same(rec.read(row.path),row.before),'Snapshot changed before switch: '+row.path);
		rec.writing(ref);
		if (slot === 'migration') {
			install.write(filter(changes,row => row.path !== generator));
			generatorProof(ctx);
			install.write(filter(changes,row => row.path === generator));
		} else install.write(changes);
		let response;
		if (slot === 'bridge') {
			inventory(legacy.bridge,bridge);
			web.clear();
			if (meta.sync) assert(service.command('sync','start').success,'Cannot start bridge listener');
			assert(service.command('web','start').success,'Cannot start bridge');
			const now = install.wait(() => bridgeProof(legacy.bridge));
			assert(now !== meta.before && (!meta.sync || service.status('sync').instance),'Bridge not ready');
			response = { instance:now };
		} else response = activate(ctx,next,id);
		const webProof = { before:meta.before, instance:response.instance,
			version:slot === 'bridge' ? legacy.bridge : next.data.version,
			revision:slot === 'bridge' ? null : next.data.revision };
		rec.finish(ref,'verified',{ web:webProof });
		return { ...response, phase:slot, before:meta.before, verified:true };
	} catch (e) {
		rec.rollback(id,false);
		die('Previous installation restored: ' + e.message);
	}
}

// Inputs are staged and pinned by the common CLI/GUI bootstrap. Each hop
// re-reads the live installation; no progress depends on the caller's ACK.
function run(input) {
	assert(!rec.pending(),'Pending recovery must finish first');
	const version = source(), route = legacy.route(version);
	if (route === 'native') {
		install.live({ version, revision:install.installed('').data.revision });
		return { installed:version, phase:'native', verified:true };
	}
	const asset = require('pt.update').asset(input.target);
	assert(type(input.payload) === 'string' && asset.size === length(input.payload) &&
		io.sha256(input.payload) === asset.sha256,'Unexpected native release');
	const next = archive.unpack(input.payload);
	assert(asset.version === next.data.version,'Unexpected native version');
	const id = input.id;
	assert(require('pt.jobs').valid(id));
	const legacyInputs = legacy.inputs(version,input), bridge = legacyInputs.target, files = legacyInputs.prior;
	return io.locked('switch',() => {
		assert(!rec.pending() && source() === version,'Installed generation changed');
		const hops = [];
		let current = version;
		if (route === 'bridge') {
			push(hops,hop('bridge',current,files,bridge,next,io.randomID(),input.dry));
			if (input.dry) return { installed:version, dry_run:true, next:legacy.bridge, target:next.data.version,hops };
			current = source();
			assert(current === legacy.bridge,'Bridge not installed');
		}
		push(hops,hop('migration',current,route === 'bridge' ? bridge : files,bridge,next,id,input.dry));
		return { installed:input.dry ? current : next.data.version, dry_run:!!input.dry, verified:!input.dry, hops };
	});
}

function status(p) {
	const proof = io.decode(io.read(rec.home+'/migration.json',4096,true) ?? '{}');
	if (proof.id !== p.id || proof.slot !== 'migration' || !require('pt.jobs').valid(p.id) || rec.pending())
		return { unknown:true };
	const info = require('pt.version'), before = proof.web?.before, instance = service.status('web').instance;
	return { id:p.id, version:info.version, state:proof.state, before, instance,
		ready:proof.state === 'verified' && !!before && !!instance && instance !== before &&
			instance === proof.web.instance && info.version === proof.web.version &&
			info.revision === proof.web.revision && install.rpcReady(info) };
}

return { source, run, status, cleanInit, bridgeProof };

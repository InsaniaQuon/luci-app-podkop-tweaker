'use strict';
import * as fs from 'fs';
const io = require('pt.io'), rec = require('pt.recovery'), install = require('pt.install');
const service = require('pt.service'), config = require('pt.config'), hook = require('pt.hook');
const bind = require('pt.bindings'), schedule = require('pt.schedule');
const syncLink = '/etc/rc.d/S98pt-subscription-sync', cron = '/etc/crontabs/root';
const wan = '/etc/hotplug.d/iface/99-pt-subs', init = '/etc/init.d/podkop', generator = '/usr/bin/podkop';
const initHash = '81398850e3481bc6c75f10cc2885529d36b49b0c91c32caf57f54467cbc8cbc2';

// A failed first install restores files but leaves empty parent directories.
// Only the matching snapshot of an absent installation permits another try.
function restoredFresh() {
	const dir = io.stat(rec.home);
	if (!dir) return false;
	const error = 'Unverified prior installation: ' + rec.home;
	assert(dir.type === 'directory' && dir.uid === 0 && dir.mode === 0700 && !rec.pending() &&
		!io.stat(rec.home+'/update.json') && !io.stat(rec.home+'/migration.json') && !io.stat(rec.home+'/bridge.json'),error);
	const proof = rec.read(rec.home+'/install.json');
	assert(proof.type === 'file' && proof.mode === 0600 && length(proof.raw) <= 4096,error);
	const ref = io.decode(proof.raw);
	assert(ref.state === 'restored' && ref.slot === 'install' && require('pt.jobs').valid(ref.id) &&
		ref.dir === rec.home+'/'+ref.id,error);
	const plan = rec.load(ref);
	assert(exists(plan.meta,'version') && plan.meta.version === null,error);
	let absent = false;
	for (let row in plan.rows) {
		if (row.observe) continue;
		if (row.path === install.indexPath) absent = row.before.type === 'absent' && row.after.type === 'file';
		assert(rec.same(rec.read(row.path),row.before),'Changed after restore: '+row.path);
	}
	return assert(absent,error);
}

function source() {
	const native = io.stat(install.indexPath), module = io.stat('/usr/share/ucode/pt/version.uc');
	assert(!io.stat('/usr/lib/lua/luci/controller/podkop-tweaker.lua') && !!native === !!module,
		'Conflicting or incomplete installation');
	if (native) {
		const prior = install.installed('');
		install.check('',prior);
		return prior;
	}
	for (let path in ['/etc/config/podkop-tweaker','/etc/config/podkop-fragment',bind.path,
		'/usr/lib/lua/pt-subs-lib.lua','/usr/lib/lua/podkop-tweaker','/usr/bin/pt-auto-update',
		'/etc/init.d/pt-subscription-sync',syncLink,'/usr/share/luci/menu.d/luci-app-podkop-tweaker.json',
		'/etc/podkop-tweaker.token','/www/luci-static/resources/podkop-tweaker','/usr/share/rpcd/ucode/podkop-tweaker',
		'/usr/share/rpcd/acl.d/luci-app-podkop-tweaker.json','/usr/share/rpcd/acl.d/luci-app-podkop-tweaker-v5.json',
		'/etc/init.d/podkop-fragment','/usr/bin/podkop-fragment-patch.sh',wan])
		assert(!io.stat(path),'Unknown installation: '+path);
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

function observe(changes,path) {
	const current = rec.read(path);
	push(changes,{ path,before:rec.facts(current),after:current,observe:true });
	return current;
}

function prepare(next) {
	rec.idle();
	assert(require('uloop') && require('pt.api') && io.stat('/usr/lib/rpcd/ucode.so')?.type === 'file',
		'Missing native LuCI or rpcd-mod-ucode support');
	for (let path in ['/bin/sync','/bin/kill','/usr/bin/ucode','/usr/bin/curl','/usr/bin/timeout','/usr/bin/dig'])
		assert(fs.stat(path)?.mode & 0111,'Required executable unavailable: '+path);
	const sync = service.status('sync'), box = service.status('singbox');
	assert(!sync.error && !sync.running && !box.error && (!box.running || box.instance),'Cannot confirm service identities');
	const before = assert(service.status('web').instance,'LuCI process identity unavailable');
	assert(!io.stat('/var/run/rpcd/snapshot-files/podkop'),'Pending LuCI rollback');
	const plan = install.plan('',null,next), changes = plan.changes;
	const link = install.change(syncLink,{type:'link',dest:'../init.d/pt-subscription-sync'});
	assert(!plan.counts.preserve && link.before.type === 'absent','Occupied installation path');
	push(changes,link);
	// External integrations are observed, never replaced during installation.
	const script = observe(changes,init), gen = observe(changes,generator);
	assert(script.hash === initHash && script.mode === 0755 && !hook.legacy(),'Unsupported Podkop init or delayed hook');
	assert(gen.hash === hook.upstream && gen.mode === 0755,'Unsupported Podkop generator');
	for (let pkg in ['podkop','stubby','sing-box','argon','podkop-tweaker']) {
		config.settled(pkg);
		const path = '/etc/config/'+pkg;
		if (pkg !== 'podkop-tweaker') observe(changes,path);
		for (let suffix in ['.auto-backup','.bundle-backup']) observe(changes,path+suffix);
	}
	for (let path in ['/etc/config/pt-update.log','/etc/config/podkop.sub-backup','/etc/init.d/stubby',
		'/etc/podkop-tweaker-argon.backup','/www/luci-static/argon/css/cascade.css',bind.path+'.bundle-backup'])
		observe(changes,path);
	const settings = schedule.settings();
	assert(schedule.plan(observe(changes,cron).raw ?? '',schedule.line(settings)).matches,'Review subscription cron entries');
	assert(!settings.auto_update_on_restart && observe(changes,wan).type === 'absent','Review WAN hook');
	const live = config.active();
	assert(observe(changes,live.path).raw === live.raw,'Live sing-box configuration changed');
	for (let suffix in ['.auto-backup','.bundle-backup','.bak']) observe(changes,live.path+suffix);
	config.validate('singbox',live.raw);
	const seed = install.seed(true);
	assert(seed.row.before.type === 'absent','Unexpected subscription state');
	push(changes,seed.row);
	let size = 0;
	for (let change in changes) size += length(change.after.raw);
	install.space('/etc',32768+int(size*2/1024));
	install.space('/tmp',24576);
	return { changes, live, state:seed.state, meta:{ before,version:null,sync:false,box:box.instance } };
}

function drained() {
	for (let name in assert(fs.lsdir('/proc'))) {
		if (!match(name,/^[0-9]+$/)) continue;
		const cmd = fs.readfile('/proc/'+name+'/cmdline',16384);
		if (!cmd) continue;
		for (let part in ['pt-auto-update','/usr/bin/podkop\x00','pt/automation.uc','pt/generator.uc','pt/worker.uc'])
			assert(index(cmd,part) < 0,'Background Podkop or Tweaker command is active');
	}
	return true;
}

function verifyNetwork(meta) {
	if (!meta.box) {
		assert(service.status('singbox').running === false,'Unexpected sing-box state');
		return;
	}
	const diag = require('pt.diagnostics');
	install.wait(() => {
		assert(service.status('singbox').instance === meta.box,'Unconfirmed sing-box process');
		assert(diag.probe({name:'Via dnsmasq',host:'127.0.0.1',port:53},'google.com').status === 'ok','Local DNS did not answer');
		assert(diag.proxy().results?.[0]?.status === 'OK','Local mixed proxy is not ready');
		return true;
	},5);
}

function activate(ctx,next,id) {
	install.check('',install.installed(''));
	assert(io.exec(['/usr/bin/ucode','/usr/share/ucode/pt/automation.uc','install-seed',id],30).success,
		'Cannot seed subscription observer');
	install.listener(null);
	const current = install.start(next.data,ctx.meta.before);
	verifyNetwork(ctx.meta);
	assert(config.active().raw === ctx.live.raw,'Live sing-box configuration changed');
	const observed = bind.load().state;
	delete ctx.state['.sync_inventory'];
	delete observed['.sync_inventory'];
	ctx.state.version ??= 1;
	assert(require('pt.edit').equal(ctx.state,observed),'Subscription bindings or settings changed');
	const status = schedule.status();
	assert(status.cron.matches && !status.cron.enabled && status.launcher.matches && status.launcher.executable &&
		!status.hotplug.enabled,'Automation not confirmed');
	const policy = require('pt.outbound').view();
	assert(policy.mask.state != 'ERROR' && policy.fragment.state != 'ERROR','Wrapper assignments not confirmed');
	install.check('',next);
	return current;
}

// Caller holds the exclusive switch guard through activation and verification.
function run(next,id,dry) {
	assert(!rec.pending() && source() === null,'Installed generation changed');
	const ctx = prepare(next), meta = ctx.meta;
	if (dry) return { phase:'install',target:next.data.version,paths:length(ctx.changes),dry_run:true };
	const ref = rec.arm(ctx.changes,meta,'install',id);
	try {
		rec.block(ref);
		assert(service.command('web','stop').success && service.status('web').running === false &&
			service.status('sync').running === false,'Services did not drain');
		install.wait(drained,10);
		for (let row in ctx.changes) assert(rec.same(rec.read(row.path),row.before),'Snapshot changed before switch: '+row.path);
		rec.writing(ref);
		install.write(filter(ctx.changes,row => !row.observe));
		const instance = activate(ctx,next,id);
		rec.finish(ref,'verified',{web:{before:meta.before,instance,version:next.data.version,revision:next.data.revision}});
		return { installed:next.data.version,phase:'install',before:meta.before,instance,verified:true };
	} catch (e) {
		rec.rollback(id,false);
		die('Previous installation restored: '+e.message);
	}
}

return { source, run };

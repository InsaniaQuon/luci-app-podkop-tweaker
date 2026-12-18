'use strict';
const io = require('pt.io'), config = require('pt.config'), bind = require('pt.bindings');
const argon = require('pt.argon'), service = require('pt.service'), schedule = require('pt.schedule');
const bundle = require('pt.bundle_plan'), wrapper = require('pt.bundle_rules');
const version = require('pt.version').version;

function stamp(seconds) {
	const t = localtime(seconds);
	return sprintf('%02d.%02d.%04d %02d:%02d',t.mday,t.mon,t.year,t.hour,t.min);
}

function backups() {
	const facts = {};
	const paths = { auto_backup_time:'/etc/config/podkop.auto-backup',
		auto_sub_backup_time:'/etc/config/podkop.sub-backup', stubby_backup_time:'/etc/config/stubby.auto-backup' };
	try {
		facts.config_path = config.configPath();
		paths.singbox_backup_time = facts.config_path + '.auto-backup';
	} catch (e) { facts.path_error = e.message; }
	for (let k, path in paths) {
		const file = io.stat(path);
		if (file?.type === 'file') facts[k] = stamp(file.mtime);
	}
	return facts;
}

// Resource acquisition order is independent of restore order. In particular
// cron, WAN and the deletion observer cannot see a half-restored inventory.
function locked(wanted, fn) {
	const locks = [];
	if ('argon' in wanted) push(locks,'argon-css');
	if (length(filter(wanted,n => n in ['subs','podkop',...wrapper.modes]))) push(locks,'subscriptions');
	if (length(filter(wanted,n => n != 'tweaker' && n != 'argon'))) push(locks,'podkop');
	push(locks,'tweaker');
	if ('stubby' in wanted) push(locks,'stubby');
	function take(i) { return i == length(locks) ? fn() : io.locked(locks[i],() => take(i+1)); }
	return take(0);
}

function withJSON(wanted, fn) {
	return length(filter(wanted,n => n in ['singbox','singbox-uci',...wrapper.modes])) ? io.locked('singbox',fn) : fn();
}

function snapshot(wanted) {
	const src = bundle.sources(), omitted = {}, items = {};
	let rules;
	for (let name in bundle.order) {
		if (!(name in wanted)) continue;
		if (name === 'argon') {
			if (!src.visible) continue;
			if (!io.stat('/www/luci-static/argon/css/cascade.css')) {
				omitted.argon = { reason:'not_found' };
				continue;
			}
			const raw = src.uci('argon');
			items.argon = { settings:argon.settings(raw == null ? null : config.parse(raw).typography) };
		} else if (name === 'subs') {
			if (src.read(bind.path,bind.cap) == null) omitted.subs = { reason:'not_found' };
			else items.subs = { data:bundle.portable(src.subscriptions()) };
		} else if (name in wrapper.modes) {
			const raw = src.uci('podkop');
			rules ??= wrapper.splitPolicy(src.app.settings?.[wrapper.option],raw == null ? null : config.parse(raw),src.subscriptions());
			items[name] = rules[name];
		} else {
			let content = name === 'singbox' ? src.read(config.configPath(config.parse(src.uci('podkop')),
				config.parse(src.uci('singbox-uci'))),config.JSON_MAX) : src.uci(name);
			if (content == null) { omitted[name] = { reason:'not_found' }; continue; }
			assert(length(trim(content)), 'Empty selected component: ' + name);
			if (name === 'tweaker' && src.app.settings?.[wrapper.option] != null)
				content = wrapper.withPolicy(content,null);
			items[name] = { content };
		}
	}
	src.seal();
	if (!length(items)) return { status:404, error:'No items to export', omitted };
	const t = gmtime(time()+10800);
	const created = sprintf('%02d.%02d.%04d_%02d.%02d',t.mday,t.mon,t.year,t.hour,t.min);
	const data = { format:bundle.format, version:2, tweaker_version:version, created:created + ' MSK', items };
	if (length(omitted)) data.omitted = omitted;
	const body = io.stringify(data);
	assert(length(body) <= bundle.cap, 'Bundle exceeds the 4 MiB import limit');
	return { body, filename:`${created}-podkop-tweaker-v${version}-backup.json` };
}

function download(p) {
	const wanted = p.items == null ? filter(bundle.order,n => !(n in ['singbox','singbox-uci'])) : bundle.selected(p.items);
	return locked(wanted,() => withJSON(wanted,() => snapshot(wanted)));
}

function backup(path, raw) {
	if (raw != null) io.publish(path + '.bundle-backup',raw,io.read(path + '.bundle-backup',config.UCI_MAX,true));
}

function verified(result, path, raw) {
	try {
		assert(io.read(path,length(raw)) === raw,'Saved configuration changed');
		return result;
	} catch (e) {
		return { ...result, success:false, unknown:true, error:'Cannot verify saved configuration', details:e.message };
	}
}

function publish(pkg, raw, prior, keepBackup) {
	const path = '/etc/config/' + pkg;
	config.settled(pkg);
	assert(io.read(path,config.UCI_MAX,true) === prior,'Configuration changed after review');
	let warning;
	if (!keepBackup && prior != null) {
		try { config.parse(prior); } catch (e) { warning = config.backupWarning(prior,path+'.bundle-backup'); }
		if (!warning) backup(path,prior);
	}
	config.settled(pkg);
	io.publish(path,raw,prior,io.stat(path)?.mode ?? 0600);
	return verified({ success:true, applied:true, warning },path,raw);
}

function dependencies(ctx, results, names) {
	for (let n in names) {
		const r = results[n];
		assert(!r || r.ok, 'Required item did not apply: ' + n);
		if (n === 'podkop' || n === 'singbox-uci') {
			const raw = r ? ctx.items[n].content : ctx.src.uci(n);
			assert(config.disk(bundle.packages[n]).raw === raw,'Dependency changed: ' + n);
		}
	}
}

function apply(n, ctx, results) {
	const item = ctx.items[n], src = ctx.src;
	if (n === 'tweaker') return publish('podkop-tweaker',ctx.settings,src.uci(n));
	if (n === 'argon') return argon.commit(ctx.argon);
	if (n === 'subs') {
		dependencies(ctx,results,['podkop']);
		const prior = src.read(bind.path,bind.cap);
		const sync = require('pt.sync');
		sync.verifyLive(ctx.seed.disk);
		assert(io.read(bind.path,bind.cap,true) === prior,'Subscriptions changed after review');
		backup(bind.path,prior);
		dependencies(ctx,results,['podkop']);
		assert(sync.settled(),'Pending LuCI apply');
		io.publish(bind.path,ctx.subscriptions,prior);
		return verified({ success:true, applied:true },bind.path,ctx.subscriptions);
	}
	if (n in wrapper.modes) {
		dependencies(ctx,results,['tweaker','podkop','subs']);
		const prior = ctx.settings ?? src.uci('tweaker');
		assert(io.read(bind.path,bind.cap,true) === (ctx.subscriptions ?? src.read(bind.path,bind.cap)),
			'Subscriptions changed before Wrapper restore');
		if (!ctx.rules.changed) return { success:true, applied:false, unchanged:true };
		return publish('podkop-tweaker',ctx.wrapped,prior,!!results.tweaker);
	}
	if (n === 'singbox-uci') {
		dependencies(ctx,results,['podkop']);
		return publish('sing-box',item.content,src.uci(n));
	}
	if (n === 'singbox') dependencies(ctx,results,['podkop','singbox-uci']);
	else config.settled(n);
	const spec = config.describe(n);
	if (n === 'singbox') assert(spec.path === ctx.path,'JSON target changed');
	const saved = config.write(spec,item.content,{ restart:false, expected:src.read(spec.path,spec.cap),
		recheck:() => assert(config.describe(n).path === spec.path,'Configuration path changed') });
	return verified(saved,spec.path,item.content);
}

function write(ctx) {
	const results = {}, view = ctx.review;
	let policy;
	for (let n in view.chosen) {
		let result;
		try { result = (n in wrapper.modes && policy) ? policy : apply(n,ctx,results); }
		catch (e) { result = { error:e.message, unknown:index(e.message,'outcome uncertain') >= 0 }; }
		if (n in wrapper.modes) {
			policy = result;
			if (result.success && !ctx.rules.modified[n]) result = { success:true, applied:false, unchanged:true };
		}
		const r = results[n] = { ...result, ok:result.success === true && !result.error && !result.unknown };
		delete r.success;
		delete r.settings;
		r.service = view.services[n] ?? null;
		if (view.checks[n].warning) {
			r.warning_count = view.checks[n].warning_count + (r.warning ? 1 : 0);
			r.warning = (r.warning ? r.warning + ' ' : '') + view.checks[n].warning;
		}
	}
	if (results.subs?.ok) {
		try {
			assert(io.read(bind.path,bind.cap) === ctx.subscriptions,'Subscriptions changed before scheduling');
			schedule.apply(ctx.schedule);
		} catch (e) {
			results.subs = { ...results.subs, ok:false, scheduling_required:true, error:'Scheduling failed', details:e.message };
		}
	}
	return results;
}

function confirmStubby(ack) {
	if (!ack?.success || !ack.previous_identity_known) return false;
	for (let i = 0; i < 20; i++) {
		if (service.changed(ack,service.status('stubby'))) return true;
		sleep(150);
	}
	return false;
}

function finish(results, restart, localDNS) {
	const restarts = {};
	for (let key in ['stubby','podkop','singbox']) {
		const names = filter(keys(results),n => results[n].ok && results[n].service === key);
		if (!length(names)) continue;
		let ack;
		try {
			if (key === 'podkop' && results['singbox-uci'] && !results['singbox-uci'].ok)
				ack = { success:false, error:'Podkop restart deferred: sing-box service settings did not apply' };
			else if (key === 'podkop' && results.stubby?.service && !confirmStubby(restarts.stubby) && localDNS)
				ack = { success:false, error:'Podkop restart deferred: Stubby startup not confirmed' };
			else ack = restart(key);
		} catch (e) { ack = { success:false, unknown:true, error:e.message }; }
		restarts[key] = ack;
		for (let name in names) {
			const r = results[name];
			r.restart = ack;
			r.restarting = ack.restarting === true;
			if (ack.success !== true || ack.unknown) {
				r.ok = false;
				r.restart_required = true;
				r.error = 'Configuration saved, but ' + (ack.error || 'restart was not confirmed');
				r.details = ack.details;
				r.unknown = !!ack.unknown;
			}
		}
	}
	let success = false, applied = false, failed = false, unknown = false;
	for (let name, r in results) {
		if (r.ok) success = true;
		else { failed = true; r.partial = r.applied === true; }
		if (r.applied) applied = true;
		if (r.unknown) unknown = true;
	}
	return { success, applied, unknown, partial:failed && applied, complete:success && !failed && !unknown,
		restarting:!!restarts.podkop?.restarting, results, restarts };
}

function preflight(p) {
	try { return bundle.plan(p,bundle.decode(p.content)).review; }
	catch (e) { return { error:e.message, applied:false }; }
}

function restore(p) {
	const data = bundle.decode(p.content), wanted = bundle.selected(p.items);
	return locked(wanted,() => {
		let ctx, results;
		// Release the generator directory before calling the Podkop init script.
		withJSON(wanted,() => {
			ctx = bundle.plan(p,data);
			const view = ctx.review;
			if (!view.ready || p.revision !== view.revision || (view.conflicts && p.replace !== '1')) return;
			results = write(ctx);
		});
		if (!results) return { error:'Bundle, selection or target changed. Review the selected items again.', applied:false };
		function restart(key) {
			if (key === 'singbox') return io.locked(key,() => service.restart(key));
			return service.restart(key);
		}
		return { ...finish(results,restart,ctx.localDNS), skipped:ctx.review.skipped };
	});
}

return { backups, portable:bundle.portable, validateService:bundle.validateService, download, preflight,
	restore, finish, cap:bundle.cap };

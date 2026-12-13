'use strict';
const io = require('pt.io'), config = require('pt.config'), bind = require('pt.bindings');
const argon = require('pt.argon'), service = require('pt.service'), schedule = require('pt.schedule');
const version = require('pt.version').version, format = 'podkop-tweaker-bundle', cap = 4194304;
const order = ['podkop','stubby','singbox-uci','singbox','argon','tweaker','subs'];
const services = { podkop:'podkop', stubby:'stubby', singbox:'singbox', 'singbox-uci':'singbox' };
const configs = { tweaker:'podkop-tweaker', 'singbox-uci':'sing-box' };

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

function portable(data) {
	assert(type(data) == 'object', 'Invalid subscriptions');
	const next = { ...data };
	delete next['.sync_inventory'];
	return bind.validate(next);
}

function item(name) {
	if (name === 'argon') return { settings:argon.inspect().settings };
	if (name === 'subs') return { data:portable(bind.load().state) };
	const path = configs[name] ? '/etc/config/' + configs[name] : config.describe(name).path;
	const content = io.read(path,name == 'singbox' ? config.JSON_MAX : config.UCI_MAX,name != 'podkop');
	if (content == null) return null;
	assert(length(trim(content)), 'Empty selected component: ' + name);
	return { content };
}

function selected(raw) {
	if (raw == null) return order;
	assert(type(raw) == 'string' && length(raw) <= 1024 && match(raw,/^[a-z0-9-]+(,[a-z0-9-]+)*$/),
		'Invalid item selection');
	return uniq(split(raw,','));
}

function download(p) {
	const wanted = selected(p.items), visible = argon.visible(), omitted = {};
	const data = { format, version:1, tweaker_version:version, created:stamp(time()), items:{} };
	for (let name in order) {
		if (!(name in wanted) || (name == 'argon' && !visible)) continue;
		const value = item(name);
		if (value) data.items[name] = value;
		else omitted[name] = { reason:'not_found' };
	}
	if (!length(data.items)) return { status:404, error:'No items to export', omitted };
	if (length(omitted)) data.omitted = omitted;
	const body = io.stringify(data);
	assert(length(body) <= cap, 'Bundle exceeds the 4 MiB import limit');
	return { body, filename:substr(data.created,0,10) + '-podkop-tweaker-bundle-backup.json' };
}

function backup(path, raw) {
	if (raw != null) io.publish(path + '.bundle-backup',raw,io.read(path + '.bundle-backup',config.UCI_MAX,true));
}

function subscriptions(data) {
	const state = portable(data), settings = { auto_update_interval:0, ...(state.settings ?? {}) };
	schedule.line(settings);
	const bytes = bind.bytes(state);
	return io.locked('subscriptions', () => {
		const snap = bind.load();
		backup(bind.path,snap.raw);
		io.publish(bind.path,bytes,snap.raw);
		try { schedule.apply(settings); }
		catch (e) { return { applied:true, scheduling_required:true, error:'Subscriptions saved; scheduling failed', details:e.message }; }
		return { applied:true, success:true };
	});
}

function validateService(raw, podkop) {
	const parsed = config.parse(raw), main = parsed.main;
	assert(main?.enabled === '1' && main.user === 'root', 'sing-box must be enabled and run as root');
	return config.checkedPath(config.parse(podkop),parsed);
}

function uci(name, raw, reference) {
	const pkg = configs[name], path = '/etc/config/' + pkg;
	const parsed = config.parse(raw);
	if (name == 'tweaker') {
		assert(parsed.settings?.['.type'] == 'settings', 'Missing Tweaker settings');
		argon.appearance(parsed.appearance,true);
		require('pt.outbound').policy(parsed.settings.outbound_wrapper_v1);
	}
	return io.locked(services[name] ?? name, () => {
		config.settled(pkg);
		const old = io.read(path,config.UCI_MAX,true);
		if (name == 'singbox-uci') {
			const current = config.disk('podkop').raw;
			assert(reference == null || reference === current, 'Podkop config changed during import');
			validateService(raw,current);
			reference = current;
		}
		let warning;
		if (old != null) {
			try { config.parse(old); } catch (e) { warning = 'Previous backup retained: invalid current configuration'; }
			if (!warning) backup(path,old);
		}
		config.settled(pkg);
		if (reference != null) assert(config.disk('podkop').raw === reference, 'Podkop config changed');
		io.publish(path,raw,old,io.stat(path)?.mode ?? 0600);
		return { success:true, applied:true, warning };
	});
}

function apply(name, data, results, items) {
	assert(type(data) === 'object', 'Invalid bundle item');
	if (name == 'subs') return subscriptions(data.data);
	if (name == 'argon') {
		assert(type(data.settings) == 'object', 'Invalid typography settings');
		return argon.save('save',data.settings);
	}
	if (name == 'singbox-uci' && results.podkop)
		assert(results.podkop.ok && !results.podkop.unknown, 'Podkop import did not complete');
	if (configs[name]) return uci(name,data.content,results.podkop && name == 'singbox-uci' ? items.podkop.content : null);
	if (name == 'singbox' && results['singbox-uci']) assert(results['singbox-uci'].ok, 'sing-box settings did not apply');
	return config.apply(name,data.content,{ restart:false });
}

function finish(results, restart) {
	const restarts = {};
	for (let key in ['podkop','stubby','singbox']) {
		const names = filter(keys(results),n => services[n] == key && results[n].ok);
		if (!length(names)) continue;
		let ack;
		try { ack = restart(key); }
		catch (e) { ack = { success:false, unknown:true, error:e.message }; }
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

function restore(p) {
	const data = io.decode(p.content), items = data?.items, wanted = selected(p.items);
	assert(data?.format === format && data.version === 1 && type(items) == 'object' && length(items) &&
		length(items) <= 128, 'Invalid or unsupported bundle');
	const visible = argon.visible(), results = {};
	const chosen = filter(order,n => exists(items,n) && n in wanted && (n != 'argon' || visible));
	for (let name in chosen) {
		let result;
		try { result = apply(name,items[name],results,items); }
		catch (e) { result = { error:e.message, unknown:index(e.message,'outcome uncertain') >= 0 }; }
		result.ok = result.success === true && !result.error && !result.unknown;
		delete result.success;
		results[name] = result;
	}
	return { ...finish(results,key => io.locked(key,() => service.restart(key))),
		skipped:filter(keys(items),n => !(n in chosen)) };
}

return { backups, portable, validateService, download, restore, finish, cap };

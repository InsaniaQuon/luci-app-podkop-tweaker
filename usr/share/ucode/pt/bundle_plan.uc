'use strict';
import * as fs from 'fs';
const io = require('pt.io'), config = require('pt.config'), bind = require('pt.bindings');
const argon = require('pt.argon'), wrapper = require('pt.bundle_rules');
const schedule = require('pt.schedule'), sync = require('pt.sync'), version = require('pt.version');
const format = 'podkop-tweaker-bundle', cap = 4194304;
const order = ['tweaker','argon','stubby','podkop','subs',...wrapper.modes,'singbox-uci','singbox'];
const packages = { tweaker:'podkop-tweaker', podkop:'podkop', stubby:'stubby', 'singbox-uci':'sing-box' };

function selected(raw) {
	if (raw == null) return order;
	assert(type(raw) == 'string' && length(raw) <= 1024 && match(raw,/^[a-z0-9-]+(,[a-z0-9-]+)*$/),
		'Invalid item selection');
	return uniq(split(raw,','));
}

function portable(data) {
	assert(type(data) == 'object', 'Invalid subscriptions');
	const next = { ...data };
	delete next['.sync_inventory'];
	return bind.validate(next);
}

// Keep a single set of committed input bytes. Check them again as a set
// before exporting or starting a restore, including absent optional inputs.
function sources() {
	const inputs = {}, packagesRead = {};
	function read(path, limit) {
		if (!exists(inputs,path)) inputs[path] = { limit, raw:io.read(path,limit,true) };
		return inputs[path].raw;
	}
	function uci(name) {
		const pkg = name === 'argon' ? name : assert(packages[name]);
		config.settled(pkg);
		packagesRead[pkg] = true;
		return read('/etc/config/' + pkg,config.UCI_MAX);
	}
	function subscriptions() {
		const raw = read(bind.path,bind.cap);
		return raw == null ? {} : bind.validate(io.decode(raw));
	}
	function seal() {
		for (let pkg in packagesRead) config.settled(pkg);
		const hashes = {};
		for (let path, file in inputs) {
			assert(io.read(path,file.limit,true) === file.raw, 'Configuration changed while reading; reopen the bundle');
			hashes[path] = file.raw == null ? null : io.sha256(file.raw);
		}
		return hashes;
	}
	const app = config.parse(uci('tweaker'));
	return { read, uci, subscriptions, seal, app, visible:argon.enabled(app) };
}

// Temporary v1 adapter: the retired classic "fragment" file is unrelated
// to per-node Wrapper policy. Only split the native embedded option.
function legacy(items) {
	for (let name in wrapper.modes) assert(!exists(items,name), 'Unexpected v2 Wrapper item');
	if (type(items.tweaker?.content) != 'string') return;
	let app;
	try { app = config.parse(items.tweaker.content); } catch (e) { return; }
	const raw = app.settings?.[wrapper.option];
	if (raw == null) return;
	items.tweaker = { content:wrapper.withPolicy(items.tweaker.content,null) };
	for (let name in wrapper.modes) items[name] = {};
	return raw;
}

function extract(items, raw, target) {
	const sections = items.podkop ? config.parse(items.podkop.content) : null;
	// With Podkop but no subscription file, check destination bindings
	// against the source connections as well as the future inventory.
	const state = items.subs ? portable(items.subs.data) : sections ? target : {};
	return wrapper.splitPolicy(raw,sections,state);
}

function decode(raw) {
	assert(type(raw) == 'string' && length(raw) <= cap, 'Invalid bundle size');
	const data = io.decode(raw);
	assert(data?.format === format && (data.version === 1 || data.version === 2) &&
		type(data.items) == 'object' && length(data.items) && length(data.items) <= 128,
		'Invalid or unsupported bundle');
	return { items:data.items, embedded:data.version === 1 ? legacy(data.items) : null };
}

function validateService(raw, podkop) {
	const parsed = config.parse(raw), main = parsed.main;
	assert(main?.['.type'] === 'sing-box' && main.enabled === '1' && main.user === 'root',
		'sing-box must be enabled and run as root');
	return config.checkedPath(config.parse(podkop),parsed);
}

function dns(podkop, stubby) {
	const s = podkop?.settings, global = stubby?.global;
	if (s?.dns_type !== 'udp' || global?.manual === '1' || type(s.dns_server) != 'string') return null;
	const local = match(s.dns_server,/^(127\.[0-9.]+)(:([0-9]+))?$/);
	if (!local) return null;
	const target = local[1] + '@' + (local[3] || '53');
	for (let value in bind.list(global?.listen_address))
		if (type(value) === 'string' && (index(value,'@') >= 0 ? value : value + '@53') === target) return true;
	return false;
}

// Publication replaces a directory entry via an adjacent stage. Check the
// parent, existing target and any backup slot before the first publication.
function writable(path) {
	const dir = fs.dirname(path);
	assert(fs.realpath(dir) === dir && fs.access(dir,'wx'), 'Cannot write to ' + dir);
	const file = io.stat(path);
	assert(!file || (file.type === 'file' && file.mode <= 0777 && !(file.mode & 0111)),
		'Invalid configuration permissions: ' + path);
}

function plan(p, data) {
	const src = sources(), items = data.items, wanted = selected(p.items);
	const available = filter(order,n => exists(items,n) && (n != 'argon' || src.visible));
	const chosen = filter(available,n => n in wanted), modes = filter(chosen,n => n in wrapper.modes);
	const checks = {}, services = {}, evidence = {};
	const review = { available, chosen, checks, services, conflicts:0,
		skipped:filter(keys(items),n => !(n in chosen)) };
	const ctx = { src, items, review };
	for (let n in chosen) checks[n] = { ok:true };
	function warn(n, text) {
		const row = checks[n];
		row.warning = row.warning ? row.warning + ' ' + text : text;
	}
	function check(n, fn) {
		if (!checks[n]?.ok) return;
		try {
			assert(type(items[n]) == 'object', 'Invalid bundle item');
			fn();
		} catch (e) { checks[n] = { ok:false, error:e.message }; }
	}
	function effective(n) {
		if (!checks[n]) return src.uci(n);
		assert(checks[n].ok,'Invalid selected configuration: ' + n);
		return items[n].content;
	}
	function target(path, limit, suffix) {
		writable(path);
		if (src.read(path,limit) != null && suffix) {
			writable(path + suffix);
			src.read(path + suffix,limit);
		}
	}
	for (let n in chosen) if (packages[n]) check(n, () => {
		const prior = src.uci(n);
		target('/etc/config/' + packages[n],config.UCI_MAX,
			n === 'podkop' || n === 'stubby' ? '.auto-backup' : '.bundle-backup');
		const raw = items[n].content, parsed = config.parse(raw);
		if (n === 'tweaker') {
			assert(parsed.settings?.['.type'] == 'settings' && !exists(parsed.settings,wrapper.option),
				'Expected separate Tweaker settings and Wrapper items');
			assert((parsed.settings.show_argon_tab ?? '1') in ['0','1'] &&
				(!parsed.appearance || parsed.appearance['.type'] === 'appearance'), 'Invalid Tweaker settings');
			argon.appearance(parsed.appearance,true);
			// Preserve the installed policy and its exact placement when
			// the incoming settings match the local portable bytes.
			const saved = src.app.settings?.[wrapper.option];
			if (saved == null) ctx.settings = raw;
			else if (wrapper.withPolicy(prior,null) === raw) ctx.settings = prior;
			else ctx.settings = wrapper.withPolicy(raw,saved);
		} else if (n === 'singbox-uci') {
			const pod = effective('podkop');
			validateService(raw,pod);
			config.configPath(config.parse(pod),parsed);
		}
		else if (n === 'podkop') assert(parsed.settings?.['.type'] === 'settings','Missing Podkop settings');
		else if (n === 'stubby') {
			assert(parsed.global?.['.type'] === 'stubby','Missing Stubby global configuration');
			if (io.stat('/etc/init.d/stubby')) services.stubby = 'stubby';
			else warn(n,'Stubby is not installed. Only its configuration will be restored.');
		}
	});
	check('argon', () => {
		assert(type(items.argon.settings) == 'object','Invalid typography settings');
		ctx.argon = argon.prepare('save',items.argon.settings);
		writable('/etc/config/argon');
		assert(src.uci('argon') === ctx.argon.prior.raw,'Argon settings changed');
		for (let row in ctx.argon.css) {
			const path = '/www/luci-static/argon/css/' + row.name;
			writable(path);
			assert(src.read(path,4194304) === row.raw,'Argon stylesheet changed');
		}
	});
	if (checks.podkop || checks.stubby) {
		const n = checks.podkop ? 'podkop' : 'stubby';
		check(n, () => {
			const pod = effective('podkop'), stub = effective('stubby');
			const sections = pod && config.parse(pod);
			ctx.localDNS = dns(sections,stub && config.parse(stub));
			if (ctx.localDNS === false) warn(n,'Podkop uses a local DNS endpoint not listed in Stubby. Check the intended resolver.');
			if (checks.podkop && !checks['singbox-uci'])
				config.configPath(sections,config.parse(src.uci('singbox-uci')));
		});
	}
	check('subs', () => {
		assert(sync.settled(),'Pending LuCI apply');
		target(bind.path,bind.cap,'.bundle-backup');
		ctx.state = portable(items.subs.data);
		ctx.schedule = { auto_update_interval:0, ...(ctx.state.settings ?? {}) };
		schedule.line(ctx.schedule);
		bind.bytes(ctx.state);
		src.subscriptions();
		const raw = effective('podkop'), sections = config.parse(raw);
		sync.verify(raw,sections,sections);
		const rows = bind.inventory(sections,ctx.state);
		ctx.seed = { disk:{ raw, sections }, stored:{ state:ctx.state }, rows };
		let unresolved = 0;
		for (let name, row in rows) for (let i, slot in row.slots)
			if (slot?.subscription_url && type(row.resolved.positions[i]) != 'int') unresolved++;
		if (unresolved) warn('subs',`${unresolved} unresolved subscription(s) will be retained.`);
		evidence.schedule = io.sha256(io.stringify(schedule.prepare(ctx.schedule)));
	});
	check('singbox', () => {
		ctx.path = config.configPath(config.parse(effective('podkop')),config.parse(effective('singbox-uci')));
		target(ctx.path,config.JSON_MAX,'.auto-backup');
		config.validate('singbox',items.singbox.content);
	});
	if (length(modes)) {
		try {
			target('/etc/config/podkop-tweaker',config.UCI_MAX,'.bundle-backup');
			const sections = config.parse(effective('podkop'));
			assert(!checks.subs || checks.subs.ok,'Invalid selected subscriptions');
			const state = ctx.state ?? src.subscriptions();
			let active;
			if (checks.singbox?.ok) active = io.decode(items.singbox.content);
			else if (!checks.singbox && effective('podkop') === src.uci('podkop') && effective('singbox-uci')) {
				const path = config.configPath(sections,config.parse(effective('singbox-uci')));
				const raw = src.read(path,config.JSON_MAX);
				if (raw) active = io.decode(raw);
			}
			const policies = data.embedded != null ? extract(items,data.embedded,state) : items;
			const r = ctx.rules = wrapper.prepare(policies,modes,src.app.settings?.[wrapper.option],sections,state,active,
				data.embedded != null && !items.podkop && !items.subs);
			review.conflicts = r.conflicts;
			for (let n in modes) {
				if (r.warnings[n]) warn(n,r.warnings[n]);
				if (!r.ready) warn(n,'Wrapper not ready. Use Repair and Apply in Sing-box Config.');
				if ((r.modified[n] || r.reapply[n]) && r.ready) services[n] = 'podkop';
			}
			if ('podkop' in values(services)) config.configPath(sections,config.parse(effective('singbox-uci')));
			const base = ctx.settings ?? src.uci('tweaker');
			ctx.wrapped = r.changed ? wrapper.withPolicy(base,r.encoded) : base;
		} catch (e) {
			for (let n in modes) checks[n] = { ok:false, error:e.message };
		}
	}
	check('subs', () => {
		// Include new local ownership evidence in the size check. No downloaded
		// inventory or previous device's backup is evidence of a current owner.
		const policy = ctx.rules?.policy ?? require('pt.outbound').policy(src.app.settings?.[wrapper.option]);
		assert(sync.refresh(ctx.seed,true,policy).removed === 0);
		ctx.subscriptions = bind.bytes(ctx.state);
	});
	if (checks.podkop) services.podkop = 'podkop';
	for (let name in ['singbox-uci','singbox']) if (checks[name])
		services[name] = 'podkop' in values(services) ? 'podkop' : 'singbox';
	review.ready = !!length(chosen) && !length(filter(chosen,n => !checks[n].ok));
	evidence.files = src.seal();
	review.revision = io.sha256(io.stringify([version,io.sha256(p.content),review,evidence]));
	return ctx;
}

return { format, cap, order, packages, portable, selected, sources, decode, validateService, plan };

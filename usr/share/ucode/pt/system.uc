'use strict';
import { connect } from 'ubus';
import * as fs from 'fs';
const io = require('pt.io'), pkg = require('pt.packages'), engine = require('pt.engine'), builds = require('pt.builds');
const info = require('pt.version'), net = require('pt.net');
const root = '/tmp/pt-v5', sources = ['podkop','engine','theme','tweaker'];

function scope() {
	const items = pkg.inventory(), binary = builds.binary(), theme = {};
	for (let name, item in items) if (pkg.owns(name)) theme[name] = item;
	let themeError;
	if (items[pkg.theme]) {
		try { pkg.themeSource(items); } catch (e) { themeError = e.message; }
	}
	return { items, binary, themeError, keys: { podkop: items.podkop, engine: engine.installed(binary,items),
		theme, tweaker: info } };
}

function cachePath(source) {
	assert(source in sources);
	return `${root}/check-${source}.json`;
}

function fresh(entry, key, now) {
	return type(entry?.checked) == 'int' && entry.checked <= now && type(entry.result) == 'object' &&
		now - entry.checked < (entry.result.error || entry.result.rollback_error ? 120 : 86400) &&
		entry.scope === io.sha256(io.stringify(key));
}

function cached(source, key) {
	const raw = io.read(cachePath(source), 131072, true);
	if (!raw) return null;
	try {
		const entry = io.decode(raw);
		if (fresh(entry, key, time())) return entry.result;
	} catch (e) {}
	return null;
}

function discover(source, key, proxy) {
	if (source === 'engine') return engine.discover(key, proxy);
	if (source === 'theme') return pkg.themeRelease(pkg.github(pkg.argon, null, proxy));
	if (source === 'podkop') return { version: builds.base(pkg.github(pkg.podkop, null, proxy).tag_name) };
	assert(source === 'tweaker');
	return require('pt.channel').release(proxy,true);
}

function enabled(source, key) {
	if (source === 'theme') return !!key[pkg.theme];
	if (source === 'engine') return key.installed && !key.error;
	return !!key;
}

// A failed check may retain one display string for the same installation.
// Never carry an old URL, digest, package plan or action into the new offer.
function lastVersion(source, prior, scopeHash) {
	if (!prior) return null;
	try {
		const old = io.decode(prior);
		if (old.scope !== scopeHash) return null;
		const data = old.result;
		const v = data.error ? data.last_version :
			source === 'engine' ? engine.display(data.latest.tag) : data.version;
		if (type(v) == 'string' && length(v) <= 48 &&
			match(v,/^[0-9]+\.[0-9]+\.[0-9]+(-(pdk-)?r[0-9]+)?$/)) return v;
	} catch (e) { /* An unreadable prior value supplies no fallback. */ }
	return null;
}

function refresh(params, progress) {
	const local = scope(), proxy = net.route();
	io.directory(root);
	for (let source in sources) {
		const key = local.keys[source];
		if (source === 'theme' && local.themeError) continue;
		if (!enabled(source,key) || (params.force !== '1' && cached(source,key))) continue;
		if (progress) progress(source);
		const path = cachePath(source), prior = io.read(path, 131072, true);
		const scopeHash = io.sha256(io.stringify(key));
		let result;
		try { result = discover(source,key,proxy); }
		catch (e) { result = { error:e.message, last_version:lastVersion(source,prior,scopeHash) }; }
		const entry = { checked:time(), scope:scopeHash, result };
		const raw = io.stringify(entry);
		assert(length(raw) <= 131072);
		io.publish(path, raw, prior);
	}
}

function simple(item) {
	return item ? replace(item.version, /-r[0-9]+$/, '') : 'not installed';
}

function view() {
	const current = scope(), installed = current.items, binary = current.binary;
	// Board metadata is independent of APK and release facts. It can be
	// temporarily unavailable while the LuCI services are being reloaded.
	const bus = connect(null,3);
	const board = bus ? bus.call('system','board',{}) : null;
	if (bus) bus.disconnect();
	const result = { podkop_version: simple(installed.podkop), luci_app_version: simple(installed['luci-app-podkop']),
		stubby_version: simple(installed.stubby), sing_box_version: binary.version, sing_box_tags: binary.tags,
		sing_box_features: binary.features, engine: { ...current.keys.engine }, tweaker_version: info.version,
		argon_theme_version: installed[pkg.theme]?.version, argon_theme_error: current.themeError,
		openwrt_version: board?.release?.description,
		device_model: board?.model, check_due: false, checks: {} };
	for (let source in sources) {
		const key = current.keys[source];
		if (!enabled(source,key)) continue;
		let data;
		try {
			if (source == 'theme') {
				if (current.themeError) continue;
				const pending = require('pt.theme').pending();
				if (pending) {
					result.argon_theme_resume_available = true;
					result.argon_theme_latest = pending.plan.release.version;
					result.argon_theme_phase = pending.plan.phase;
					result.checks.theme = { update_available:true, resume_available:true };
					continue;
				}
			}
			data = cached(source,key);
			if (!data) { result.check_due = true; continue; }
			assert(!data.error, data.error);
			let available = false;
			if (source === 'podkop') {
				result.podkop_latest_version = builds.base(data.version);
				available = builds.compare(data.version + '-r0', result.podkop_version + '-r0') > 0;
				result.update_available = available;
			} else if (source === 'engine') {
				const e = result.engine;
				e.latest_version = engine.display(data.latest.tag);
				available = builds.compare(e.latest_version, e.version) > 0;
				if (available) engine.target(e, 'latest', data.latest);
				if (data.rollback) e.rollback_version = engine.target(e, 'rollback', data.rollback).version;
				e.update_available = available;
				if (data.rollback_error) e.rollback_error = data.rollback_error;
			} else if (source === 'theme') {
				available = !!length(pkg.steps(data, installed));
				result.argon_theme_update_available = available;
				result.argon_theme_latest = data.version;
			} else if (data.classic_version != null) {
				const version = builds.base(data.classic_version);
				assert(version === data.classic_version && index(version,'4.') === 0,'Invalid classic release');
				result.tweaker_classic_version = version;
			} else {
				require('pt.update').asset(data);
				result.tweaker_latest = data.version;
				result.tweaker_download_url = data.url;
				result.tweaker_sha256 = data.sha256;
				available = builds.compare(data.version + '-r0', info.version + '-r0') > 0;
			}
			result.checks[source] = { update_available: available };
		} catch (e) {
			result.checks[source] = { error: e.message };
			if (data?.error && data.last_version) result.checks[source].last_version = data.last_version;
			if (source === 'engine') result.engine.error = e.message;
			if (source === 'theme') result.argon_theme_error = e.message;
		}
	}
	return result;
}

function check(params, progress) {
	refresh(params,progress);
	if (progress) progress('verify');
	return view();
}

// Keep the interactive upstream installer on a terminal. No script is piped
// through stdin, no other ttyd process is killed, and the URL is single-use.
function terminal() {
	const config = require('pt.config'), current = view();
	assert(current.update_available, 'Check for a newer Podkop release first');
	const id = io.randomID(), path = root + '/podkop-' + id + '.sh';
	const url = 'https://raw.githubusercontent.com/itdoginfo/podkop/refs/heads/main/install.sh';
	const raw = net.fetch(url, { proxy: net.route(), secure: true, seconds: 20, limit: 524288 }).data;
	assert(raw && index(raw,'#!') === 0, 'Cannot retrieve the Podkop installer');
	io.exclusive(path, raw, 0700);
	let failure;
	try {
		assert(io.exec(['/bin/sh','-n',path], 5).success, 'Installer syntax check failed');
		io.locked('podkop', () => {
			const spec = config.describe('podkop'), snapshot = config.disk('podkop');
			io.publish(spec.backup, snapshot.raw, io.read(spec.backup, spec.cap, true));
			assert(snapshot.raw === config.disk('podkop').raw, 'Podkop config changed');
		});
		const cmd = `ttyd -p 7682 -W -O -o -b /pt-${id} /bin/sh ${path}`;
		const script = `trap '' HUP; (timeout 1800 ${cmd}; rm -f ${path}) </dev/null >/dev/null 2>&1 &`;
		assert(system(['/bin/sh','-c',script], 3000) == 0, 'Cannot start terminal');
		for (let n = 0; n < 15; n++) {
			sleep(150);
			if (io.exec(['curl','-q','--noproxy','*','-fs','-m','1','-o','/dev/null',
				`http://127.0.0.1:7682/pt-${id}/`], 2).success) return { success: true, path: `/pt-${id}/` };
		}
		failure = 'Cannot verify update terminal';
	} catch (e) { failure = e.message; }
	if (io.stat(path)) assert(fs.unlink(path));
	die(failure);
}

return { view, scope, check, cached, cachePath, fresh, terminal };

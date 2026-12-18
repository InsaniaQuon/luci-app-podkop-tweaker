'use strict';
import * as fs from 'fs';
import { cursor } from 'uci';
const io = require('pt.io'), service = require('pt.service');
const UCI_MAX = 1048576, JSON_MAX = 2097152;
const names = ['podkop','stubby','sing-box','podkop-tweaker','argon','podkop-fragment'];

// Use a private package and save directory. Never merge pending LuCI edits into a disk snapshot.
function parse(raw) {
	assert(type(raw) == 'string' && length(raw) && length(raw) <= UCI_MAX && index(raw, '\x00') < 0,
		'Invalid UCI content');
	return io.temporary('/tmp', dir => {
		io.exclusive(dir + '/candidate', raw);
		const c = assert(cursor(dir, dir, dir));
		const sections = c.get_all('candidate');
		assert(type(sections) == 'object' && length(sections), 'Invalid or empty UCI configuration');
		return sections;
	});
}

function settled(name) {
	assert(name in names);
	for (let dir in ['/tmp/.uci/', '/var/run/uci/'])
		assert(!io.stat(dir + name)?.size, `Uncommitted edits: ${name}`);
}

function disk(name) {
	settled(name);
	const raw = io.read('/etc/config/' + name, UCI_MAX);
	return { raw, sections: parse(raw) };
}

function checkedPath(podkop, singbox) {
	const path = podkop.settings?.config_path;
	assert(type(path) == 'string' && path === singbox.main?.conffile &&
		match(path, /^\/[a-zA-Z0-9._\/-]+\.json$/) && length(path) <= 512,
		'Podkop and sing-box must use the same absolute JSON path');
	for (let part in slice(split(path, '/'), 1))
		assert(length(part) && part != '.' && part != '..', 'Invalid sing-box path');
	assert(path !== '/etc/config/podkop-tweaker-subs.json' && path !== '/etc/podkop-tweaker-argon-update.json' &&
		index(path,'/etc/podkop-tweaker-v5/') !== 0 && index(path,'/tmp/pt-v5/') !== 0,
		'The sing-box path overlaps Tweaker state');
	return path;
}

function configPath(podkop, singbox) {
	const path = checkedPath(podkop ?? disk('podkop').sections, singbox ?? disk('sing-box').sections);
	assert(fs.realpath(fs.dirname(path)) === fs.dirname(path), 'Invalid sing-box directory');
	return path;
}

function active(podkop) {
	const path = configPath(podkop);
	const raw = io.read(path, JSON_MAX);
	const data = io.decode(raw);
	assert(type(data) == 'object' && type(data.outbounds) == 'array', 'Invalid sing-box configuration');
	return { path, raw, data };
}

function validate(key, raw) {
	if (key != 'singbox') {
		parse(raw);
		return;
	}
	assert(length(raw) <= JSON_MAX && type(io.decode(raw)) == 'object', 'Invalid sing-box JSON');
	io.temporary('/tmp', dir => {
		const path = dir + '/check.json';
		io.exclusive(path, raw);
		const result = io.exec(['/usr/bin/sing-box','check','-c',path], 15);
		assert(!result.unknown, 'Cannot run sing-box check');
		assert(result.success, 'sing-box check failed: ' + result.details);
	});
}

function describe(key) {
	assert(key in ['podkop','stubby','singbox']);
	const path = key == 'singbox' ? configPath() : '/etc/config/' + key;
	return { key, path, backup: path + '.auto-backup', cap: key == 'singbox' ? JSON_MAX : UCI_MAX };
}

function backupWarning(prior, path) {
	const reason = length(trim(prior)) ? 'failed validation' : 'was empty';
	const saved = io.stat(path);
	return `Backup skipped: previous configuration ${reason}.` +
		(saved?.type === 'file' && saved.size ? ' Existing backup left unchanged.' : '');
}

function write(spec, raw, opts) {
	const key = spec.key, path = spec.path, cap = spec.cap;
	const prior = io.read(path, cap, true);
	if (exists(opts,'expected')) assert(opts.expected === prior, 'Configuration changed after review');
	if (opts.restore) raw = io.read(spec.backup, cap);
	validate(key, raw);
	if (opts.skip && prior === raw) return { success: true, unchanged: true };
	const mode = io.stat(path)?.mode ?? 0600;
	assert(mode <= 0777 && !(mode & 0111), 'Invalid configuration permissions');
	let warning;
	// A fresh Stubby installation can deliberately have no configuration yet.
	if (!opts.restore && prior != null && (key !== 'stubby' || length(trim(prior)))) {
		const backup = opts.backup ?? spec.backup;
		try { validate(key, prior); }
		catch (e) {
			if (index(e.message, 'Invalid ') != 0 && index(e.message, 'sing-box check failed:') != 0 &&
				index(e.message, 'Syntax error') != 0) die(e.message);
			warning = backupWarning(prior, backup);
		}
		if (!warning) io.publish(backup, prior, io.read(backup, cap, true));
	}
	if (key != 'singbox') settled(key);
	if (opts.recheck) opts.recheck();
	io.publish(path, raw, prior, mode);
	let result = { success: true };
	if (opts.restart !== false) {
		try { result = service.restart(key); }
		catch (e) { result = { error: 'Restart result unknown', unknown: true }; }
	}
	if (warning) result.warning = warning;
	return { ...result, applied: true };
}

function apply(key, raw, options) {
	return io.locked(key, () => {
		const spec = describe(key);
		if (key != 'singbox') settled(key);
		return write(spec, raw, { ...options, recheck: () => assert(describe(key).path == spec.path) });
	});
}

function download(key, filename, backup) {
	const spec = describe(key);
	const body = io.read(backup ? spec.backup : spec.path, spec.cap, true);
	if (body == null) return { status: 404, error: 'File not found' };
	if (!length(trim(body))) return { status: 409, error: 'Empty configuration' };
	// Identify the exact file read by the editor, even with a custom config_path.
	if (key == 'singbox' && !filename) return { body, config_path: spec.path };
	return { body, filename };
}

function register(api, key, exported, backup) {
	const suffix = key == 'podkop' ? '' : key + '_';
	const limit = key == 'singbox' ? JSON_MAX : UCI_MAX;
	api['read_' + suffix + 'config'] = { run: () => download(key) };
	api['export_' + suffix + 'config'] = { run: () => download(key, exported) };
	api['download_' + suffix + 'backup'] = { run: () => download(key, backup, true) };
	api['save_' + suffix + 'config'] = { post: true, limit, run: p => apply(key, p.content, { skip: true }) };
	api['import_' + suffix + 'config'] = { post: true, limit, run: p => apply(key, p.content, {}) };
	api[key == 'podkop' ? 'rollback' : 'rollback_' + key] = {
		post: true, run: () => apply(key, null, { restore: true })
	};
	api[suffix + 'service_status'] = { run: () => service.status(key) };
	api[key + '_service_toggle'] = { post: true, run: p => service.toggle(key, p.action) };
	if (key != 'singbox') {
		api[key + '_autostart'] = { run: () => service.boot(key) };
		api[key + '_autostart_toggle'] = { post: true, run: p => service.boot(key, assert(p.action)) };
	}
}

function routes(api) {
	register(api, 'podkop', 'podkop-config-export.conf', 'podkop-auto-backup.conf');
	register(api, 'stubby', 'stubby-config.txt', 'stubby-backup.txt');
	register(api, 'singbox', 'singbox-config.json', 'singbox-backup.json');
}

return { parse, settled, disk, active, configPath, checkedPath, validate, describe, backupWarning, write, apply, routes, UCI_MAX, JSON_MAX };

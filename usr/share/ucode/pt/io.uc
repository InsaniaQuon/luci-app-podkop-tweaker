'use strict';
import * as fs from 'fs';
import { sha256 } from 'digest';

function randomID() {
	const bytes = fs.readfile('/dev/urandom', 16);
	assert(length(bytes) == 16, 'Random source unavailable');
	return hexenc(bytes);
}

function stat(path) {
	const st = fs.lstat(path);
	if (!st) assert(fs.error() == 'No such file or directory', 'Cannot inspect ' + path);
	return st;
}

function read(path, maxBytes, optional) {
	const st = stat(path);
	if (!st && optional) return null;
	assert(st?.type == 'file' && st.size <= maxBytes, 'Invalid or missing file: ' + path);
	// fs.error() and file.error() share the same sticky error slot. A handled
	// EEXIST (for example a busy switch barrier) is not this read's error.
	fs.error();
	const fd = assert(fs.open(path, 'r'), 'Cannot open ' + path);
	let raw, failure;
	try {
		raw = fd.read(maxBytes + 1);
		assert(!fd.error() && length(raw) == st.size, 'Read error or concurrent change');
	} catch (e) { failure = e.message; }
	assert(fd.close(), 'Cannot close ' + path);
	if (failure) die(failure);
	return raw ?? '';
}

function exclusive(path, raw, mode) {
	fs.error();
	const fd = assert(fs.open(path, 'wx', 0600), 'Cannot create private file');
	let ok = false;
	try {
		ok = (!length(raw) || fd.write(raw) == length(raw)) && fd.flush() && !fd.error();
	} catch (e) { ok = false; }
	if (!fd.close() || !ok || !fs.chmod(path, mode ?? 0600)) {
		fs.unlink(path);
		die('Cannot complete private file');
	}
}

// Each adjacent stage belongs only to this invocation. Never clean up a failed open.
function staged(path, raw, fn) {
	const temp = path + '.pt-' + randomID();
	exclusive(temp, raw);
	let result, failure;
	try {
		assert(read(temp, length(raw)) === raw, 'Staging mismatch');
		let promoted = false;
		result = fn(temp, (prior, mode) => {
			assert(!promoted && read(temp, length(raw)) === raw, 'Stage changed before publication');
			assert(fs.chmod(temp, mode ?? 0600), 'Cannot set permissions');
			assert(read(path, length(prior), true) === prior, 'Source changed before publication');
			assert(fs.rename(temp, path), 'Cannot publish file');
			promoted = true;
			return true;
		});
		if (promoted) return result;
	} catch (e) { failure = e.message; }
	if (stat(temp)) assert(fs.unlink(temp), 'Cannot remove private stage');
	if (failure) die(failure);
	return result;
}

function publish(path, raw, prior, mode) {
	assert(type(raw) == 'string' && (prior == null || type(prior) == 'string'));
	return staged(path, raw, (temp, commit) => commit(prior, mode));
}

function directory(path) {
	if (!stat(path)) fs.mkdir(path, 0700);
	const st = stat(path);
	assert(st?.type == 'directory' && st.uid == 0 && st.mode == 0700, 'Unsafe private directory');
	return path;
}

function temporary(parent, fn) {
	const path = assert(fs.mkdtemp(parent + '/pt.XXXXXX'));
	let result, failure;
	try { result = fn(path); } catch (e) { failure = e.message; }
	// Only flat, invocation-owned scratch. Preserve unexpected subdirectories.
	for (let name in assert(fs.lsdir(path))) assert(fs.unlink(path + '/' + name));
	assert(fs.rmdir(path));
	if (failure) die(failure);
	return result;
}

// The native parser also accepts comments, single quotes, trailing commas,
// non-finite numbers and invalid decimals. Check the lexical layer as well.
function decode(raw) {
	assert(type(raw) == 'string' && length(raw) && index(raw, '\x00') < 0, 'Invalid JSON bytes');
	const value = json(raw);
	const tokens = replace(raw, /"([^"\\[:cntrl:]]|\\(["\\\/bfnrt]|u[0-9A-Fa-f]{4}))*"/g, 's');
	assert(!match(tokens, /,[ \r\n\t]*[]}]|(^|[: ,\r\n\t]|\[)-?0[0-9]/), 'Invalid JSON separator or number');
	const rest = replace(tokens, /-?(0|[1-9][0-9]*)(\.[0-9]+)?([Ee][+-]?[0-9]+)?|null|true|false/g, '');
	assert(!match(rest, /[^]s,[{}: \t\r\n]/), 'Invalid JSON syntax');
	return value;
}

function stringify(data) {
	return sprintf('%J', data) + '\n';
}

function quote(s) {
	assert(type(s) == 'string' && index(s, '\x00') < 0);
	return "'" + replace(s, "'", "'\\''") + "'";
}

// argv only. A capture failure is never a successful command, including on exit 0.
function exec(args, seconds, cap) {
	assert(type(args) == 'array' && length(args) && type(seconds) == 'int' && seconds > 0);
	const limit = cap ?? 65536;
	fs.error();
	const pipe = fs.popen(`exec timeout ${seconds} ${join(' ', map(args, quote))} </dev/null 2>&1`, 'r');
	if (!pipe) return { error: 'Cannot start command', unknown: true };
	let output = '', failure;
	try {
		output = pipe.read(limit + 1) ?? '';
		failure = pipe.error();
	} catch (e) { failure = e.message; }
	const code = pipe.close();
	if (failure || length(output) > limit || type(code) != 'int' || code < 0)
		return { error: failure || 'Output limit or interrupted command', unknown: true, details: output };
	return code == 0 ? { success: true, code, output } :
		{ error: code == 124 ? 'Command timed out' : 'Command failed', code, details: output };
}

function identity(pid) {
	assert(match('' + pid, /^[1-9][0-9]*$/));
	const path = '/proc/' + pid + '/stat';
	if (!stat(path)) return null;
	const raw = fs.readfile(path, 4096);
	if (!raw && !stat(path)) return null;
	assert(raw, 'Process identity unavailable');
	const start = split(substr(raw, rindex(raw, ') ') + 2), ' ')[19];
	assert(match(start, /^[0-9]+$/), 'Malformed process identity');
	return pid + ':' + start;
}

const order = ['switch', 'admit', 'web-update', 'argon-css', 'subscriptions', 'podkop', 'tweaker', 'stubby', 'singbox'];
const held = [];
function locked(key, fn, sharedSwitch) {
	const rank = index(order, key);
	assert(rank >= 0 && (!length(held) || rank > held[length(held)-1]), 'Invalid lock order');
	const dir = directory('/tmp/pt-v5');
	const path = dir + '/' + key + '.lock';
	// A detached worker/monitor must never inherit its caller's flock.
	const guard = assert(fs.open(path, 'a+e', 0600));
	if (!guard.lock(key == 'switch' && sharedSwitch ? 'sn' : 'xn')) {
		guard.close();
		die(`Busy: ${key}`);
	}
	// The generator and the 4.x editor also use this mkdir boundary.
	const shared = '/var/lock/podkop-fragment.lock';
	if (key == 'singbox' && !fs.mkdir(shared, 0700)) {
		guard.close();
		die('Busy: singbox');
	}
	push(held, rank);
	let result, error;
	try { result = fn(); } catch (e) { error = e.message; }
	pop(held);
	const released = key != 'singbox' || fs.rmdir(shared);
	assert(guard.close() && released, 'Lock release failed; outcome uncertain');
	if (error) die(error);
	return result;
}

// Ordinary writers share this guard. A generation switch needs exclusive
// access; its crash marker remains an admission barrier across reboots.
function writer(fn) {
	return locked('switch',() => {
		assert(!stat('/etc/podkop-tweaker-v5/pending.json'), 'Installation or recovery in progress');
		return fn();
	},true);
}

return { randomID, stat, read, exclusive, staged, publish, directory, temporary, decode, stringify,
	quote, exec, identity, locked, writer, sha256 };

'use strict';
import * as fs from 'fs';
const io = require('pt.io'), bind = require('pt.bindings'), journal = require('pt.journal');
const cron = '/etc/crontabs/root', launcher = '/usr/bin/pt-auto-update', hook = '/etc/hotplug.d/iface/99-pt-subs';
const script = '#!/bin/sh\nexec /usr/bin/ucode /usr/share/ucode/pt/automation.uc update\n';
const wan = '#!/bin/sh\n[ "$ACTION" = "ifup" ] && [ "$INTERFACE" = "wan" ] && (sleep 30; /usr/bin/pt-auto-update) >/dev/null 2>&1 &\n';
const limit = 65536;

function settings() {
	const s = bind.load().state.settings ?? {};
	return { auto_update_interval: s.auto_update_interval ?? 0, auto_update_start: s.auto_update_start ?? '',
		auto_update_on_restart: s.auto_update_on_restart ?? false, log_display_count: s.log_display_count ?? 10 };
}

function line(s) {
	const step = s.auto_update_interval;
	if (step === 0) return null;
	const t = match(s.auto_update_start, /^([01][0-9]|2[0-3]):([0-5][0-9])$/);
	assert(type(step) == 'int' && step >= 1 && step <= 24 && t, 'Invalid schedule');
	const hours = [];
	for (let h = int(t[1], 10); h <= 23; h += step) push(hours, h);
	return `${int(t[2], 10)} ${join(',', hours)} * * * ${launcher}`;
}

function plan(raw, expected) {
	const actual = [], lines = [];
	for (let row in split(raw, '\n')) {
		const text = trim(row), words = split(text, /[[:space:]]+/);
		if (substr(text, 0, 1) != '#' && length(words) == 6 && words[5] == launcher) push(actual, text);
		else push(lines, row);
	}
	let next = join('\n', lines);
	const matches = expected ? length(actual) == 1 && actual[0] === expected : !length(actual);
	if (matches) next = raw;
	else if (expected) next += (length(next) && substr(next, -1) != '\n' ? '\n' : '') + expected + '\n';
	assert(length(next) <= limit, 'Crontab too large');
	return { matches, actual, next };
}

function file(path, expected) {
	try {
		const data = io.read(path, limit, true);
		return { exists: data != null, matches: data === expected, executable: !!(io.stat(path)?.mode & 0100) };
	} catch (e) { return { error: e.message }; }
}

function status() {
	const s = settings(), crond = io.exec(['pidof','crond'], 3, 1024);
	const facts = { enabled: s.auto_update_interval > 0 };
	if (crond.success && match(trim(crond.output), /^[0-9 ]+$/)) facts.running = true;
	else if (crond.code === 1 && !length(crond.details)) facts.running = false;
	try {
		const expected = line(s), own = plan(io.read(cron, limit, true) ?? '', expected);
		if (expected) facts.expected = expected;
		facts.actual = own.actual;
		facts.matches = own.matches;
	} catch (e) { facts.error = e.message; }
	let recent;
	try { recent = journal.tail(limit); } catch (e) { recent = { log_error: e.message }; }
	return { ...recent, cron: facts, launcher: file(launcher, script),
		hotplug: { ...file(hook, wan), enabled: s.auto_update_on_restart }, log_window_bytes: limit };
}

// Read-only part of Apply, also used to check a bundle before writing.
function prepare(s) {
	const expected = line(s);
	const before = io.read(cron, limit, true), jobs = plan(before ?? '', expected);
	const old = io.read(hook, limit, true);
	assert(old == null || old === wan, 'Unrecognized WAN hook');
	if (expected || s.auto_update_on_restart) {
		const current = file(launcher, script);
		assert(current.matches && current.executable, 'Automatic launcher requires repair');
	}
	return { before, jobs, old };
}

// Call under subscriptions. Only the exact owned command and hook are replaceable.
function apply(s) {
	const ready = prepare(s), before = ready.before, jobs = ready.jobs, old = ready.old;
	if (!jobs.matches) io.staged('/tmp/pt-subscriptions.cron', jobs.next, temp => {
		assert(io.read(cron, limit, true) === before, 'Crontab changed');
		const result = io.exec(['crontab',temp], 5);
		assert(result.success && io.read(cron, limit) === jobs.next, 'Cannot install or verify crontab');
	});
	if (s.auto_update_on_restart) {
		if (old == null || !file(hook, wan).executable) io.publish(hook, wan, old, 0755);
	} else if (old != null) assert(io.read(hook, limit) === old && fs.unlink(hook), 'Cannot remove WAN hook');
}

function save(p) {
	return io.locked('subscriptions', () => {
		const snap = bind.load();
		const s = snap.state.settings ??= {};
		assert(match(p.log_display_count, /^([1-9]|1[0-9]|2[0-5])$/), 'Invalid log count');
		s.log_display_count = int(p.log_display_count, 10);
		if (p.log_only !== '1') {
			assert(match(p.auto_update_interval, /^(0|[1-9]|1[0-9]|2[0-4])$/) &&
				p.auto_update_on_restart in ['0','1'], 'Invalid options');
			s.auto_update_interval = int(p.auto_update_interval, 10);
			s.auto_update_start = s.auto_update_interval ? p.auto_update_start : '';
			s.auto_update_on_restart = p.auto_update_on_restart === '1';
			line(s);
		}
		bind.save(snap);
		if (p.log_only !== '1') {
			try { apply(s); }
			catch (e) { return { error: 'Settings saved, but scheduling failed', applied: true,
				settings_saved: true, details: e.message }; }
		}
		return { success: true };
	});
}

return { line, plan, settings, prepare, apply, status, save, script, wan };

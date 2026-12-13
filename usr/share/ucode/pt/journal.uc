'use strict';
import * as fs from 'fs';
const io = require('pt.io');
const path = '/etc/config/pt-update.log';
const cap = 4194304;

function stamp() {
	const t = localtime();
	return sprintf('%02d:%02d %02d.%02d.%04d', t.hour, t.min, t.mday, t.mon, t.year);
}

function blocks(raw) {
	const out = [];
	let block = [];
	for (let line in split(raw, '\n')) {
		if (match(line, /^[^[:space:]]/) && length(block)) {
			push(out, join('\n', block) + '\n');
			block = [];
		}
		push(block, line);
	}
	if (length(block) && length(join('\n', block))) push(out, join('\n', block));
	return out;
}

function record(r, pending) {
	const clean = value => replace('' + value, /[[:cntrl:]]/g, ' ');
	const lines = [
		`${r.timestamp}|${r.mode}|updated=${r.updated}|unchanged=${r.unchanged}|failed=${r.failed}` +
		`|id=${r.operation_id}|state=${pending ? 'pending' : 'finished'}|service=${r.service}` +
		`|skipped=${r.skipped}|outcome=${r.outcome}`
	];
	let section;
	for (let row in r.outcomes) {
		if (row.section !== section) {
			section = row.section;
			push(lines, `  ${clean(section)}:`);
		}
		push(lines, `    ${clean(row.proxy)}: ${row.status}` + (row.error ? ` (${clean(row.error)})` : ''));
	}
	if (r.error) push(lines, '  operation:', '    ' + clean(r.error));
	if (r.restart) push(lines, '  service:', '    podkop: ' + r.service +
		(r.restart.error ? ` (${clean(r.restart.error)} ${clean(r.restart.details || '')})` : ''));
	return join('\n', lines) + '\n';
}

function merge(raw, entry, pending) {
	const items = blocks(raw);
	if (pending) {
		const i = index(items, pending);
		assert(i >= 0 && i == rindex(items, pending), 'Pending operation mismatch');
		items[i] = entry;
	} else push(items, entry);
	let complete = 0;
	const kept = [];
	for (let i = length(items)-1; i >= 0; i--) {
		const item = items[i];
		if ('state=pending' in split(split(item, '\n')[0], '|') || ++complete <= 25)
			unshift(kept, item + (substr(item, -1) == '\n' ? '' : '\n'));
	}
	const next = join('', kept);
	assert(length(next) <= cap, 'Journal exceeds size limit');
	return next;
}

function finish(r, restart) {
	let pending;
	function write(waiting) {
		const entry = record(r, waiting);
		io.locked('subscriptions', () => {
			const before = io.read(path, cap, true);
			io.publish(path, merge(before ?? '', entry, pending), before);
		});
		if (waiting) pending = entry;
		r.journal = { recorded: true, finalized: !waiting };
	}
	r.journal = { recorded: false, finalized: false };
	r.service = restart ? 'pending' : 'not_required';
	r.outcome = 'pending';
	try {
		if (restart) {
			write(true);
			try { r.restart = restart(); }
			catch (e) { r.restart = { error: 'Restart result unavailable', unknown: true }; }
			r.restarted = r.restart.success === true;
			r.service = r.restarted ? 'requested' : r.restart.unknown ? 'unknown' : 'failed';
			if (!r.restarted) { r.error = r.restart.error; r.unknown = !!r.restart.unknown; }
		}
		r.success = !r.error && !r.failed && !r.skipped;
		r.outcome = r.success ? 'ok' : r.applied || r.unchanged || r.skipped ? 'partial' : 'failed';
		write(false);
	} catch (e) {
		r.error = r.error || 'Journal not finalized';
		if (restart && !r.restart) r.restart_required = true;
		r.success = false;
		r.journal.error = e.message;
		r.outcome = r.applied ? 'partial' : 'failed';
	}
	return r;
}

function automatic(raw) {
	const result = {};
	for (let line in split(raw, '\n')) {
		const fields = split(rtrim(line, '\r'), '|');
		if (!(length(fields) in [5,10]) || fields[1] !== 'auto' ||
			!match(fields[0], /^[0-9]{2}:[0-9]{2} [0-9]{2}\.[0-9]{2}\.[0-9]{4}$/)) continue;
		const event = { ts: fields[0] };
		let valid = true;
		for (let i = 2; i < length(fields); i++) {
			const pair = split(fields[i], '='), k = pair[0], v = pair[1];
			if (length(pair) != 2 || exists(event, k) ||
				(i < 5 ? k !== ['updated','unchanged','failed'][i-2] :
					!(k in ['id','state','service','skipped','outcome']))) { valid = false; break; }
			if (k in ['updated','unchanged','failed','skipped']) {
				if (!match(v, /^[0-9]{1,10}$/)) { valid = false; break; }
				event[k] = int(v, 10);
			} else event[k] = v;
		}
		if (!valid) continue;
		if (length(fields) == 5) event.legacy = true;
		else if (!match(event.id, /^[0-9a-f]{32}$/) || !(event.state in ['pending','finished']) ||
			!(event.service in ['pending','requested','failed','unknown','not_required']) ||
			!(event.outcome in ['pending','ok','partial','failed']) ||
			(event.state == 'pending' ? event.service != 'pending' || event.outcome != 'pending' :
				event.outcome == 'pending')) continue;
		if (event.state == 'pending') result.last_auto_pending = event;
		else { result.last_auto = event; delete result.last_auto_pending; }
	}
	return result;
}

function tail(size) {
	const st = io.stat(path);
	if (!st) return {};
	assert(st.type == 'file');
	fs.error();
	const fd = assert(fs.open(path, 'r'));
	const offset = max(st.size - size, 0);
	let raw;
	try {
		if (fd.seek(offset)) raw = fd.read(size) ?? '';
	} catch (e) { raw = null; }
	const error = fd.error();
	assert(fd.close() && !error && raw != null && length(raw) == st.size - offset);
	if (offset) raw = index(raw, '\n') < 0 ? '' : substr(raw, index(raw, '\n') + 1);
	return automatic(raw);
}

return { stamp, merge, blocks, finish, automatic, tail, read: () => io.read(path, cap, true) ?? '' };

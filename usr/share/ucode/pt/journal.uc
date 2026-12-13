'use strict';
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

return { stamp, merge, blocks, finish, read: () => io.read(path, cap, true) ?? '' };

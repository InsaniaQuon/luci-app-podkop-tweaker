'use strict';
const io = require('pt.io'), bind = require('pt.bindings'), config = require('pt.config');
const edit = require('pt.edit'), journal = require('pt.journal'), net = require('pt.net');
const svc = require('pt.service');
const backup = '/etc/config/podkop.sub-backup';

function snapshot() {
	const stored = bind.load(), disk = config.disk('podkop'), backups = [];
	for (let name, slots in stored.state) {
		if (type(slots) != 'array' || !length(filter(slots, e => e && !e.binding_id))) continue;
		for (let path in [backup, '/etc/config/podkop.auto-backup']) {
			const raw = io.read(path, bind.cap, true);
			if (raw != null) push(backups, config.parse(raw));
		}
		break;
	}
	return { stored, disk, rows: bind.inventory(disk.sections, stored.state, backups) };
}

function view() {
	const snap = snapshot(), sections = [];
	for (let name, row in snap.rows) {
		const slots = [], unresolved = [];
		for (let i, link in row.links) {
			const item = { index: i, proxy: bind.proxy(link) };
			const owner = row.resolved.owners[i];
			if (type(owner) == 'int') {
				const s = row.slots[owner];
				item.subscription = { subscription_url: s.subscription_url, proxy_name: s.proxy_name,
					last_updated: s.last_updated, binding_id: s.binding_id, paused: !!s.paused };
			}
			push(slots, item);
		}
		for (let i, slot in row.slots)
			if (slot?.subscription_url && row.resolved.positions[i] == null)
				push(unresolved, { index: i, name: slot.proxy_name || '', url: slot.subscription_url,
					binding: slot.binding_id || '', paused: !!slot.paused });
		push(sections, { name, proxy_config_type: row.kind, slots, slot_count: length(slots), unresolved });
	}
	return { sections, section_count: length(sections) };
}

function fetch(url, seconds) {
	// Only an explicitly configured HTTP feed may use plaintext on any hop.
	const plain = type(url) === 'string' && index(url, 'http://') === 0;
	const request = net.fetch(url, { agent: 'sing-box', limit: bind.cap, seconds, secure: !plain });
	if (request.error) return { ...request, http_warning: plain };
	return { proxies: bind.feed(request.data), http_warning: plain };
}

function same(slot, p) {
	return (slot?.binding_id || '') === (p.previous_binding || '') &&
		(slot?.subscription_url || '') === (p.previous_url || '') &&
		(slot?.proxy_name || '') === (p.previous_name || '');
}

function context(snap, p) {
	const row = assert(snap.rows[p.section], 'Section no longer available');
	const pos = row.resolved.keysByLink[bind.key(p.previous_link)];
	assert(type(pos) == 'int' && row.links[pos] === p.previous_link, 'Ambiguous or changed node; refresh');
	const store = row.resolved.owners[pos];
	assert(store !== false && same(row.slots[store], p), 'Subscription changed; refresh');
	return { row, pos, store, link: row.links[pos] };
}

function plan(rows, target, result) {
	const jobs = [];
	let paused = 0;
	for (let name, row in rows) {
		for (let i, slot in row.slots) {
			if (!slot?.subscription_url) continue;
			const pos = row.resolved.positions[i], link = row.links[pos];
			if (target && (target.section !== name || !link || target.previous_link !== link || !same(slot, target))) continue;
			if (slot.paused) { paused++; continue; }
			push(jobs, { section: name, store: i, kind: row.kind, previous_link: link, previous_url: slot.subscription_url,
				previous_binding: slot.binding_id, previous_name: slot.proxy_name });
		}
	}
	assert(!target || length(jobs) + paused == 1, 'Subscription changed; refresh');
	if (result) result.paused = paused;
	return jobs;
}

// Keep only the selected candidates per feed; never cache subscription contents across runs.
function download(jobs, get) {
	const byURL = {};
	for (let job in jobs) {
		if (!job.previous_link) { job.error = 'No unique ownership'; continue; }
		byURL[job.previous_url] ??= [];
		push(byURL[job.previous_url], job);
	}
	const end = clock(true)[0] + 60;
	let retries = 2;
	for (let url, group in byURL) {
		const index = {};
		let error;
		try {
			const remaining = end - clock(true)[0];
			assert(remaining > 0, 'Subscription time budget exhausted');
			let res = get(url, min(15, remaining));
			if (res.code in [6,7,28,52,56] && retries > 0 && clock(true)[0] < end) {
				retries--;
				res = get(url, max(1, min(10, end - clock(true)[0])));
			}
			assert(!res.error, 'Subscription download failed' + (res.code ? ' (' + res.code + ')' : ''));
			for (let proxy in res.proxies) bind.unique(index, bind.key(proxy.link), proxy);
		} catch (e) { error = e.message; }
		for (let job in group) {
			const next = index[bind.key(job.previous_link)];
			if (error || !next) job.error = error || 'No unique successor. Use Change to select a node.';
			else job.next = next;
		}
	}
}

function protect(state, row, pos, slot, policy, id) {
	if (slot.binding_id) return slot.binding_id;
	const name = bind.label(row.links[pos]) || (row.kind == 'url' ? '@section' : '');
	const aliases = state['.wrapper_aliases'] ?? {};
	let legacy;
	for (let n in uniq([name, slot.proxy_name])) {
		const k = row.name + ':' + n;
		if (!n || !policy.rules[k] || (aliases[k] && policy.binding_aliases?.[k] !== aliases[k])) continue;
		if (n !== name && row.history[n] !== bind.key(row.links[pos])) continue;
		const count = length(filter([...row.links, ...row.fallback], link => (bind.label(link) || '@section') == n));
		assert(!legacy && count == (n == name ? 1 : 0), 'Ambiguous legacy assignment');
		legacy = k;
	}
	if (legacy) {
		aliases[legacy] = id;
		state['.wrapper_aliases'] = aliases;
	}
	return id;
}

function policy() {
	const raw = config.disk('podkop-tweaker').sections.settings?.outbound_wrapper_v1;
	const p = raw == null ? { rules: {} } : io.decode(raw);
	assert(type(p.rules) == 'object' || (type(p.rules) == 'array' && !length(p.rules)));
	return p;
}

function reconcile(snap, jobs, result, rules) {
	const changes = [], state = snap.stored.state;
	for (let i, job in jobs) {
		const detail = { section: job.section, proxy: job.previous_name || 'Proxy' };
		let live;
		try {
			// Pause can arrive during a grouped fetch, including a failed one.
			// A stored index alone never identifies the live connection.
			const saved = !job.attach && snap.rows[job.section]?.slots[job.store];
			if (saved?.paused && same(saved, job)) { result.paused++; continue; }
			if (job.previous_link) live = context(snap, job);
			if (live?.row.slots[live.store]?.paused) { result.paused++; continue; }
			if (live && job.kind && job.kind !== live.row.kind) die('Proxy type changed');
		} catch (e) {
			push(result.outcomes, detail);
			detail.status = 'skipped';
			detail.error = 'Association or link changed during download';
			result.skipped++;
			continue;
		}
		push(result.outcomes, detail);
		try {
			assert(!job.error && live && job.next, job.error || 'Unresolved proxy');
			const row = live.row, pos = live.pos, next = job.next.link, key = bind.key(next);
			detail.slot = pos;
			detail.proxy = job.previous_name || bind.proxy(live.link).name;
			assert(key && (job.attach || key === bind.key(live.link)), 'Unconfirmed successor');
			let store = live.store;
			if (store == null) {
				assert(job.attach);
				store = pos;
				if (row.slots[store]) {
					store = 0;
					while (row.slots[store]) store++;
				}
				assert(store < 1000);
			}
			for (let n, link in row.links) assert(n == pos || bind.key(link) !== key, 'Duplicate node');
			for (let n, entry in row.slots)
				if (entry && n != store) assert(entry.binding_key !== key &&
					(entry.binding_id || entry.proxy_name !== job.next.name), 'Node already claimed');
			const slot = row.slots[store] || {};
			const priorID = protect(state, row, pos, slot, rules, result.operation_id + '-' + (2*i));
			const updated = {
				...slot, binding_id: key === bind.key(live.link) ? priorID : result.operation_id + '-' + (2*i+1),
				binding_key: key, subscription_url: job.url ?? job.previous_url,
				proxy_name: job.next.name, last_updated: `${result.timestamp} (${result.mode})`
			};
			row.slots[store] = updated;
			state[row.name] = row.slots;
			if (live.link !== next) {
				push(changes, { section: row.name, field: row.field, kind: row.kind, pos, prior: live.link, next });
				detail.status = 'updated';
			} else {
				detail.status = 'unchanged';
				const inv = state['.sync_inventory'];
				if (job.attach && inv?.version == 1 && inv.nodes?.[row.name]?.[key] === 1 &&
					type(inv.owners?.[row.name]) == 'object') inv.owners[row.name][key] = updated.binding_id;
			}
			detail.binding_id = updated.binding_id;
			result[detail.status]++;
		} catch (e) {
			detail.status = 'failed';
			detail.error = e.message;
			result.failed++;
		}
	}
	return changes;
}

function locked(fn) {
	return io.locked('subscriptions', () => io.locked('podkop', fn));
}

function run(mode, p) {
	const result = { mode, timestamp: journal.stamp(), operation_id: io.randomID(), outcomes: [],
		updated: 0, unchanged: 0, failed: 0, skipped: 0, paused: 0, applied: false };
	let restart = false;
	try {
		let jobs;
		if (p && p.action != 'update') {
			assert(net.valid(p.subscription_url));
			jobs = [{ ...p, attach: true, url: p.subscription_url, next: bind.proxy(p.link) }];
		} else {
			jobs = locked(() => plan(snapshot().rows, p, result));
			download(jobs, fetch);
		}
		if (length(jobs)) locked(() => {
			const snap = snapshot();
			const changes = reconcile(snap, jobs, result, policy());
			if (!result.updated && !result.unchanged) return;
			const state = bind.bytes(snap.stored.state);
			const candidate = length(changes) ? edit.batch(snap.disk.raw, changes) : null;
			const path = '/etc/config/podkop';
			io.staged(bind.path, state, (temp, commit) => {
				config.settled('podkop');
				assert(io.read(path, bind.cap) === snap.disk.raw, 'Podkop changed before publication');
				assert(io.read(bind.path, bind.cap, true) === snap.stored.raw, 'Subscriptions changed');
				if (candidate != null) {
					io.publish(backup, snap.disk.raw, io.read(backup, bind.cap, true));
					io.publish(path, candidate, snap.disk.raw, io.stat(path).mode);
					result.applied = true;
				}
				commit(snap.stored.raw);
				result.applied = true;
				restart = candidate != null;
			});
		});
	} catch (e) {
		result.error = e.message;
		result.unknown = result.applied;
		result.restart_required = result.applied && !restart;
		if (!result.applied) {
			for (let row in result.outcomes) {
				if (!(row.status in ['updated','unchanged'])) continue;
				result[row.status]--;
				row.status = 'failed';
				row.error = 'Batch not published';
				result.failed++;
			}
		}
	}
	if (result.paused && !length(result.outcomes) && !result.error) {
		// Cron and WAN may keep firing while every connection is paused.
		// Leave the journal and the last actual automatic run untouched.
		if (p) return { ...result, success: false, error: 'Updates paused. Resume this subscription first.' };
		return { ...result, success: true, service: 'not_required' };
	}
	journal.finish(result, restart ? () => io.locked('podkop', () => svc.restart('podkop')) : null);
	if (p) {
		result.unchanged = result.unchanged == 1;
		if (!result.success && !result.error) result.error = result.outcomes[0]?.error || 'No confirmed update';
	}
	return result;
}

function editRecord(p, remove) {
	return locked(() => {
		const snap = snapshot(), row = assert(snap.rows[p.section]);
		let store, live;
		if (p.unresolved == '1') {
			assert(match(p.index, /^(0|[1-9][0-9]{0,2})$/));
			store = int(p.index);
			assert(row.resolved.positions[store] == null && row.slots[store] && same(row.slots[store], p));
		} else {
			live = context(snap, p);
			store = live.store;
		}
		const slot = row.slots[store];
		if (remove) {
			if (store == null) return { success: true };
			if (live) protect(snap.stored.state, row, live.pos, slot, policy(), io.randomID() + '-0');
			row.slots[store] = null;
		} else {
			assert(slot?.subscription_url && (p.paused === '1' || p.paused === '0'), 'Invalid pause request');
			if (p.paused === '1') slot.paused = true;
			else delete slot.paused;
		}
		assert(io.read('/etc/config/podkop', bind.cap) === snap.disk.raw);
		bind.save(snap.stored);
		return remove ? { success: true } : { success: true, paused: !!slot.paused };
	});
}

function routes(api) {
	api.subscription_state = { run: view };
	api.subscription_detach = { post: true, run: p => editRecord(p, true) };
	api.subscription_pause = { post: true, run: p => editRecord(p, false) };
	api.subscription_fetch = { post: true, run: p => {
		const result = fetch(p.url, 15);
		return { ...result, success: !result.error };
	} };
	api.download_sub_backup = { run: () => ({ filename: 'podkop-sub-backup.conf', body: io.read(backup, bind.cap) }) };
	api.read_update_log = { run: () => ({ lines: split(journal.read(), '\n') }) };
}

return { snapshot, plan, fetch, download, reconcile, view, run, routes, protect, policy };

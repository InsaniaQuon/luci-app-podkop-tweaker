'use strict';
import * as fs from 'fs';
import { connect } from 'ubus';
import { cursor } from 'uci';
const bind = require('pt.bindings'), subs = require('pt.subscriptions'), edit = require('pt.edit');
const io = require('pt.io'), service = require('pt.service');
const key = '.sync_inventory', link = '/etc/rc.d/S98pt-subscription-sync';
const fields = ['proxy_string','urltest_proxy_links','selector_proxy_links','urltest_fallback_links'];

function settled() {
	const bus = assert(connect(null, 3));
	const reply = bus.call('session', 'get', { ubus_rpc_session: '00000000000000000000000000000000', keys: ['rollback'] });
	bus.disconnect();
	assert(type(reply?.values) == 'object', 'LuCI rollback unknown');
	const r = reply.values.rollback;
	if (r != null) {
		assert(type(r) == 'object', 'Unexpected rollback data');
		if (length(r)) {
			assert(type(r.timeout) == 'int' && type(r.token) == 'string' && type(r.session) == 'string');
			if (r.timeout >= time()) return false;
		}
	}
	return !io.stat('/var/run/rpcd/snapshot-files/podkop') && !io.stat('/tmp/.uci/podkop')?.size;
}

// Compare the native committed package, the disk-only parse and explicit source
// declarations. An unsupported or partial section is not proof of a deletion.
function verify(raw, disk, live) {
	assert(disk.settings?.['.type'] == 'settings' && io.stringify(disk) === io.stringify(live),
		'Podkop inventories disagree');
	const names = {}, relevant = [...fields, 'connection_type','proxy_config_type','outbound_json'];
	let current;
	edit.scan(raw, tokens => {
		const verb = tokens[0].value, name = tokens[1]?.value, value = tokens[2]?.value;
		if (verb == 'config') {
			assert(name && length(tokens) <= 3);
			if (value) {
				assert(!names[value] && disk[value]?.['.type'] === name);
				names[value] = true;
			}
			current = null;
			if (name == 'section') {
				assert(value && match(value, /^[a-zA-Z0-9_-]+$/));
				current = {};
			}
		} else {
			assert(verb in ['list','option'] && length(tokens) == 3);
			if (current && name in relevant) {
				if (verb == 'list') assert(name in fields && name != 'proxy_string' && current[name] != 'option');
				else assert(!current[name]);
				current[name] = verb;
			}
		}
	});
	for (let name, section in disk) {
		if (section['.type'] != 'section') continue;
		assert(names[name] && !section['.anonymous']);
		if (section.connection_type == 'proxy') {
			if (section.proxy_config_type == 'outbound') assert(section.outbound_json);
			else assert(exists(bind.fields, section.proxy_config_type));
		} else assert(section.connection_type in ['block','exclusion','vpn']);
	}
}

function capture(snap, boot, policy) {
	const data = { version: 1, nodes: {}, owners: {}, opaque: {}, boot };
	for (let name, s in snap.disk.sections) {
		if (s['.type'] != 'section') continue;
		const row = snap.rows[name], counts = {}, owners = {};
		if (s.outbound_json) data.opaque[name] = s.outbound_json;
		for (let field in fields)
			for (let item in bind.list(s[field])) {
				const id = assert(bind.key(item));
				counts[id] = (counts[id] ?? 0) + 1;
			}
		for (let store, pos in row?.resolved.positions) {
			const slot = row.slots[store], id = bind.key(row.links[pos]);
			if (counts[id] != 1 || !slot.subscription_url) continue;
			if (!slot.binding_id) {
				slot.binding_id = subs.protect(snap.stored.state, row, pos, slot, policy, io.randomID() + '-0');
				slot.binding_key = id;
			}
			owners[id] = slot.binding_id;
		}
		data.nodes[name] = counts;
		data.owners[name] = owners;
	}
	return data;
}

function validate(old) {
	// Accept only the empty-array representation of the old Lua maps.
	for (let field in ['nodes','owners','opaque']) {
		if (type(old[field]) == 'array' && !length(old[field])) old[field] = {};
		if (field != 'opaque')
			for (let name, entry in old[field])
				if (type(entry) == 'array' && !length(entry)) old[field][name] = {};
	}
	assert(old?.version === 1 && type(old.boot) == 'string' && type(old.nodes) == 'object' &&
		type(old.owners) == 'object' && type(old.opaque) == 'object', 'Invalid sync inventory');
	for (let name, text in old.opaque) assert(type(text) == 'string');
	for (let name, nodes in old.nodes) {
		assert(match(name, /^[a-zA-Z0-9_-]+$/) && type(nodes) == 'object' && type(old.owners[name]) == 'object');
		for (let node, count in nodes) assert(bind.url(node) && type(count) == 'int' && count > 0);
	}
	for (let name, owners in old.owners) {
		assert(old.nodes[name] && type(owners) == 'object');
		for (let node, id in owners) assert(old.nodes[name][node] === 1 && bind.id(id));
	}
}

function reconcile(state, now, seed) {
	const old = state[key];
	if (old != null) validate(old);
	state[key] = now;
	if (seed || !old || old.boot !== now.boot) return 0;
	const present = {};
	for (let name, text in now.opaque) if (old.opaque[name] !== text) return 0;
	for (let name, counts in now.nodes)
		for (let node, count in counts) {
			if (count > (old.nodes[name]?.[node] ?? 0)) return 0;
			present[node] = true;
		}
	let removed = 0;
	for (let name, claims in old.owners) {
		for (let i, slot in state[name]) {
			if (!slot?.binding_id || present[slot.binding_key] || claims[slot.binding_key] !== slot.binding_id) continue;
			state[name][i] = null;
			removed++;
		}
	}
	return removed;
}

function inspect(seed) {
	assert(settled(), 'Pending LuCI apply');
	const snap = subs.snapshot();
	const live = cursor('/etc/config', '/tmp/.uci', '').get_all('podkop');
	verify(snap.disk.raw, snap.disk.sections, live);
	const boot = trim(fs.readfile('/proc/sys/kernel/random/boot_id', 64));
	assert(match(boot, /^[a-f0-9-]{36}$/));
	const now = capture(snap, boot, subs.policy());
	const removed = reconcile(snap.stored.state, now, seed);
	return { snap, removed };
}

function run(seed) {
	return io.locked('subscriptions', () => io.locked('podkop', () => {
		const result = inspect(seed), snap = result.snap;
		const raw = bind.bytes(snap.stored.state);
		if (raw !== snap.stored.raw)
			io.staged(bind.path, raw, (temp, commit) => {
				assert(settled() && io.read('/etc/config/podkop', bind.cap) === snap.disk.raw, 'Podkop changed');
				commit(snap.stored.raw);
			});
		return result.removed;
	}));
}

function wake(event) {
	return (event.type == 'config.change' && event.data?.config == 'podkop') ||
		(event.type == 'instance.start' && event.data?.service == 'podkop');
}

function listen() {
	const loop = require('uloop');
	loop.init();
	const bus = assert(connect());
	let delay = 2000, seeded = false, timer;
	timer = loop.timer(-1, () => {
		const status = system(['/usr/bin/ucode','/usr/share/ucode/pt/automation.uc', seeded ? 'reconcile' : 'seed'], 30000);
		if (status == 0) { seeded = true; delay = 2000; }
		else { timer.set(delay); delay = min(delay * 2, 60000); }
	});
	const sub = bus.subscriber(event => {
		if (wake(event)) { delay = 2000; timer.set(500); }
	}, () => loop.end());
	assert(sub && sub.subscribe('service') && timer.set(1));
	loop.run();
}

function enable() {
	const current = service.status('sync');
	assert(!current.error, 'Cannot check subscription listener');
	if (!io.stat(link)) assert(service.command('sync','enable').success);
	assert(fs.readlink(link) === '../init.d/pt-subscription-sync', 'Unexpected boot link');
	if (!current.running) assert(service.command('sync','start').success);
	return true;
}

return { inspect, verify, capture, reconcile, wake, run, listen, enable };

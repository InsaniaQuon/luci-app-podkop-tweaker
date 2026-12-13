'use strict';
import { urldecode } from 'luci.http';
const io = require('pt.io'), net = require('pt.net');
const fields = { url: 'proxy_string', urltest: 'urltest_proxy_links', selector: 'selector_proxy_links' };
const path = '/etc/config/podkop-tweaker-subs.json';
const cap = 1048576;

function url(link) {
	return type(link) == 'string' && length(link) <= 16384 && !match(link, /[[:cntrl:]]/) &&
		!!match(link, /^[a-zA-Z0-9]+:\/\/.+/);
}

// The credential + host + port identify a VLESS endpoint across transport changes.
// For other protocols only a label change preserves the key.
function key(link) {
	if (!url(link)) return null;
	const base = split(link, '#')[0];
	const m = match(base, /^vless:\/\/([^@\/?]+)@(\[[^]]+\]|[^:@\/?]+):([0-9]+)([\/?]|$)/);
	return m ? `vless://${m[1]}@${lc(m[2])}:${m[3]}` : base;
}

function label(link) {
	const at = index(link, '#');
	return at < 0 ? '' : urldecode(substr(link, at + 1));
}

function proxy(link) {
	assert(url(link), 'Invalid or oversized proxy link');
	const base = split(link, '#')[0];
	const host = match(base, /@(\[[^]]+\]|[^:@\/?]+):([0-9]+)([\/?]|$)/);
	let server = host?.[1] || 'unknown';
	if (substr(server, 0, 1) == '[') server = substr(server, 1, length(server)-2);
	const name = replace(label(link), /\+/g, ' ') || server;
	assert(length(name) <= 1024 && !match(name, /[[:cntrl:]]/), 'Invalid node label');
	return { name, protocol: uc(split(base, ':')[0]), server, port: host?.[2] ?? '',
		security: match(base, /[?&]security=([^&]+)/)?.[1] || 'none', link };
}

function feed(raw) {
	assert(type(raw) == 'string' && length(raw) && length(raw) <= cap, 'Invalid subscription length');
	if (!match(raw, /(vless|ss|vmess|trojan):\/\//)) {
		let encoded = replace(raw, /[ \t\r\n]/g, '');
		assert(match(encoded, /^[a-zA-Z0-9+\/_-]+={0,2}$/) && length(encoded) % 4 != 1 &&
			(index(encoded, '=') < 0 || length(encoded) % 4 == 0), 'Invalid Base64');
		encoded = replace(replace(encoded, /-/g, '+'), /_/g, '/');
		while (length(encoded) % 4) encoded += '=';
		raw = assert(b64dec(encoded), 'Cannot decode subscription');
		assert(b64enc(raw) === encoded, 'Noncanonical Base64');
	}
	assert(index(raw, '\x00') < 0 && !match(replace(raw, /[\t\r\n]/g, ''), /[[:cntrl:]]/), 'Invalid subscription bytes');
	const rows = [];
	for (let line in split(raw, '\n')) {
		line = trim(line);
		if (!match(line, /^(vless|vmess|ss|trojan):\/\//)) continue;
		assert(length(rows) < 1000, 'Too many proxies');
		push(rows, proxy(line));
	}
	assert(length(rows), 'No proxy links found');
	return rows;
}

function id(value) {
	return type(value) == 'string' && length(value) <= 40 && match(value, /^[0-9a-f]+-[0-9]+$/);
}

function validate(state) {
	assert(type(state) == 'object', 'Invalid subscription state');
	// luci.jsonc encodes an empty Lua table as [] even for known map fields.
	for (let name in ['settings','.wrapper_aliases'])
		if (type(state[name]) == 'array' && !length(state[name])) state[name] = {};
	if (exists(state, 'version')) assert(type(state.version) == 'int' && state.version > 0);
	if (exists(state, 'settings')) {
		const s = state.settings;
		assert(type(s) == 'object');
		if (exists(s, 'auto_update_start')) assert(type(s.auto_update_start) == 'string');
		if (exists(s, 'auto_update_on_restart')) assert(type(s.auto_update_on_restart) == 'bool');
		if (exists(s, 'auto_update_interval'))
			assert(type(s.auto_update_interval) == 'int' && s.auto_update_interval >= 0 && s.auto_update_interval <= 24);
		if (exists(s, 'log_display_count'))
			assert(type(s.log_display_count) == 'int' && s.log_display_count > 0 && s.log_display_count <= 25);
	}
	if (exists(state, '.wrapper_aliases')) {
		assert(type(state['.wrapper_aliases']) == 'object');
		for (let k, v in state['.wrapper_aliases']) assert(match(k, /^[a-zA-Z0-9_-]+:.+$/) && length(k) <= 512 && id(v));
	}
	for (let section, slots in state) {
		if (type(slots) != 'array') continue;
		const seen = {};
		assert(length(slots) <= 1000);
		for (let slot in slots) {
			if (slot === false || slot == null) continue;
			assert(type(slot) == 'object', 'Invalid subscription slot');
			if (exists(slot, 'subscription_url')) assert(slot.subscription_url === '' || net.valid(slot.subscription_url));
			if (exists(slot, 'proxy_name')) assert(type(slot.proxy_name) == 'string' && length(slot.proxy_name) <= 1024);
			if (exists(slot, 'last_updated')) assert(type(slot.last_updated) == 'string');
			if (exists(slot, 'binding_id') || exists(slot, 'binding_key')) {
				assert(id(slot.binding_id) && !seen[slot.binding_id] && url(slot.binding_key), 'Invalid subscription binding');
				seen[slot.binding_id] = true;
			}
		}
	}
	return state;
}

function load() {
	const raw = io.read(path, cap, true);
	return { raw, state: raw == null ? {} : validate(io.decode(raw)) };
}

function bytes(state) {
	state.version ??= 1;
	const raw = io.stringify(validate(state));
	assert(length(raw) <= cap, 'Subscription state too large');
	return raw;
}

function save(snapshot) {
	const raw = bytes(snapshot.state);
	if (snapshot.raw !== raw) io.publish(path, raw, snapshot.raw);
	snapshot.raw = raw;
}

function unique(dict, k, v) {
	if (k != null) dict[k] = exists(dict, k) ? false : v;
}

function resolve(slots, links, history) {
	const names = {}, keysByLink = {}, owners = {}, positions = {};
	for (let i, link in links) {
		unique(names, proxy(link).name, i);
		unique(keysByLink, key(link), i);
	}
	for (let i, slot in slots) {
		if (!slot || !(slot.binding_id || slot.subscription_url)) continue;
		let pos;
		if (slot.binding_id) pos = keysByLink[slot.binding_key];
		else {
			pos = names[slot.proxy_name];
			const prior = history?.[slot.proxy_name];
			if (prior === false || (prior && type(pos) == 'int' && key(links[pos]) !== prior)) continue;
			if (pos == null && prior) pos = keysByLink[prior];
		}
		if (type(pos) == 'int' && keysByLink[key(links[pos])] === pos) unique(owners, pos, i);
	}
	for (let pos, store in owners) if (type(store) == 'int') positions[store] = int(pos);
	return { owners, positions, keysByLink };
}

function list(value) {
	if (value == null || value === '') return [];
	if (type(value) == 'string') return [value];
	assert(type(value) == 'array');
	return value;
}

function inventory(sections, state, backups) {
	const rows = {};
	for (let name, section in sections) {
		const kind = section.proxy_config_type, field = fields[kind];
		if (section['.type'] != 'section' || section.connection_type != 'proxy' || !field) continue;
		assert(match(name, /^[a-zA-Z0-9_-]+$/));
		const links = list(section[field]);
		if (!length(links)) continue;
		assert(length(links) <= 1000);
		rows[name] = { name, kind, field, links, fallback: list(section.urltest_fallback_links) };
	}
	for (let name, slots in state)
		if (!rows[name] && match(name, /^[a-zA-Z0-9_-]+$/) && type(slots) == 'array' &&
			length(filter(slots, slot => !!slot?.subscription_url)))
			rows[name] = { name, kind: 'No active slots', links: [], fallback: [] };
	for (let name, row in rows) {
		const slots = state[name] ?? [];
		assert(type(slots) == 'array' || (type(slots) == 'object' && !length(slots)), 'Invalid subscriptions for section');
		row.slots = type(slots) == 'array' ? slots : [];
		const history = {};
		if (length(filter(row.slots, e => e && !e.binding_id))) {
			for (let copy in backups ?? []) {
				const found = {};
				for (let link in list(copy[name]?.[row.field])) unique(found, proxy(link).name, key(link));
				for (let n, k in found)
					history[n] = exists(history, n) && history[n] !== k ? false : k;
			}
		}
		row.history = history;
		row.resolved = resolve(row.slots, row.links, history);
	}
	return rows;
}

return { key, url, label, proxy, feed, validate, load, bytes, save, resolve, inventory, list, unique, path, cap, fields, id };

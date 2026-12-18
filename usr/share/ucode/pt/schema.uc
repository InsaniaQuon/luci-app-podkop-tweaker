'use strict';
// Also copied into the independent recovery directory. Keep this module pure:
// rewinding a confirmed installation must not load the current application.
function http(url, secure) {
	return type(url) == 'string' && length(url) <= 4096 && !match(url, /[[:cntrl:][:space:]]/) &&
		!!match(url, secure ? /^https:\/\/[^\/]+/ : /^https?:\/\/[^\/]+/);
}

function url(link) {
	return type(link) == 'string' && length(link) <= 16384 && !match(link, /[[:cntrl:]]/) &&
		!!match(link, /^[a-zA-Z0-9]+:\/\/.+/);
}

function id(value) {
	return type(value) == 'string' && length(value) <= 40 && match(value, /^[0-9a-f]+-[0-9]+$/);
}

function subscriptions(state) {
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
			if (exists(slot, 'subscription_url')) assert(slot.subscription_url === '' || http(slot.subscription_url));
			if (exists(slot, 'proxy_name')) assert(type(slot.proxy_name) == 'string' && length(slot.proxy_name) <= 1024);
			if (exists(slot, 'last_updated')) assert(type(slot.last_updated) == 'string');
			if (exists(slot, 'paused')) assert(type(slot.paused) == 'bool', 'Invalid subscription pause flag');
			if (exists(slot, 'binding_id') || exists(slot, 'binding_key')) {
				assert(id(slot.binding_id) && !seen[slot.binding_id] && url(slot.binding_key), 'Invalid subscription binding');
				seen[slot.binding_id] = true;
			}
		}
	}
	return state;
}

function inventory(old) {
	assert(type(old) == 'object', 'Invalid sync inventory');
	// Accept only the empty-array representation of the old Lua maps.
	for (let field in ['nodes','owners','opaque']) {
		if (type(old[field]) == 'array' && !length(old[field])) old[field] = {};
		if (field != 'opaque')
			for (let name, entry in old[field])
				if (type(entry) == 'array' && !length(entry)) old[field][name] = {};
	}
	assert(old.version === 1 && type(old.boot) == 'string' && type(old.nodes) == 'object' &&
		type(old.owners) == 'object' && type(old.opaque) == 'object', 'Invalid sync inventory');
	for (let name, text in old.opaque) assert(type(text) == 'string');
	for (let name, nodes in old.nodes) {
		assert(match(name, /^[a-zA-Z0-9_-]+$/) && type(nodes) == 'object' && type(old.owners[name]) == 'object');
		for (let node, count in nodes) assert(url(node) && type(count) == 'int' && count > 0);
	}
	for (let name, owners in old.owners) {
		assert(old.nodes[name] && type(owners) == 'object');
		for (let node, owner in owners) assert(old.nodes[name][node] === 1 && id(owner));
	}
}

return { http, url, id, subscriptions, inventory };

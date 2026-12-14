'use strict';
const io = require('pt.io'), bind = require('pt.bindings'), out = require('pt.outbound');
const edit = require('pt.edit'), option = 'outbound_wrapper_v1';
const fragment = 'wrapper-fragment', mask = 'wrapper-finalmask', modes = [fragment,mask];

function withPolicy(raw, value) {
	return edit.options(raw,'settings','settings',{ [option]:value });
}

function mode(rule) {
	return rule === 'fragment' ? fragment : mask;
}

function fingerprint(section, key) {
	return key && io.sha256(section + '\x00' + key);
}

// A label/tag is not an identity. Bind each assignment to a unique connection
// in its section, without putting proxy links in a policy-only download.
function identities(sections, state) {
	const ids = {}, seen = {};
	for (let row in out.nodes(sections,state)) {
		const key = row.link ? bind.key(row.link) : sections[row.section].outbound_json;
		const digest = fingerprint(row.section,key);
		if (digest && exists(seen,digest)) {
			ids[seen[digest]] = null;
			ids[row.id] = null;
		} else {
			ids[row.id] = row.eligible && !exists(ids,row.id) ? digest : null;
			if (digest) seen[digest] = row.id;
		}
	}
	return ids;
}

function splitPolicy(raw, sections, state) {
	const p = out.policy(raw);
	out.translate(p,state);
	const ids = sections ? identities(sections,state) : {};
	// A v1 export may carry the subscription bindings but omit Podkop.
	// Require the same binding and unique key in the destination inventory.
	if (!sections) for (let section, slots in state) {
		if (type(slots) != 'array') continue;
		for (let slot in slots) if (slot?.binding_id)
			ids[`${section}!:${slot.binding_id}`] = fingerprint(section,slot.binding_key);
	}
	const items = {
		[fragment]:{ tcp:p.tcp, record:p.record, delay:p.delay, rules:{}, identities:{} },
		[mask]:{ rules:{}, identities:{} }
	};
	for (let id, rule in p.rules) {
		const item = items[mode(rule)];
		item.rules[id] = rule;
		item.identities[id] = ids[id] ?? null;
	}
	return items;
}

function checked(name, item) {
	assert(type(item?.rules) == 'object' && type(item.identities) == 'object' &&
		length(item.rules) === length(item.identities), 'Invalid Wrapper assignments');
	for (let id, rule in item.rules) {
		const digest = item.identities[id];
		assert(exists(item.identities,id) && (digest === null ||
			(type(digest) == 'string' && match(digest,/^[0-9a-f]{64}$/))), 'Invalid Wrapper identity');
		assert(name === fragment ? rule === 'fragment' : type(rule) == 'string' && exists(out.presets,rule),
			'Unexpected Wrapper mode or preset');
	}
	const profile = name === fragment ? item : out.policy(null);
	const p = out.policy(io.stringify({ tcp:profile.tcp, record:profile.record, delay:profile.delay, rules:item.rules }));
	if (name === fragment && length(p.rules)) assert(p.tcp || p.record, 'Missing fragmentation method');
	return p;
}

function prepare(items, selected, raw, sections, state, active, settingsOnly) {
	const p = out.policy(raw), ids = identities(sections,state);
	out.translate(p,state);
	const current = { ...p.rules };
	const live = {}, changes = {}, warnings = {}, assignments = {}, reapply = {};
	if (active) for (let row in out.inventory(active,sections,out.policy(raw),state)) live[row.id] = row;
	let conflicts = 0, enableMask = false;
	const modified = {};
	for (let name in selected) {
		const item = items[name], next = checked(name,item);
		let skipped = 0;
		for (let id, rule in next.rules) {
			assert(!exists(assignments,id), 'Conflicting Wrapper assignments');
			assignments[id] = true;
			const identity = item.identities[id], row = live[id];
			// Old settings-only archives have no connection fingerprint. A
			// verified binding ID can still resolve; a display name cannot.
			const bound = settingsOnly && !identity && index(id,'!:') > 0;
			if (!ids[id] || (!bound && identity !== ids[id]) ||
			    (row && !row.missing && (!row.eligible || (row.mask && !row.preset)))) {
				skipped++;
				continue;
			}
			if ((current[id] && mode(current[id]) !== name) ||
			    (name === mask ? row?.fragment : row?.mask)) conflicts++;
			changes[id] = rule;
			if (!row || row.missing || (name === mask ? row.fragment || row.preset !== rule : row.mask || !row.matches_fragment))
				reapply[name] = true;
			if (name === mask) enableMask = true;
		}
		// A partial match is not permission to clear the rest of the mode.
		if (skipped) warnings[name] = `${skipped} unresolved or conflicting assignment(s) skipped.`;
		else for (let id, rule in current) if (mode(rule) === name) delete p.rules[id];
		if (name === fragment && (!skipped || skipped < length(next.rules))) {
			if (p.tcp !== next.tcp || p.record !== next.record || p.delay !== next.delay) modified[fragment] = true;
			p.tcp = next.tcp;
			p.record = next.record;
			p.delay = next.delay;
		}
	}
	for (let id, rule in changes) p.rules[id] = rule;
	if (enableMask) require('pt.builds').mask();
	for (let id, rule in current) if (p.rules[id] !== rule) modified[mode(rule)] = true;
	for (let id, rule in p.rules) if (current[id] !== rule) modified[mode(rule)] = true;
	const changed = !!length(modified);
	const encoded = changed ? trim(io.stringify(p)) : raw;
	if (changed) out.policy(encoded);
	let ready = false;
	try { ready = require('pt.hook').ready(); } catch (e) {}
	return { encoded, changed, modified, reapply, ready, conflicts, warnings, policy:p };
}

return { option, modes, withPolicy, splitPolicy, prepare };

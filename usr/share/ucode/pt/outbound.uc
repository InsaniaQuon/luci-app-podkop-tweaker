'use strict';
import { urldecode } from 'luci.http';
const io = require('pt.io'), bind = require('pt.bindings'), config = require('pt.config'), edit = require('pt.edit');
const hook = require('pt.hook'), builds = require('pt.builds'), service = require('pt.service');
const option = 'outbound_wrapper_v1';
function xray(lengths) {
	return { tcp: [
		{ type: 'fragment', packets: 'tlshello', lengths, delays: ['0'], max_split: '0' },
		{ type: 'fragment', packets: '1-1', lengths: ['114','1'], delays: ['1'], max_split: '11' }
	] };
}
const presets = {
	'podkop-engine': { tcp: [
		{ type: 'fragment', packets: 'tlshello', length: '11-24', delay: '0' },
		{ type: 'fragment', packets: '1-1', length: '100-200', max_split: '2' }
	] },
	'tlshello-0-len': xray(['0','104','1']),
	'tlshello-6-98': xray(['6','98','1'])
};

function profile(p) {
	assert(type(p.tcp) == 'bool' && type(p.record) == 'bool' && type(p.delay) == 'string' &&
		length(p.delay) <= 12 && match(p.delay, /^[0-9]+m?s$/), 'Invalid Fragment settings');
}

function policy(raw) {
	if (raw == null) return { rules: {}, tcp: false, record: true, delay: '500ms' };
	assert(type(raw) == 'string' && length(raw) <= 65536, 'Invalid wrapper settings');
	const p = io.decode(raw);
	profile(p);
	for (let name in ['rules','binding_aliases'])
		if (type(p[name]) == 'array' && !length(p[name])) p[name] = {};
	assert(type(p.rules) == 'object' && (p.binding_aliases == null || type(p.binding_aliases) == 'object'));
	const prior = p.mask_preset ?? 'podkop-engine';
	assert(exists(presets, prior), 'Unknown FinalMask preset');
	for (let id, rule in p.rules) {
		assert(match(id, /^[a-zA-Z0-9_-]+!?:.+$/) && length(id) <= 512, 'Invalid outbound identity');
		if (rule == 'mask') p.rules[id] = prior;
		else assert(rule === 'fragment' || exists(presets, rule), 'Invalid saved selection');
	}
	delete p.mask_preset;
	return p;
}

function translate(p, state, sections) {
	const former = {};
	for (let id in p.rules) {
		const name = split(id, /!?:/)[0];
		if (sections && !exists(sections, name)) delete p.rules[id];
	}
	for (let key, binding in state['.wrapper_aliases']) {
		const pos = index(key, ':'), section = substr(key, 0, pos);
		const id = `${section}!:${binding}`;
		former[id] = substr(key, pos+1);
		p.binding_aliases ??= {};
		if (p.binding_aliases[key] === binding) continue;
		if (p.rules[key]) {
			assert(!p.rules[id], 'Conflicting legacy and bound assignments');
			p.rules[id] = p.rules[key];
			delete p.rules[key];
		}
		p.binding_aliases[key] = binding;
	}
	return former;
}

function matches(o, link) {
	const m = match(link, /^(vless|trojan):\/\/([^@]+)@(\[[^]]+\]|[^:\/?#]+):([0-9]+)([\/?#]|$)/);
	if (!m || m[1] !== o.type || int(m[4], 10) !== o.server_port) return false;
	const host = substr(m[3], 0, 1) == '[' ? substr(m[3], 1, length(m[3])-2) : m[3];
	return host === o.server && urldecode(m[2]) === (o.type == 'vless' ? o.uuid : o.password);
}

// Resolve the same section/binding identities before and after generation.
function nodes(sections, state) {
	const rows = [];
	function add(section, tag, link, single, binding, ambiguous) {
		const name = link ? bind.label(link) : '';
		const named = length(name) && length(name) <= 256 && !match(name, /[[:cntrl:]]/);
		const id = binding ? `${section}!:${binding}` : section + ':' + (named ? name : single ? '@section' : tag);
		push(rows, { id, section, tag, name:named ? name : tag, link, eligible:!!(!ambiguous && (named || single || binding)) });
	}
	const inventory = bind.inventory(sections, state);
	for (let section, s in sections) {
		if (s['.type'] != 'section' || s.connection_type != 'proxy') continue;
		if (s.proxy_config_type == 'outbound') { add(section, section + '-out', null, true); continue; }
		const row = inventory[section], single = s.proxy_config_type == 'url';
		for (let i, link in row?.links) {
			const owner = row.resolved.owners[i];
			const binding = type(owner) == 'int' ? row.slots[owner].binding_id : null;
			add(section, section + (single ? '' : '-' + (i+1)) + '-out', link, single, binding,
				owner === false || row.resolved.keysByLink[bind.key(link)] === false);
		}
		if (s.proxy_config_type == 'urltest')
			for (let i, link in bind.list(s.urltest_fallback_links)) add(section, `${section}-fallback-${i+1}-out`, link, false);
	}
	return rows;
}

function inventory(data, sections, p, state) {
	assert(type(data?.outbounds) == 'array', 'Invalid generated outbounds');
	const former = translate(p, state, sections);
	const byTag = {}, rows = [], counts = {};
	for (let o in data.outbounds) {
		assert(type(o) == 'object');
		if (type(o.tag) != 'string') continue;
		assert(!exists(byTag, o.tag), 'Duplicate outbound tag');
		byTag[o.tag] = o;
	}
	for (let r in nodes(sections,state)) {
		const o = byTag[r.tag];
		if (!o) continue;
		const tls = o.tls ?? {};
		r.eligible = r.eligible && tls.enabled === true && !o.detour && (!r.link || matches(o,r.link));
		delete r.link;
		r.mask = exists(o,'finalmask');
		r.fragment = tls.fragment === true || tls.record_fragment === true;
		r.matches_fragment = r.fragment && (tls.fragment === true) == p.tcp &&
			(tls.record_fragment === true) == p.record && (!p.tcp || tls.fragment_fallback_delay === p.delay);
		if (r.mask) for (let k, preset in presets) if (edit.equal(o.finalmask, preset, true)) r.preset = k;
		r.exact = !!r.preset && p.rules[r.id] === r.preset;
		counts[r.id] = (counts[r.id] ?? 0) + 1;
		push(rows,r);
	}
	for (let id in p.rules) {
		if (counts[id]) continue;
		const section = split(id, /!?:/)[0];
		push(rows, { id, section, name: former[id] || substr(id, index(id, ':') + 1), tag: '', eligible: false, missing: true });
	}
	for (let r in rows) {
		if (counts[r.id] !== 1) r.eligible = false;
		const rule = p.rules[r.id];
		if (rule == 'fragment') r.wanted = rule;
		else if (rule) { r.wanted = 'mask'; r.saved_preset = rule; }
	}
	function cmp(a, b) { return a === b ? 0 : a < b ? -1 : 1; }
	sort(rows, (a, b) => cmp(a.section, b.section) || cmp(a.tag, b.tag));
	return rows;
}

function summary(rows, p, mode, ready) {
	const selected = length(filter(values(p.rules), r => (r === 'fragment') == (mode == 'fragment')));
	let applied = 0, temporary = 0, conflict = false;
	for (let r in rows) {
		const present = mode == 'fragment' ? r.fragment : r.mask;
		if (r.wanted === mode) {
			if (r.eligible && (mode == 'mask' ? r.exact && !r.fragment : r.matches_fragment && !r.mask)) applied++;
		} else if (present) temporary++;
		if (present && ((r.mask && r.fragment) || (mode == 'mask' && !r.preset))) conflict = true;
	}
	const state = conflict || applied != selected || (selected && !ready) ? 'ERROR' :
		selected ? 'ON' : temporary ? 'Temporary' : 'OFF';
	return { state, selected, applied, temporary };
}

function snapshot(candidate) {
	const settings = config.disk('podkop-tweaker'), p = policy(settings.sections.settings?.[option]);
	const podkop = config.disk('podkop'), sing = config.disk('sing-box');
	const path = config.checkedPath(podkop.sections, sing.sections);
	if (candidate) assert(index(candidate, path + '.pt-outbound.') == 0 &&
		match(substr(candidate, length(path)), /^\.pt-outbound\.[a-zA-Z0-9]{6}$/), 'Invalid generator path');
	const raw = io.read(candidate ?? path, config.JSON_MAX), data = io.decode(raw);
	const stored = bind.load();
	const rows = inventory(data, podkop.sections, p, stored.state);
	const revision = io.sha256(join(':', map([settings.raw,podkop.raw,sing.raw,raw,stored.raw ?? ''], io.sha256)));
	return { p, settings, rows, data, raw, revision };
}

function view() {
	const cur = snapshot(), rows = cur.rows, p = cur.p, ready = hook.ready();
	return { ready, revision: cur.revision, rows, count: length(rows), per_node: true, mask_presets: presets,
		tcp: p.tcp, record: p.record, delay: p.delay, fragment: summary(rows, p, 'fragment', ready),
		mask: summary(rows, p, 'mask', ready) };
}

function select(req, p, rows) {
	const indexed = {};
	for (let r in rows) indexed[r.id] = r;
	if (req.mode === 'mask') {
		assert(type(req.changes) == 'object' && length(req.changes) && !exists(req,'ids'));
		let enable = false;
		for (let id, choice in req.changes) {
			const r = assert(indexed[id], 'Unknown outbound');
			if (choice === 'off') {
				assert(r.wanted == 'mask', 'No assignment to remove');
				delete p.rules[id];
			} else {
				assert(type(choice) == 'string' && exists(presets, choice) && r.eligible && (!r.mask || r.preset),
					'Invalid selection or custom mask');
				assert((r.wanted != 'fragment' && !r.fragment) || req.replace === true, 'Explicit mode replacement required');
				p.rules[id] = choice;
				enable = true;
			}
		}
		return enable;
	}
	assert(req.mode === 'fragment' && type(req.ids) == 'array');
	profile(req);
	assert(!length(req.ids) || req.tcp || req.record, 'Choose a fragmentation method');
	const chosen = {};
	for (let id in req.ids) {
		const r = indexed[id];
		assert(type(id) == 'string' && !chosen[id] && r && (r.eligible || r.wanted == 'fragment') &&
			(!r.mask || r.preset), 'Unavailable outbound or custom mask');
		assert((!r.mask && r.wanted != 'mask') || req.replace === true, 'Explicit mode replacement required');
		chosen[id] = true;
	}
	p.tcp = req.tcp;
	p.record = req.record;
	p.delay = req.delay;
	for (let id, rule in p.rules) if (rule == 'fragment' && !chosen[id]) delete p.rules[id];
	for (let id in chosen) p.rules[id] = 'fragment';
	return false;
}

function apply(params) {
	assert(type(params.selection) == 'string' && length(params.selection) <= 65536);
	const req = io.decode(params.selection);
	return io.locked('podkop', () => {
		io.locked('tweaker', () => {
			const cur = snapshot();
			assert(hook.ready() && cur.revision === req.revision, 'Wrapper or inventory changed; reopen settings');
			if (select(req, cur.p, cur.rows)) builds.mask();
			const encoded = trim(io.stringify(cur.p));
			assert(length(encoded) <= 65536);
			const path = '/etc/config/podkop-tweaker', prior = cur.settings.raw;
			const raw = edit.options(prior, 'settings', 'settings', { [option]: encoded });
			config.settled('podkop-tweaker');
			io.publish(path, raw, prior, io.stat(path).mode);
			assert(config.disk('podkop-tweaker').sections.settings[option] === encoded, 'Cannot verify selection');
		});
		return { ...service.restart('podkop'), settings_saved: true, applied: true };
	});
}

function transform(data, rows, p) {
	const rules = {};
	for (let r in rows) {
		if (!r.wanted || !r.eligible || (r.wanted == 'fragment' ? r.mask : r.fragment || (r.mask && !r.exact))) continue;
		rules[r.tag] = p.rules[r.id];
	}
	for (let o in data.outbounds) {
		const rule = rules[o.tag];
		if (!rule) continue;
		if (rule == 'fragment') {
			o.tls.fragment = p.tcp;
			o.tls.record_fragment = p.record;
			if (p.tcp) o.tls.fragment_fallback_delay = p.delay;
			else delete o.tls.fragment_fallback_delay;
		} else o.finalmask = presets[rule];
	}
	return length(rules);
}

function generate(path) {
	const cur = snapshot(path);
	if (!transform(cur.data, cur.rows, cur.p)) return;
	const data = sprintf('%.J\n', cur.data);
	assert(length(data) <= config.JSON_MAX, 'Generated config too large');
	io.publish(path, data, cur.raw);
}

return { view, apply, generate, policy, nodes, translate, inventory, summary, select, transform, presets };

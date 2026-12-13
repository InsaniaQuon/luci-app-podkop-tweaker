'use strict';
const out = require('pt.outbound'), bind = require('pt.bindings'), io = require('pt.io');
const edit = require('pt.edit'), config = require('pt.config'), build = require('pt.builds');
function fails(fn) {
	let caught = false;
	try { fn(); } catch (e) { caught = true; }
	assert(caught);
}
assert(build.compare('1.14.7-pdk-r31','v1.14.6-r42') > 0);
assert(build.inspect('sing-box version 1.14.7-pdk-r31\nTags: podkop_slim,podkop_full').flavor === 'full');
const a = 'vless://a@one.test:443#renamed', b = 'vless://b@two.test:443#second';
const sections = { main: { '.type': 'section', connection_type: 'proxy', proxy_config_type: 'selector',
	selector_proxy_links: [b, a] } };
const state = { main: [{ binding_key: bind.key(a), binding_id: 'fa-0' }], '.wrapper_aliases': { 'main:old': 'fa-0' } };
const p = out.policy(io.stringify({ rules: { 'main:old':'mask', 'main:second':'fragment' },
	mask_preset:'tlshello-6-98', tcp: false, record: true, delay:'500ms' }));
const data = { route: { rules: [], empty: {}, extra: null }, outbounds: [
	{ tag:'main-1-out', type:'vless', server:'two.test', server_port:443, uuid:'b', tls: { enabled:true } },
	{ tag:'main-2-out', type:'vless', server:'one.test', server_port:443, uuid:'a', tls: { enabled:true } }
] };
let rows = out.inventory(data, sections, p, state);
assert(rows[1].id == 'main!:fa-0' && rows[1].eligible && rows[1].saved_preset === 'tlshello-6-98');
assert(out.transform(data, rows, p) == 2);
const transformed = io.decode(sprintf('%.J', data));
assert(type(transformed.route.rules) == 'array' && type(transformed.route.empty) == 'object' &&
	exists(transformed.route, 'extra') && transformed.route.extra == null);
assert(transformed.outbounds[0].tls.record_fragment && !transformed.outbounds[0].finalmask);
assert(transformed.outbounds[1].finalmask.tcp[0].packets == 'tlshello' &&
	transformed.outbounds[1].finalmask.tcp[1].packets == '1-1');
rows = out.inventory(data, sections, p, state);
assert(out.summary(rows, p, 'mask', true).state == 'ON' && out.summary(rows, p, 'fragment', true).state == 'ON');
const req = { mode: 'mask', changes: { 'main:second': 'podkop-engine' } };
fails(() => out.select(req, p, rows));
assert(out.select({ ...req, replace: true }, p, rows));
assert(p.rules['main!:fa-0'] === 'tlshello-6-98');
data.outbounds[0].finalmask = { tcp: [{ type:'custom' }] };
rows = out.inventory(data, sections, p, state);
fails(() => out.select({ ...req, replace: true }, p, rows));
out.transform(data, rows, p);
assert(data.outbounds[0].finalmask.tcp[0].type === 'custom');
data.outbounds[1].uuid = 'another';
assert(!out.inventory(data, sections, p, state)[1].eligible);
const initial = "config settings 'settings'\n option flag '1' # keep\nconfig other 'other'\n list n 'x'\n";
const first = edit.options(initial, 'settings', 'settings', { policy: io.stringify(p) });
assert(index(first, "option flag '1' # keep") > 0);
const second = edit.options(first, 'settings', 'settings', { policy: "a'b" });
assert(config.parse(second).settings.policy === "a'b");
fails(() => require('pt.hook').candidate('unsupported'));
print('PASS: binding translation, per-node modes, custom mask conflicts, lossless UCI, r30 mask order\n');

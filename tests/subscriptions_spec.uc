'use strict';
const bind = require('pt.bindings'), subs = require('pt.subscriptions'), edit = require('pt.edit');
const config = require('pt.config'), journal = require('pt.journal'), io = require('pt.io');
const a = 'vless://a@ONE.test:443?security=tls#old';
const b = 'vless://b@[2001:db8::1]:444#blue';
const next = 'vless://a@one.test:443?security=reality#new';
const second = b + '2';
const feed = 'https://feed.example.test/1';
const encoded = replace(b64enc(next + '\n' + second + '\n'), /=+$/, '');
const parsed = bind.feed(encoded);
assert(length(parsed) == 2 && parsed[0].name == 'new' && parsed[1].server == '2001:db8::1');
assert(bind.key(a) === bind.key(next) && bind.key(a) !== bind.key(b));
assert(bind.key('ss://id@host:1?a#name') !== bind.key('ss://id@host:1?b#name'));
const raw = `# header\nconfig section 'main'\n option connection_type 'proxy'\n option proxy_config_type 'selector'\n` +
	` option note 'a\n list selector_proxy_links bad\nb'\n list selector_proxy_links '${b}' # keep\n list selector_proxy_links '${a}'\n`;
const initial = { main: [
	{ binding_id: 'fa-1', binding_key: bind.key(a), subscription_url: feed, proxy_name: 'old', extension: true },
	null, { binding_id: 'fa-2', binding_key: bind.key(b), subscription_url: feed, proxy_name: 'blue' }
], version: 1, settings: { log_display_count: 7 }, extra: { ok: true } };
function snap() {
	const state = bind.validate(io.decode(bind.bytes(initial)));
	return { stored: { state }, rows: bind.inventory(config.parse(raw), state) };
}
function result() {
	return { operation_id: io.randomID(), mode: 'manual', timestamp: journal.stamp(),
		outcomes: [], updated: 0, unchanged: 0, skipped: 0, failed: 0 };
}
const live = snap();
assert(live.rows.main.resolved.owners[0] === 2 && live.rows.main.resolved.owners[1] === 0);
assert(bind.resolve(initial.main, [a,next]).positions[0] == null);
const jobs = subs.plan(live.rows);
let calls = 0;
subs.download(jobs, url => { calls++; assert(url == feed); return { proxies: parsed }; });
assert(calls == 1 && length(jobs) == 2);
const res = result();
const changes = subs.reconcile(live, jobs, res, { rules: {} });
assert(res.updated == 2 && length(changes) == 2);
assert(edit.batch(raw, changes) === replace(replace(raw, a, next), b, second));
assert(live.stored.state.main[0].binding_id == 'fa-1' && live.stored.state.main[0].extension);
assert(live.stored.state.main[1] === null && live.stored.state.main[2].binding_id == 'fa-2');
const other = snap(), skip = result();
other.rows.main.links[1] = next;
other.rows.main.slots[2].subscription_url = 'https://changed.example.test';
assert(!length(subs.reconcile(other, jobs, skip, { rules: {} })) && skip.skipped == 2);
const ambiguous = subs.plan(snap().rows), errors = result();
subs.download(ambiguous, () => ({ proxies: [parsed[0], parsed[0]] }));
assert(!length(subs.reconcile(snap(), ambiguous, errors, { rules: {} })) && errors.failed == 2);
const past = '00:00 01.01.2026|auto|updated=0|unchanged=0|failed=0|state=pending\n  pending\n';
let log = past;
for (let i = 0; i < 30; i++) log = journal.merge(log, `event${i}\n  detail\n`);
assert(length(journal.blocks(log)) == 26 && index(log, past) == 0);
assert(index(journal.merge(log, 'complete\n', past), past) < 0);
io.exclusive('/etc/config/podkop', raw);
io.exclusive('/etc/config/podkop-tweaker', "config settings 'settings'\n");
io.exclusive(bind.path, bind.bytes(initial));
const args = { section: 'main', index: '0', previous_link: a, previous_binding: 'fa-1',
	previous_url: feed, previous_name: 'old', subscription_url: feed, link: a };
const saved = subs.run('manual', args);
assert(saved.success && saved.unchanged && saved.outcomes[0].slot == 1 && saved.journal.finalized);
assert(!io.stat('/etc/config/podkop.sub-backup') && io.read('/etc/config/podkop', 1024) === raw);
assert(require('pt.api').subscription_detach.run(args).success);
assert(bind.load().state.main[0] === null && bind.load().state.main[2].binding_id == 'fa-2');
const stale = subs.run('manual', args);
assert(!stale.success && stale.skipped == 1 && !stale.applied);
const r = result();
let attempts = 0;
journal.finish(r, () => {
	attempts++;
	assert(index(journal.read(), `id=${r.operation_id}|state=pending`) >= 0);
	return { error: 'Lost result', unknown: true };
});
assert(attempts == 1 && r.journal.finalized && r.unknown && r.service == 'unknown');
assert(index(journal.read(), `id=${r.operation_id}|state=finished`) >= 0);
print('PASS: shared feed, reorder, ambiguity, lost ownership, exact UCI spans, journal rotation\n');

'use strict';
const io = require('pt.io'), bind = require('pt.bindings'), subs = require('pt.subscriptions');
const api = require('pt.api'), ops = require('pt.operations'), journal = require('pt.journal');
const net = require('pt.net'), reject = loadfile('tests/checks.uc')().reject;
const path = '/etc/config/podkop', feed = 'https://feed.test/shared';
const a = 'vless://a@one.test:443#blue', b = 'vless://b@two.test:443#red';
const raw = `config section 'main'\n option connection_type 'proxy'\n option proxy_config_type 'selector'\n` +
	` list selector_proxy_links '${b}'\n list selector_proxy_links '${a}'\n`;
const initial = {
	main: [
		{binding_id:'ab-0', binding_key:bind.key(a), proxy_name:'blue', subscription_url:feed, last_updated:'old', extra:42},
		null, {binding_id:'cd-2', binding_key:bind.key(b), proxy_name:'red', subscription_url:feed}
	], settings:{log_display_count:7}, custom:{keep:true}
};
const blue = {section:'main',index:'0',previous_link:a,previous_binding:'ab-0',previous_name:'blue',previous_url:feed};
const red = {section:'main',index:'1',previous_link:b,previous_binding:'cd-2',previous_name:'red',previous_url:feed};
const set = (p, value) => api.subscription_pause.run({...p, paused:value});
const read = () => api.subscription_state.run().sections[0].slots;
let calls = 0, restarts = 0;
require('pt.service').restart = () => { restarts++; return {success:true}; };
net.fetch = url => { calls++; assert(url === feed); return {data:b}; };
io.exclusive(path,raw);
io.exclusive('/etc/config/podkop-tweaker',"config settings 'settings'\n");
io.exclusive(bind.path,bind.bytes(initial));
assert(api.subscription_pause.post && read()[1].subscription.paused === false);
for (let invalid in [null,true,1,'yes','2']) reject(() => set(blue,invalid));
for (let invalid in [{previous_binding:'cd-2'},{previous_link:b},{previous_link:a+'2'},
	{previous_name:'red'},{previous_url:feed+'2'},{unresolved:'1'}]) reject(() => set({...blue,...invalid},'1'));
assert(bind.load().raw === bind.bytes(initial));
assert(set(blue,'1').paused && set(blue,'1').paused);
assert(read()[1].subscription.paused && !read()[0].subscription.paused);
assert(!journal.read() && !calls && !restarts);
const stored = bind.load().state;
assert(stored.main[1] === null && stored.custom.keep && stored.main[0].last_updated === 'old');
assert(stored.main[0].extra === 42 && stored.main[0].paused && !stored.main[2].paused);
assert(api.settings_save.run({log_only:'1',log_display_count:'5'}).success && read()[1].subscription.paused);

// A stale tab cannot refresh or replace the paused owner. Both automatic
// triggers and Update All share the same planner, even for one shared URL.
for (let action in [{action:'update'},{subscription_url:feed,link:a+'2'}]) {
	const one = ops.subscription_attach.run({...blue,...action});
	assert(!one.success && !one.applied && one.paused === 1 && !one.failed && !one.skipped);
}
assert(!journal.read() && !calls);
for (let mode in ['manual','auto']) {
	const result = mode === 'manual' ? ops.update_all_subs.run() : subs.run(mode);
	assert(result.success && result.unchanged === 1 && result.paused === 1 && !result.skipped && !result.failed);
	assert(length(result.outcomes) === 1 && result.outcomes[0].slot === 0);
	assert(index(journal.read(),'blue') < 0 && bind.load().state.main[0].last_updated === 'old');
}
assert(calls === 2 && !restarts && set(red,'1').paused);
const log = journal.read(), before = bind.load().raw;
for (let mode in ['manual','auto']) {
	const none = subs.run(mode);
	assert(none.success && none.paused === 2 && !none.applied && !length(none.outcomes));
}
assert(journal.read() === log && calls === 2 && bind.load().raw === before);

// A pause while downloading wins over a successor and over an error.
for (let reply in [{data:a+'2'},{error:'Synthetic failure'}]) {
	assert(set(blue,'0').paused === false && !read()[1].subscription.paused);
	net.fetch = () => { calls++; assert(set(blue,'1').paused); return reply; };
	const raced = subs.run('auto');
	assert(raced.success && raced.paused === 2 && !raced.applied && !raced.failed && !raced.skipped);
	assert(!length(raced.outcomes) && journal.read() === log);
}
assert(calls === 4 && !restarts && !io.stat(path+'.sub-backup') && io.read(path,4096) === raw);
assert(set(blue,'0').success && calls === 4);
net.fetch = () => { calls++; return {data:a}; };
assert(ops.subscription_attach.run({...blue,action:'update'}).success && calls === 5 && !restarts);

// A saved record with no live owner needs its own exact identity.
const gone = { ...blue, unresolved:'1', previous_link:'' };
io.publish(path,replace(raw,` list selector_proxy_links '${a}'\n`,''),raw);
reject(() => set(blue,'1'));
reject(() => set({...gone,index:'2'},'1'));
assert(set(gone,'1').paused && api.subscription_state.run().sections[0].unresolved[0].paused);
assert(subs.run('auto').paused === 2 && calls === 5);
assert(api.subscription_detach.run(gone).success && bind.load().state.main[0] === null);
assert(read()[0].subscription.paused && !restarts);
print('PASS: manual pause, shared feeds, reorder, stale requests, all paused, in-flight refresh and unresolved records\n');

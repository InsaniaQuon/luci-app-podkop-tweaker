'use strict';
const io = require('pt.io'), bind = require('pt.bindings'), api = require('pt.api');
const ops = require('pt.operations'), subs = require('pt.subscriptions'), journal = require('pt.journal');
const secure = 'https://feed.test/private', other = 'https://other.test/feed', plain = 'http://feed.test/nodes';
const a = 'vless://a@one.test:443#blue', b = 'vless://b@two.test:443#red';
const links = a + '-new\n' + b + '-new';
const hops = {
	[secure]: ['https://cdn.test/next', 'http://plain.test/private'],
	[other]: ['https://cdn.test/nodes'],
	[plain]: ['http://legacy.test/first', 'https://cdn.test/nodes']
};
let requests = 0, restarts = 0;
// Exercise the real curl argument builder. Model redirects only at the process boundary.
io.exec = args => {
	assert(args[0] === '/usr/bin/curl' && args[1] === '--disable' && '-sfL' in args);
	const url = args[length(args)-1], policy = url === plain ? '=http,https' : '=https';
	assert(args[index(args,'--proto')+1] === policy && args[index(args,'--proto-redir')+1] === policy);
	requests++;
	for (let hop in hops[url])
		if (index(hop,'http://') === 0 && policy === '=https')
			return { code:1, details:'Refused '+url+' -> '+hop };
	return { success:true, output:links };
};
require('pt.service').restart = () => { restarts++; return { success:true }; };
for (let url in [secure,other,plain]) {
	const reply = api.subscription_fetch.run({url});
	assert(reply.http_warning === (url === plain) && reply.success === (url !== secure));
	if (url === secure) assert(reply.code === 1 && !reply.proxies && index(io.stringify(reply),'private') < 0);
	else assert(length(reply.proxies) === 2);
}
const path = '/etc/config/podkop';
const config = `config section 'main'\n option connection_type 'proxy'\n option proxy_config_type 'selector'\n` +
	` list selector_proxy_links '${a}'\n list selector_proxy_links '${b}'\n`;
const slot = { subscription_url:secure, proxy_name:'blue', binding_id:'fa-0', binding_key:bind.key(a) };
const state = bind.bytes({main:[slot,{subscription_url:other,proxy_name:'red',binding_id:'fa-1',binding_key:bind.key(b)}]});
io.exclusive(path,config);
io.exclusive('/etc/config/podkop-tweaker',"config settings 'settings'\n");
io.exclusive(bind.path,state);
const single = ops.subscription_attach.run({action:'update',section:'main',previous_url:secure,
	previous_link:a,previous_name:'blue',previous_binding:'fa-0'});
assert(single.failed === 1 && !single.applied && !restarts && requests === 4);
assert(io.read(path,4096) === config && bind.load().raw === state);
for (let mode in ['manual','auto']) {
	const result = mode === 'manual' ? ops.update_all_subs.run() : subs.run('auto');
	assert(result.failed === 1 && result.updated === 1 && result.outcome === 'partial' && result.journal.finalized);
	assert(result.outcomes[0].status === 'failed' && index(result.outcomes[0].error,'download failed') >= 0);
	assert(io.stringify(bind.load().state.main[0]) === io.stringify(slot));
	assert(io.read(path,4096) === replace(config,b,b+'-new'));
	assert(index(io.stringify(result),'://') < 0 && index(journal.read(),'://') < 0);
	if (mode === 'manual') {
		io.publish(path,config,io.read(path,4096));
		io.publish(bind.path,state,bind.load().raw);
	}
}
assert(requests === 8 && restarts === 2);
print('PASS: HTTPS-only feed redirects, HTTP warning, isolated failures and preserved bindings on manual/auto refresh\n');

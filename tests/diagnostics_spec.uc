'use strict';
const net = require('pt.net'), diag = require('pt.diagnostics'), io = require('pt.io');
const service = require('pt.service'), check = loadfile('tests/checks.uc')();
const data = { inbounds: [
	{ type: 'direct', users: [{ port: 12 }] },
	{ type: 'mixed', listen: '127.0.0.1', users: [], listen_port: 9000 }
], dns: { servers: [{ server: 'not-an-outbound.example' }] },
outbounds: [{ type: 'selector', outbounds: ['one', 'two'] },
	{ server: 'Real.Example', tls: { server: 'not-a-server.example' } },
	{ server: 'real.example' }, { server: '192.0.2.1' }, { server: '2001:db8::1' }] };
assert(net.mixed(data).url == 'http://127.0.0.1:9000');
assert(length(diag.targets(data)) == 1 && diag.targets(data)[0] == 'real.example');
assert(!diag.domain('a..example') && !diag.domain('-option.example'));
io.exclusive('/etc/config/podkop', "config settings 'settings'\n option dns_type 'udp'\n option dns_server '127.0.0.53'\n" +
	" option config_path '/tmp/custom.json'\n option download_lists_via_proxy '1'\n");
io.exclusive('/etc/config/sing-box', "config sing-box 'main'\n option conffile '/tmp/custom.json'\n");
io.exclusive('/tmp/custom.json', io.stringify(data));
const ctx = diag.context();
assert(net.route() === 'http://127.0.0.1:9000' && ctx.targets[0] == 'real.example' && length(ctx.paths) == 2);
const answer = { success: true, code: 0, output: ';; status: NOERROR,\nreal.example.  42\tIN A 192.0.2.5\n;; Query time: 23 msec' };
assert(diag.outcome(ctx.paths[0], answer).dns.answers[0].ttl == 42);
assert(diag.outcome(ctx.paths[0], { code: 0, success:true, output:'status: NXDOMAIN' }).status == 'dns_fail');
assert(diag.outcome(ctx.paths[0], { unknown:true, details:'status: NOERROR' }).status == 'unknown');
assert(diag.outcome(ctx.paths[0], { code:124 }).status == 'timeout');
assert(diag.round({ domain:'openwrt.org', round:'1', order:'AB', context_id:'other' }).error_code == 'context_changed');
data.inbounds[1].users = [{ username: 'auth' }];
let denied = false;
try { net.mixed(data); } catch (e) { denied = true; }
assert(denied);
let calls = 0;
io.exec = (args,timeout,cap) => {
	assert(args[0] === 'dig' && timeout === 4 && cap === 8192);
	assert(args[2] === (calls ? '@127.0.0.53' : '@127.0.0.1') && args[5] === 'node.test');
	calls++;
	return calls === 1 ? {unknown:true,details:check.bytes(1024)} : answer;
};
const params = {domain:'node.test',round:'2',order:'BA',context_id:ctx.context_id};
check.reject(() => diag.round({...params,round:'21'}));
check.reject(() => diag.round({...params,domain:'bad..test'}));
const results = diag.round(params).results;
assert(calls === 2 && results[0].order_position === 1 && results[1].order_position === 2);
assert(results[0].status === 'unknown' && results[0].raw_truncated && length(results[0].raw) === 512);
assert(results[1].status === 'ok' && results[1].dns.query_time_ms === 23);
io.publish('/tmp/custom.json',io.stringify({...data,outbounds:[]}),io.read('/tmp/custom.json',4096));
assert(diag.round(params).error_code === 'context_changed' && calls === 2);
data.inbounds[1].users = [];
io.publish('/tmp/custom.json',io.stringify(data),io.read('/tmp/custom.json',4096));
service.status = () => ({error:'no status'});
assert(diag.proxy().error === 'Cannot query sing-box status');
service.status = () => ({running:false});
assert(diag.proxy().error === 'sing-box is not running');
let response = 'synthetic-1\n';
io.exec = (args,timeout,cap) => {
	calls++;
	assert(args[0] == '/usr/bin/curl' && timeout === 12 && args[index(args,'--proto-redir')+1] === '=https');
	assert(args[index(args,'--')+1] === (cap === 256 ? 'https://bash.ws/id' : 'https://bash.ws/dnsleak/test/synthetic-1?json'));
	return {success:true,output:response};
};
check.reject(() => diag.observation('invalid/identifier'));
assert(calls === 2);
const start = diag.observation(null);
assert(length(start.hosts) === 6 && start.hosts[5] === '6.synthetic-1.bash.ws');
response = io.stringify([{type:'ip',ip:'192.0.2.1'},{type:'dns',ip:'not-an-ip'},{type:'conclusion',text:'ignored'}]);
const empty = diag.observation(start.id);
assert(!empty.complete && !length(empty.resolvers) && empty.control_request_scope === 'router' && length(empty.control_request_ips) === 1);
const row = {type:'dns',ip:'2001:db8::1',asn:'test\nvalue',country_name:check.bytes(300)};
response = io.stringify([row,row]);
const seen = diag.observation(start.id);
assert(seen.complete && length(seen.resolvers) === 1 && seen.resolvers[0].asn === 'test value' && length(seen.resolvers[0].country) === 200);
response = 'invalid';
check.reject(() => diag.observation(start.id));

// Exercise the registered operations, including their HTTP job results. Stub
// only service state and the command boundary; no external provider is used.
const http = loadfile('tests/http.uc')(), run = name => http.job(name,'diagnostics');
io.exclusive('/etc/config/stubby',"config stubby 'global'\n list listen_address '127.0.0.53@5453'\n" +
	"config resolver 'one'\n option address '192.0.2.1'\n option tls_auth_name 'dot.test'\n option tls_port '8853'\n" +
	"config resolver 'two'\n option address '2001:db8::2'\n");
service.status = key => { assert(key in ['stubby','singbox']); return {running:true}; };
const chain = http.get('stubby_chain_info').data;
assert(chain.stubby_running && chain.stubby_listen === '127.0.0.53@5453' && chain.podkop_dns === '127.0.0.53');
assert(chain.resolvers[0].tls_port === '8853' && chain.resolvers[1].tls_port === '853');
const probes = [], replies = [answer,{success:true,code:0,output:'status: SERVFAIL'},
	{code:124,details:'timed out'},{unknown:true,details:'interrupted'}];
io.exec = (args,seconds,cap) => {
	assert(args[0] === 'dig' && seconds === 4 && cap === 8192);
	assert(args[5] === 'google.com' && args[6] === 'A' && '+tries=1' in args);
	push(probes,join(' ',slice(args,2,5)));
	return shift(replies);
};
const dns = run('diag_dns').results;
assert(join(',',probes) === '@192.0.2.1 -p 53,@2001:db8::2 -p 53,@127.0.0.53 -p 5453,@127.0.0.1 -p 53');
assert(join(',',map(dns,r => r.source)) === 'dot.test,2001:db8::2,Via Stubby,Via dnsmasq');
assert(join(',',map(dns,r => r.outcome)) === 'ok,dns_fail,timeout,unknown');
assert(dns[0].ip === '192.0.2.5' && dns[0].status === 'OK' && dns[1].status === 'FAIL' && dns[1].execution.exit_code === 0);
assert(dns[2].execution.timed_out && !dns[3].execution.known && !dns[3].ip);

let proxy = true, external = '2001:db8::7\n', web = '204 0.125';
const routes = [];
io.exec = (args,seconds,cap) => {
	assert(seconds === 12);
	if (args[0] === '/usr/bin/curl') {
		assert(!proxy && cap === 128 && args[index(args,'--')+1] === 'https://api.ipify.org');
		assert(args[index(args,'--proto-redir')+1] === '=https' && !('--proxy' in args));
		push(routes,'ip');
		return external == null ? {code:28} : {success:true,output:external};
	}
	assert(args[0] === 'curl' && cap === 4096 && args[length(args)-1] === 'https://www.google.com');
	assert(args[index(args,'--noproxy')+1] === (proxy ? '' : '*'));
	if (proxy) assert(args[index(args,'--proxy')+1] === 'http://127.0.0.1:9000');
	else assert(!('--proxy' in args));
	push(routes,proxy ? 'mixed' : 'direct');
	return web == null ? {code:28} : {success:true,output:web};
};
const via = run('diag_proxy').results[0];
assert(via.source === 'sing-box mixed (:9000)' && via.status === 'OK' && via.http_code === 204 && via.time_ms === 125);
web = '503 1.500';
assert(run('diag_proxy').results[0].status === 'FAIL');
proxy = false;
const direct = run('diag_e2e');
assert(direct.status === 'FAIL' && direct.http_code === 503 && direct.time_ms === 1500 && direct.external_ip === trim(external));
external = 'not an IP';
web = '302 0.250';
const invalid = run('diag_e2e');
assert(invalid.status === 'OK' && invalid.external_ip === 'unknown');
external = web = null;
const outage = run('diag_e2e');
assert(outage.status === 'FAIL' && outage.http_code === 0 && outage.external_ip === 'unknown');
assert(join(',',routes) === 'mixed,mixed,ip,direct,ip,direct,ip,direct');
print('PASS: DNS chain and rounds, stale contexts, provider limits, mixed proxy and direct end-to-end jobs\n');

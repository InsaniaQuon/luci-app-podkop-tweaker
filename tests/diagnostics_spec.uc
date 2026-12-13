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
print('PASS: active path, mixed policy, DNS execution, stale contexts, bounded provider and separate control IPs\n');

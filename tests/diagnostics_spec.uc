'use strict';
const net = require('pt.net'), diag = require('pt.diagnostics'), io = require('pt.io');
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
print('PASS: active custom path, nested arrays, mixed policy, DNS outcomes and stale contexts\n');

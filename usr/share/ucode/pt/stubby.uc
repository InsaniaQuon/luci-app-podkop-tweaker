'use strict';
import * as fs from 'fs';
const io = require('pt.io'), config = require('pt.config'), service = require('pt.service');
const path = '/etc/init.d/stubby';
const template = `config stubby 'global'
	option manual '0'
	option trigger 'wan'
	option triggerdelay '5'
	list dns_transport 'GETDNS_TRANSPORT_TLS'
	option tls_authentication '1'
	option tls_query_padding_blocksize '128'
	option tls_min_version '1.3'
	option tls_ciphersuites 'TLS_AES_256_GCM_SHA384:TLS_CHACHA20_POLY1305_SHA256:TLS_AES_128_GCM_SHA256'
	option tls_connection_retries '2'
	option tls_backoff_time '3600'
	option timeout '5000'
	option idle_timeout '30000'
	option log_level '3'
	option round_robin_upstreams '0'
	option dnssec_return_status '0'
	option edns_client_subnet_private '1'
	list listen_address '127.0.0.53@53'

config resolver
	option address '1.1.1.1'
	option tls_auth_name 'cloudflare-dns.com'
	option tls_port '853'

config resolver
	option address '1.0.0.1'
	option tls_auth_name 'cloudflare-dns.com'
	option tls_port '853'

config resolver
	option address '9.9.9.9'
	option tls_auth_name 'dns.quad9.net'
	option tls_port '853'

config resolver
	option address '149.112.112.112'
	option tls_auth_name 'dns.quad9.net'
	option tls_port '853'

config resolver
	option address '185.222.222.222'
	option tls_auth_name 'dot.sb'
	option tls_port '853'

config resolver
	option address '45.11.45.11'
	option tls_auth_name 'dot.sb'
	option tls_port '853'
`;

// Recognize the packaged, single-line procd declaration. A shell payload
// containing a lookalike is not an edit location.
function declaration(raw) {
	if (raw == null) return { state:'missing' };
	const lines = split(raw,'\n');
	let count = 0, inside = false, user, pos;
	for (let i, line in lines) {
		if (match(line,/^[ \t]*(#|$)/)) continue;
		assert(index(line,'\x00') < 0 && !match(line,/<<|\\$|`|\$'|\r/), 'Unsupported init syntax');
		const plain = replace(line,/("[^"\\]*(\\.[^"\\]*)*"|'[^']*'|\\.)/g,'');
		assert(!match(split(plain,'#')[0],/["']/), 'Multiline shell text');
		if (match(line,/^start_service[ \t]*\([ \t]*\)[ \t]*\{[ \t]*(#.*)?$/)) {
			inside = true;
			count++;
		} else if (match(line,/start_service[ \t]*\(/)) die('Unexpected function declaration');
		else if (inside && match(line,/^}[ \t]*(#.*)?$/)) inside = false;
		if (!match(line,/procd_(set|append)_param[ \t]+['"]?user/)) continue;
		const m = match(line,/^[ \t]*procd_set_param[ \t]+user[ \t]+([a-zA-Z0-9_-]{1,32})([ \t]+#.*|[ \t]*)$/);
		assert(m && inside && !user, 'Ambiguous Stubby init user');
		user = m[1];
		pos = i;
	}
	assert(user && count == 1 && !inside, 'Unsupported Stubby init layout');
	if (user === 'stubby') lines[pos] = replace(lines[pos], /stubby/, 'root');
	return { state:'literal', user, candidate:join('\n',lines) };
}

function runtime() {
	const ids = io.exec(['pidof','stubby'], 3, 512), processes = [], uids = {};
	if (ids.code === 1 && !length(ids.details)) return { state:'stopped', processes, process_count:0 };
	assert(ids.success && match(trim(ids.output),/^[1-9][0-9]*( [1-9][0-9]*){0,15}$/), 'Invalid Stubby PID census');
	for (let pid in split(trim(ids.output),' ')) {
		const instance = assert(io.identity(pid));
		const raw = assert(fs.readfile('/proc/' + pid + '/status',16384));
		assert(index(raw,'Name:\tstubby\n') == 0, 'Stubby process changed');
		const euid = int(assert(match(raw,/\nUid:[ \t]+[0-9]+[ \t]+([0-9]+)/))[1],10);
		push(processes,{ pid, instance, euid });
		uids[euid] = true;
	}
	return { state:length(uids) > 1 ? 'mixed' : uids[0] ? 'root' : 'user', processes, process_count:length(processes) };
}

function listeners(processes) {
	const entries = [], pids = map(processes, p => p.pid);
	if (length(pids)) {
		const query = io.exec(['netstat','-lnptu'], 4, 65536);
		assert(query.success, 'Cannot read listening sockets');
		for (let line in split(query.output,'\n')) {
			if (!match(line,/^(tcp|udp)/)) continue;
			const fields = split(trim(line),/[ \t]+/);
			const owner = assert(match(fields[length(fields)-1],/^([1-9][0-9]*)\/(.+)$/), 'Cannot verify socket ownership');
			if (!(owner[1] in pids)) continue;
			const m = assert(match(fields[3],/^([0-9a-fA-F.:]{1,64}):([0-9]{1,5})$/));
			assert(owner[2] == 'stubby' && length(entries) < 128 && +m[2] > 0 && +m[2] <= 65535);
			push(entries,{ protocol:substr(line,0,3), address:m[1], port:int(m[2],10), pid:owner[1] });
		}
	}
	return { state:length(entries) ? 'observed' : 'none', entries, count:length(entries) };
}

function observe(fn) {
	try { return fn(); } catch (e) { return { state:'unknown', error:e.message }; }
}

function check() {
	const init = observe(() => declaration(io.read(path,262144,true)));
	delete init.candidate;
	const run = observe(runtime);
	let sockets = run.error ? run : observe(() => listeners(run.processes));
	const ctx = observe(() => {
		const s = assert(config.disk('stubby').sections.global, 'Missing Stubby UCI section');
		const list = require('pt.bindings').list(s.listen_address);
		assert(length(list) <= 32);
		for (let value in list) assert(type(value) == 'string' && length(value) <= 256 && !match(value,/[[:cntrl:]]/));
		assert((s.manual ?? '0') in ['0','1']);
		return { state:s.manual == '1' ? 'manual' : 'uci', listen_addresses:list, listen_count:length(list) };
	});
	const verified = observe(() => {
		for (let p in run.processes ?? []) assert(io.identity(p.pid) === p.instance, 'Stubby process changed');
		return run;
	});
	if (verified.error) sockets = verified;
	const available = init.user === 'stubby';
	return { check_version:2, init, runtime:verified, listeners:sockets, config:ctx,
		status:init.state == 'missing' ? 'not_installed' : verified.state == 'root' ? 'fixed' : 'unknown',
		repair:{ available, reason:available ? 'Literal stubby user' : 'No supported change' } };
}

function fix() {
	return io.locked('stubby', () => {
		const raw = io.read(path,262144), init = declaration(raw);
		if (init.user in ['root','0']) return { success:true, message:'Already fixed' };
		assert(init.user === 'stubby' && declaration(init.candidate).user === 'root', 'Unsupported init script');
		io.staged(path,init.candidate,(temp,commit) => {
			assert(io.exec(['/bin/sh','-n',temp],5).success, 'Stubby init syntax check failed');
			commit(raw,0755);
		});
		try { return { ...service.restart('stubby'), applied:true }; }
		catch (e) { return { applied:true, unknown:true, error:e.message }; }
	});
}

return { declaration, check, fix, template, apply:() => config.apply('stubby',template,{}) };

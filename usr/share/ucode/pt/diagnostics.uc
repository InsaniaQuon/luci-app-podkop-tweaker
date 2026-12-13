'use strict';
const io = require('pt.io'), net = require('pt.net'), config = require('pt.config'), service = require('pt.service');

function chain() {
	const stubby = config.disk('stubby').sections, podkop = config.disk('podkop').sections;
	const servers = [];
	for (let name, s in stubby) {
		if (s['.type'] != 'resolver') continue;
		assert(length(servers) < 32, 'Too many upstream resolvers');
		push(servers, { address: s.address ?? '', tls_auth_name: s.tls_auth_name ?? '', tls_port: s.tls_port ?? '853' });
	}
	const listen = stubby.global?.listen_address ?? '';
	const result = { resolvers: servers, stubby_listen: type(listen) == 'array' ? join(', ', listen) : listen,
		podkop_dns: podkop.settings?.dns_server ?? '' };
	const status = service.status('stubby');
	if (type(status.running) == 'bool') result.stubby_running = status.running;
	return result;
}

function domain(s) {
	if (type(s) != 'string' || length(s) > 253 || !match(s, /\.[a-z][a-z0-9_-]*$/i)) return false;
	for (let label in split(s, '.')) if (!match(label, /^[a-z0-9_][a-z0-9_-]{0,62}$/i)) return false;
	return true;
}

function targets(data) {
	assert(type(data?.outbounds) == 'array', 'Invalid sing-box outbounds');
	const result = [];
	for (let outbound in data.outbounds) {
		assert(type(outbound) == 'object');
		const name = outbound.server;
		if (domain(name) && !(lc(name) in result)) push(result, lc(name));
		if (length(result) == 16) break;
	}
	return result;
}

function context() {
	const podkop = config.disk('podkop').sections;
	const s = podkop.settings;
	if (!s) return { error: 'Missing Podkop settings', error_code: 'path_error' };
	const m = type(s.dns_server) == 'string' && match(s.dns_server, /^([0-9.]+)(:([0-9]{1,5}))?$/);
	const port = m?.[3] ? int(m[3], 10) : 53;
	if (s.dns_type != 'udp' || !m || length(iptoarr(m[1])) != 4 || port < 1 || port > 65535)
		return { error: 'Configured Podkop DNS must be a numeric IPv4 UDP endpoint', error_code: 'unsupported_dns' };
	const paths = [{ name: 'Configured Podkop DNS', host: m[1], port }];
	if (m[1] !== '127.0.0.1' || port !== 53) push(paths, { name: 'Via dnsmasq', host: '127.0.0.1', port: 53 });
	const result = { paths, qtype: 'A', targets: [], limits: { min_rounds: 1, max_rounds: 20,
		default_rounds: 10, min_interval: 1, max_interval: 5, default_interval: 1 } };
	try {
		const active = config.active(podkop);
		result.targets = targets(active.data);
		if (!length(result.targets)) result.notes = ['No domain outbound servers discovered; manual entry is available'];
	} catch (e) { result.notes = ['Cannot verify the active configuration; manual domain entry is available']; }
	result.context_id = io.sha256(io.stringify([s.dns_type,s.dns_server,s.config_path,paths,result.targets,result.notes]));
	return result;
}

function outcome(path, result) {
	const output = result.output ?? result.details ?? '';
	const probe = { path_name: path.name, server: path.host + ':' + path.port,
		execution: { known: type(result.code) == 'int' }, raw: substr(output, 0, 512),
		raw_original_bytes: length(output), raw_retained_bytes: min(512, length(output)) };
	if (length(output) > 512) probe.raw_truncated = true;
	if (probe.execution.known) probe.execution.exit_code = result.code;
	const header = match(output, /status:[[:space:]]*([A-Z]+)/);
	if (!probe.execution.known) probe.status = 'unknown';
	else if (result.code == 124 || (!result.success && match(output, /timed out|no servers could be reached/))) {
		probe.status = 'timeout';
		probe.execution.timed_out = true;
	} else if (!result.success) probe.status = 'error';
	else if (!header) probe.status = 'unparsed';
	else {
		const answers = [];
		const qt = match(output, /Query time:[[:space:]]*([0-9]+)/);
		for (let line in split(output, '\n')) {
			const parts = split(trim(line), /[[:space:]]+/);
			if (length(parts) == 5 && parts[2] == 'IN' && parts[3] == 'A' &&
				match(parts[1], /^[0-9]+$/) && length(iptoarr(parts[4])) == 4)
				push(answers, { ip: parts[4], ttl: int(parts[1], 10) });
			if (length(answers) == 8) break;
		}
		probe.dns = { rcode: header[1], answers };
		if (qt) probe.dns.query_time_ms = int(qt[1], 10);
		probe.status = header[1] !== 'NOERROR' ? 'dns_fail' : length(answers) ? 'ok' : 'no_record';
	}
	return probe;
}

function probe(path, name) {
	assert(iptoarr(path.host) && domain(name) && type(path.port) == 'int' && path.port > 0 && path.port <= 65535);
	const result = io.exec(['dig','-r','@' + path.host,'-p','' + path.port,name,'A',
		'+timeout=2','+tries=1','+noall','+comments','+answer','+stats'], 4, 8192);
	return outcome(path, result);
}

function round(p) {
	const name = lc(trim(p.domain));
	assert(domain(name) && match(p.round, /^([1-9]|1[0-9]|20)$/) && p.order in ['AB','BA'], 'Invalid DNS round');
	const ctx = context();
	if (ctx.error) return ctx;
	if (ctx.context_id !== p.context_id)
		return { error: 'DNS context changed since discovery; restart the series', error_code: 'context_changed' };
	assert(p.order != 'BA' || length(ctx.paths) == 2, 'Invalid path order');
	const paths = p.order == 'BA' ? [ctx.paths[1],ctx.paths[0]] : ctx.paths;
	const results = [];
	for (let i, path in paths) push(results, { ...probe(path, name), order_position: i+1 });
	return { round: int(p.round, 10), context_id: ctx.context_id, actual_order: p.order, domain: name, qtype: 'A', results };
}

function dns() {
	const facts = chain(), results = [];
	function add(source, target, port) {
		const r = probe({ name: source, host: target, port: port ?? 53 }, 'google.com');
		push(results, { source, target, ip: r.dns?.answers[0]?.ip ?? '', status: r.status == 'ok' ? 'OK' : 'FAIL',
			outcome: r.status, execution: r.execution });
	}
	for (let s in facts.resolvers) if (s.address) add(s.tls_auth_name || s.address, s.address);
	const listener = split(split(facts.stubby_listen, ',')[0], '@');
	if (listener[0]) add('Via Stubby', listener[0], listener[1] ? int(listener[1], 10) : 53);
	add('Via dnsmasq', '127.0.0.1');
	return { results };
}

function httpCheck(proxy) {
	const args = ['curl','--disable','-s','-o','/dev/null','-w','%{http_code} %{time_total}','-m','10'];
	if (proxy) push(args, '--noproxy','','--proxy',proxy);
	else push(args, '--noproxy','*');
	push(args, 'https://www.google.com');
	const result = io.exec(args, 12, 4096);
	const fields = match(result.output ?? '', /^([0-9]{3}) ([0-9]+\.[0-9]+)$/);
	const code = fields ? int(fields[1], 10) : 0;
	return { http_code: code, time_ms: fields ? int(+fields[2] * 1000) : 0,
		status: code >= 200 && code < 400 ? 'OK' : 'FAIL' };
}

function proxy() {
	const mixed = net.mixed(config.active().data), status = service.status('singbox');
	if (status.error) return { error: 'Cannot query sing-box status' };
	if (!status.running) return { error: 'sing-box is not running' };
	return { results: [{ ...httpCheck(mixed.url), source: `sing-box mixed (:${mixed.port})` }] };
}

function e2e() {
	const ip = trim(net.fetch('https://api.ipify.org', { seconds: 10, limit: 128, secure: true }).data ?? '');
	return { ...httpCheck(), external_ip: iptoarr(ip) ? ip : 'unknown' };
}

function observation(id) {
	const start = id === null;
	const valid = s => type(s) == 'string' && match(s, /^[a-zA-Z0-9][a-zA-Z0-9-]{0,62}$/) && substr(s,-1) != '-';
	assert(start || valid(id), 'Invalid DNS observation ID');
	const raw = net.fetch(start ? 'https://bash.ws/id' : `https://bash.ws/dnsleak/test/${id}?json`,
		{ seconds: 10, limit: start ? 256 : 65536, secure: true });
	assert(!raw.error, 'Cannot contact external DNS provider');
	const result = { success: true, scope: 'current_browser', provider: 'bash.ws' };
	if (start) {
		id = trim(raw.data);
		assert(valid(id), 'Invalid provider test ID');
		return { ...result, id, hosts: map([1,2,3,4,5,6], n => `${n}.${id}.bash.ws`) };
	}
	const list = io.decode(raw.data), seen = {}, resolvers = [], control = [];
	assert(type(list) == 'array' && length(list) <= 128, 'Invalid observation response');
	const clean = value => type(value) == 'string' ? substr(replace(value, /[[:cntrl:]]/g, ' '), 0, 200) : '';
	for (let row in list) {
		if (!(row?.type in ['dns','ip']) || type(row.ip) != 'string' || !iptoarr(row.ip)) continue;
		const key = row.type + ':' + row.ip;
		if (seen[key]) continue;
		seen[key] = true;
		push(row.type == 'dns' ? resolvers : control, { ip: row.ip, country: clean(row.country_name), asn: clean(row.asn) });
	}
	return { ...result, id, resolvers, control_request_scope: 'router', control_request_ips: control,
		complete: !!length(resolvers), conclusion: length(resolvers) ?
			'Resolver observations collected; compare with your intended DNS/routing policy' :
			'No resolver observations yet; no conclusion about DNS leaks is possible' };
}

return { context, chain, targets, outcome, domain, probe, round, dns, proxy, e2e, observation };

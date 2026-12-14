'use strict';
const io = require('pt.io'), valid = require('pt.schema').http;

function command(url, opts) {
	assert(valid(url, opts.secure), 'Invalid HTTP(S) URL');
	const protocols = opts.secure ? '=https' : '=http,https';
	const argv = ['/usr/bin/curl','--disable','-sfL','--globoff','--max-redirs','5',
		'--max-time','' + opts.seconds,'--max-filesize','' + opts.limit,
		'--proto',protocols,'--proto-redir',protocols,'-A',opts.agent ?? 'PodkopTweaker'];
	if (opts.proxy) push(argv, '--proxy', opts.proxy, '--noproxy', '');
	else push(argv, '--noproxy', '*');
	// Only release lookups opt in. Keep successful signed bytes exact and
	// never include raw response bodies, headers or URLs in diagnostics.
	if (opts.release) push(argv, '--write-out', '%{onerror}PT_HTTP:%{http_code}:%header{x-ratelimit-remaining}');
	return argv;
}

function releaseError(result) {
	const http = result.code === 22 ? match(result.details ?? '', /^PT_HTTP:([45][0-9]{2}):([0-9]*)$/) : null;
	if (http) {
		const limited = http[1] === '429' || (http[1] === '403' && http[2] === '0');
		return (limited ? 'GitHub rate limit reached' : 'GitHub request failed') + ` (HTTP ${http[1]})`;
	}
	const reason = { '5':'Proxy DNS failure', '6':'DNS failure', '7':'Connection failed',
		'28':'Request timed out', '35':'TLS connection failed', '60':'TLS certificate verification failed' };
	return (reason[''+result.code] ?? 'Download failed') + ` (curl ${result.code ?? 'unknown'})`;
}

function fetch(url, opts) {
	const result = io.exec([...command(url, opts), '--', url], opts.seconds + 2, opts.limit);
	if (!result.success) return { error: opts.release ? releaseError(result) : 'Download failed',
		code: result.code, unknown: result.unknown };
	return { data: result.output };
}

// Files are created in a fresh private directory owned by the caller. Keep the
// large APK out of the interpreter heap and verify again just before use.
function verify(path, asset) {
	const st = io.stat(path);
	assert(st?.type == 'file' && st.size === asset.size && st.nlink == 1, 'Downloaded size mismatch');
	const result = io.exec(['sha256sum', path], 30, 1024);
	assert(result.success && trim(result.output) === `${asset.sha256}  ${path}`, 'Downloaded digest mismatch');
}

function download(path, asset, proxy, seconds) {
	const opts = { proxy, secure: true, limit: asset.size, seconds: seconds ?? 480 };
	assert(!io.stat(path), 'Download path already exists');
	const result = io.exec([...command(asset.url, opts), '--show-error', '-o', path, '--', asset.url], opts.seconds + 2);
	assert(result.success, `Download failed: ${result.details ?? result.error}`);
	verify(path, asset);
}

function mixed(data) {
	assert(type(data?.inbounds) == 'array', 'Invalid sing-box inbounds');
	const options = [];
	for (let inbound in data.inbounds) {
		assert(type(inbound) == 'object', 'Invalid inbound');
		if (inbound.type !== 'mixed') continue;
		const port = inbound.listen_port;
		if (type(port) != 'int' || port < 1 || port > 65535 ||
			!(inbound.listen in ['127.0.0.1','0.0.0.0','::','::1']) || length(inbound.users)) continue;
		const host = index(inbound.listen, ':') >= 0 ? '[::1]' : '127.0.0.1';
		push(options, { port, url: `http://${host}:${port}` });
	}
	assert(length(options) == 1, 'Expected one usable local mixed inbound');
	return options[0];
}

function route() {
	const c = require('pt.config'), podkop = c.disk('podkop').sections;
	const setting = podkop.settings?.download_lists_via_proxy;
	assert(setting == null || setting in ['0','1'], 'Invalid download policy');
	return setting == '1' ? mixed(c.active(podkop).data).url : null;
}

return { valid, fetch, route, mixed, verify, download };

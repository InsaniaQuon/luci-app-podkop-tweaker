'use strict';
const io = require('pt.io');

function valid(url, secure) {
	return type(url) == 'string' && length(url) <= 4096 && !match(url, /[[:cntrl:][:space:]]/) &&
		!!match(url, secure ? /^https:\/\/[^\/]+/ : /^https?:\/\/[^\/]+/);
}

function fetch(url, opts) {
	assert(valid(url, opts.secure), 'Invalid HTTP(S) URL');
	const protocols = opts.secure ? '=https' : '=http,https';
	const argv = ['/usr/bin/curl','--disable','-sfL','--globoff','--max-redirs','5',
		'--max-time','' + opts.seconds,'--max-filesize','' + opts.limit,
		'--proto',protocols,'--proto-redir',protocols,'-A',opts.agent ?? 'PodkopTweaker'];
	if (opts.proxy) push(argv, '--proxy', opts.proxy, '--noproxy', '');
	else push(argv, '--noproxy', '*');
	push(argv, '--', url);
	const result = io.exec(argv, opts.seconds + 2, opts.limit);
	if (!result.success) return { error: 'Download failed', code: result.code, unknown: result.unknown };
	return { data: result.output };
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

return { valid, fetch, route, mixed };

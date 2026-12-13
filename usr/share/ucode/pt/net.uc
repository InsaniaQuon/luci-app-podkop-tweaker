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

return { valid, fetch };

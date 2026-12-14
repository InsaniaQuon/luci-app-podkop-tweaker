'use strict';
import * as fs from 'fs';

// Only private, unlinked storage is touched while LuCI is parsing a request.
// The dispatcher must not use `post: true` here: that parses before setfilehandler().
function receive(http, token, spec) {
	const bytes = +http.getenv('CONTENT_LENGTH');
	const mime = http.getenv('CONTENT_TYPE') || '';
	if (http.parsed_input || length(http.getenv('QUERY_STRING')) || !(bytes > 0))
		return { status: 400, error: 'Invalid request body' };
	if (bytes > (spec.limit ? spec.limit + 8192 : 102400))
		return { status: 413, error: 'Request too large' };
	if (spec.limit ? !match(mime, /^multipart\/form-data;\s*boundary=/i) :
	    !match(mime, /^application\/x-www-form-urlencoded(;|$)/i))
		return { status: 415, error: 'Unexpected content type' };
	const name = spec.field || 'content_file';
	const input = http.input;
	let size = 0, consumed = 0, file, part, ended = false, bad = false, outcome;
	try {
		http.input = function(len) {
			const chunk = input(len);
			consumed += length(chunk);
			return chunk;
		};
		http.setfilehandler((field, chunk, eof) => {
			if (!spec.limit || ended || field.name !== name || !length(field.file) ||
			    (part && part !== field)) bad = true;
			part = field;
			size += length(chunk);
			if (bad || size > spec.limit) return;
			file ??= assert(fs.mkstemp(), 'Cannot allocate upload');
			if (length(chunk)) assert(file.write(chunk) == length(chunk));
			ended = eof;
		});
		const params = http.formvalue();
		if (!length(token) || type(params.token) != 'string' || params.token !== token)
			outcome = { status: 403, error: 'Invalid request token' };
		else if (spec.limit && size > spec.limit)
			outcome = { status: 413, error: 'File too large' };
		else if (bad || consumed != bytes || (spec.limit && (!ended || !size || params[name] !== part)))
			outcome = { status: 400, error: 'Missing, duplicate or incomplete file' };
		else {
			delete params.token;
			if (spec.limit) delete params[name];
			for (let k, v in params)
				assert(type(v) == 'string' && match(k, /^[a-zA-Z0-9_]+$/));
			if (file) {
				assert(file.seek(0));
				const data = file.read(size + 1);
				assert(length(data) == size);
				params.content = data;
			}
			outcome = { params };
		}
	} catch (e) {
		outcome = { status: 400, error: 'Malformed or incomplete request' };
	}
	http.input = input;
	if (file && !file.close()) return { status: 500, error: 'Cannot close upload' };
	return outcome;
}

function reply(http, result) {
	if (result?.status && result.error) http.status(result.status, 'Request failed');
	if (result?.body != null) {
		if (result.filename) {
			assert(match(result.filename, /^[a-zA-Z0-9_.-]+$/));
			http.header('Content-Disposition', `attachment; filename="${result.filename}"`);
		} else if (result.config_path) {
			assert(!match(result.config_path, /[^a-zA-Z0-9._\/-]/));
			http.header('X-PT-Config-Path', result.config_path);
		}
		http.prepare_content(result.filename ? 'application/octet-stream' : 'text/plain; charset=UTF-8');
		http.header('Content-Length', '' + length(result.body));
		http.write(result.body);
	} else {
		http.prepare_content('application/json');
		http.write_json(result ?? { error: 'Missing response' });
	}
}

function handle(http, ctx, methods, args) {
	http.header('Cache-Control', 'no-store');
	const acl = ctx.authacl?.['access-group']?.['luci-app-podkop-tweaker-v5'];
	const verb = http.getenv('REQUEST_METHOD');
	const name = args[0];
	if (!length(ctx.authsession) || !('read' in acl))
		return reply(http, { status: 403, error: 'Access denied' });
	if (length(args) != 1 || !exists(methods, name))
		return reply(http, { status: 404, error: 'Unknown action' });
	const spec = methods[name];
	if (verb !== (spec.post ? 'POST' : 'GET'))
		return reply(http, { status: 405, error: 'Wrong request method' });
	if (spec.post && !('write' in acl))
		return reply(http, { status: 403, error: 'Read-only session' });
	const parsed = spec.post ? receive(http, ctx.authtoken, spec) : { params: http.formvalue(null, true) };
	if (parsed.error) return reply(http, parsed);
	let result;
	try {
		result = spec.post ? require('pt.io').writer(() => spec.run(parsed.params)) : spec.run(parsed.params);
	} catch (e) {
		result = { status: 500, error: 'Operation failed', details: e.message, unknown: !!spec.post };
	}
	reply(http, result);
}

return { handle, receive };

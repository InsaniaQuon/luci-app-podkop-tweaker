'use strict';
import request from 'luci.http';
import { sha256 } from 'digest';
const api = require('pt.api');
const transport = require('pt.transport');

function test(data, token, extra, acl, cut) {
	let body = '--pt\r\nContent-Disposition: form-data; name="archive"; filename="a"\r\n\r\n' + data +
		'\r\n' + (extra || '') + '--pt\r\nContent-Disposition: form-data; name="token"\r\n\r\n' + token + '\r\n--pt--\r\n';
	let offset = 0, output = '';
	const req = request({
		REQUEST_METHOD: 'POST', CONTENT_TYPE: 'multipart/form-data; boundary=pt',
		CONTENT_LENGTH: length(body) + (cut || 0)
	}, () => {
		if (offset >= length(body)) return null;
		offset += 3979;
		return substr(body, offset - 3979, 3979);
	}, s => { output += s; });
	const session = { authsession: 'session', authtoken: 'valid',
		authacl: { 'access-group': { 'luci-app-podkop-tweaker-v5': acl ?? ['read','write'] } } };
	transport.handle(req, session, api, ['inspect_archive']);
	req.close();
	assert(index(lc(output), 'cache-control: no-store') >= 0, output);
	return json(split(output, '\r\n\r\n')[1]);
}
const sample = 'binary\x00\xff';
assert(test(sample, 'valid').sha256 == sha256(sample));
assert(test(sample, 'wrong').status == 403);
assert(test(sample, 'valid', null, ['read']).status == 403);
assert(test(sample, 'valid', null, []).status == 403);
assert(test(sample, 'valid', null, null, 2).status == 400);
assert(test('', 'valid').status == 400);
assert(test(sample, 'valid', '--pt\r\nContent-Disposition: form-data; name="archive"; filename="b"\r\n\r\nx\r\n').status == 400);
print('PASS: multipart, ACL, CSRF, duplicate and short body\n');

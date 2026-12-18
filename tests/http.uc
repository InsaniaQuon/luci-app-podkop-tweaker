'use strict';
import request from 'luci.http';
const transport = require('pt.transport'), api = require('pt.api');
const form = 'application/x-www-form-urlencoded', multi = 'multipart/form-data; boundary=fixture';
const read = ['read'], access = ['read','write'];

// Use the LuCI parser, route descriptors and response writer. Transport
// tests can supply a replacement for the final handler.
function send(action, opt) {
	const body = opt.body ?? '', methods = { ...api };
	let offset = 0, output = '', chunks = 0, calls = 0;
	if (opt.run && methods[action]) methods[action] = { ...methods[action], run: p => { calls++; return opt.run(p); } };
	const http = request({
		REQUEST_METHOD:opt.verb ?? 'POST', QUERY_STRING:opt.query ?? '',
		CONTENT_TYPE:opt.mime ?? form, CONTENT_LENGTH:opt.size ?? length(body)
	}, () => {
		if (offset >= length(body)) return null;
		chunks++;
		const data = substr(body,offset,opt.chunk ?? 8179);
		offset += length(data);
		return data;
	}, s => { output += s; });
	const ctx = { authsession:opt.session ?? 'fixture', authtoken:'test+token',
		authacl:{ 'access-group':{ 'luci-app-podkop-tweaker-v5':opt.acl ?? access } } };
	transport.handle(http,ctx,methods,opt.args ?? [action]);
	http.close();
	const end = index(output,'\r\n\r\n'), headers = lc(substr(output,0,end));
	assert(end > 0 && index(headers,'cache-control: no-store') >= 0);
	const raw = substr(output,end+4);
	return { headers, raw, chunks, calls, data:index(headers,'application/json') >= 0 ? json(raw) : null };
}

function part(name, value, file) {
	return `--fixture\r\nContent-Disposition: form-data; name="${name}"` +
		(file ? '; filename="synthetic.bin"' : '') + '\r\n\r\n' + value + '\r\n';
}

function get(name, query) {
	return send(name,{verb:'GET',acl:read,query});
}

// Capture the detached launch, then claim the actual queued request in this
// guest. Restore the caller's command adapter before entering the worker.
function job(operation, lane, id, fields) {
	const jobs = require('pt.jobs'), operations = require('pt.operations');
	id ??= require('pt.io').randomID();
	const body = `token=test%2Btoken&job_id=${id}` + (lane == 'web' ? `&restart_id=${id}` : '') + (fields ? '&'+fields : '');
	const run = global.system, launches = [];
	global.system = (args, ms) => { push(launches,{args,ms}); return 0; };
	const ack = send(operation,{body}).data;
	global.system = run;
	assert(ack.accepted && ack.operation === operation && ack.id === id && ack.lane === lane);
	assert(length(launches) === 1 && launches[0].ms === 3000 &&
		index(launches[0].args[2],`/usr/share/ucode/pt/worker.uc ${lane} ${id} `) >= 0);
	const status = () => get('job_status',`operation=${operation}&id=${id}`).data;
	assert(status().state === 'queued');
	const done = jobs.work(lane,id,operations);
	assert(done && !jobs.work(lane,id,operations));
	const observed = status();
	assert(observed.operation === operation && observed.id === id && observed.state === done.state);
	assert(observed.state === (observed.result.error ? 'failed' : 'completed'));
	return observed.result;
}

return { send, get, job, part, multi, read, token:part('token','test+token'), end:'--fixture--\r\n' };

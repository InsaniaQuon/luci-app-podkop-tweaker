'use strict';
import * as fs from 'fs';
const io = require('pt.io'), jobs = require('pt.jobs');
function fails(fn) {
	let caught = false;
	try { fn(); } catch (e) { caught = true; }
	assert(caught, 'Expected rejection');
}
const files = '/tmp/config';
io.publish(files, 'abc', null);
assert(io.read(files, 3) === 'abc' && fs.stat(files).mode == 0600);
assert(!fs.mkdir(files,0700));
assert(io.read(files, 3) === 'abc');
fails(() => io.exclusive(files,'overwrite'));
io.exclusive('/tmp/other','ok');
assert(io.read('/tmp/other',2) === 'ok' && io.read(files,3) === 'abc');
fails(() => io.read(files, 2));
fails(() => io.publish(files, 'new', 'old'));
assert(io.read(files, 3) === 'abc');
io.publish(files, 'new', 'abc', 0644);
assert(fs.stat(files).mode == 0644 && io.read(files, 3) == 'new');
assert(fs.symlink(files, '/tmp/link'));
fails(() => io.publish('/tmp/link', 'bad', 'new'));
fails(() => io.locked('podkop', () => io.locked('subscriptions', () => true)));
assert(io.locked('subscriptions', () => io.locked('podkop', () => true)));
assert(io.temporary('/tmp', dir => { io.exclusive(dir + '/a', 'test'); return true; }));
const obj = { a: [], b: {}, c: [null, true, false, 1, -3.1], text: 'a \\ \n " ,] \t' };
assert(io.decode('[1.01,2e01,0.000001]')[1] == 20);
assert(io.stringify(io.decode(io.stringify(obj))) == io.stringify(obj));
for (let raw in ['{"a":1,}', '[1, ]', '[01]', '[-01]', '[1.]', '[NaN]', '{/*a*/}', "{'x':1}", '{}\x00'])
	fails(() => io.decode(raw));
let calls = 0;
const op = { test: { lane: 'fixture', timeout: 1, run: data => { calls++; return data; } } };
const id = io.randomID();
assert(jobs.admit('fixture', id, 'test', obj, () => true).accepted);
assert(jobs.admit('fixture', io.randomID(), 'test', obj, () => true).error);
assert(jobs.work('fixture', id, op));
assert(!jobs.work('fixture', id, op) && calls == 1);
assert(jobs.admit('fixture', id, 'test', obj, () => true).error);
assert(jobs.status('fixture', id, 'test').state == 'completed');
assert(jobs.status('fixture', io.randomID(), 'test').unknown);
assert(jobs.status('fixture', id).unknown);
assert(jobs.observe({ state: 'queued', created: time()-60 }).state == 'start_unconfirmed');
assert(jobs.observe({ state: 'running', pid: 1, instance: '1:other' }).state == 'interrupted');
print('PASS: staging, guards, strict JSON, job claim and interruption\n');

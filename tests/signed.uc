'use strict';
// Executed inside the independent release image and on the ARM64 bench.
const io = require('pt.io'), channel = require('pt.channel'), app = require('pt.version');
const raw = io.read('channel.json',65536), signature = io.read('channel.json.sig',1024);
const data = channel.verify(raw,signature,app.version);
for (let bad in [[raw+' ',signature],[raw,substr(signature,0,-8)]]) {
	let error;
	try { channel.verify(bad[0],bad[1],app.version); } catch (e) { error = e.message; }
	assert(error === 'Tweaker index signature verification failed','Unexpected signature result');
}
for (let a in [data.target,data.bridge,data.migrator]) {
	const bytes = io.read(a.name,a.size);
	assert(bytes && length(bytes) === a.size && io.sha256(bytes) === a.sha256,'Release data mismatch');
}
const modules = io.decode(io.read('migrator.json',1048576));
for (let path, raw in modules) assert(io.read('usr/share/ucode/pt/'+path,1048576) === raw);
const target = require('pt.archive').unpack(io.read(data.target.name,data.target.size));
assert(target.data.version === app.version && target.data.revision === app.revision);
const legacy = require('pt.legacy');
const bridge = legacy.unpack(io.read(data.bridge.name,data.bridge.size),data.bridge);
assert(legacy.identity(bridge[legacy.ctrl]) === legacy.bridge);
print('PASS: native usign, modified message and signature rejected; exact migrator, app and bridge\n');

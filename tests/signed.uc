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
for (let a in [data.target,data.migrator]) {
	const bytes = io.read(a.name,a.size);
	assert(bytes && length(bytes) === a.size && io.sha256(bytes) === a.sha256,'Release data mismatch');
}
const modules = io.decode(io.read('migrator.json',1048576));
for (let path, raw in modules) assert(io.read('usr/share/ucode/pt/'+path,1048576) === raw);
const archive = require('pt.archive'), update = require('pt.update');
const content = io.read(data.target.name,data.target.size), target = archive.unpack(content);
assert(target.data.version === app.version && target.data.revision === app.revision);
const local = update.candidate(content,data.target.sha256,app.version,false,{reinstall:'1'});
assert(local.raw === target.raw);
const sig = local.data.signature, suffix = `,"signature":"${sig}"}\n`;
const message = substr(local.raw,0,-length(suffix)) + '}\n';
const reject = loadfile('tests/checks.uc')().reject;
function refuse(text, reason) {
	const manifest = archive.manifest(text);
	reject(() => channel.verifyManifest(manifest),reason);
}
refuse(message, 'Missing archive signature');
refuse(replace(local.raw,sig,'bad'), 'Invalid archive signature');
refuse(replace(local.raw,sig,sig+'!'), 'Invalid archive signature');
const failure = 'Archive signature verification failed';
// An authenticated index and exact digest cannot substitute for a successful
// manifest verifier. Model an unavailable verifier after the index check.
const exec = io.exec;
io.exec = (args, seconds, cap) => args[0] === '/usr/bin/usign' ? {unknown:true} : exec(args, seconds, cap);
reject(() => update.candidate(content,data.target.sha256,app.version,true,{}),failure);
io.exec = exec;
refuse(replace(local.raw,sig,substr(sig,0,40)+(substr(sig,40,1)==='A'?'B':'A')+substr(sig,41)),failure);
refuse(replace(local.raw,local.data.files[0].sha256,io.sha256('changed')),failure);
refuse(replace(local.raw,`"revision":${app.revision}`,`"revision":${app.revision===1?2:1}`),failure);
refuse(replace(local.raw,`"version":"${app.version}"`,`"version":"${app.version==='5.99.0'?'5.98.0':'5.99.0'}"`),failure);
refuse(replace(local.raw,sig,split(signature,'\n')[1]),failure);
// An independently valid signature by an unrelated, disposable key is not a release.
io.temporary('/tmp',dir => {
	const pub = dir+'/test.pub', key = dir+'/test.sec', path = dir+'/message', proof = path+'.sig';
	io.exclusive(path,message);
	for (let args in [['-G','-p',pub,'-s',key],['-S','-m',path,'-s',key,'-x',proof],['-V','-p',pub,'-m',path,'-x',proof]])
		assert(io.exec(['/usr/bin/usign',...args],5,1024).success);
	refuse(replace(local.raw,sig,split(io.read(proof,1024),'\n')[1]),failure);
});
assert(!exists(data,'bridge') && !exists(data,'sources'));
print('PASS: OpenWrt usign for index, Git and Local archives; missing, malformed, altered and foreign signatures rejected; exact bootstrap and app\n');

'use strict';
import * as fs from 'fs';
const io = require('pt.io'), a = require('pt.archive'), u = require('pt.update');
const install = require('pt.install'), recovery = require('pt.recovery');
function reject(fn) {
	let caught = false;
	try { fn(); } catch (e) { caught = true; }
	assert(caught,'Expected rejection');
}
const tar = io.read('payload.tar',9437184), next = a.parse(tar);
assert(next.data.version === require('pt.version').version);
// The ARM64 fixture has no usign binary. Exercise the exact verification
// boundary; signed.uc additionally verifies both signatures with OpenWrt usign.
const channel = require('pt.channel'), exec = io.exec;
const sig = next.data.signature;
assert(type(sig) === 'string' && length(sig) === 100);
const unsigned = replace(next.raw,`,"signature":"${sig}"`,'');
let calls = 0;
io.exec = args => {
	assert(args[0] === '/usr/bin/usign' && args[1] === '-V');
	assert(io.read(args[6],a.metadata) === unsigned && split(io.read(args[8],1024),'\n')[1] === sig);
	calls++;
	return calls === 1 ? {success:true} : {unknown:true};
};
channel.verifyManifest(next);
reject(() => channel.verifyManifest(next));
reject(() => channel.verifyManifest(a.manifest(unsigned)));
assert(calls === 2);
io.exec = exec;
reject(() => a.parse(substr(tar,0,156)+'2'+substr(tar,157)));
reject(() => a.parse(substr(tar,0,1024)+'X'+substr(tar,1025)));
reject(() => a.parse(substr(tar,0,-1)+'x'));
reject(() => a.parse(tar+tar));
const found = index(tar,next.files['usr/share/ucode/pt/version.uc']);
assert(found > 0);
reject(() => a.parse(substr(tar,0,found)+'!'+substr(tar,found+1)));
for (let bad in ['etc/config/podkop','etc/rc.d/S09pt-tweaker-recovery','usr/share/ucode/pt/../xx.uc',
	'usr/share/ucode/pt/foo/bar.uc','/etc/passwd','usr/share/rpcd/ucode/other','usr/bin/podkop'])
	assert(!a.allowed(bad));
const meta = io.decode(next.raw);
push(meta.files,meta.files[0]);
reject(() => a.manifest(io.stringify(meta)));
pop(meta.files);
meta.files[0].mode = 0755;
reject(() => a.manifest(io.stringify(meta)));
const v = next.data.version;
u.policy(v,false,{reinstall:'1'});
reject(() => u.policy(v,false,{}));
reject(() => u.policy(v,true,{force:'1'}));
reject(() => u.policy('4.17.0',true,{force:'1'}));
u.policy('5.99.0',true,{});
const asset = { version:v, name:`luci-app-podkop-tweaker-v${v}.tar.gz`, size:11234, sha256:io.sha256('ok') };
asset.url = `https://github.com/InsaniaQuon/luci-app-podkop-tweaker/releases/download/v${v}/${asset.name}`;
u.asset(asset);
reject(() => u.asset({ ...asset,url:asset.url+'?x' }));
reject(() => u.asset({ ...asset,sha256:null }));

const root = '/tmp/device';
assert(fs.mkdir(root,0700));
const index = root + install.indexPath;
const path = root + '/' + a.defaults, custom = "config settings 'settings'\n option custom 'preserved'\n";
recovery.publish(path,{type:'absent'},install.file(custom,0600));
const first = install.plan(root,null,next);
assert(first.counts.add === length(next.entries)-1 && first.counts.preserve === 1);
const empty = recovery.snap('/tmp/first',first.changes,{});
install.write(first.changes);
install.check(root,install.installed(root));
assert(io.read(path,1024) === custom && io.stat(path).mode === 0600);
const old = 'usr/share/ucode/pt/obsolete.uc', code = 'www/luci-static/resources/pt/common.css';
// An older installed generation lacks a signature. Its code hashes and
// rollback ownership still apply when switching back to this payload.
const future = io.decode(unsigned), raw = 'old\n';
push(future.files,{path:old,kind:'code',size:length(raw),sha256:io.sha256(raw),mode:0644});
for (let row in future.files) if (row.path == code) { row.size = length(raw); row.sha256 = io.sha256(raw); }
const update = { ...a.manifest(io.stringify(future)),files:{...next.files,[code]:raw,[old]:raw} };
const changes = install.plan(root,install.installed(root),update);
assert(changes.counts.add === 1 && changes.counts.replace === 1);
const snap = recovery.snap('/tmp/backup',changes.changes,{});
install.write(slice(changes.changes,0,2));
recovery.restore(snap);
recovery.restore(snap);
install.check(root,next);
assert(!io.stat(root+'/'+old));
install.write(changes.changes);
const revert = install.plan(root,install.installed(root),next);
assert(revert.counts.remove === 1 && revert.counts.replace === 1);
io.publish(root+'/'+old,'manual',raw,0644);
reject(() => install.plan(root,install.installed(root),next));
reject(() => recovery.restore(snap));
io.publish(root+'/'+old,raw,'manual',0644);
install.write(revert.changes);
install.check(root,next);
assert(!io.stat(root+'/'+old) && io.read(index,131072) === next.raw);
recovery.restore(empty);
assert(!io.stat(index) && io.read(path,1024) === custom);
assert(fs.symlink('/tmp',root+'/usr/share/ucode/pt/redirect'));
reject(() => recovery.read(root+'/usr/share/ucode/pt/redirect/out'));
// A competing legacy owner cannot be cleared by a partial switch.
const id = io.randomID(), barrier = '/var/lock/podkop-tweaker-web-update.lock';
io.directory(recovery.home);
const ref = {id, attempt:io.randomID(),dir:recovery.home+'/'+id,slot:'bridge',phase:'preparing',hash:io.sha256('snap')};
io.exclusive(recovery.active,io.stringify(ref));
assert(fs.mkdir(barrier,0700));
reject(() => recovery.block(ref));
assert(recovery.pending().phase === 'preparing');
reject(() => io.writer(() => true));
assert(io.read('/var/lock/podkop-fragment.lock/pt-switch',64) === ref.attempt);
recovery.release({ ...ref, attempt:io.randomID() });
assert(io.read('/var/lock/podkop-fragment.lock/pt-switch',64) === ref.attempt);
recovery.release(ref);
assert(!io.stat('/var/lock/podkop-fragment.lock') && fs.rmdir(barrier));
assert(recovery.pending().phase === 'preparing');
recovery.guard(false,io.randomID());
assert(recovery.pending().attempt === ref.attempt);
// A provider can change an observed config during a switch. Restore the code
// without writing that file, but reject an unrelated edit of a changed path.
const reference = { ...install.change(path,recovery.read(path)), observe:true };
const change = install.change(root+'/code',install.file('new',0644));
const checkpoint = recovery.snap('/tmp/observed',[reference,change],{});
install.write([change]);
io.publish(path,'provider update',custom);
io.publish(change.path,'manual edit','new',0644);
reject(() => recovery.restore(checkpoint));
assert(io.read(change.path,1024) === 'manual edit');
io.publish(change.path,'new','manual edit',0644);
recovery.restore(checkpoint);
assert(!io.stat(change.path) && io.read(path,1024) === 'provider update');
// A subscription seed belongs to the in-progress switch. After confirmation,
// an explicit offline rewind must retain newer subscriber data and aliases.
const subs = '/etc/config/podkop-tweaker-subs.json';
const seed = '{"version":1,"settings":{}}', current = io.stringify({version:1,settings:{log_display_count:7},
	'.wrapper_aliases':{'main:old':'fa-1'},main:[null,{binding_id:'fa-1',binding_key:'vless://a@one.test:443'}]});
io.exclusive(subs,'{"version":1}');
const seeded = install.change(subs,install.file(seed,0600));
const prior = recovery.snap('/tmp/seeded',[seeded,change],{version:'4.17.0'});
install.write([seeded,change]);
assert(!recovery.retainedState(prior));
io.publish(subs,current,seed);
reject(() => recovery.restore(prior));
const rewind = { ...prior, kept:recovery.retainedState(prior) };
for (let raw in ['broken','{"version":2}','{"version":1,"main":[{"binding_id":"ab-0"}]}',
	'{"version":1,"settings":{"auto_update_interval":5}}','{"version":1,".sync_inventory":{"version":1}}',
	'{"version":1,".wrapper_aliases":{"main:old":1}}']) {
	io.publish(subs,raw,current);
	reject(() => recovery.retainedState(prior));
	reject(() => recovery.restore(rewind));
	assert(io.read(change.path,16) === 'new');
	io.publish(subs,current,raw);
}
recovery.restore(rewind);
assert(!io.stat(change.path) && io.read(subs,1024) === current);
const work = '/tmp/pt-v5/job-web.json';
io.exclusive(work,io.stringify({ lane:'web',state:'queued',created:time() }));
reject(() => recovery.idle());
assert(fs.unlink(work));
recovery.idle();
print('PASS: native archive, manifest ownership, Local/Git direction, interrupted switch, conflict and offline rollback\n');

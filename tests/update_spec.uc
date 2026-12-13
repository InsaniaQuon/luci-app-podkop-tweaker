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
const future = io.decode(next.raw), raw = 'old\n';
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
print('PASS: native archive, manifest ownership, Local/Git direction, interrupted switch, conflict and offline rollback\n');

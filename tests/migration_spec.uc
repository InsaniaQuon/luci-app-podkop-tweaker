'use strict';
import * as fs from 'fs';
const l = require('pt.legacy'), io = require('pt.io'), a = require('pt.archive');
const m = require('pt.migrate');
function reject(fn) {
	let caught = false;
	try { fn(); } catch (e) { caught = true; }
	assert(caught,'Expected rejection');
}
for (let v in ['4.15.99','4.16','04.17.0','4.17.0-1','v4.16.0','','broken']) reject(() => l.route(v));
assert(l.route('4.16.0') === 'bridge' && l.route('4.16.10') === 'bridge');
assert(l.route('4.17.0') === 'migration' && l.route('4.20.1') === 'migration');
assert(l.route('5.0.0') === 'native' && l.route(null) === 'fresh');
for (let v in ['4.16.0','4.16.2','4.17.0','4.18.0']) reject(() => l.inputs(v,{}));
reject(() => l.inputs('4.16.1',{pin:{version:'4.17.1'}}));
reject(() => l.inputs('4.18.1',{priorPin:{version:'4.17.0'}}));
assert(!length(l.inputs('5.0.0',{})) && !length(l.inputs(null,{})));
assert(m.source() == null);
io.exclusive('/etc/config/podkop-tweaker','old');
reject(() => m.source());
assert(!io.stat('/etc/podkop-tweaker-v5'));
assert(fs.unlink('/etc/config/podkop-tweaker'));
const rec = require('pt.recovery'), install = require('pt.install');
const proof = io.directory(rec.home)+'/migration.json';
reject(() => m.source());
function restored(version) {
	const id = io.randomID(), changes = [install.change(install.indexPath,install.file('manifest',0600))];
	return { ...rec.snap(rec.home+'/'+id,changes,{version}), id, slot:'migration', state:'restored' };
}
const fresh = restored(null);
for (let ref in [restored('4.17.0'), {...fresh,state:'verified'}, {...fresh,slot:'bridge'},
	{...fresh,id:io.randomID()}, {...fresh,hash:io.sha256('wrong')}]) {
	io.exclusive(proof,io.stringify(ref));
	reject(() => m.source());
	assert(fs.unlink(proof));
}
io.exclusive(proof,io.stringify(fresh));
assert(m.source() === null);
io.exclusive('/etc/config/podkop-tweaker','unrecognized');
reject(() => m.source());
const tar = io.read('baseline.tar',5242880);
const files = l.parse(tar,'4.16.0');
assert(length(files) === 54 && l.identity(files[l.ctrl]) === '4.16.0');
reject(() => l.parse(tar,'4.17.0'));
reject(() => l.parse(substr(tar,0,156)+'2'+substr(tar,157),'4.16.0'));
reject(() => l.identity('local APP_VERSION = "4.15.9"\n'));
reject(() => l.identity('local APP_VERSION = "4.17.0"\nlocal APP_VERSION = "4.16.0"\n'));
reject(() => l.identity(files[l.ctrl] + '\nlocal APP_VERSION = "4.18.0"\n'));
const read = path => ({type:'file',hash:io.sha256(files[substr(path,1)])});
const old = l.inventory('4.16.0',files,read);
assert(length(old) == 52 && !old[a.defaults]);
reject(() => l.inventory('4.16.0',files,path => path === '/'+l.ctrl ? {type:'file',hash:'wrong'} : read(path)));
const later = { ...files, [l.ctrl]:replace(files[l.ctrl],'"4.16.0"','"4.20.1"') };
assert(l.identity(later[l.ctrl]) === '4.20.1');
reject(() => l.inventory('4.20.1',later,read));
reject(() => m.cleanInit('start_service() {\n}\n'));
print('PASS: exact 4.16.0 inventory, skipped versions, bridge requirement, modified code and unknown installation\n');

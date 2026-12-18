'use strict';
import * as fs from 'fs';
const io = require('pt.io'), fresh = require('pt.fresh'), rec = require('pt.recovery'), install = require('pt.install');
const reject = loadfile('tests/checks.uc')().reject;
assert(fresh.source() === null);
assert(!exists(require('pt.api'),'bridge_status'));
io.exclusive('/etc/config/podkop-tweaker','unknown');
reject(() => fresh.source());
assert(!io.stat(rec.home));
assert(fs.unlink('/etc/config/podkop-tweaker'));
const proof = io.directory(rec.home)+'/install.json';
reject(() => fresh.source());
function restored(version) {
	const id = io.randomID(), changes = [install.change(install.indexPath,install.file('manifest',0600))];
	return { ...rec.snap(rec.home+'/'+id,changes,{version}),id,slot:'install',state:'restored' };
}
const absent = restored(null);
for (let ref in [restored('5.2.0'),{...absent,state:'verified'},{...absent,slot:'update'},
	{...absent,id:io.randomID()},{...absent,hash:io.sha256('wrong')}]) {
	io.exclusive(proof,io.stringify(ref));
	reject(() => fresh.source());
	assert(fs.unlink(proof));
}
io.exclusive(proof,io.stringify(absent));
assert(fresh.source() === null);
io.exclusive('/etc/config/podkop-tweaker','unrecognized');
reject(() => fresh.source());
print('PASS: fresh installation, explicit retry, conflicting ownership and damaged proof\n');

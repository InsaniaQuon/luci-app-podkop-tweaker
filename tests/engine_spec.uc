'use strict';
import * as fs from 'fs';
const io = require('pt.io'), engine = require('pt.engine'), pkg = require('pt.packages');
const net = require('pt.net'), service = require('pt.service'), reject = loadfile('tests/checks.uc')().reject;
const version = '1.14.6-pdk-r30', arch = 'aarch64_cortex-a53', tag = 'v1.14.6-r30';
const request = {version,arch,flavor:'slim',target:'switch',expected:version};
const name = `podkop-engine-full_1.14.6-r30_openwrt_${arch}.apk`, bytes = 'synthetic package bytes';
const url = `https://github.com/${pkg.engine}/releases/download/${tag}/${name}`;
const release = {draft:false,prerelease:false,tag_name:tag,assets:[{name,size:length(bytes),
	digest:'sha256:'+io.sha256(bytes),browser_download_url:url}]};
const ok = output => ({success:true,code:0,output});
const row = {name:'podkop-engine',arch,version:'1.14.6-r30',status:['installed']};
io.exec = () => ok(io.stringify([row,row]));
reject(pkg.inventory,'ambiguous');
io.exec = () => ok(io.stringify([{...row,status:['installed','broken']}]));
assert(!pkg.inventory()[row.name].healthy);
net.route = () => 'http://127.0.0.1:8080';
let mode, file, checks, installs, restarts, changed;
service.restart = key => {
	assert(key == 'podkop');
	restarts++;
	if (mode == 'restart') return {success:false,error:'Synthetic restart failure'};
	return service.evidence({running:true,instance:'11:50'},ok(''));
};
service.status = () => ({running:true,instance:'11:51',pid:'11'});
io.exec = (cmd,seconds,limit) => {
	if (cmd[0] == '/usr/bin/sing-box') return ok(`sing-box version ${version}\nTags: podkop_slim\n`);
	if (cmd[0] == 'apk' && cmd[1] == 'query') return ok(io.stringify([changed ? {...row,arch:'changed'} : row]));
	if (cmd[0] == '/usr/bin/curl') {
		const arg = key => cmd[index(cmd,key)+1];
		assert(arg('--proxy') === 'http://127.0.0.1:8080' && arg('--noproxy') === '');
		assert(arg('--proto') === '=https' && arg('--proto-redir') === '=https' && arg('--max-redirs') === '5');
		if (!('-o' in cmd)) {
			assert(arg('--') === `https://api.github.com/repos/${pkg.engine}/releases/tags/${tag}` && limit === 524288);
			return ok(io.stringify(release));
		}
		assert(arg('--') === url && +arg('--max-filesize') === length(bytes) && seconds === 482);
		file = arg('-o');
		io.exclusive(file,mode === 'short' ? 'short' : bytes);
		if (mode === 'timeout') return {error:'timeout',code:28};
		return ok('');
	}
	if (cmd[0] == 'sha256sum') {
		assert(cmd[1] === file);
		const digest = io.sha256(io.read(file,128));
		checks++;
		if (mode === 'changed') changed = true;
		if (mode === 'tamper' && checks === 1) io.publish(file,uc(bytes),bytes);
		return ok(digest+'  '+file+'\n');
	}
	assert(join(' ',cmd) === `apk add --allow-untrusted ${file} !podkop-engine`);
	assert(checks === 2 && io.read(file,128) === bytes);
	installs++;
	if (mode === 'hook') return {code:1,details:'package hook failed\nfull output'};
	return ok('');
};
for (let key in ['short','timeout','changed','tamper','hook','restart','wrong-flavor']) {
	mode = key;
	changed = false;
	file = null;
	checks = installs = restarts = 0;
	if (key in ['short','timeout','changed','tamper']) {
		reject(() => engine.apply(request),({short:'size mismatch',timeout:'timeout',changed:'changed during download',
			tamper:'digest mismatch'})[key]);
		assert(!installs && !restarts);
	} else {
		const r = engine.apply(request);
		assert(!r.success && installs === 1);
		if (key === 'hook') assert(!restarts && r.unknown && r.command_exit_code === 1 && r.details === 'package hook failed\nfull output');
		else if (key === 'restart') assert(restarts === 1 && r.applied && r.restart.error === 'Synthetic restart failure');
		else assert(restarts === 1 && r.applied && r.unknown && r.version_match && !r.flavor_match);
	}
	assert(file && !io.stat(file) && !length(fs.glob('/tmp/pt.*')));
}
print('PASS: engine swap, verified downloads, competing package changes, hook errors and binary mismatch\n');

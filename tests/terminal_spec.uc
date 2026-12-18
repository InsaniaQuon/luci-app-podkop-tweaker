'use strict';
import * as fs from 'fs';
const io = require('pt.io'), sys = require('pt.system'), http = loadfile('tests/http.uc')();
const pkg = require('pt.packages'), builds = require('pt.builds');
const installed = {podkop:{version:'0.7.24-r1'}};
pkg.inventory = () => installed;
builds.binary = () => ({installed:false});
const root = io.directory('/tmp/pt-v5'), config = '/etc/config/podkop', backup = config+'.auto-backup';
const original = "config settings 'settings'\n option download_lists_via_proxy '0'\n# fixture\n";
const installer = '#!/bin/sh\nprintf fixture >/tmp/ran-installer\n';
io.exclusive(config,original);
io.exclusive(backup,'keep');
io.exclusive(root+'/podkop-foreign.sh','unrelated');
const run = global.system;
let mode, path, id, launch, downloads = 0, probes = 0, launches = 0, waits = 0;
global.sleep = ms => { assert(ms === 150); waits++; };
io.exec = (args, seconds, cap) => {
	if (args[0] === '/usr/bin/curl') {
		assert(args[index(args,'--')+1] === 'https://raw.githubusercontent.com/itdoginfo/podkop/refs/heads/main/install.sh');
		assert(args[index(args,'--proto-redir')+1] === '=https' && seconds === 22 && cap === 524288);
		downloads++;
		return {success:true,output:mode == 'html' ? '<html>error</html>' : installer};
	}
	if (args[0] === '/bin/sh') {
		assert(args[1] === '-n' && seconds === 5);
		path = args[2];
		id = assert(match(path,/^\/tmp\/pt-v5\/podkop-([a-f0-9]{32})\.sh$/))[1];
		assert(io.stat(path).mode === 0700 && io.read(path,1024) === installer);
		return {success:mode != 'syntax'};
	}
	assert(seconds === 2 && join(' ',args) === `curl -q --noproxy * -fs -m 1 -o /dev/null http://127.0.0.1:7682/pt-${id}/`);
	probes++;
	return {success:mode == 'ready' && probes == 2};
};
global.system = (args, ms) => {
	assert(ms === 3000 && args[0] === '/bin/sh' && args[1] === '-c');
	assert(io.read(backup,4096) === original && io.read(path,1024) === installer);
	assert(index(args[2],`(timeout 1800 ttyd -p 7682 -W -O -o -b /pt-${id} /bin/sh ${path}; rm -f ${path})`) >= 0);
	launch = args;
	launches++;
	return mode == 'launch' ? 1 : 0;
};
const update = () => http.job('update_start','packages');
assert(index(update().error,'Check for a newer Podkop') === 0 && !downloads && !launches);
io.exclusive(sys.cachePath('podkop'),io.stringify({checked:time(),scope:io.sha256(io.stringify(installed.podkop)),
	result:{version:'0.7.25'}}));
for (let scenario, message in {html:'Cannot retrieve the Podkop installer',syntax:'Installer syntax check failed',
	launch:'Cannot start terminal',timeout:'Cannot verify update terminal'}) {
	mode = scenario;
	const failed = update();
	assert(failed.error === message && failed.unknown && !failed.path,io.stringify(failed));
	assert(io.read(backup,4096) === (mode in ['html','syntax'] ? 'keep' : original));
	assert(length(fs.glob(root+'/podkop-*.sh')) === 1 && io.read(root+'/podkop-foreign.sh',64) === 'unrelated');
}
assert(launches === 2 && probes === 15 && waits === probes);
mode = 'ready';
probes = waits = 0;
const result = update();
assert(result.success && result.path === `/pt-${id}/` && downloads === 5 && launches === 3 && probes === 2 && waits === probes);
assert(io.read(path,1024) === installer && io.read(config,4096) === original && io.read(backup,4096) === original);

// The x86-64 guest has BusyBox. Check detachment separately and run the
// captured command in the foreground so the test joins cleanup within 3 s.
if (io.stat('/bin/busybox')) {
	const stub = 'timeout() { shift; "$@"; }\nttyd() { shift 7; "$@"; }\nrm() { /bin/busybox rm "$@"; }\n';
	assert(substr(launch[2],-2) === ' &');
	assert(run(['/bin/sh','-c',stub + substr(launch[2],0,-2)],3000) === 0);
	assert(io.read('/tmp/ran-installer',32) === 'fixture' && !io.stat(path));
	assert(io.read(root+'/podkop-foreign.sh',64) === 'unrelated');
}
print('PASS: Podkop offer, isolated installer, backup before ttyd, bounded probes, launch errors and cleanup\n');

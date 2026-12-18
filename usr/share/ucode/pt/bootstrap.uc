'use strict';
// Entry point for the pinned Terminal launcher in a private working directory.
import * as fs from 'fs';
const io = require('pt.io'), fresh = require('pt.fresh'), rec = require('pt.recovery');
const install = require('pt.install'), channel = require('pt.channel');

function run() {
	const dir = io.stat(fs.getcwd()), id = ARGV[1];
	assert(ARGV[0] in ['install','dry-run'] && require('pt.jobs').valid(id),'Invalid bootstrap request');
	assert(dir?.mode === 0700 && dir.uid === 0,'Private bootstrap directory required');
	assert(!rec.pending(),'Pending recovery must finish first');
	const installed = fresh.source();
	if (installed) return io.locked('switch',() => {
		assert(!rec.pending() && fresh.source()?.raw === installed.raw,'Installed generation changed');
		install.live(installed.data);
		return { installed:installed.data.version, phase:'native', verified:true };
	});

	assert(ARGV[2] in ['online','offline'],'Missing authenticated delivery mode');
	const info = require('pt.version'), offline = ARGV[2] === 'offline';
	const index = channel.verify(io.read('channel.json',65536),io.read('channel.json.sig',1024),info.version);
	const bytes = channel.obtain(index.target,offline,offline ? null : require('pt.net').route());
	assert(length(bytes) === index.target.size && io.sha256(bytes) === index.target.sha256,'Unexpected release');
	const next = require('pt.archive').unpack(bytes);
	assert(next.data.version === info.version && next.data.revision === info.revision,'Unexpected release identity');
	return io.locked('switch',() => fresh.run(next,id,ARGV[0] === 'dry-run'));
}

try { print(io.stringify(run())); }
catch (e) {
	warn('Tweaker: '+substr(split(e.message,'\n')[0],0,480)+'\n');
	exit(1);
}

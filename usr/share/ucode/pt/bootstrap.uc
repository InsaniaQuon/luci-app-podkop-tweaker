'use strict';
// Invoked from the privately staged, authenticated release by the common
// Terminal/GUI launcher. These are local files, never caller-selected URLs.
import * as fs from 'fs';
const io = require('pt.io'), migrate = require('pt.migrate');
function prepare() {
	const dir = fs.getcwd();
	assert(ARGV[0] in ['install','dry-run'] && require('pt.jobs').valid(ARGV[1]),'Invalid bootstrap request');
	assert(io.stat(dir)?.mode === 0700 && io.stat(dir).uid === 0,'Private bootstrap directory required');
	assert(!require('pt.recovery').pending(),'Pending recovery must finish first');
	const version = migrate.source(), route = require('pt.legacy').route(version);
	const input = { id:ARGV[1], dry:ARGV[0] == 'dry-run' };
	if (route === 'native') return input;
	assert(ARGV[2] in ['online','offline'],'Missing authenticated delivery mode');
	const channel = require('pt.channel'), offline = ARGV[2] === 'offline';
	const index = channel.verify(io.read('channel.json',65536),io.read('channel.json.sig',1024),
		require('pt.version').version);
	const proxy = offline ? null : require('pt.net').route();
	input.target = index.target;
	input.payload = channel.obtain(input.target,offline,proxy);
	if (route === 'bridge' || version === '4.17.0') {
		input.pin = index.bridge;
		input.bridge = channel.obtain(input.pin,offline,proxy);
	}
	if (version !== '4.16.0' && version !== '4.17.0' && route in ['bridge','migration']) {
		input.priorPin = assert(index.sources[version],'Missing exact installed release');
		input.prior = channel.obtain(input.priorPin,offline,proxy);
	}
	return input;
}

try {
	print(io.stringify(migrate.run(prepare())));
} catch (e) {
	// Report one bounded diagnostic to the waiting CLI/bridge without printing
	// the interpreter stack, command arguments or parsed configuration values.
	warn('Tweaker: '+substr(split(e.message,'\n')[0],0,480)+'\n');
	exit(1);
}

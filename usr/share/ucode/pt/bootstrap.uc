'use strict';
// Invoked from the privately staged, authenticated release by the common
// Terminal/GUI launcher. These are local files, never caller-selected URLs.
import * as fs from 'fs';
const io = require('pt.io'), migrate = require('pt.migrate');
const dir = fs.getcwd();
assert(ARGV[0] in ['install','dry-run'] && require('pt.jobs').valid(ARGV[1]),'Invalid bootstrap request');
assert(io.stat(dir)?.mode === 0700 && io.stat(dir).uid === 0,'Private bootstrap directory required');
assert(!require('pt.recovery').pending(),'Pending recovery must finish first');
const version = migrate.source(), route = require('pt.legacy').route(version);
const input = { id:ARGV[1], dry:ARGV[0] == 'dry-run' };
const index = route === 'native' ? null : io.decode(io.read('channel.json',65536));
if (route !== 'native') {
	input.target = require('pt.update').asset(index.target);
	input.payload = io.read('app.tar.gz',2097152);
}
if (route == 'bridge' || version === '4.17.0') {
	input.bridge = io.read('bridge.gz',512000);
	input.pin = index.bridge;
}
if (version !== '4.16.0' && version !== '4.17.0' && route in ['bridge','migration']) {
	input.priorPin = index.sources?.[version];
	input.prior = io.read('prior.gz',512000);
}
print(io.stringify(migrate.run(input)));

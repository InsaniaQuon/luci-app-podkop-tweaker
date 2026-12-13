'use strict';
const io = require('pt.io');

function tag(version) {
	assert(type(version) == 'string');
	return replace(replace(version, /^v/, ''), '-pdk-r', '-r');
}

function parts(input) {
	const version = tag(input);
	const m = type(version) == 'string' && match(version, /^([0-9]+)\.([0-9]+)\.([0-9]+)-r([0-9]+)$/);
	assert(m && length(version) <= 48, 'Expected X.Y.Z-rN');
	const values = map(slice(m, 1), v => int(v, 10));
	for (let n in values) assert(n <= 999999, 'Unsupported version');
	assert(`${values[0]}.${values[1]}.${values[2]}-r${values[3]}` === version, 'Invalid version');
	return values;
}

function base(version) {
	assert(type(version) == 'string');
	const v = replace(version, /^v/, '');
	assert(match(v, /^[0-9]+\.[0-9]+\.[0-9]+$/), 'Expected X.Y.Z');
	parts(v + '-r0');
	return v;
}

function compare(a, b) {
	const left = parts(a), right = parts(b);
	for (let i, n in left) if (n != right[i]) return n > right[i] ? 1 : -1;
	return 0;
}

function inspect(raw) {
	const lines = split(raw, '\n');
	const version = assert(match(lines[0], /^sing-box version ([^[:space:]]+)/), 'No sing-box version')[1];
	let tags = '', features = '';
	for (let line in lines) {
		if (index(line, 'Tags:') == 0) tags = trim(substr(line, 5));
		if (index(line, 'Features:') == 0) features = trim(substr(line, 9));
	}
	const names = split(replace(tags, /[[:space:]]/g, ''), ',');
	const flavor = 'podkop_full' in names ? 'full' : 'podkop_slim' in names ? 'slim' : null;
	return { version, tags, features, flavor, installed: !!flavor };
}

function binary() {
	const result = io.exec(['/usr/bin/sing-box','version'], 5);
	assert(result.success, 'Cannot read installed sing-box build');
	return inspect(result.output);
}

function mask() {
	const build = binary();
	assert(build.installed && compare(build.version, '1.14.6-r30') >= 0 &&
		'dialer.finalmask' in split(replace(build.features, /[[:space:]]/g, ''), ','),
		'Enabling FinalMask requires podkop-engine 1.14.6-r30 or newer with dialer.finalmask');
}

return { inspect, binary, parts, compare, mask, tag, base };

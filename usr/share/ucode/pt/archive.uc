'use strict';
const io = require('pt.io'), builds = require('pt.builds');
const limit = 2097152, expanded = 8388608, metadata = 131072, count = 512;
const stream = expanded + count * 1024 + 10240;
const versionPath = 'usr/share/ucode/pt/version.uc', defaults = 'etc/config/podkop-tweaker';
const executables = ['etc/init.d/pt-subscription-sync','usr/bin/pt-auto-update'];
const required = [defaults, ...executables, versionPath,
	'usr/share/luci/menu.d/luci-app-podkop-tweaker.json',
	'usr/share/rpcd/acl.d/luci-app-podkop-tweaker-v5.json','usr/share/rpcd/ucode/podkop-tweaker',
	'www/luci-static/resources/view/pt/main.js','www/luci-static/resources/pt/common.css',
	'www/luci-static/resources/pt/common.js','www/luci-static/resources/pt/jobs.js',
	...map(['config','stubby','singbox','diagnostics','subscriptions','argon','import_export','system_info','update','about'],
		page => `www/luci-static/resources/pt/pages/${page}.js`),
	...map(['http','api','io','automation','worker','restart','web','generator','archive','update','install','recovery',
		'guard','schema','bootstrap','channel'],
		name => `usr/share/ucode/pt/${name}.uc`)];

function allowed(path) {
	return type(path) == 'string' && length(path) <= 100 && (path in required ||
		!!match(path,/^usr\/share\/ucode\/pt\/[a-z][a-z0-9_]*\.uc$/) ||
		!!match(path,/^www\/luci-static\/resources\/pt\/(pages\/)?[a-z][a-z0-9_]*\.(js|css)$/));
}

function version(value) {
	assert(builds.base(value) === value && index(value,'5.') === 0, 'Expected a canonical 5.x version');
	return value;
}

function manifest(raw) {
	assert(length(raw) <= metadata, 'Oversized manifest');
	const data = io.decode(raw), entries = {};
	assert(data?.format === 1 && type(data.files) == 'array' && length(data.files) < count &&
		type(data.revision) == 'int' && data.revision > 0 && data.revision <= 999999, 'Unsupported manifest');
	version(data.version);
	let total = length(raw);
	for (let row in data.files) {
		const p = row?.path;
		assert(allowed(p) && !exists(entries,p), 'Unexpected or duplicate application path');
		assert(row.kind === (p === defaults ? 'default' : 'code') &&
			row.mode === (p in executables ? 0755 : 0644) && type(row.size) == 'int' &&
			row.size > 0 && row.size <= limit && type(row.sha256) == 'string' && match(row.sha256,/^[a-f0-9]{64}$/),
			'Invalid file metadata: ' + p);
		entries[p] = row;
		total += row.size;
	}
	assert(total <= expanded, 'Expanded payload too large');
	for (let p in required) assert(entries[p], 'Missing application file: ' + p);
	return { raw, data, entries, total };
}

// Accept the one reproducible USTAR layout emitted by tools/build.py. No
// filesystem extraction, extended headers, aliases, links or device entries.
const zeros = hexdec(sprintf('%020480d',0));
function header(name, size, mode) {
	const prefix = name + substr(zeros,0,100-length(name)) + sprintf('%07o',mode) + '\x00' +
		'0000000\x000000000\x00' + sprintf('%011o',size) + '\x0000000000000\x00';
	const suffix = '0' + substr(zeros,0,100) + 'ustar\x0000' + substr(zeros,0,247);
	let sum = 8*32;
	for (let s in [prefix,suffix]) for (let i=0; i<length(s); i++) sum += ord(s,i);
	return prefix + sprintf('%06o',sum) + '\x00 ' + suffix;
}

function parse(tar) {
	assert(length(tar) >= 10240 && length(tar) <= stream && length(tar)%10240 === 0, 'Invalid archive length');
	let offset = 0;
	function member(path,size,mode) {
		assert(substr(tar,offset,512) === header(path,size,mode), 'Invalid USTAR header: ' + path);
		offset += 512;
		const raw = substr(tar,offset,size), pad = (512-size%512)%512;
		offset += size;
		assert(length(raw) === size && substr(tar,offset,pad) === substr(zeros,0,pad), 'Truncated or nonzero padding');
		offset += pad;
		return raw;
	}
	const field = substr(tar,124,11);
	assert(match(field,/^[0-7]{11}$/) && int(field,8) <= metadata, 'Invalid manifest header');
	const result = manifest(member('manifest.json',int(field,8),0644)), files = {};
	for (let row in result.data.files) {
		const raw = member(row.path,row.size,row.mode);
		assert(io.sha256(raw) === row.sha256 && index(raw,'\x00') < 0 && index(raw,'\r') < 0,
			'Payload differs from manifest: ' + row.path);
		files[row.path] = raw;
	}
	const end = length(tar)-offset;
	assert(end >= 1024 && end < 11264 && substr(tar,offset) === substr(zeros+zeros,0,end), 'Invalid end of archive');
	const identity = `'use strict';\nreturn { version: '${result.data.version}', revision: ${result.data.revision} };`;
	assert(files[versionPath] in [identity,identity+'\n'], 'Version module disagrees with manifest');
	return { ...result, files };
}

function inflate(bytes) {
	assert(type(bytes) == 'string' && length(bytes) >= 18 && length(bytes) <= limit &&
		substr(bytes,0,4) === '\x1f\x8b\x08\x00', 'Invalid or oversized gzip payload');
	let expected = 0;
	for (let i=0; i<4; i++) expected = expected * 256 + ord(bytes,length(bytes)-1-i);
	assert(expected > 0 && expected <= stream, 'Invalid gzip size');
	return io.temporary('/tmp',dir => {
		const path = dir + '/archive.gz';
		io.exclusive(path,bytes);
		const decoded = io.exec(['/bin/gzip','-dc',path],20,expected);
		assert(decoded.success && length(decoded.output) === expected, 'Cannot verify compressed payload');
		return decoded.output;
	});
}

// All incoming archives carry a signed manifest. Installed records and
// recovery snapshots use their own ownership checks.
function unpack(bytes) {
	const next = parse(inflate(bytes));
	require('pt.channel').verifyManifest(next);
	return next;
}

return { allowed, version, manifest, parse, unpack, defaults, required, limit, expanded, metadata };

'use strict';
const io = require('pt.io'), archive = require('pt.archive'), builds = require('pt.builds');
const ctrl = 'usr/lib/lua/luci/controller/podkop-tweaker.lua', entry = 'usr/lib/lua/podkop-tweaker/bridge.lua';
const fixed = [ctrl,'usr/lib/lua/pt-auto-update.lua','usr/lib/lua/pt-subs-lib.lua',
	'usr/share/luci/menu.d/luci-app-podkop-tweaker.json','usr/share/rpcd/acl.d/luci-app-podkop-tweaker.json',
	'etc/config/podkop-tweaker','etc/config/podkop-fragment','etc/init.d/podkop-fragment','usr/bin/podkop-fragment-patch.sh'];
const baseline = '23e615db38fe07dbaef12e1030ea7a4fcb8cd835c9004a3edb84ca8e8719f33c';
const bridge = '4.17.0';

function route(v) {
	if (v === null) return 'fresh';
	assert(type(v) == 'string' && builds.base(v) === v, 'Cannot determine installed version');
	assert(builds.compare(v+'-r0','4.16.0-r0') >= 0, 'Unsupported installation: requires 4.16.0 or later');
	if (builds.compare(v+'-r0',bridge+'-r0') < 0) return 'bridge';
	return index(v,'4.') === 0 ? 'migration' : 'native';
}

function identity(raw) {
	const lines = filter(split(raw,'\n'),line => !!match(line,/^[ \t]*local[ \t]+APP_VERSION[ \t=]/));
	const value = length(lines) === 1 && match(lines[0],/^local APP_VERSION = "([0-9.]+)"[ \t]*$/)?.[1];
	assert(type(value) === 'string' && index(value,'4.') === 0, 'Invalid 4.x controller');
	route(value);
	return value;
}

function allowed(p) {
	return p in fixed || !!match(p,/^usr\/lib\/lua\/podkop-tweaker\/[a-z0-9_]+\.lua$/) ||
		!!match(p,/^usr\/lib\/lua\/luci\/view\/podkop-tweaker\/[a-z0-9-]+\.htm$/) ||
		!!match(p,/^www\/luci-static\/resources\/podkop-tweaker\/[a-z0-9-]+\.(css|js)$/);
}

function text(s) {
	const i = index(s,'\x00');
	if (i < 0) return s;
	assert(substr(s,i) === substr(hexdec(sprintf('%0200d',0)),0,length(s)-i), 'Ambiguous legacy header');
	return substr(s,0,i);
}

// 4.x CI emits short GNU/USTAR names and explicit directory members. Decode
// only regular application files, in memory, after authenticating the asset.
function parse(tar,expected) {
	const files = {}, seen = {}, empty = hexdec(sprintf('%01024d',0));
	let n = 0, offset = 0, size = 0;
	while (offset < length(tar)) {
		const h = substr(tar,offset,512);
		if (h === empty) break;
		assert(length(h) === 512 && ++n <= 256 && substr(h,257,5) === 'ustar' &&
			substr(h,157,100) === substr(empty,0,100) && substr(h,345) === substr(empty,345),'Unsupported 4.x header');
		const raw = text(substr(h,0,100)), path = replace(replace(raw,/^\.\//,''),/\/$/,'');
		const typeflag = substr(h,156,1), field = substr(h,124,11);
		let sum = 0;
		for (let i=0; i<512; i++) sum += i >= 148 && i < 156 ? 32 : ord(h,i);
		assert(match(field,/^[0-7]{11}$/) && substr(h,148,8) === sprintf('%06o',sum)+'\x00 ', 'Invalid 4.x checksum');
		const bytes = int(field,8);
		assert(!exists(seen,path) && bytes <= 1048576 && length(path) <= 100,'Invalid 4.x archive entry');
		seen[path] = true;
		offset += 512;
		if (typeflag == '5') {
			assert(!bytes && (path === '' || (match(path,/^[a-zA-Z0-9_\/.-]+$/) && index(path,'..') < 0)));
			continue;
		}
		assert(typeflag == '0' && allowed(path) && bytes > 0 && substr(raw,-1) != '/','Not a 4.x application file');
		const data = substr(tar,offset,bytes);
		size += bytes;
		assert(length(data) === bytes && size <= 4194304 && index(data,'\x00') < 0);
		files[path] = data;
		const pad = (512-bytes%512)%512;
		offset += bytes;
		assert(substr(tar,offset,pad) === substr(empty,0,pad));
		offset += pad;
	}
	assert(offset+1024 <= length(tar) && length(tar)%512 === 0);
	for (;offset<length(tar);offset+=512) assert(substr(tar,offset,512) === empty,'Unexpected trailing archive data');
	for (let p in fixed) assert(files[p], 'Incomplete legacy inventory: ' + p);
	assert(identity(files[ctrl]) === expected && length(files) >= 54,'Wrong legacy version');
	if (route(expected) == 'migration') assert(files[entry] && index(files[ctrl],'api_bridge_status') >= 0 &&
		index(files[ctrl],'api_upgrade_to_5') >= 0,'Missing compatibility entry');
	return files;
}

function unpack(bytes,pin) {
	assert(type(pin) === 'object' && type(bytes) === 'string' && pin.version === builds.base(pin.version) &&
		index(pin.version,'4.') === 0 && pin.size === length(bytes) && pin.size <= 512000 &&
		io.sha256(bytes) === pin.sha256,'Missing or incorrect 4.x archive');
	const name = `luci-app-podkop-tweaker-v${pin.version}.tar.gz`;
	assert(pin.name === name && pin.url === `https://github.com/InsaniaQuon/luci-app-podkop-tweaker/releases/download/v${pin.version}/${name}`,
		'Expected an exact-tag bridge asset');
	return parse(archive.inflate(bytes,true),pin.version);
}

// 4.16.0 has an embedded inventory digest. For any other supported 4.x,
// verify the exact source inventory before touching a single installed file.
function inputs(version, input) {
	const kind = route(version);
	if (kind in ['fresh','native']) return {};
	let target, prior;
	if (kind === 'bridge' || version === bridge) {
		assert(input.pin?.version === bridge,'Missing exact bridge');
		target = unpack(input.bridge,input.pin);
	}
	if (version === '4.16.0' || version === bridge) prior = target;
	else {
		assert(input.priorPin?.version === version,'Missing exact installed release');
		prior = unpack(input.prior,input.priorPin);
	}
	return {target,prior};
}

function inventory(version,files,read) {
	const old = {}, list = [];
	for (let p in sort(keys(files))) {
		if (index(p,'etc/config/') === 0 || (version === '4.16.0' && p === entry)) continue;
		const current = read('/'+p);
		assert(current.type === 'file','Missing legacy file: '+p);
		if (version !== '4.16.0') assert(current.hash === io.sha256(files[p]),'Modified legacy file: ' + p);
		push(list,current.hash+'  '+p+'\n');
		old[p] = current;
	}
	if (version === '4.16.0') assert(io.sha256(join('',list)) === baseline,'Modified 4.16.0 code; review before migration');
	return old;
}

return { route, identity, parse, unpack, inputs, inventory, bridge, ctrl, entry, allowed };

'use strict';
// The installed release key authorizes both the Git index and offline manifests.
const io = require('pt.io'), net = require('pt.net'), builds = require('pt.builds');
const repo = 'InsaniaQuon/luci-app-podkop-tweaker';
const key = 'untrusted comment: Podkop Tweaker 5.x release index\nRWSUWis0o378KI2uXNQ2YpNrLmIih+o5UWpg+Evdj+Y7vS1uHyUjFV8H\n';
const kit = '/root/pt-tweaker-upgrade';

function latest(rows, includeClassic) {
	assert(type(rows) === 'array' && length(rows) <= 5, 'Invalid release list');
	let newest;
	for (let row in rows) {
		if (row?.draft !== false || type(row.tag_name) !== 'string' ||
			!match(row.tag_name,/^v[45]\.(0|[1-9][0-9]{0,5})\.(0|[1-9][0-9]{0,5})$/)) continue;
		if (index(row.tag_name,'v4.') === 0 && (includeClassic !== true || row.prerelease !== false)) continue;
		const version = builds.base(row.tag_name);
		if (!newest || builds.compare(version+'-r0',newest+'-r0') > 0) newest = version;
	}
	return assert(newest,includeClassic ? 'No published Tweaker release' : 'No published Tweaker 5.x release');
}

function classic(asset, v) {
	assert(type(v) === 'string' && index(v,'4.') === 0 && builds.base(v) === v &&
		builds.compare(v+'-r0','4.16.0-r0') >= 0 && asset?.version === v &&
		require('pt.packages').valid(asset,repo,'v'+v,`luci-app-podkop-tweaker-v${v}.tar.gz`,512000),
		'Invalid 4.x channel asset');
}

function validate(data, expected) {
	assert(data?.format === 1 && data.channel === 'tweaker-5' && type(data.sources) === 'object' &&
		length(data.sources) <= 32,'Unsupported Tweaker index');
	const target = require('pt.update').asset(data.target);
	assert(expected == null || target.version === expected,'Release tag and signed index disagree');
	assert(require('pt.packages').valid(data.migrator,repo,'v'+target.version,'migrator.json',1048576),
		'Invalid migrator descriptor');
	classic(data.bridge,'4.17.0');
	for (let version, asset in data.sources) {
		assert(!(version in ['4.16.0','4.17.0']),'Ambiguous source release');
		classic(asset,version);
	}
	return data;
}

function signed(raw, signature) {
	return io.temporary('/tmp',dir => {
		const message = dir+'/message', sig = message+'.sig', pub = dir+'/release.pub';
		io.exclusive(message,raw);
		io.exclusive(sig,signature);
		io.exclusive(pub,key);
		return io.exec(['/usr/bin/usign','-V','-q','-p',pub,'-m',message,'-x',sig],5,1024).success === true;
	});
}

function verify(raw, signature, expected) {
	assert(type(raw) === 'string' && length(raw) && length(raw) <= 65536 &&
		type(signature) === 'string' && length(signature) && length(signature) <= 1024,'Invalid signed metadata');
	assert(signed(raw,signature),'Tweaker index signature verification failed');
	return validate(io.decode(raw),expected);
}

// Format 1 signs the original compact JSON through the final LF. Remove only
// the exact last field emitted by build.py; never reserialize untrusted JSON.
function verifyManifest(next) {
	const sig = next.data.signature;
	assert(sig != null, 'Missing archive signature');
	assert(type(sig) === 'string' && length(sig) === 100 && match(sig,/^[A-Za-z0-9+\/]{99}=$/),
		'Invalid archive signature');
	const bytes = b64dec(sig), suffix = `,"signature":"${sig}"}\n`;
	assert(length(bytes) === 74 && substr(bytes,0,2) === 'Ed' && b64enc(bytes) === sig &&
		substr(next.raw,-length(suffix)) === suffix, 'Invalid archive signature');
	const message = substr(next.raw,0,-length(suffix)) + '}\n';
	assert(signed(message,`untrusted comment: Tweaker manifest\n${sig}\n`),
		'Archive signature verification failed');
}

function release(proxy, includeClassic) {
	function get(url,limit) {
		const result = net.fetch(url,{proxy,secure:true,release:true,seconds:20,limit});
		return assert(result.data,result.error ?? 'Cannot download Tweaker release metadata');
	}
	const rows = io.decode(get(`https://api.github.com/repos/${repo}/releases?per_page=5`,262144));
	const version = latest(rows,includeClassic);
	// Before the first native release, System Information can compare against
	// a public classic tag. It has no install descriptor or download authority.
	if (index(version,'4.') === 0) return { classic_version:version };
	const url = `https://github.com/${repo}/releases/download/v${version}/channel.json`;
	return verify(get(url,65536),get(url+'.sig',1024),version).target;
}

// An administrator can pre-position a signed kit. It never substitutes for
// the online Git channel, nor can a browser choose a local path.
function obtain(asset, offline, proxy) {
	if (offline) {
		const dir = io.stat(kit);
		assert(dir?.type === 'directory' && dir.uid === 0 && dir.mode === 0700,'Unsafe offline kit');
		const raw = io.read(kit+'/'+asset.name,asset.size);
		assert(length(raw) === asset.size && io.sha256(raw) === asset.sha256,'Offline asset mismatch');
		return raw;
	}
	return io.temporary('/tmp',dir => {
		net.download(dir+'/asset',asset,proxy,90);
		return io.read(dir+'/asset',asset.size);
	});
}

return { latest, validate, verify, verifyManifest, release, obtain };

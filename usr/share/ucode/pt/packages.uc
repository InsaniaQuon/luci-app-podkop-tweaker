'use strict';
const io = require('pt.io'), builds = require('pt.builds'), net = require('pt.net');
const engine = 'podkop-net/podkop-engine', argon = 'jerrykuku/luci-theme-argon', podkop = 'itdoginfo/podkop';
const theme = 'luci-theme-argon', compat = 'luci-app-argon-config';

function inventory() {
	const query = io.exec(['apk','query','--from','installed','--installed','--fields','name,version,arch,status',
		'--format','json','--match','name','*'], 5, 524288);
	assert(query.success, 'Cannot read installed packages');
	const rows = io.decode(query.output), result = {};
	assert(type(rows) == 'array' && length(rows), 'Invalid APK inventory');
	for (let row in rows) {
		const name = row.name;
		assert(type(name) == 'string' && !exists(result, name) && type(row.version) == 'string' &&
			type(row.arch) == 'string', 'Invalid or ambiguous APK record');
		result[name] = { version: row.version, arch: row.arch, healthy: row.status === 'installed' ||
			(type(row.status) == 'array' && length(row.status) == 1 && row.status[0] === 'installed') };
	}
	return result;
}

function github(repo, tag, proxy) {
	assert(repo in [engine,argon,podkop]);
	if (tag) assert(tag === 'v' + builds.tag(tag) && builds.parts(tag));
	const path = tag ? 'tags/' + tag : 'latest';
	const r = net.fetch(`https://api.github.com/repos/${repo}/releases/${path}`,
		{ secure: true, seconds: 20, limit: 524288, proxy });
	assert(!r.error, `Cannot check ${repo}: ${r.error} (${r.code ?? 'unknown'})`);
	const value = io.decode(r.data);
	assert(value?.draft === false && value.prerelease === false && type(value.tag_name) == 'string' &&
		(!tag || value.tag_name === tag) && type(value.assets) == 'array', 'Unexpected GitHub release');
	return value;
}

function valid(asset, repo, tag, name, cap) {
	return asset?.name === name && type(asset.size) == 'int' && asset.size > 0 && asset.size <= cap &&
		type(asset.sha256) == 'string' && !!match(asset.sha256, /^[0-9a-f]{64}$/) &&
		asset.url === `https://github.com/${repo}/releases/download/${tag}/${name}`;
}

function descriptor(a, repo, tag, name, cap) {
	const item = { name: a.name, size: a.size, url: a.browser_download_url,
		sha256: match(a.digest ?? '', /^sha256:([a-f0-9]{64})$/)?.[1] };
	assert(valid(item, repo, tag, name, cap), 'Invalid asset: ' + name);
	return item;
}

function owns(name) {
	return name in [theme,compat] || (length(name) <= 80 && !!match(name, /^luci-i18n-argon-config-[a-z][a-z0-9-]*$/));
}

function themeRelease(release) {
	const tag = release.tag_name;
	assert(tag === 'v' + builds.base(tag));
	const found = {};
	let version;
	for (let a in release.assets) {
		const m = match(a.name, /^(luci[a-z0-9-]+)-([0-9]+\.[0-9]+\.[0-9]+-r[0-9]+)\.apk$/);
		if (!m || !owns(m[1]) || index(m[2], substr(tag, 1) + '-r') !== 0) continue;
		builds.parts(m[2]);
		found[m[2]] ??= {};
		assert(!exists(found[m[2]], m[1]), 'Duplicate Argon APK');
		found[m[2]][m[1]] = descriptor(a, argon, tag, a.name, 2097152);
		if (m[1] === theme && (!version || builds.compare(m[2],version) > 0)) version = m[2];
	}
	assert(version, 'Missing Argon theme APK');
	return { version, tag, packages: found[version] };
}

function validateTheme(release) {
	const v = release.version;
	assert(builds.parts(v) && builds.tag(v) === v && release.tag === 'v' + split(v, '-')[0] &&
		type(release.packages) == 'object' && length(release.packages) <= 32 && release.packages[theme]);
	for (let name, a in release.packages)
		assert(owns(name) && valid(a, argon, release.tag, `${name}-${v}.apk`, 2097152), 'Invalid Argon plan');
}

function steps(release, installed) {
	validateTheme(release);
	const v = release.version, current = installed[theme].version;
	assert(builds.compare(current,'2.4.4-r0') >= 0 && builds.compare(current,v) <= 0, 'Unsupported Argon transition');
	const todo = [];
	if (installed[compat] && builds.parts(v)[0] >= 3 && builds.parts(installed[compat].version)[0] < 3)
		push(todo, compat);
	if (builds.compare(current,v) < 0) push(todo, theme);
	for (let name in sort(keys(installed))) {
		if (!owns(name) || name in [theme,compat]) continue;
		const installedVersion = installed[name].version;
		if (installedVersion in ['0','unknown'] || builds.compare(installedVersion,v) < 0) push(todo, name);
	}
	for (let name in todo) assert(release.packages[name], `Missing Argon APK: ${name}`);
	return todo;
}

return { inventory, github, valid, descriptor, engine, argon, podkop, owns, theme, compat,
	themeRelease, validateTheme, steps };

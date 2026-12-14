'use strict';
import * as fs from 'fs';
const io = require('pt.io'), net = require('pt.net'), builds = require('pt.builds');
const pkg = require('pt.packages'), service = require('pt.service');
const cap = 33554432;

function name(flavor) {
	assert(flavor in ['full','slim']);
	return flavor === 'full' ? 'podkop-engine-full' : 'podkop-engine';
}

function opposite(flavor) { return flavor === 'full' ? 'slim' : 'full'; }

function installed(binary, packages) {
	if (!binary.installed) return { installed: false };
	const f = { installed: true, version: binary.version, flavor: binary.flavor };
	const item = packages[name(f.flavor)];
	if (!item?.healthy || packages[name(opposite(f.flavor))] || item.version !== builds.tag(f.version) ||
		item.arch === 'noarch' || !match(item.arch, /^[a-z0-9_-]+$/))
		return { ...f, error: 'Engine binary and installed package disagree' };
	builds.parts(f.version);
	return { ...f, arch: item.arch };
}

function assetName(tag, facts) {
	assert(tag === 'v' + builds.tag(tag) && builds.parts(tag) && match(facts.arch, /^[a-z0-9_-]+$/));
	return `${name(facts.flavor)}_${substr(tag,1)}_openwrt_${facts.arch}.apk`;
}

function asset(release, facts) {
	const tag = release.tag_name, wanted = assetName(tag, facts);
	const list = filter(release.assets, a => a.name === wanted);
	assert(length(list) == 1, 'No unique engine asset for this device');
	return { ...pkg.descriptor(list[0], pkg.engine, tag, wanted, cap), tag };
}

function previous(atom, current) {
	let best;
	const entries = match(atom, /<id>tag:github\.com,2008:Repository\/[0-9]+\/(v[0-9]+\.[0-9]+\.[0-9]+-r[0-9]+)<\/id>/g);
	assert(length(entries), 'No engine release identifiers');
	for (let row in entries)
		if (builds.compare(row[1], current) < 0 && (!best || builds.compare(row[1],best) > 0)) best = row[1];
	return best;
}

function discover(facts, proxy) {
	const latest = asset(pkg.github(pkg.engine, null, proxy), facts);
	const result = { latest };
	try {
		const atom = net.fetch(`https://github.com/${pkg.engine}/releases.atom`,
			{ secure: true, release:true, proxy, seconds: 20, limit: 1048576 });
		const older = previous(assert(atom.data, atom.error ?? 'Cannot fetch engine history'), facts.version);
		if (older) result.rollback = asset(pkg.github(pkg.engine, older, proxy), facts);
	} catch (e) { result.rollback_error = e.message; }
	return result;
}

function display(tag) { return replace(builds.tag(tag), '-r', '-pdk-r'); }

function target(facts, which, desc) {
	assert(facts.installed && !facts.error && which in ['latest','rollback','switch'] && desc, 'Invalid engine target');
	const flavor = which === 'switch' ? opposite(facts.flavor) : facts.flavor;
	const order = builds.compare(desc.tag, facts.version);
	assert(order === (which === 'switch' ? 0 : which === 'latest' ? 1 : -1), 'Wrong engine version direction');
	assert(pkg.valid(desc, pkg.engine, desc.tag, assetName(desc.tag, { ...facts, flavor }), cap), 'Invalid engine asset');
	return { version: display(desc.tag), flavor, arch: facts.arch };
}

function proof(expected, actual, restart, observed, executable) {
	const version_match = !!(actual.installed && !actual.error && expected.version === actual.version);
	const flavor_match = expected.flavor === actual.flavor && expected.arch === actual.arch;
	const restarted = !!(restart.success && restart.command_result_known && restart.command_exit_code === 0 &&
		service.changed(restart, observed) && executable);
	return { success: version_match && flavor_match && restarted, version_match, flavor_match, restarted,
		version_after: actual.version, flavor_after: actual.flavor, instance: observed.instance };
}

function verify(expected, restart) {
	const binary = fs.stat('/usr/bin/sing-box');
	const actual = installed(builds.binary(), pkg.inventory());
	let result;
	for (let n = 0; n < 30; n++) {
		const live = service.status('singbox');
		const exe = live.instance ? fs.stat('/proc/' + live.pid + '/exe') : null;
		result = proof(expected, actual, restart, live, !!(exe && binary && exe.inode === binary.inode &&
			exe.dev.major === binary.dev.major && exe.dev.minor === binary.dev.minor && io.identity(live.pid) === live.instance));
		if (result.success || !result.version_match || !result.flavor_match || !restart.previous_identity_known) break;
		sleep(2000);
	}
	return result;
}

function apply(params, progress) {
	const which = params.target, facts = installed(builds.binary(), pkg.inventory());
	assert(facts.installed && !facts.error && params.version === facts.version && params.flavor === facts.flavor &&
		params.arch === facts.arch && which in ['latest','rollback','switch'], 'Engine inventory changed; refresh');
	const proxy = net.route();
	const desc = which === 'switch'
		? asset(pkg.github(pkg.engine, 'v' + builds.tag(facts.version), proxy), { ...facts, flavor: opposite(facts.flavor) })
		: require('pt.system').cached('engine', facts)?.[which];
	const expected = target(facts, which, desc);
	assert(expected.version === params.expected, 'Release changed; repeat the check');
	return io.temporary('/tmp', dir => {
		const file = dir + '/engine.apk';
		if (progress) progress('download');
		net.download(file, desc, proxy);
		return io.locked('podkop', () => {
			const now = installed(builds.binary(), pkg.inventory());
			assert(!now.error && now.version === facts.version && now.arch === facts.arch && now.flavor === facts.flavor,
				'Engine changed during download');
			net.verify(file, desc);
			const cmd = ['apk','add','--allow-untrusted',file];
			if (which === 'switch') push(cmd, '!' + name(facts.flavor));
			if (progress) progress('install');
			const apk = io.exec(cmd, 120, 524288);
			if (!apk.success) return { error: 'APK installation failed or unconfirmed', details: apk.details,
				unknown: true, command_exit_code: apk.code };
			try {
				if (progress) progress('restart');
				const restart = service.restart('podkop');
				if (progress) progress('verify');
				if (!restart.success) return { ...restart, applied: true, restart };
				const checked = verify(expected, restart);
				if (checked.success) return { ...checked, applied: true, restart };
				return { ...checked, applied: true, restart, unknown: true,
					error: 'Engine installed; version, flavor or new process could not be verified' };
			} catch (e) { return { applied: true, unknown: true, error: 'Engine verification failed', details: e.message }; }
		});
	});
}

return { installed, display, asset, previous, discover, target, proof, verify, apply };

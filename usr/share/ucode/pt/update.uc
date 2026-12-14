'use strict';
import * as fs from 'fs';
const io = require('pt.io'), archive = require('pt.archive'), install = require('pt.install');
const info = require('pt.version'), builds = require('pt.builds'), web = require('pt.web');
const path = '/tmp/pt-v5/upload.gz', repo = 'InsaniaQuon/luci-app-podkop-tweaker';

function compare(version) {
	return builds.compare(archive.version(version)+'-r0',info.version+'-r0');
}

function policy(version, git, p) {
	const order = compare(version);
	assert(git ? p.reinstall == null && (p.force === '1' ? order < 0 : order > 0) :
		p.force == null && (p.reinstall === '1' ? order === 0 : order > 0),
		'Unsupported version or update direction');
}

function asset(data) {
	const version = archive.version(data.version), name = `luci-app-podkop-tweaker-v${version}.tar.gz`;
	assert(require('pt.packages').valid(data,repo,'v'+version,name,archive.limit), 'Invalid Tweaker release asset');
	return data;
}

// Only incoming local archives require the embedded signature. Git authenticates
// the exact archive through its signed index, including pre-signature releases.
function localArchive(bytes) {
	const next = archive.unpack(bytes);
	require('pt.channel').verifyManifest(next);
	return next;
}

function preview(p) {
	return io.locked('web-update',() => {
		assert(!require('pt.jobs').active('web') && !web.holding(), 'Web operation in progress');
		const digest = io.sha256(p.content);
		let next;
		try { next = localArchive(p.content); }
		catch (e) { return { error:'Cannot verify archive', details:e.message, signature_verified:false, digest }; }
		const cmp = compare(next.data.version);
		const diff = install.plan('',install.installed(''),next);
		io.publish(path,p.content,io.read(path,archive.limit,true));
		return { success:true, current_version:info.version, archive_version:next.data.version,
			same_version:cmp === 0, can_update:cmp > 0, changes:diff.counts, signature_verified:true, digest };
	});
}

function candidate(bytes,digest,version,git,p) {
	assert(io.sha256(bytes) === digest, 'Archive changed; repeat preview');
	const next = git ? archive.unpack(bytes) : localArchive(bytes);
	assert(next.data.version === version, 'Unexpected archive version');
	policy(version,git,p);
	return next;
}

function obtain(p,git) {
	if (!git) return candidate(io.read(path,archive.limit),p.digest,p.expected,false,p);
	// Re-verify signed metadata at use time; a request URL is only an
	// optimistic concurrency check, never the download authority.
	const net = require('pt.net'), proxy = net.route();
	const desc = asset(require('pt.channel').release(proxy));
	assert(desc.url === p.download_url && desc.version === p.expected && desc.sha256 === p.digest,
		'Release changed; repeat check');
	policy(desc.version,true,p);
	return io.temporary('/tmp',dir => {
		const file = dir+'/update.gz';
		net.download(file,desc,proxy,90);
		return candidate(io.read(file,archive.limit),desc.sha256,desc.version,true,p);
	});
}

function apply(p,git,progress) {
	if (progress) progress(git ? 'download' : 'verify');
	let next;
	try { next = obtain(p,git); }
	catch (e) { return { error:'Cannot validate update', details:e.message }; }
	if (progress) progress('install');
	const result = install.run(next,p.restart_id);
	if (result.success && !git && io.sha256(io.read(path,archive.limit,true) ?? '') === p.digest) fs.unlink(path);
	return result;
}

return { policy, asset, preview, candidate, apply };

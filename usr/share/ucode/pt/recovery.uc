'use strict';
import * as fs from 'fs';
// Also loaded from a device-local copy. Recovery must not depend on the
// installed application, the downloaded archive, LuCI, SSH or the network.
const source = fs.dirname(sourcepath()), io = loadfile(source + '/io.uc')();
const home = '/etc/podkop-tweaker-v5', active = home + '/pending.json';
const init = '/etc/init.d/pt-tweaker-recovery', link = '/etc/rc.d/S09pt-tweaker-recovery';
const target = '../init.d/pt-tweaker-recovery', cap = 4194304;
const boot = `#!/bin/sh
exec /usr/bin/ucode ${home}/guard.uc boot
`;
const helpers = ['io.uc','schema.uc','recovery.uc','guard.uc'];
const sync = '/etc/init.d/pt-subscription-sync';
const subscriptions = '/etc/config/podkop-tweaker-subs.json';
const legacy = ['web-update','argon-css','subscriptions','podkop','tweaker','stubby'];
const shared = '/var/lock/podkop-fragment.lock';

function pending() {
	// Phase changes and disarm replace/unlink the record atomically. A guard
	// can stat the old inode just as it opens the new one. Retry only the read.
	let raw;
	try { raw = io.read(active,4096,true); }
	catch (e) { raw = io.read(active,4096,true); }
	if (raw == null) return null;
	const ref = io.decode(raw);
	assert(match(ref.id,/^[a-f0-9]{32}$/) && ref.dir === home + '/' + ref.id && match(ref.attempt,/^[a-f0-9]{32}$/) &&
		match(ref.hash,/^[a-f0-9]{64}$/) && ref.slot in ['update','bridge','migration'] &&
		ref.phase in ['preparing','draining','writing']);
	return ref;
}

function flush() { assert(system(['/bin/sync'],15000) === 0, 'Cannot flush recovery state'); }

function phase(ref,from,to) {
	const old = io.read(active,4096), current = io.decode(old);
	assert(current.id === ref.id && current.attempt === ref.attempt && current.phase === from);
	io.publish(active,io.stringify({ ...current,phase:to }),old);
	flush();
}

function writing(ref) {
	phase(ref,'draining','writing');
}

function barriers(ref) {
	const paths = [shared];
	if (ref.slot !== 'update') {
		push(paths,'/var/lock/podkop-fragment-wrapper.lock');
		for (let key in legacy) push(paths,`/var/lock/podkop-tweaker-${key}.lock`);
	}
	return paths;
}

function block(ref) {
	const job = pending();
	assert(job?.id === ref.id && job.attempt === ref.attempt && job.phase === 'preparing');
	for (let path in barriers(ref)) {
		assert(fs.mkdir(path,0700),'Busy: ' + path);
		try { io.exclusive(path+'/pt-switch',ref.attempt); }
		catch (e) { fs.rmdir(path); die(e.message); }
	}
	phase(ref,'preparing','draining');
}

function release(ref) {
	for (let path in barriers(ref)) {
		if (io.stat(path)?.type !== 'directory') continue;
		const marker = path+'/pt-switch';
		if (io.read(marker,64,true) !== ref.attempt) continue;
		assert(fs.unlink(marker) && fs.rmdir(path),'Cannot release owned barrier: '+path);
	}
}

function parents(path, create) {
	assert(match(path,/^\/[a-zA-Z0-9._\/-]+$/) && length(path) <= 1024);
	let dir = '';
	for (let part in slice(split(fs.dirname(path),'/'),1)) {
		assert(part && part != '.' && part != '..');
		dir += '/' + part;
		if (!io.stat(dir)) {
			if (!create) continue;
			assert(fs.mkdir(dir,0755) && fs.chmod(dir,0755), 'Cannot create ' + dir);
		}
		assert(io.stat(dir)?.type === 'directory', 'Unsafe application directory: ' + dir);
	}
}

function read(path) {
	parents(path,false);
	const st = io.stat(path);
	if (!st) return { type:'absent' };
	assert(st.uid === 0 && st.gid === 0 && st.nlink === 1, 'Unexpected file owner or link: ' + path);
	if (st.type == 'link' || st.type == 'symlink') {
		assert(match(path,/\/etc\/rc\.d\/[SK][0-9]{2}(pt-subscription-sync|podkop-fragment)$/), 'Unexpected link: ' + path);
		const dest = assert(fs.readlink(path));
		assert(dest === '../init.d/'+substr(fs.basename(path),3), 'Unexpected boot link');
		return { type:'link', dest };
	}
	assert(st.type == 'file' && st.mode <= 0777 && st.size <= cap, 'Unsafe application file: ' + path);
	const raw = io.read(path,cap);
	return { type:'file', mode:st.mode, hash:io.sha256(raw), raw };
}

function facts(row) {
	const result = { ...row };
	delete result.raw;
	return result;
}

function same(a,b) {
	return a.type === b.type && a.mode === b.mode && a.hash === b.hash && a.dest === b.dest;
}

function snap(dir, changes, meta) {
	assert(!io.stat(dir) && fs.mkdir(dir,0700));
	io.directory(dir);
	const rows = [], seen = {};
	let size = 0;
	for (let i, change in changes) {
		const path = change.path;
		assert(!seen[path] && i < 1152, 'Duplicate recovery path');
		seen[path] = true;
		const current = read(path);
		assert(same(change.before,current), 'Changed before snapshot: ' + path);
		if (current.type == 'file') {
			size += length(current.raw);
			assert(size <= 33554432, 'Snapshot exceeds 32 MiB');
			io.exclusive(dir + '/' + i,current.raw);
		}
		const observe = !!change.observe;
		assert(!observe || same(current,change.after));
		push(rows,{ path, before:facts(current), after:facts(change.after), observe });
	}
	const raw = io.stringify({ rows, meta });
	assert(length(raw) <= 1048576);
	io.exclusive(dir + '/snapshot.json',raw);
	return { dir, hash:io.sha256(raw) };
}

function load(ref) {
	const dir = io.stat(ref.dir);
	assert(dir?.type === 'directory' && dir.uid === 0 && dir.mode === 0700, 'Missing or unsafe recovery directory');
	const raw = io.read(ref.dir + '/snapshot.json',1048576);
	assert(io.sha256(raw) === ref.hash, 'Invalid recovery record');
	const plan = io.decode(raw);
	for (let i, row in plan.rows) if (row.before.type === 'file')
		assert(io.sha256(io.read(ref.dir + '/' + i,cap)) === row.before.hash, 'Damaged recovery copy: ' + row.path);
	return plan;
}

function publish(path,current,next) {
	assert(same(read(path),current), 'Changed before commit: ' + path);
	if (same(current,next)) return;
	parents(path,true);
	if (next.type == 'absent') assert(fs.unlink(path), 'Cannot remove ' + path);
	else if (next.type == 'link') assert(current.type == 'absent' && fs.symlink(next.dest,path));
	else {
		assert(next.type == 'file' && io.sha256(next.raw) === next.hash);
		io.publish(path,next.raw,current.raw,next.mode);
	}
	assert(same(read(path),next), 'Readback mismatch: ' + path);
}

// A confirmed migration can be followed by a reboot, a subscription refresh
// or an explicit edit. Both receivers support this state. Pin the newer file
// only for an explicit rewind, never for a failed or incomplete installation.
function retainedState(ref) {
	const plan = load(ref);
	if (!plan.meta.version) return null;
	for (let row in plan.rows) {
		if (row.path !== subscriptions) continue;
		const current = read(subscriptions);
		if (same(current,row.after)) return null;
		assert(current.type === 'file' && current.mode === 0600 && length(current.raw) <= 1048576,
			'Unexpected subscription file before rewind');
		const schema = loadfile(source+'/schema.uc')();
		const state = schema.subscriptions(io.decode(current.raw));
		assert(state.version === 1,'Incompatible subscription state before rewind');
		if (exists(state,'.sync_inventory')) schema.inventory(state['.sync_inventory']);
		if (state.settings?.auto_update_interval)
			assert(match(state.settings.auto_update_start,/^([01][0-9]|2[0-3]):[0-5][0-9]$/),
				'Invalid subscription schedule before rewind');
		return facts(current);
	}
	return null;
}

function restore(ref) {
	const plan = load(ref);
	const keep = row => row.path === subscriptions && ref.kept;
	// Refuse unrelated edits and missing snapshot bytes before changing any file.
	for (let row in plan.rows) {
		if (row.observe && !keep(row)) continue;
		const current = read(row.path);
		assert(keep(row) ? same(current,ref.kept) : same(current,row.before) || same(current,row.after),
			'Rollback conflict: ' + row.path);
	}
	for (let i=length(plan.rows)-1; i>=0; i--) {
		const row = plan.rows[i];
		if (row.observe || keep(row)) continue;
		const current = read(row.path);
		if (same(current,row.before)) continue;
		assert(same(current,row.after), 'Rollback conflict: ' + row.path);
		const next = row.before;
		if (next.type == 'file') next.raw = io.read(ref.dir + '/' + i,cap);
		publish(row.path,current,next);
	}
	for (let row in plan.rows) if (!row.observe || keep(row))
		assert(same(read(row.path),keep(row) || row.before), 'Restore verification failed: ' + row.path);
	return plan.meta;
}

function disarm(id) {
	assert(pending()?.id === id && fs.unlink(active));
	flush();
	if (fs.readlink(link) === target) assert(fs.unlink(link));
	if (io.read(init,8192,true) === boot) assert(fs.unlink(init));
}

function protect(ref,slot,id) {
	assert(!pending(),'Unfinished installation: recovery required');
	if (!io.stat(init)) io.exclusive(init,boot,0755);
	assert(io.read(init,8192) === boot && io.stat(init).mode === 0755, 'Unexpected recovery init');
	if (!io.stat(link)) assert(fs.symlink(target,link));
	assert(fs.readlink(link) === target, 'Unexpected recovery boot link');
	flush();
	const pid = int(fs.readlink('/proc/self')), owner = assert(io.identity(pid));
	// A rewind reuses snapshot bytes, but never a previous monitor's identity.
	const attempt = io.randomID();
	const job = { ...ref, pid, owner, id, attempt, slot, phase:'preparing', deadline:time()+300 };
	io.publish(active,io.stringify(job),null);
	flush();
	const cmd = `trap '' HUP; /usr/bin/ucode ${home}/guard.uc watch ${attempt} </dev/null >/dev/null 2>&1 &`;
	const launched = system(['/bin/sh','-c',cmd],3000) === 0;
	for (let i=0; launched && i<50; i++) {
		if (io.read(ref.dir+'/ready',64,true) === attempt) return job;
		sleep(100);
	}
	disarm(id);
	die('Recovery monitor did not start');
}

function arm(changes, meta, slot, id) {
	assert(slot in ['update','bridge','migration'] && match(id,/^[a-f0-9]{32}$/));
	io.directory(home);
	assert(!pending(), 'Unfinished installation: recovery required');
	const ref = snap(home + '/' + id,changes,meta);
	load(ref);
	for (let file in helpers) {
		const raw = io.read(source + '/' + file,65536), path = home + '/' + file;
		io.publish(path,raw,io.read(path,65536,true));
	}
	return protect(ref,slot,id);
}

function fingerprint(ref, kept, verify) {
	const owned = filter(load(ref).rows,row => !row.observe);
	if (kept) assert(same(read(subscriptions),kept),'Subscription state changed before rewind');
	return io.sha256(io.stringify(map(owned,row => {
		const current = facts(read(row.path));
		if (kept && row.path === subscriptions) {
			assert(same(current,kept),'Subscription state changed before rewind');
			return row.after;
		}
		if (verify) assert(same(current,row.after),'Changed before confirmation: '+row.path);
		return current;
	})));
}

function finish(ref, state, evidence) {
	const current = pending();
	assert(current?.id === ref.id && current.attempt === ref.attempt && state in ['verified','restored']);
	if (state === 'verified') assert(current.phase === 'writing');
	const path = home + '/' + ref.slot + '.json', old = io.read(path,4096,true);
	const result = { ...current, state, boot_recovery:!!evidence?.early, fingerprint:fingerprint(ref,null,state === 'verified') };
	if (evidence?.web) result.web = evidence.web;
	io.publish(path,io.stringify(result),old);
	flush();
	release(ref);
	disarm(ref.id);
}

function command(args) {
	assert(io.exec(args,90,262144).success, 'Recovery command failed: ' + args[0]);
}

function rollback(id, early) {
	const ref = pending();
	if (ref?.id !== id) return;
	const meta = load(ref).meta;
	// Unlike installation, rewind only takes barriers in 'draining'. Until
	// 'writing' has been persisted it has not stopped a service or changed code.
	if (ref.phase === 'preparing' || (ref.rewind && ref.phase === 'draining')) {
		release(ref);
		disarm(ref.id);
		return;
	}
	if (!early) {
		if (io.stat(sync)) command([sync,'stop']);
		command(['/etc/init.d/uhttpd','stop']);
	}
	if (ref.phase === 'writing') restore(ref);
	if (!early) {
		for (let file in assert(fs.lsdir('/tmp')))
			if (match(file,/^luci-indexcache\.[0-9a-f]+\.json$/)) assert(fs.unlink('/tmp/'+file));
		if (meta.cron) command(['crontab','/etc/crontabs/root']);
		if (meta.sync) command([sync,'start']);
		command(['/etc/init.d/rpcd','reload']);
		command(['/etc/init.d/uhttpd','start']);
		assert(io.exec(['ubus','-t','10','wait_for','session','luci'],12).success, 'LuCI recovery unconfirmed');
		if (meta.sync) command([sync,'running']);
		command(['/etc/init.d/uhttpd','running']);
	}
	finish(ref,'restored',{ early });
}

function guard(early, attempt) {
	const ref = pending();
	if (!ref || (!early && attempt !== ref.attempt)) return;
	load(ref);
	if (!early) {
		const ready = ref.dir+'/ready';
		io.publish(ready,attempt,io.read(ready,64,true));
		let elapsed = 0;
		while (pending()?.attempt === attempt && io.identity(ref.pid) === ref.owner) {
			if (time() > ref.deadline || elapsed++ > 300) {
				assert(io.identity(ref.pid) === ref.owner);
				command(['/bin/kill','-TERM',''+ref.pid]);
				break;
			}
			sleep(1000);
		}
	}
	for (let n=0; n<30 && pending()?.attempt === ref.attempt; n++) {
		try {
			io.locked('switch',() => {
				if (pending()?.attempt === ref.attempt) rollback(ref.id,early);
			});
			return;
		} catch (e) {
			if (e.message !== 'Busy: switch' && index(e.message,'Rollback conflict: ') !== 0) die(e.message);
			sleep(1000);
		}
	}
	assert(pending()?.attempt !== ref.attempt, 'Cannot complete recovery');
}

// The switch flock excludes live writers; also reject a queued job or a
// downloading updater before removing the code it is about to execute.
function idle() {
	for (let lane in ['web','subscriptions','packages','diagnostics','releases']) {
		const raw = io.read(`/tmp/pt-v5/job-${lane}.json`,1048576,true);
		if (raw == null) continue;
		const job = io.decode(raw);
		assert(job.lane === lane && (job.state in ['failed','completed'] ||
			(job.state === 'queued' && type(job.created) === 'int' && time() > job.created+30) ||
			(job.state === 'running' && type(job.instance) === 'string' && io.identity(job.pid) !== job.instance)),
			'Active worker: '+lane);
	}
	const web = io.read('/tmp/pt-v5/restart.json',8192,true);
	if (web != null) {
		const record = io.decode(web);
		assert(!(record.state in ['queued','restarting']) || time() >= record.created+120, 'Pending web restart');
	}
	assert(!io.stat('/etc/podkop-tweaker-argon-update.json'),'Incomplete theme recovery');
}

// An explicit offline rewind is allowed only while verified code is current.
function rewind(slot) {
	assert(slot in ['bridge','migration','update']);
	return io.locked('switch',() => {
		assert(!pending(),'Installation in progress');
		idle();
		const ref = io.decode(io.read(home+'/'+slot+'.json',4096));
		assert(ref.state === 'verified' && ref.slot === slot && match(ref.id,/^[a-f0-9]{32}$/) &&
			ref.dir === home+'/'+ref.id,'No verified snapshot');
		const kept = retainedState(ref);
		assert(ref.fingerprint === fingerprint(ref,kept),'Snapshot no longer matches installation');
		const job = protect({dir:ref.dir, hash:ref.hash, kept, rewind:true},slot,ref.id);
		try {
			block(job);
			assert(ref.fingerprint === fingerprint(ref,kept),'Installation changed before rewind');
			writing(job);
		} catch (e) {
			rollback(ref.id,false);
			die(e.message);
		}
		rollback(ref.id,false);
		return true;
	});
}

return { home, active, read, facts, same, snap, load, publish, restore, pending, arm, finish, guard, rollback,
	block, writing, release, rewind, retainedState, idle };

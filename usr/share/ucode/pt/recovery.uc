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
const helpers = ['io.uc','recovery.uc','guard.uc'];
const sync = '/etc/init.d/pt-subscription-sync';
const legacy = ['web-update','argon-css','subscriptions','podkop','tweaker','stubby'];
const shared = '/var/lock/podkop-fragment.lock';

function barriers(ref) {
	const paths = [shared];
	if (ref.slot !== 'update') for (let key in legacy) push(paths,`/var/lock/podkop-tweaker-${key}.lock`);
	return paths;
}

function block(ref) {
	assert(pending()?.id === ref.id);
	for (let path in barriers(ref)) {
		assert(fs.mkdir(path,0700),'Busy: ' + path);
		io.exclusive(path+'/pt-switch',ref.id);
	}
}

function release(ref) {
	for (let path in barriers(ref)) {
		if (io.stat(path)?.type !== 'directory') continue;
		const marker = path+'/pt-switch';
		if (io.read(marker,64,true) !== ref.id) continue;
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
		push(rows,{ path, before:facts(current), after:facts(change.after), shared:!!change.shared });
	}
	const raw = io.stringify({ rows, meta });
	assert(length(raw) <= 1048576);
	io.exclusive(dir + '/snapshot.json',raw);
	return { dir, hash:io.sha256(raw) };
}

function load(ref) {
	io.directory(ref.dir);
	const raw = io.read(ref.dir + '/snapshot.json',1048576);
	assert(io.sha256(raw) === ref.hash, 'Invalid recovery record');
	const plan = io.decode(raw);
	for (let i, row in plan.rows) if (row.before.type === 'file')
		assert(io.sha256(io.read(ref.dir + '/' + i,cap)) === row.before.hash, 'Damaged recovery copy: ' + row.path);
	return plan;
}

function publish(path,current,next) {
	parents(path,true);
	assert(same(read(path),current), 'Changed before commit: ' + path);
	if (same(current,next)) return;
	if (next.type == 'absent') assert(fs.unlink(path), 'Cannot remove ' + path);
	else if (next.type == 'link') assert(current.type == 'absent' && fs.symlink(next.dest,path));
	else {
		assert(next.type == 'file' && io.sha256(next.raw) === next.hash);
		io.publish(path,next.raw,current.raw,next.mode);
	}
	assert(same(read(path),next), 'Readback mismatch: ' + path);
}

function restore(ref) {
	const plan = load(ref);
	// Refuse unrelated edits and missing snapshot bytes before changing any file.
	for (let row in plan.rows) {
		const current = read(row.path);
		assert(same(current,row.before) || same(current,row.after) || row.shared, 'Rollback conflict: ' + row.path);
	}
	for (let i=length(plan.rows)-1; i>=0; i--) {
		const row = plan.rows[i], current = read(row.path);
		if (same(current,row.before)) continue;
		assert(same(current,row.after) || row.shared, 'Rollback conflict: ' + row.path);
		const next = row.before;
		if (next.type == 'file') next.raw = io.read(ref.dir + '/' + i,cap);
		publish(row.path,current,next);
	}
	for (let row in plan.rows) assert(same(read(row.path),row.before), 'Restore verification failed: ' + row.path);
	return plan.meta;
}

function pending() {
	const raw = io.read(active,4096,true);
	if (raw == null) return null;
	const ref = io.decode(raw);
	assert(match(ref.id,/^[a-f0-9]{32}$/) && ref.dir === home + '/' + ref.id &&
		match(ref.hash,/^[a-f0-9]{64}$/) && ref.slot in ['update','bridge','migration']);
	return ref;
}

function flush() { assert(system(['/bin/sync'],15000) === 0, 'Cannot flush recovery state'); }

function disarm(id) {
	assert(pending()?.id === id && fs.unlink(active));
	flush();
	if (fs.readlink(link) === target) assert(fs.unlink(link));
	if (io.read(init,8192,true) === boot) assert(fs.unlink(init));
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
	if (!io.stat(init)) io.exclusive(init,boot,0755);
	assert(io.read(init,8192) === boot && io.stat(init).mode === 0755, 'Unexpected recovery init');
	if (!io.stat(link)) assert(fs.symlink(target,link));
	assert(fs.readlink(link) === target, 'Unexpected recovery boot link');
	flush();
	const pid = int(fs.readlink('/proc/self')), owner = assert(io.identity(pid));
	const job = { ...ref, pid, owner, id, slot, deadline:time()+300 };
	io.publish(active,io.stringify(job),null);
	flush();
	const cmd = `trap '' HUP; /usr/bin/ucode ${home}/guard.uc watch ${id} </dev/null >/dev/null 2>&1 &`;
	assert(system(['/bin/sh','-c',cmd],3000) === 0, 'Cannot launch recovery monitor');
	for (let i=0; i<50; i++) {
		if (io.read(ref.dir+'/ready',64,true) === id) return job;
		sleep(100);
	}
	die('Recovery monitor did not start');
}

function finish(ref, state) {
	assert(pending()?.id === ref.id && state in ['verified','restored']);
	release(ref);
	const path = home + '/' + ref.slot + '.json', old = io.read(path,4096,true);
	io.publish(path,io.stringify({ ...ref, state }),old);
	flush();
	disarm(ref.id);
}

function command(args) {
	assert(io.exec(args,90,262144).success, 'Recovery command failed: ' + args[0]);
}

function rollback(id, early) {
	const ref = pending();
	if (ref?.id !== id) return;
	const meta = load(ref).meta;
	if (!early) {
		if (io.stat(sync)) command([sync,'stop']);
		command(['/etc/init.d/uhttpd','stop']);
	}
	restore(ref);
	release(ref);
	if (!early) {
		for (let file in assert(fs.lsdir('/tmp')))
			if (match(file,/^luci-indexcache\.[0-9a-f]+\.json$/)) assert(fs.unlink('/tmp/'+file));
		if (meta.cron) command(['crontab','/etc/crontabs/root']);
		if (meta.sync) command([sync,'start']);
		command(['/etc/init.d/rpcd','reload']);
		command(['/etc/init.d/uhttpd','start']);
		assert(io.exec(['ubus','-t','10','wait_for','session','luci'],12).success, 'LuCI recovery unconfirmed');
	}
	finish(ref,'restored');
}

function guard(early, id) {
	const ref = pending();
	if (!ref || (!early && id !== ref.id)) return;
	load(ref);
	if (!early) {
		io.exclusive(ref.dir+'/ready',ref.id);
		let elapsed = 0;
		while (pending()?.id === id && io.identity(ref.pid) === ref.owner) {
			if (time() > ref.deadline || elapsed++ > 300) {
				assert(io.identity(ref.pid) === ref.owner);
				command(['/bin/kill','-TERM',''+ref.pid]);
				break;
			}
			sleep(1000);
		}
	}
	for (let n=0; n<30 && pending()?.id === ref.id; n++) {
		try {
			io.locked('switch',() => rollback(ref.id,early));
			return;
		} catch (e) {
			if (e.message !== 'Busy: switch') die(e.message);
			sleep(1000);
		}
	}
	assert(pending()?.id !== ref.id, 'Cannot acquire recovery lock');
}

return { home, active, read, facts, same, snap, load, publish, restore, pending, arm, finish, guard, rollback, block, release };

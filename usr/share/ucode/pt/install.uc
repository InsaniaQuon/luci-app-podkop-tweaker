'use strict';
import * as fs from 'fs';
import { connect } from 'ubus';
const io = require('pt.io'), archive = require('pt.archive'), recovery = require('pt.recovery');
const web = require('pt.web'), service = require('pt.service'), jobs = require('pt.jobs');
const indexPath = recovery.home + '/manifest.json';
const syncLink = '/etc/rc.d/S98pt-subscription-sync', subs = '/etc/config/podkop-tweaker-subs.json';

function file(raw,mode) {
	return { type:'file', raw, mode, hash:io.sha256(raw) };
}

function change(path,after) {
	return { path, before:recovery.facts(recovery.read(path)), after };
}

// Pin both legal states before arming recovery. A competing edit must never
// be mistaken for an installer write, even on the first listener startup.
function seed(fresh) {
	const result = require('pt.sync').inspect(true, fresh ? { rules:{} } : null);
	assert(result.removed === 0, 'Seed attempted to remove subscriptions');
	const stored = result.snap.stored, before = recovery.read(subs);
	assert((before.raw ?? null) === stored.raw, 'Subscription state changed during inspection');
	const raw = require('pt.bindings').bytes(stored.state);
	const row = { path:subs, before:recovery.facts(before), observe:raw === stored.raw,
		after:raw === stored.raw ? before : file(raw,0600) };
	return { row, state:stored.state };
}

function installed(root) {
	const index = recovery.read(root+indexPath);
	assert(index.type === 'file' && index.mode === 0600, 'Missing or unsafe installed manifest');
	return archive.manifest(index.raw);
}

function check(root, prior) {
	for (let path, row in prior.entries) {
		const live = recovery.read(root + '/' + path);
		assert(live.type === 'file', 'Missing installed file: ' + path);
		if (row.kind === 'default') continue;
		assert(live.hash === row.sha256 && live.mode === row.mode, 'Modified installed file: ' + path);
	}
}

// The old manifest only establishes ownership of matching code. A default is
// never a deletion target, and new paths must be unoccupied.
function plan(root, prior, next, legacy) {
	const changes = [], counts = { add:0, replace:0, remove:0, preserve:0 };
	if (prior) check(root,prior);
	for (let path, row in next.entries) {
		const after = file(next.files[path],row.mode);
		const action = change(root + '/' + path,after), before = action.before;
		assert(after.hash === row.sha256);
		if (row.kind === 'default' && before.type == 'file') {
			counts.preserve++;
			continue;
		}
		const old = prior?.entries[path];
		if (legacy?.[path]) assert(!prior && recovery.same(before,legacy[path]), 'Legacy source changed: ' + path);
		else if (old) assert(before.hash === old.sha256 && before.mode === old.mode, 'Source changed: ' + path);
		else assert(before.type === 'absent', 'Unowned file at destination: ' + path);
		if (recovery.same(before,after)) continue;
		if (old || legacy?.[path]) counts.replace++;
		else counts.add++;
		push(changes,action);
	}
	for (let path, old in prior?.entries ?? {}) {
		if (next.entries[path] || old.kind != 'code') continue;
		const action = change(root + '/' + path,{ type:'absent' });
		assert(action.before.hash === old.sha256 && action.before.mode === old.mode,'Cannot remove modified file: ' + path);
		counts.remove++;
		push(changes,action);
	}
	const index = change(root+indexPath,file(next.raw,0600));
	assert(prior ? index.before.hash === io.sha256(prior.raw) : index.before.type === 'absent','Manifest changed');
	push(changes,index);
	return { changes, counts };
}

function write(changes) {
	for (let action in changes) {
		const current = recovery.read(action.path);
		assert(recovery.same(action.before,current),'Source changed: ' + action.path);
		recovery.publish(action.path,current,action.after);
	}
}

function space(path,kib) {
	const disk = io.exec(['df','-k',path],5,4096);
	const row = split(trim(disk.output ?? ''),'\n');
	const values = split(trim(row[length(row)-1]),/[ \t]+/);
	assert(disk.success && length(row) === 2 && length(values) >= 6 && match(values[3],/^[0-9]+$/) &&
		+values[3] >= kib, 'Insufficient or unknown free space: ' + path);
}

// A local, short-lived read-only session exercises the actual dispatcher,
// independently of the caller's connection or any browser credentials.
function probe(endpoint, group) {
	assert(endpoint in ['app_version','bridge_status']);
	const bus = assert(connect(null,3));
	let sid, failure, result;
	try {
		sid = bus.call('session','create',{timeout:20})?.ubus_rpc_session;
		assert(match(sid,/^[a-f0-9]{32}$/));
		const data = {ubus_rpc_session:sid};
		bus.call('session','set',{ ...data, values:{ username:'pt-check', token:io.randomID()+io.randomID() } });
		assert(!bus.error());
		bus.call('session','grant',{ ...data, scope:'access-group', objects:[[group,'read']] });
		assert(!bus.error());
		result = io.temporary('/tmp',dir => {
			const path = dir+'/cookie';
			io.exclusive(path,`Cookie: sysauth_http=${sid}\n`);
			const reply = io.exec(['curl','--disable','-fs','--noproxy','*','--max-time','5','-H','@'+path,
				'http://127.0.0.1/cgi-bin/luci/admin/services/podkop-tweaker/api/'+endpoint],7,8192);
			assert(reply.success, 'LuCI endpoint unavailable');
			return io.decode(reply.output);
		});
	} catch (e) { failure = e.message; }
	if (sid) bus.call('session','destroy',{ubus_rpc_session:sid});
	bus.disconnect();
	if (failure) die(failure);
	return result;
}

function rpcReady(info) {
	const bus = assert(connect(null,3)), rpc = bus.call('luci.podkopTweaker','identity',{});
	bus.disconnect();
	return rpc?.version === info.version && rpc.revision === info.revision;
}

function live(info) {
	const answer = probe('app_version','luci-app-podkop-tweaker-v5');
	assert(answer?.version === info.version && answer.revision === info.revision && rpcReady(info),
		'Live version or asset revision mismatch');
}

function wait(fn, retries) {
	let message;
	for (let i=0; i<(retries ?? 15); i++) {
		try { return fn(); } catch (e) { message = e.message; }
		sleep(500);
	}
	die(message);
}

function start(info, before) {
	web.clear();
	assert(io.exec(['/etc/init.d/rpcd','reload'],15).success, 'Cannot reload rpcd');
	const cmd = service.command('web','start');
	assert(cmd.success, 'Cannot start LuCI');
	const current = wait(() => {
		const web = service.status('web');
		assert(web.instance && before !== web.instance, 'New LuCI instance not confirmed');
		live(info);
		return web.instance;
	});
	return current;
}

function listener(old) {
	assert(fs.readlink(syncLink) === '../init.d/pt-subscription-sync', 'Unexpected listener link');
	assert(service.command('sync','start').success, 'Cannot start subscription listener');
	return wait(() => {
		const current = service.status('sync');
		assert(current.instance && old !== current.instance, 'Listener not running');
		const args = fs.readfile('/proc/'+current.pid+'/cmdline',4096);
		assert(index(args,'/usr/share/ucode/pt/automation.uc\x00listen\x00') >= 0, 'Unexpected subscription listener');
		return current.instance;
	});
}

function idle() {
	assert(!recovery.pending() && !web.holding() && !require('pt.theme').pending(), 'Another update requires verification');
	for (let lane in ['subscriptions','packages','diagnostics','releases'])
		assert(!jobs.active(lane),'Active worker: ' + lane);
}

function run(next,id) {
	const info = require('pt.version');
	return io.locked('switch',() => {
		idle();
		const prior = installed('');
		assert(info.version === prior.data.version && info.revision === prior.data.revision, 'Installed manifest mismatch');
		const update = plan('',prior,next);
		space('/etc',8192 + int((next.total+prior.total)/1024));
		space('/tmp',16384);
		const before = assert(service.status('web').instance), old = assert(service.status('sync').instance);
		live(info);
		push(update.changes,seed(false).row);
		const ref = recovery.arm(update.changes,{ sync:true, before, version:info.version },'update',id);
		try {
			recovery.block(ref);
			assert(service.command('web','stop').success && service.command('sync','stop').success, 'Cannot drain LuCI and listener');
			assert(service.status('web').running === false && service.status('sync').running === false, 'Services still running');
			recovery.writing(ref);
			write(update.changes);
			check('',installed(''));
			assert(io.exec(['/usr/bin/ucode','/usr/share/ucode/pt/automation.uc','install-seed',id],30).success, 'Cannot seed subscription listener');
			listener(old);
			const current = start(next.data,before);
			check('',next);
			web.confirm(id,next.data,before,current);
			recovery.finish(ref,'verified');
			return { success:true, applied:true, restart_id:id, new_version:next.data.version, changes:update.counts };
		} catch (e) {
			recovery.rollback(id,false);
			return { error:'Update failed; prior installation restored', details:e.message, restored:true };
		}
	});
}

return { indexPath, file, change, seed, installed, check, plan, write, space, probe, live, rpcReady, wait, start, listener, idle, run };

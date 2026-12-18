'use strict';
import { connect } from 'ubus';
const io = require('pt.io');
const names = { podkop: 'podkop', stubby: 'stubby', singbox: 'sing-box', sync: 'pt-subscription-sync', web: 'uhttpd' };

function identify(reply, name) {
	if (type(reply) != 'object') return { error: 'Cannot query procd' };
	if (!length(reply)) return { running: false };
	// A filtered, non-verbose service.list omits instances for a registration
	// with only triggers. A malformed reply must never prove a stopped service.
	const entry = reply[name];
	if (length(reply) != 1 || type(entry) != 'object' ||
		(exists(entry,'autostart') && type(entry.autostart) != 'bool') ||
		(exists(entry,'data') && type(entry.data) != 'object') ||
		(exists(entry,'instances') && type(entry.instances) != 'object'))
		return { error: 'Invalid procd service' };
	for (let field in keys(entry))
		if (!(field in ['autostart','data','instances'])) return { error: 'Invalid procd service' };
	if (!exists(entry,'instances')) return { running: false };
	let pid;
	for (let key, row in entry.instances) {
		if (type(row) != 'object' || type(row.running) != 'bool' || (!row.running && exists(row,'pid')))
			return { error: 'Invalid procd instance' };
		if (!row.running) continue;
		if (pid || type(row.pid) != 'int' || row.pid < 1) return { error: 'Ambiguous service process' };
		pid = row.pid;
	}
	if (!pid) return { running: false };
	const result = { running: true, pid: '' + pid };
	try { result.instance = io.identity(pid); } catch (e) {}
	if (!result.instance) result.identity_error = 'Cannot verify process start time';
	return result;
}

function status(key) {
	const name = key == 'podkop' ? 'sing-box' : assert(names[key]);
	const bus = connect(null, 3);
	if (!bus) return { error: 'ubus unavailable' };
	let reply;
	try {
		const result = bus.call('service', 'list', { name });
		if (!bus.error()) reply = result;
	} catch (e) {}
	bus.disconnect();
	return identify(reply, name);
}

function evidence(before, result) {
	const facts = {
		command_result_known: type(result.code) == 'int', command_exit_code: result.code,
		previous_running: before.running, previous_instance: before.instance,
		previous_identity_known: before.running === false || !!before.instance,
		verification_required: true
	};
	if (!result.success) return { ...facts, success: false, error: result.error, details: result.details, unknown: !!result.unknown };
	return { ...facts, success: true, restarting: true };
}

function changed(before, current) {
	return before.previous_identity_known && current.running === true && !!current.instance &&
		(before.previous_running === false || (!!before.previous_instance && before.previous_instance !== current.instance));
}

function command(key, action) {
	assert(exists(names, key) && action in ['start','stop','restart','enable','disable','enabled','reload']);
	return io.exec(['/etc/init.d/' + names[key], action], action == 'enabled' ? 5 : 90, 262144);
}

function restart(key) {
	const before = status(key);
	return evidence(before, command(key, 'restart'));
}

function toggle(key, action) {
	assert(action in ['start','stop'], 'Invalid service action');
	return io.locked(key, () => {
		const before = status(key);
		const result = evidence(before, command(key, action));
		if (!result.success) return result;
		const current = status(key);
		if (current.running !== (action == 'start'))
			return { ...result, ...current, success: false, error: 'Requested state not observed', unknown: true };
		return { ...result, ...current, applied: true, requested: action, command_accepted: true };
	});
}

function boot(key, action) {
	if (action != null) {
		assert(action in ['enable','disable']);
		return io.locked(key, () => {
			const done = command(key, action);
			if (!done.success) return done;
			const observed = boot(key);
			return observed.enabled === (action == 'enable') ? { ...observed, success: true } :
				{ error: 'Autostart change not verified', unknown: true };
		});
	}
	const result = command(key, 'enabled');
	if (result.success) return { enabled: true };
	if (result.code === 1 && !length(result.details)) return { enabled: false };
	return { error: 'Cannot verify autostart' };
}

return { status, identify, changed, command, evidence, restart, boot, toggle };

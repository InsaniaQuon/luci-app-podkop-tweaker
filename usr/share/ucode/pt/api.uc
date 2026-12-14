'use strict';
import { sha256 } from 'digest';
const info = require('pt.version');

function inspect(params) {
	return { size: length(params.content), sha256: sha256(params.content) };
}

const methods = {
	app_version: { run: () => info },
	bridge_status: { run:p => require('pt.migrate').status(p) },
	upload_update: { post:true, field:'archive', limit:2097152, run:p => require('pt.update').preview(p) },
	inspect_archive: { post: true, field: 'archive', limit: 2097152, run: inspect },
	inspect_bundle: { post: true, limit: 4194304, run: inspect }
};

require('pt.config').routes(methods);
require('pt.subscriptions').routes(methods);
require('pt.argon').routes(methods);
methods.backup_info = { run:() => require('pt.bundle').backups() };
methods.export_bundle = { run:p => require('pt.io').writer(() => require('pt.bundle').download(p)) };
methods.preflight_bundle = { post:true, limit:4194304, run:p => require('pt.bundle').preflight(p) };
methods.import_bundle = { post:true, limit:4194304, run:p => require('pt.bundle').restore(p) };
methods.stubby_init_check = { run:() => require('pt.stubby').check() };
methods.stubby_init_fix = { post:true, run:() => require('pt.stubby').fix() };
methods.apply_recommended_stubby = { post:true, run:() => require('pt.stubby').apply() };
const schedule = require('pt.schedule');
methods.settings_read = { run: schedule.settings };
methods.settings_save = { post: true, run: schedule.save };
methods.auto_update_status = { run: schedule.status };
methods.outbound_policy = { run: () => require('pt.outbound').view() };
methods.outbound_policy_repair = { post: true, run: () => require('pt.hook').install() };
methods.outbound_policy_apply = { post: true, run: p => require('pt.outbound').apply(p) };
methods.stubby_chain_info = { run: () => require('pt.diagnostics').chain() };
methods.diag_dns_context = { run: () => require('pt.diagnostics').context() };
const jobs = require('pt.jobs'), operations = require('pt.operations');
methods.system_info = { run: p => {
	const activity = jobs.activity();
	// A returning tab can follow the existing operation without running APK
	// queries during package replacement or offering Resume mid-install.
	if (p?.activity === '1' || (activity && activity.operation !== 'check_updates')) return { activity };
	return { ...require('pt.system').view(), activity };
} };
methods.restart_status = { run:p => require('pt.web').status(p.id) };
function register(name, op) {
	methods[name] = { post: true, run: p => {
		if (op.lane == 'web') assert(jobs.valid(p.restart_id) && p.job_id === p.restart_id, 'Invalid restart ID');
		return jobs.admit(op.lane, p.job_id, name, p);
	} };
}
for (let name, op in operations) register(name, op);
methods.job_status = { run: p => {
	assert(exists(operations, p.operation));
	return jobs.status(operations[p.operation].lane, p.id, p.operation);
} };
return methods;

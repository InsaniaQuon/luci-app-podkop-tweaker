'use strict';
const action = ARGV[0];
if (action == 'update') {
	const jobs = require('pt.jobs'), id = require('pt.io').randomID();
	const slot = jobs.admit('subscriptions', id, 'automatic', {}, () => true);
	if (slot.error) exit(75);
	const done = jobs.work('subscriptions', id, {
		automatic: { lane: 'subscriptions', timeout: 180, run: () => require('pt.subscriptions').run('auto') }
	});
	exit(done?.result?.success ? 0 : 1);
}
const sync = require('pt.sync');
if (action == 'listen') sync.listen();
else if (action == 'install') {
	const schedule = require('pt.schedule');
	require('pt.io').locked('subscriptions', () => schedule.apply(schedule.settings()));
	sync.enable();
} else if (action in ['seed','reconcile']) {
	try { sync.run(action == 'seed'); } catch (e) { exit(75); }
} else die('Unknown automation command');

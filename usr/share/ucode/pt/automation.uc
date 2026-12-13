'use strict';
const action = ARGV[0];
if (action == 'update') {
	const jobs = require('pt.jobs'), id = require('pt.io').randomID();
	const slot = require('pt.io').writer(() => jobs.admit('subscriptions', id, 'automatic', {}, () => true));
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
	const io = require('pt.io');
	io.writer(() => {
		io.locked('subscriptions', () => schedule.apply(schedule.settings()));
		sync.enable();
	});
} else if (action == 'install-seed') {
	const ref = require('pt.recovery').pending();
	assert(ref?.id === ARGV[1] && ARGV[1] && ref.phase === 'writing');
	// The installer has already published the exact planned state. This new
	// generation may verify it, but must never introduce an untracked write.
	const stored = sync.inspect(true).snap.stored;
	assert(require('pt.bindings').bytes(stored.state) === stored.raw, 'Seed no longer matches Podkop');
} else if (action in ['seed','reconcile']) {
	try { require('pt.io').writer(() => sync.run(action == 'seed')); } catch (e) { exit(75); }
} else die('Unknown automation command');

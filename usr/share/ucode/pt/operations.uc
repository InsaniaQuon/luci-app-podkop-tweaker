'use strict';
// The worker resolves operations from local code only, never from a caller-supplied path.
return {
	update_all_subs: { lane: 'subscriptions', timeout: 180, run: () => require('pt.subscriptions').run('manual') },
	subscription_attach: { lane: 'subscriptions', timeout: 180, run: p => require('pt.subscriptions').run('manual', p) }
};

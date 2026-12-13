'use strict';
// The worker resolves operations from local code only, never from a caller-supplied path.
return {
	apply_update: { lane:'web', timeout:360, run:p => require('pt.update').apply(p,false) },
	tweaker_git_update: { lane:'web', timeout:480, run:p => require('pt.update').apply(p,true) },
	argon_theme_update: { lane:'web', timeout:1200, run:p => require('pt.theme').apply(p) },
	clear_cache: { lane:'web', timeout:60, run:p => require('pt.web').flush(p) },
	check_updates: { lane: 'releases', timeout: 210, run: p => require('pt.system').check(p) },
	engine_update: { lane: 'packages', timeout: 920, run: p => require('pt.engine').apply(p) },
	update_start: { lane: 'packages', timeout: 65, run: () => require('pt.system').terminal() },
	diag_dns: { lane: 'diagnostics', timeout: 150, run: () => require('pt.diagnostics').dns() },
	diag_proxy: { lane: 'diagnostics', timeout: 15, run: () => require('pt.diagnostics').proxy() },
	diag_e2e: { lane: 'diagnostics', timeout: 25, run: () => require('pt.diagnostics').e2e() },
	diag_dns_round: { lane: 'diagnostics', timeout: 13, run: p => require('pt.diagnostics').round(p) },
	dns_observation_start: { lane: 'diagnostics', timeout: 13, run: () => require('pt.diagnostics').observation(null) },
	dns_observation_results: { lane: 'diagnostics', timeout: 13, run: p => require('pt.diagnostics').observation(assert(p.id)) },
	update_all_subs: { lane: 'subscriptions', timeout: 180, run: () => require('pt.subscriptions').run('manual') },
	subscription_attach: { lane: 'subscriptions', timeout: 180, run: p => require('pt.subscriptions').run('manual', p) }
};

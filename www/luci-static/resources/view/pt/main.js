'use strict';
'require view';
'require rpc';
'require pt.common as common';
'require pt.jobs as jobs';

const identity = rpc.declare({
	object: 'luci.podkopTweaker', method: 'identity', reject: true, nobatch: true
});
const jobState = rpc.declare({
	object: 'luci.podkopTweaker', method: 'job', params: ['operation','id'], reject: true, nobatch: true
});

const tabs = {
	config: 'Podkop Config',
	stubby: 'Stubby Config',
	singbox: 'Sing-box Config',
	diagnostics: 'Diagnostics',
	subscriptions: 'Subscriptions',
	argon: 'Argon Config',
	'import-export': 'Import/Export',
	'system-info': 'System Information',
	update: 'Local Update',
	about: 'About'
};

function header(info, base, current) {
	const context = E('span', { id: 'ps-theme-context', hidden: true, 'data-theme': L.env.media, 'data-mode': info.mode || 'normal' });
	for (const [k,v] of Object.entries(info.appearance || {}))
		context.setAttribute('data-' + k.replace('mono_font_', 'mono_').replaceAll('_', '-'), v);
	const items = Object.keys(tabs).filter(key => key !== 'argon' || info.showArgon).map(key =>
		E('li', { class: current === key ? 'cbi-tab' : 'cbi-tab-disabled' }, [
			E('a', { href: base + '/' + key, ...(current === key ? { 'aria-current':'page' } : {}) }, tabs[key])
		]));
	const reload = E('button', { type: 'button', class: 'btn cbi-button', click: () => location.reload() }, 'Reload');
	return [context, E('ul', { class: 'cbi-tabmenu' }, items),
		E('div', { class: 'ps-stale-banner', id: 'ps-stale-banner' }, [
			document.createTextNode('The installed Tweaker version has changed. Reload this page before continuing. '), reload
		])];
}

function applyLayout(root, info) {
	const html = document.documentElement;
	if (info.uiSize) {
		html.style.setProperty('--ps-base-size', info.uiSize + 'px');
		root.setAttribute('data-pt-size', info.uiSize);
	}
	if (typeof info.uiFamily === 'string')
		html.style.setProperty('--ps-interface-font', info.uiFamily || 'var(--font-family-sans-serif, inherit)');

	const tabs = root.querySelector('.cbi-tabmenu');
	function revealTab() {
		if (!tabs.isConnected) return;
		const item = tabs.querySelector('.cbi-tab').getBoundingClientRect();
		const track = tabs.getBoundingClientRect();
		if (item.left < track.left || item.right > track.right)
			tabs.scrollLeft += item.left - track.left - (track.width - item.width) / 2;
	}
	if (typeof ResizeObserver !== 'undefined') {
		const observer = new ResizeObserver(revealTab);
		observer.observe(tabs);
		observer.observe(tabs.querySelector('.cbi-tab'));
		document.fonts.ready.then(revealTab);
		window.addEventListener('pagehide', () => observer.disconnect(), { once:true });
	}
}

function html(value) {
	const span = document.createElement('span');
	span.textContent = value ?? '';
	return span.innerHTML.replaceAll('"', '&quot;').replaceAll("'", '&#39;');
}

return view.extend({
	handleSaveApply: null, handleSave: null, handleReset: null,
	async load() {
		const info = await identity();
		if (!/^5\.\d+\.\d+$/.test(info.version) || !Number.isInteger(info.revision))
			throw new Error('Cannot identify Podkop Tweaker');
		const path = L.env.requestpath;
		const base = L.url(...path.slice(0, 3));
		const key = path[3] || 'config';
		if (!Object.hasOwn(tabs, key)) throw new Error('Unavailable tab');
		if (key === 'argon' && info.showArgon !== true) {
			location.replace(base + '/config');
			return;
		}
		if (key === 'import-export') {
			const response = await fetch(base + '/api/backup_info', { cache: 'no-store' });
			const facts = await response.json();
			if (!response.ok || facts.error) throw new Error(facts.details || 'Cannot read backup metadata');
			Object.assign(info, facts);
		}
		const css = E('link', { rel: 'stylesheet', href: L.resource('pt/common.css') + '?v=' + info.version + '-' + info.revision });
		document.head.appendChild(css);
		return { key, base, info, page: await L.require('pt.pages.' + key.replace('-', '_')) };
	},
	render(data) {
		if (!data) return E('div');
		const { key, base, info, page } = data;
		const root = E('div', { 'data-pt-page': key, 'data-pt-version': info.version });
		root.innerHTML = page.markup(info, html);
		root.querySelector('[data-pt-header]').replaceWith(...header(info, base, key));
		const api = base + '/api', urls = {};
		for (const [name, path] of Object.entries(page.actions)) urls[name] = api + '/' + path;
		const PT = { version: info.version, csrf: L.env.token, urls, api, jobState, configPath: info.config_path,
			hiddenItems: info.showArgon ? ['fragment'] : ['fragment','argon'] };
		// LuCI attaches the returned view after render(). Bind only to this mounted view.
		requestAnimationFrame(() => {
			if (!root.isConnected) return;
			applyLayout(root, info);
			common.initialize(PT);
			jobs.install(PT, ['diag_dns','diag_proxy','diag_e2e','diag_dns_round','dns_observation_start',
				'dns_observation_results','subscription_attach','update_all_subs','check_updates','engine_update','update_start',
				'argon_theme_update','clear_cache','apply_update','tweaker_git_update']);
			page.mount(PT);
		});
		return root;
	}
});

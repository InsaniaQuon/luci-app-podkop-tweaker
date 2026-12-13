'use strict';
import { cursor } from 'uci';
const io = require('pt.io'), config = require('pt.config'), edit = require('pt.edit');
const path = '/etc/config/argon', tweaker = '/etc/config/podkop-tweaker';
const sheet = '/www/luci-static/argon/css/cascade.css', cap = 4194304;
const start = '/* === Podkop Tweaker Typography === */', end = '/* === End Podkop Tweaker Typography === */';
const defaults = { profile:'soft', mono_font_size:'13', mono_font_weight:'400', mono_line_height:'1.6',
	color_success_light:'#00be00', color_error_light:'#ff0000', color_warning_light:'#ff8c42',
	color_success_dark:'#00ff00', color_error_dark:'#ff8080', color_warning_dark:'#ffbd42' };
const typography = { font_size:'', font_family:'Google Sans', font_family_custom:'', font_weight:'400',
	line_height:'', letter_spacing:'', menu_font_size:'', menu_padding:'' };
const families = {
	'Google Sans':'"Google Sans", "Microsoft Yahei", "WenQuanYi Micro Hei", sans-serif',
	'system-ui':'system-ui, -apple-system, sans-serif', Arial:'Arial, Helvetica, sans-serif',
	Verdana:'Verdana, Geneva, sans-serif', Tahoma:'Tahoma, Geneva, sans-serif',
	monospace:'"Cascadia Code", "JetBrains Mono", "Fira Code", monospace'
};
const ranges = { font_size:[13,20], font_weight:[300,700], line_height:[1,2], letter_spacing:[-0.5,2],
	menu_font_size:[0.7,1.2], menu_padding:[5,20] };

function appearance(section, strict) {
	const result = {};
	for (let k, def in defaults) {
		const value = section?.[k] ?? def;
		const valid = type(value) == 'string' && (k === 'profile' ? value in ['soft','contrast'] :
			k === 'mono_font_size' ? match(value, /^1[2-8]$/) : k === 'mono_font_weight' ? value in ['400','500'] :
			k === 'mono_line_height' ? match(value, /^1\.[3-8]$/) : match(value, /^#[a-fA-F0-9]{6}$/));
		if (strict) assert(valid, 'Invalid appearance option: ' + k);
		result[k] = valid ? lc(value) : def;
	}
	return result;
}

// Only small render hints cross rpcd. Mutations independently check committed files.
function context() {
	const c = cursor(), app = c.get_all('podkop-tweaker'), argon = c.get_all('argon');
	let mode = 'normal';
	for (let name, s in argon ?? {}) if (s['.type'] == 'global') {
		if (s.mode in ['light','dark']) mode = s.mode;
		break;
	}
	return { mode, appearance: appearance(app?.appearance), showArgon: app?.settings?.show_argon_tab === '1' };
}

function visible() {
	return config.disk('podkop-tweaker').sections.settings?.show_argon_tab === '1';
}

function settings(section) {
	const s = {};
	if (section && exists(section,'.type')) assert(section['.type'] === 'typography', 'Unexpected typography section');
	for (let k, def in typography) {
		const v = section?.[k] ?? def;
		assert(type(v) == 'string' && length(v) <= 256, 'Invalid typography option: ' + k);
		if (ranges[k] && v !== '') assert(match(v,/^-?[0-9]+(\.[0-9]+)?$/) &&
			+v >= ranges[k][0] && +v <= ranges[k][1], 'Typography option out of range: ' + k);
		s[k] = k === 'font_family_custom' ? replace(v, /[^a-zA-Z0-9 ,'-]/g, '') : v;
	}
	return s;
}

function block(input) {
	const s = settings(input), root = [], body = [], menu = [], rows = [start];
	const family = s.font_family === 'custom' ? s.font_family_custom : families[s.font_family];
	if (s.font_size) push(root, `  font-size: ${s.font_size}px;`);
	if (family) push(root, `  --font-family-sans-serif: ${family};`);
	if (length(root)) push(rows, ':root {', ...root, '}');
	if (s.font_weight) push(body, `  font-weight: ${s.font_weight};`);
	if (s.line_height) push(body, `  line-height: ${s.line_height};`);
	if (s.letter_spacing) push(body, `  letter-spacing: ${s.letter_spacing}px;`);
	if (length(body)) push(rows, 'body {', ...body, '}');
	if (s.menu_font_size) push(menu, `font-size: ${s.menu_font_size}rem;`);
	if (s.menu_padding) push(menu, `padding-top: ${s.menu_padding}px;`, `padding-bottom: ${s.menu_padding}px;`);
	if (length(menu)) push(rows, '.main-left .nav li a { ' + join(' ',menu) + ' }');
	push(rows,end);
	return join('\n',rows);
}

function replaceBlock(raw, css) {
	const a = index(raw,start), b = index(raw,end);
	if (a < 0 && b < 0) return css ? raw + '\n' + css + '\n' : raw;
	assert(a >= 0 && b > a && a === rindex(raw,start) && b === rindex(raw,end), 'Ambiguous typography CSS markers');
	return substr(raw,0,a) + (css ?? '') + substr(raw,b + length(end));
}

function stylesheet() {
	const raw = io.read(sheet,cap);
	assert(length(trim(raw)), 'Empty Argon stylesheet');
	replaceBlock(raw);
	return raw;
}

function inject(s, raw) {
	raw ??= stylesheet();
	const candidate = replaceBlock(raw, s ? block(s) : null);
	assert(length(candidate) <= cap);
	if (candidate !== raw) io.publish(sheet,candidate,raw,0644);
	assert(stylesheet() === candidate, 'Cannot confirm Argon stylesheet');
}

function read() {
	config.settled('argon');
	const raw = io.read(path,config.UCI_MAX,true);
	return { raw, settings: settings(raw == null ? null : config.parse(raw).typography) };
}

function available() {
	assert(!require('pt.jobs').active('web'), 'Web update in progress');
}

function inspect() {
	available();
	const current = read();
	return { settings:current.settings, stale:index(stylesheet(),start) < 0,
		font_families:sort(keys(families)), config_missing:current.raw == null };
}

function save(mode, input) {
	return io.locked('argon-css', () => {
		available();
		const prior = read(), css = stylesheet();
		const s = mode == 'reinject' ? prior.settings : settings(mode == 'reset' ? null : input);
		let changed = false;
		if (mode != 'reinject') {
			const changes = {};
			for (let k, v in s) changes[k] = v === '' ? null : v;
			const raw = edit.options(prior.raw ?? "config typography 'typography'\n",'typography','typography',changes);
			config.settled('argon');
			if (raw !== prior.raw) {
				io.publish(path,raw,prior.raw,io.stat(path)?.mode ?? 0600);
				changed = true;
			}
		}
		try {
			assert(edit.equal(s, read().settings), 'Typography readback failed');
			inject(mode == 'reset' ? null : s, css);
		} catch (e) { return { error:e.message, applied:changed, uci_saved:changed, unknown:true }; }
		return { success:true, applied:true, settings:s, stale:mode == 'reset' };
	});
}

function appearanceAction(mode, p) {
	const snap = config.disk('podkop-tweaker'), section = snap.sections.appearance;
	assert(!section || section['.type'] === 'appearance');
	const current = appearance(section,true);
	if (mode == 'read') return { settings:current };
	const changes = {};
	for (let key, def in defaults) {
		if (mode == 'save') changes[key] = assert(p[key], 'Missing appearance value');
		else if ((index(key,'color_') === 0) == (mode == 'colors')) changes[key] = def;
	}
	const next = appearance({ ...current,...changes },true);
	for (let k in changes) changes[k] = next[k];
	const raw = edit.options(snap.raw,'appearance','appearance',changes);
	config.settled('podkop-tweaker');
	if (raw !== snap.raw) io.publish(tweaker,raw,snap.raw,io.stat(tweaker).mode);
	try { assert(edit.equal(next, appearance(config.disk('podkop-tweaker').sections.appearance,true))); }
	catch (e) { return { error:'Cannot verify saved appearance', applied:true, unknown:true }; }
	return { success:true, settings:next };
}

function routes(api) {
	function guard(fn) {
		return p => visible() ? fn(p) : { error:'Argon tab is disabled' };
	}
	api.argon_typography = { run:guard(inspect) };
	api.argon_typography_save = { post:true, run:guard(p => save('save',p)) };
	api.argon_typography_reset = { post:true, run:guard(() => save('reset')) };
	api.argon_reinject = { post:true, run:guard(() => save('reinject')) };
	api.tweaker_appearance = { run:guard(() => appearanceAction('read')) };
	function change(mode) { return { post:true, run:p => io.locked('tweaker',guard(() => appearanceAction(mode,p))) }; }
	api.tweaker_appearance_save = change('save');
	api.tweaker_appearance_reset = change('reset');
	api.tweaker_appearance_colors_reset = change('colors');
}

return { context, visible, appearance, settings, block, replaceBlock, inspect, inject, read, save, routes };

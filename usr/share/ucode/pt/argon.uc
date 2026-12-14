'use strict';
import { cursor } from 'uci';
const io = require('pt.io'), config = require('pt.config'), edit = require('pt.edit');
const path = '/etc/config/argon', tweaker = '/etc/config/podkop-tweaker';
const dir = '/www/luci-static/argon/css/', cap = 4194304;
const fontImport = '@import url("/luci-static/resources/pt/medeo.css?v=1.1.0"); /* Podkop Tweaker font */\n';
const start = '/* === Podkop Tweaker Typography === */', end = '/* === End Podkop Tweaker Typography === */';
const defaults = { profile:'soft', mono_font_size:'15', mono_font_weight:'400', mono_line_height:'1.6',
	color_success_light:'#00be00', color_error_light:'#ff0000', color_warning_light:'#ff8c42',
	color_success_dark:'#00ff00', color_error_dark:'#ff8080', color_warning_dark:'#ffbd42' };
const typography = { font_size:'', font_family:'', font_family_custom:'', font_weight:'400',
	line_height:'', letter_spacing:'', menu_font_size:'', menu_padding:'' };
const families = {
	'Medeo Sans':'"Medeo Sans", "Segoe UI", Arial, sans-serif',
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

function enabled(app) {
	return app?.settings?.['.type'] === 'settings' && (app.settings.show_argon_tab ?? '1') === '1';
}

function visible() {
	return enabled(config.disk('podkop-tweaker').sections);
}

function settings(section) {
	// A new installation gets the design defaults locally. The empty family
	// in an existing section explicitly delegates to the theme.
	section ??= { font_size:'18', font_family:'Medeo Sans' };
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

function family(s) {
	return s.font_family === 'custom' ? s.font_family_custom : families[s.font_family];
}

// Only small render hints cross rpcd. Mutations independently check committed files.
function context() {
	const c = cursor(), app = c.get_all('podkop-tweaker'), argon = c.get_all('argon');
	let mode = 'normal';
	for (let name, s in argon ?? {}) if (s['.type'] == 'global') {
		if (s.mode in ['light','dark']) mode = s.mode;
		break;
	}
	const result = { mode, appearance: appearance(app?.appearance), showArgon: enabled(app) };
	// A stale theme sheet must not hide a saved preference on the ten views.
	// Never pass an unchecked UCI value to a CSS property.
	try {
		const s = settings(argon?.typography);
		result.uiSize = s.font_size;
		result.uiFamily = family(s) || '';
	} catch (e) { /* The checked settings endpoint reports invalid configuration. */ }
	return result;
}

function block(input) {
	const s = settings(input), root = [], body = [], menu = [], rows = [start];
	const font = family(s);
	if (s.font_size) push(root, `  font-size: ${s.font_size}px;`);
	if (length(root)) push(rows, ':root {', ...root, '}');
	// Leave Argon's own font variable available for the Theme default preview.
	if (font) push(rows, `html, body { font-family: ${font}; }`);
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

function stylesheet(name) {
	const raw = io.read(dir + name,cap);
	assert(length(trim(raw)), 'Empty Argon stylesheet');
	replaceBlock(raw);
	return raw;
}

// Argon 3.2.1 links base and admin directly. Its cascade.css is only a
// compatibility shim. Older, single-sheet themes still load cascade.css.
function sheets() {
	const cascade = stylesheet('cascade.css');
	if (match(cascade, /@import\s+["']admin\.css[?"']/))
		return { name:'admin.css', raw:stylesheet('admin.css'), legacy:cascade };
	return { name:'cascade.css', raw:cascade };
}

function render(raw, s) {
	// @import must precede all style rules. Own exactly one marked line
	// after any @charset and preserve the rest of the upstream bytes.
	const pos = length(match(raw, /^@charset "[^"]+";\s*/)?.[0] ?? '');
	const head = substr(raw,0,pos), rest = substr(raw,pos);
	const prior = match(rest, /^@import url\("\/luci-static\/resources\/pt\/medeo\.css\?v=[0-9.]+"\); \/\* Podkop Tweaker font \*\/\n/)?.[0] ?? '';
	const body = substr(rest,length(prior));
	assert(index(body,'/* Podkop Tweaker font */') < 0 && (!prior || index(body,start) >= 0),
		'Ambiguous typography font import');
	const next = head + (s?.font_family === 'Medeo Sans' ? fontImport : '') + replaceBlock(body,s ? block(s) : null);
	assert(length(next) <= cap, 'Oversized Argon stylesheet');
	return next;
}

function plan(s, source) {
	const rows = [{ name:source.name, raw:source.raw, next:render(source.raw,s) }];
	if (source.legacy != null)
		push(rows,{ name:'cascade.css', raw:source.legacy, next:render(source.legacy,null) });
	return rows;
}

function inject(s, rows) {
	for (let row in rows ?? plan(s,sheets())) {
		if (row.next !== row.raw) io.publish(dir + row.name,row.next,row.raw,0644);
		assert(stylesheet(row.name) === row.next, 'Cannot confirm Argon stylesheet: ' + row.name);
	}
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
	const current = read(), source = sheets();
	const stale = length(filter(plan(current.settings,source), row => row.raw !== row.next)) > 0;
	return { settings:current.settings, stale, stylesheet:source.name,
		font_families:sort(keys(families)), config_missing:current.raw == null };
}

function prepare(mode, input) {
	available();
	const prior = read();
	const s = mode == 'reinject' ? prior.settings : settings(mode == 'reset' ? {} : input);
	const css = plan(mode == 'reset' ? null : s,sheets());
	let raw = prior.raw;
	if (mode != 'reinject') {
		const changes = {};
		for (let k, v in s) changes[k] = v === '' ? null : v;
		raw = edit.options(prior.raw ?? "config typography 'typography'\n",'typography','typography',changes);
	}
	return { mode, prior, s, css, raw };
}

// Caller holds argon-css across preparation and publication.
function commit(p) {
	const changed = p.raw !== p.prior.raw;
	config.settled('argon');
	if (changed) io.publish(path,p.raw,p.prior.raw,io.stat(path)?.mode ?? 0600);
	try {
		assert(edit.equal(p.s, read().settings), 'Typography readback failed');
		inject(p.mode == 'reset' ? null : p.s, p.css);
	} catch (e) { return { error:e.message, applied:changed, uci_saved:changed, unknown:true }; }
	return { success:true, applied:true, settings:p.s, stale:p.mode == 'reset' };
}

function save(mode, input) {
	return io.locked('argon-css', () => commit(prepare(mode,input)));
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

return { context, visible, enabled, appearance, settings, block, replaceBlock, inspect, inject, read, prepare, commit, save, routes };

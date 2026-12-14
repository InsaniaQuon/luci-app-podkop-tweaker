'use strict';
const theme = require('pt.theme'), io = require('pt.io'), pkg = require('pt.packages'), edit = require('pt.edit');
const sys = require('pt.system'), net = require('pt.net'), argon = require('pt.argon'), web = require('pt.web');
function reject(fn) {
	let caught = false;
	try { fn(); } catch (e) { caught = true; }
	assert(caught, 'Expected rejection');
}
const original = `config global
	option bing_background '1'
	option dark_primary '#344556'
	option blur '6'
	option blur_dark '8'
	list extra 'one'
	list extra 'two'
config typography 'typography'
	option font_size '16'
`;
const rows = theme.expected(original,true), raw = theme.serialize(rows);
assert(rows[0].options.online_wallpaper === 'bing' && rows[0].options.dark_glass_mode === 'custom' &&
	rows[0].options.dark_primary_mode === 'custom' && !rows[0].options.bing_background);
theme.verify(rows,raw,true);
reject(() => theme.verify(rows,replace(raw,"'one'","'two'"),true));
assert(edit.equal(theme.expected(original,false),theme.snapshot(original)));
const before = {}, names = [pkg.compat,pkg.theme,'luci-i18n-argon-config-ru'], v = '3.2.1-r1', assets = [];
for (let name in names) {
	before[name] = { version:'2.4.4-r1', healthy:true };
	const file = `${name}-${v}.apk`;
	push(assets,{ name:file, size:300, digest:'sha256:'+io.sha256(file),
		browser_download_url:`https://github.com/${pkg.argon}/releases/download/v3.2.1/${file}` });
}
const release = pkg.themeRelease({tag_name:'v3.2.1',assets});
let installed = { ...before, 'base-files':{} }, sequence = [], injected = false;
const path = '/etc/config/argon', handoff = '/etc/argon-config-migration/argon';
io.exclusive(path,original);
io.exclusive('/etc/openwrt_release',"DISTRIB_RELEASE='25.12.6'\n");
sys.scope = () => ({ items:installed, keys:{theme:before} });
sys.cached = () => release;
pkg.inventory = () => installed;
net.route = () => null;
let unavailable = true, reloads = 0, queued = 0;
net.download = (file,asset) => {
	if (unavailable && asset.name === names[2]+'-'+v+'.apk') die('Fixture download failed');
	io.exclusive(file,asset.name);
};
net.verify = (file,asset) => assert(io.read(file,1024) === asset.name);
web.clear = themeOnly => assert(themeOnly === true);
web.queue = (id,target,version) => { queued++; return {success:true, version}; };
let cssBlocked = true;
argon.inject = s => {
	if (cssBlocked) die('Synthetic CSS conflict');
	injected = s.font_size == '16';
};
io.exec = args => {
	if (args[1] == '--version') return { success:true,output:'apk-tools 3.0.5' };
	if (args[0] == '/etc/init.d/rpcd') return { success:++reloads > 1, details:'Synthetic reload failure' };
	assert(args[0] == 'apk' && args[1] == 'add' && args[2] == '--allow-untrusted');
	const name = names[length(sequence)];
	assert(io.read(args[3],1024) === name+'-'+v+'.apk');
	push(sequence,name);
	installed[name] = { version:v, healthy:true };
	if (name == pkg.compat) return { error:'Other broken package', details:'Full command output' };
	if (name == pkg.theme) {
		assert(io.read(handoff,4096) === original);
		assert(require('fs').unlink(path));
	}
	return { success:true };
};
const request = { expected:v, restart_id:io.randomID() };
const offline = theme.apply(request);
assert(offline.phase === 'download' && !offline.resume_available && !theme.pending() && !length(sequence));
assert(!length(require('fs').glob('/tmp/pt.*')) && io.read(path,4096) === original);
unavailable = false;
io.directory('/etc/argon-config-migration');
io.exclusive(handoff,raw);
const conflict = theme.apply(request);
assert(conflict.error === 'Conflicting Argon migration backup' && !theme.pending() && !length(sequence));
assert(io.read(path,4096) === original && io.read(handoff,4096) === raw && require('fs').unlink(handoff));
const failure = theme.apply(request);
assert(failure.error && failure.resume_available && failure.details === 'Full command output',io.stringify(failure));
assert(theme.pending().original === original);
reject(() => theme.apply(request));
installed[pkg.compat].healthy = false;
assert(theme.apply({ ...request,resume:'1' }).error && length(sequence) == 1);
installed[pkg.compat].healthy = true;
const resume = { ...request,resume:'1' }, backup = '/etc/podkop-tweaker-argon.backup';
io.publish(backup,'changed',original);
reject(() => theme.apply(resume));
io.publish(backup,original,'changed');
const external = original+'# manual change\n';
io.publish(path,external,original);
assert(theme.apply(resume).error && length(sequence) === 1 && io.read(path,4096) === external);
io.publish(path,original,external);
const phases = [];
const css = theme.apply(resume,stage => push(phases,stage));
assert(pkg.theme in phases && names[2] in phases && phases[-1] === 'css');
assert(css.phase === 'css' && css.resume_available && css.error === 'Synthetic CSS conflict');
assert(!reloads && !queued && !injected && edit.equal(sequence,names));
const migrated = io.read(path,4096);
theme.verify(rows,migrated,true);
cssBlocked = false;
const reload = theme.apply(resume);
assert(reload.phase === 'rpcd' && reload.resume_available && reload.details === 'Synthetic reload failure');
assert(!queued && theme.pending().original === original && edit.equal(sequence,names));
assert(io.read(path,4096) === migrated);
io.publish(handoff,external,original);
assert(theme.apply(resume).error === 'Argon handoff changed' && io.read(handoff,4096) === external);
io.publish(handoff,original,external);
const edited = replace(migrated,"'one'","'edited'");
io.publish(path,edited,migrated);
assert(index(theme.apply(resume).error,'Argon setting changed') >= 0 && io.read(path,4096) === edited);
assert(reloads === 1 && !queued && theme.pending().original === original);
io.publish(path,migrated,edited);
const result = theme.apply(resume,stage => push(phases,stage));
assert(join(',',slice(phases,-4)) === 'css,rpcd,cache,restart');
assert(result.success && result.version === v && !theme.pending() && injected,io.stringify(result));
assert(edit.equal(sequence,names) && queued === 1 && reloads === 2);
theme.verify(rows,io.read(path,4096),true);
print('PASS: Argon predownload, APK, CSS and rpcd failures, verified migration, conflict handling and explicit Resume\n');

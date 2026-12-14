'use strict';
import * as fs from 'fs';
const theme = require('pt.theme'), io = require('pt.io'), pkg = require('pt.packages'), edit = require('pt.edit');
const sys = require('pt.system'), net = require('pt.net'), argon = require('pt.argon'), web = require('pt.web');
const reject = loadfile('tests/checks.uc')().reject;
const path = '/etc/config/argon', backup = '/etc/podkop-tweaker-argon.backup';
const state = '/etc/podkop-tweaker-argon-update.json', v = '3.2.2-r1', prior = '3.2.1-r1';
const ru = 'luci-i18n-argon-config-ru', names = [pkg.theme,ru];
const original = `config global
	option online_wallpaper 'none'
	option dark_primary '#344556'
	option blur '6'
	option blur_dark '8'
	list extra 'one'
	list extra 'two'
config typography 'typography'
	option font_family 'Medeo Sans'
	option font_size '18'
`;
const rows = theme.expected(original,v), raw = theme.serialize(rows);
assert(rows[0].options.dark_glass_mode === 'custom' && rows[0].options.dark_primary_mode === 'custom');
theme.verify(rows,raw);
const reordered = theme.snapshot(raw);
reordered[0].options.extra = ['two','one'];
reject(() => theme.verify(rows,theme.serialize(reordered)),'global.extra');
const sparse = theme.expected("config typography 'typography'\n option font_size '18'\n",v);
assert(sparse[1].kind === 'global' && sparse[1].options.dark_primary_mode === 'auto' &&
	sparse[1].options.dark_glass_mode === 'inherit');
// 3.2 separates the provider setting. A pre-existing destination must survive.
const early = "config global\n option online_wallpaper 'unsplash'\n option use_api_key 'fixture'\n";
assert(theme.expected(early,'3.1.4-r1')[0].options.use_api_key === 'fixture');
assert(theme.expected(early,v)[0].options.unsplash_api_key === 'fixture');
const occupied = theme.expected(early+" option unsplash_api_key 'existing'\n",v)[0].options;
assert(occupied.unsplash_api_key === 'existing' && occupied.legacy_wallpaper_api_key === 'fixture');
assert(theme.expected(replace(early,'unsplash','none'),v)[0].options.legacy_wallpaper_api_key === 'fixture');

function asset(name) {
	const file = `${name}-${v}.apk`;
	return { name:file, size:300, digest:'sha256:'+io.sha256(file),
		browser_download_url:`https://github.com/${pkg.argon}/releases/download/v3.2.2/${file}` };
}
const release = pkg.themeRelease({tag_name:'v3.2.2',assets:map(names,asset)});
const installed = { 'base-files':{}, [pkg.theme]:{version:prior,healthy:true}, [ru]:{version:prior,healthy:true} };
const sequence = [], downloads = [], phases = [];
io.exclusive(path,original);
io.exclusive('/etc/openwrt_release',"DISTRIB_RELEASE='25.12.6'\n");
require('pt.builds').binary = () => ({installed:false});
sys.cached = () => release;
pkg.inventory = () => installed;
net.route = () => null;
let unavailable = true, reloads = 0, queued = 0, injected = 0, cssBlocked = true;
net.download = (file,asset) => {
	push(downloads,asset.name);
	if (unavailable && asset.name === ru+'-'+v+'.apk') die('Fixture download failed');
	io.exclusive(file,asset.name);
};
net.verify = (file,asset) => assert(io.read(file,1024) === asset.name);
web.clear = themeOnly => assert(themeOnly === true);
web.queue = (id,target,version) => {
	assert(target === 'theme' && version === v);
	queued++;
	return {success:true,version};
};
argon.inject = s => {
	if (cssBlocked) die('Synthetic CSS conflict');
	assert(s.font_family === 'Medeo Sans' && s.font_size === '18');
	injected++;
};
let install;
io.exec = args => {
	if (args[1] == '--version') return { success:true,output:'apk-tools 3.0.5' };
	if (args[0] == '/etc/init.d/rpcd') return { success:++reloads > 1, details:'Synthetic reload failure' };
	assert(args[0] == 'apk' && args[1] == 'add' && args[2] == '--allow-untrusted');
	const name = replace(io.read(args[3],1024),'-'+v+'.apk','');
	push(sequence,name);
	return install(name);
};
install = name => {
	installed[name] = { version:v, healthy:true };
	if (name === pkg.theme) {
		assert(io.read(backup,4096) === original && fs.unlink(path));
		return { error:'Interrupted after installation', details:'Full command output' };
	}
	return { success:true };
};
const request = { expected:v, restart_id:io.randomID() };
const resume = { ...request,resume:'1' };
installed[pkg.theme].version = '2.4.8-r1';
reject(() => theme.apply(request),'3.0.0');
installed[pkg.theme].version = prior;
const leftover = '/etc/argon-config-migration/argon';
io.directory('/etc/argon-config-migration');
io.exclusive(leftover,'unrelated');
assert(index(theme.apply(request).error,'Unresolved Argon') >= 0);
assert(io.read(leftover,4096) === 'unrelated' && fs.unlink(leftover));
assert(!length(downloads) && !io.stat(state) && !io.stat(backup) && io.read(path,4096) === original);
const offline = theme.apply(request);
assert(offline.phase === 'download' && !offline.resume_available && !theme.pending() && !length(sequence));
assert(!length(fs.glob('/tmp/pt.*')) && !io.stat(backup) && io.read(path,4096) === original);
unavailable = false;
const external = original+'# manual change\n';
const conflict = theme.apply(request,stage => {
	if (stage === 'backup') io.publish(path,external,original);
});
assert(conflict.resume_available && !length(sequence) && io.read(path,4096) === external);
io.publish(path,original,external);
reject(() => theme.apply(request),'Recovery state changed');
reject(() => theme.apply({...resume,expected:prior}),'Theme target changed');
io.publish(backup,'changed',original);
reject(() => theme.apply(resume),'Argon backup changed');
io.publish(backup,original,'changed');

// Older schema-2 plans can list an unused APK. It cannot authorize a step.
const saved = theme.pending(), empty = 'luci-app-argon-config';
saved.plan.release.packages[empty] = pkg.descriptor(asset(empty),pkg.argon,release.tag,asset(empty).name,2097152);
const pinned = io.stringify(saved.plan);
io.publish(state,pinned,saved.raw);
reject(() => theme.validate({...saved.plan,steps:[empty,...names]}),'Invalid Argon recovery plan');
const invalid = io.stringify({...saved.plan,before:{[pkg.theme]:{version:'2.4.8-r1'}}});
io.publish(state,invalid,pinned);
reject(() => theme.apply(resume),'3.0.0');
assert(io.read(state,131072) === invalid && io.read(backup,4096) === original && !length(sequence));
io.publish(state,pinned,invalid);
assert(sys.view().argon_theme_resume_available);
sys.cached = () => die('Resume must use the pinned release');
const failure = theme.apply(resume,stage => push(phases,stage));
assert(failure.error && failure.resume_available && failure.details === 'Full command output',io.stringify(failure));
assert(theme.pending().original === original && !io.stat(path));
installed[pkg.theme].healthy = false;
assert(theme.apply(resume).error && length(sequence) === 1);
installed[pkg.theme].healthy = true;
const count = length(downloads);
const css = theme.apply(resume,stage => push(phases,stage));
assert(length(downloads) === count+1 && downloads[-1] === asset(ru).name);
assert(pkg.theme in phases && ru in phases && phases[-1] === 'css');
assert(css.phase === 'css' && css.resume_available && css.error === 'Synthetic CSS conflict');
assert(!reloads && !queued && !injected && edit.equal(sequence,names));
const restored = io.read(path,4096);
theme.verify(rows,restored);
cssBlocked = false;
const reload = theme.apply(resume);
assert(reload.phase === 'rpcd' && reload.resume_available && reload.details === 'Synthetic reload failure');
assert(!queued && theme.pending().original === original && edit.equal(sequence,names));
const edited = replace(restored,"'one'","'edited'");
io.publish(path,edited,restored);
assert(index(theme.apply(resume).error,'Argon setting changed') >= 0 && io.read(path,4096) === edited);
assert(reloads === 1 && !queued && theme.pending().original === original);
io.publish(path,restored,edited);
const result = theme.apply(resume,stage => push(phases,stage));
assert(join(',',slice(phases,-4)) === 'css,rpcd,cache,restart');
assert(result.success && result.version === v && !theme.pending() && injected,io.stringify(result));
assert(edit.equal(sequence,names) && queued === 1 && reloads === 2);
theme.verify(rows,io.read(path,4096));

// Locale-only recovery must neither initialize theme defaults nor install
// a missing package. A changed theme invalidates the pinned locale target.
const local = "# keep exactly\nconfig global\n option mode 'light'\n";
io.publish(path,local,restored);
installed[ru].version = prior;
sys.cached = () => release;
install = name => ({error:'Translation interrupted'});
assert(theme.apply(request).resume_available && edit.equal(theme.pending().plan.steps,[ru]));
installed[pkg.theme].version = prior;
assert(theme.apply(resume).error && length(sequence) === 3);
installed[pkg.theme].version = v;
delete installed[ru];
assert(theme.apply(resume).error && length(sequence) === 3);
installed[ru] = {version:prior,healthy:true};
install = name => {
	assert(name === ru && fs.unlink(path));
	installed[ru].version = v;
	return {success:true};
};
assert(theme.apply(resume).success && io.read(path,4096) === local && io.read(backup,4096) === local);
assert(!theme.pending() && queued === 2 && injected === 2);

// A theme update with no prior file initializes only the global section.
assert(fs.unlink(path));
installed[pkg.theme].version = '3.0.0-r0';
install = name => {
	assert(name === pkg.theme && !io.stat(path));
	installed[pkg.theme].version = v;
	return {success:true};
};
assert(theme.apply(request).success && !theme.pending() && queued === 3 && injected === 2);
const defaults = theme.snapshot(io.read(path,4096));
assert(length(defaults) === 1 && defaults[0].options.online_wallpaper === 'none' && io.read(backup,4096) === '');
print('PASS: Argon 3.x, pinned Resume, APK/CSS/rpcd failures, settings recovery, typography and locale-only updates\n');

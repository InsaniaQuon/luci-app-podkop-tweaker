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
const path = '/etc/config/argon';
io.exclusive(path,original);
io.exclusive('/etc/openwrt_release',"DISTRIB_RELEASE='25.12.6'\n");
sys.scope = () => ({ items:installed, keys:{theme:before} });
sys.cached = () => release;
pkg.inventory = () => installed;
net.route = () => null;
net.download = (file,asset) => io.exclusive(file,asset.name);
net.verify = (file,asset) => assert(io.read(file,1024) === asset.name);
web.clear = () => true;
web.queue = (id,target,version) => ({success:true, version});
argon.inject = s => { injected = s.font_size == '16'; };
io.exec = args => {
	if (args[1] == '--version') return { success:true,output:'apk-tools 3.0.5' };
	if (args[0] == '/etc/init.d/rpcd') return { success:true };
	assert(args[0] == 'apk' && args[1] == 'add' && args[2] == '--allow-untrusted');
	const name = names[length(sequence)];
	assert(io.read(args[3],1024) === name+'-'+v+'.apk');
	push(sequence,name);
	installed[name] = { version:v, healthy:true };
	if (name == pkg.compat) return { error:'Other broken package', details:'Full command output' };
	if (name == pkg.theme) {
		assert(io.read('/etc/argon-config-migration/argon',4096) === original);
		assert(require('fs').unlink(path));
	}
	return { success:true };
};
const request = { expected:v, restart_id:io.randomID() };
const failure = theme.apply(request);
assert(failure.error && failure.resume_available && failure.details === 'Full command output',io.stringify(failure));
assert(theme.pending().original === original);
reject(() => theme.apply(request));
installed[pkg.compat].healthy = false;
assert(theme.apply({ ...request,resume:'1' }).error && length(sequence) == 1);
installed[pkg.compat].healthy = true;
const result = theme.apply({ ...request,resume:'1' });
assert(result.success && result.version === v && !theme.pending() && injected,io.stringify(result));
assert(edit.equal(sequence,names));
theme.verify(rows,io.read(path,4096),true);
print('PASS: Argon saved plan, incomplete package, explicit resume, missing config, ordered lists and typography\n');

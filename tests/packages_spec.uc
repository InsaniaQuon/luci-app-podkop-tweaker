'use strict';
const pkg = require('pt.packages'), engine = require('pt.engine'), io = require('pt.io'), sys = require('pt.system');
function fails(fn) {
	let caught = false;
	try { fn(); } catch (e) { caught = true; }
	assert(caught, 'Expected rejection');
}
const item = { arch:'aarch64_cortex-a53', version:'1.14.6-r30', healthy:true };
const facts = engine.installed({ installed:true, version:'1.14.6-pdk-r30', flavor:'slim' }, { 'podkop-engine':item });
assert(facts.arch === item.arch);
assert(engine.installed({ installed:true, version:'1.14.6-pdk-r30', flavor:'full' }, { 'podkop-engine':item }).error);
const entry = { checked:100, scope:io.sha256(io.stringify(facts)), result:{} };
assert(sys.fresh(entry,facts,200) && !sys.fresh(entry,facts,99) && !sys.fresh(entry,facts,86500));
for (let key in ['version','flavor','arch']) assert(!sys.fresh(entry,{ ...facts, [key]:'other' },200));
entry.result.rollback_error = 'atom';
assert(!sys.fresh(entry,facts,220));
const prev = engine.previous(join('', map(['v1.13.21-r87','v1.14.4-r29','v1.14.6-r30','v1.14.7-r31'],
	v => `<id>tag:github.com,2008:Repository/2/${v}</id>`)), facts.version);
assert(prev === 'v1.14.4-r29');
function release(repo, tag, names) {
	return { tag_name:tag, assets:map(names, name => ({ name, size:300, digest:'sha256:' + io.sha256(name),
		browser_download_url:`https://github.com/${repo}/releases/download/${tag}/${name}` })) };
}
const latest = release(pkg.engine,'v1.14.7-r31',['podkop-engine_1.14.7-r31_openwrt_aarch64_cortex-a53.apk']);
const a = engine.asset(latest,facts), expected = engine.target(facts,'latest',a);
fails(() => engine.target(facts,'rollback',a));
fails(() => engine.target({ ...facts, flavor:'full' },'latest',a));
fails(() => engine.target(facts,'latest',{ ...a, url:a.url+'?x' }));
fails(() => engine.target(facts,'latest',{ ...a, sha256:'abc' }));
const other = engine.asset(release(pkg.engine,'v1.14.6-r30',['podkop-engine-full_1.14.6-r30_openwrt_aarch64_cortex-a53.apk']),
	{ ...facts, flavor:'full' });
assert(engine.target(facts,'switch',other).flavor === 'full');
const restart = { success:true, previous_running:true, previous_instance:'12:300', previous_identity_known:true,
	command_result_known:true, command_exit_code:0 };
const actual = { ...expected, installed:true }, live = { running:true, instance:'12:301' };
assert(engine.proof(expected,actual,restart,live,true).success);
assert(!engine.proof(expected,actual,restart,{ ...live, instance:'12:300' },true).success);
assert(!engine.proof(expected,actual,{ ...restart, previous_identity_known:false },live,true).success);
assert(!engine.proof(expected,actual,restart,live,false).success);
assert(!engine.proof(expected,{ ...actual, flavor:'full' },restart,live,true).success);
assert(!engine.proof(expected,facts,restart,live,true).success);
const names = [pkg.theme, pkg.compat, 'luci-i18n-argon-config-ru'], installed = {};
for (let name in names) installed[name] = { version:'2.4.4-r1' };
const theme = pkg.themeRelease(release(pkg.argon, 'v3.2.1', map(names, n => n+'-3.2.1-r1.apk')));
assert(join(',',pkg.steps(theme,installed)) === join(',',[names[1],names[0],names[2]]));
delete theme.packages[names[2]];
fails(() => pkg.steps(theme,installed));
print('PASS: engine scope, rollback discovery, canonical assets, executable and process proof, Argon APK order\n');

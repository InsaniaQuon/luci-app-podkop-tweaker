'use strict';
const sys = require('pt.system'), pkg = require('pt.packages'), io = require('pt.io');
const net = require('pt.net'), web = require('pt.web'), builds = require('pt.builds');
const info = require('pt.version'), api = require('pt.api'), reject = loadfile('tests/checks.uc')().reject;
const installed = {
	podkop:{version:'0.7.24-r1'}, [pkg.theme]:{version:'3.2.1-r1',healthy:true},
	'podkop-engine':{version:'1.14.6-r30',arch:'aarch64_cortex-a53',healthy:true}
};
pkg.inventory = () => installed;
builds.binary = () => ({installed:true,flavor:'slim',version:'1.14.6-pdk-r30'});
net.route = () => null;
const key = sys.scope().keys;
io.directory('/tmp/pt-v5');
const versions = {podkop:'0.7.25',engine:'1.14.7-pdk-r31',theme:'3.2.2-r1',tweaker:'5.9.9'};
for (let source, v in versions) {
	const old = source === 'engine' ? {latest:{tag:'v1.14.7-r31'}} : {version:v};
	io.exclusive(sys.cachePath(source),io.stringify({checked:time()-86500,scope:io.sha256(io.stringify(key[source])),
		result:{...old,url:'old asset',sha256:io.sha256('old asset')}}));
}
let calls = 0, stages = [], response = {code:22,details:'PT_HTTP:403:0'};
io.exec = argv => {
	assert(argv[0] === '/usr/bin/curl' && '--write-out' in argv && '=https' in argv);
	calls++;
	return response;
};
const failed = sys.check({},phase => push(stages,phase));
assert(calls === 4 && join(',',stages) === 'podkop,engine,theme,tweaker,verify');
assert(failed.tweaker_version === info.version && failed.argon_theme_version === '3.2.1-r1');
assert(failed.podkop_version === '0.7.24' && failed.engine.version === '1.14.6-pdk-r30');
assert(!failed.tweaker_download_url && !failed.tweaker_sha256 && !failed.update_available);
for (let source, v in versions) {
	const entry = sys.cached(source,key[source]);
	assert(failed.checks[source].last_version === v && index(failed.checks[source].error,'rate limit reached (HTTP 403)') >= 0);
	assert(!entry.version && !entry.url && !entry.sha256 && !entry.latest && !entry.packages);
}
assert(!sys.check({}).check_due && calls === 4, 'Recent failures should not generate another check');
response = {code:28,details:'private fixture'};
const timed = sys.check({force:'1'});
assert(calls === 8 && timed.checks.tweaker.last_version === versions.tweaker);
assert(index(timed.checks.theme.error,'timed out') >= 0 && index(io.stringify(timed),'private fixture') < 0);
installed.podkop.version = '0.7.25-r1';
response = {code:22,details:'PT_HTTP:503:'};
const changed = sys.check({});
assert(calls === 9 && !changed.checks.podkop.last_version && index(changed.checks.podkop.error,'HTTP 503') >= 0);
assert(changed.checks.engine.last_version === versions.engine);
web.clear(true);
assert(!io.stat(sys.cachePath('theme')) && api.system_info.run({}).check_due);
for (let source in ['engine','podkop','tweaker']) assert(io.stat(sys.cachePath(source)));
installed[pkg.theme].version = '3.2.2-r1';
const name = 'luci-theme-argon-3.2.2-r1.apk';
response = {success:true,output:io.stringify({draft:false,prerelease:false,tag_name:'v3.2.2',assets:[
	{name,size:123,digest:'sha256:'+io.sha256(name),browser_download_url:`https://github.com/${pkg.argon}/releases/download/v3.2.2/${name}`}
]})};
const updated = sys.check({});
assert(calls === 10 && updated.argon_theme_version === '3.2.2-r1' && updated.checks.theme.update_available === false);
assert(!updated.check_due && !updated.argon_theme_error && updated.checks.engine.error);
// The optional empty package neither owns a cache entry nor triggers an offer.
installed['luci-app-argon-config'] = {version:'3.0.0-r1',healthy:true};
assert(!sys.check({}).checks.theme.update_available && calls === 10);
installed[pkg.theme].version = '2.4.8-r1';
const unsupported = sys.check({});
assert(calls === 10 && !unsupported.check_due && unsupported.argon_theme_version === '2.4.8-r1');
assert(!unsupported.checks.theme && index(unsupported.argon_theme_error,'3.0.0') >= 0 && !unsupported.argon_theme_latest &&
	!unsupported.argon_theme_update_available && !unsupported.argon_theme_resume_available);
assert(unsupported.checks.engine.error === updated.checks.engine.error);
installed[pkg.theme].version = '3.2.2-r1';
const locale = 'luci-i18n-argon-config-ru-3.2.2-r1.apk', metadata = io.decode(response.output);
installed['luci-i18n-argon-config-ru'] = {version:'3.2.1-r1',healthy:true};
push(metadata.assets,{name:locale,size:123,digest:'sha256:'+io.sha256(locale),
	browser_download_url:`https://github.com/${pkg.argon}/releases/download/v3.2.2/${locale}`});
response.output = io.stringify(metadata);
const translations = sys.check({});
assert(calls === 11 && translations.argon_theme_latest === translations.argon_theme_version &&
	translations.checks.theme.update_available && translations.argon_theme_update_available);
web.clear();
for (let source in keys(versions)) assert(!io.stat(sys.cachePath(source)));
pkg.inventory = () => die('APK temporarily unavailable');
assert(api.system_info.run({activity:'1'}).activity == null);
reject(() => api.system_info.run({}),'APK temporarily unavailable');
print('PASS: per-source release errors, no stale actions, scoped cache invalidation and recovery\n');

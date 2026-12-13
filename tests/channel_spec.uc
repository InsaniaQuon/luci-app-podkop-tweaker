'use strict';
const io = require('pt.io'), channel = require('pt.channel'), update = require('pt.update');
const net = require('pt.net');
function reject(fn) {
	let caught = false;
	try { fn(); } catch (e) { caught = true; }
	assert(caught,'Expected a channel rejection');
}
const repo = 'InsaniaQuon/luci-app-podkop-tweaker';
function pin(v,name) {
	name ??= `luci-app-podkop-tweaker-v${v}.tar.gz`;
	return {version:v,name,size:200,sha256:io.sha256(name),url:`https://github.com/${repo}/releases/download/v${v}/${name}`};
}
const target = pin('5.10.0'), data = { format:1,channel:'tweaker-5',target,bridge:pin('4.17.0'),
	migrator:pin('5.10.0','migrator.json'),sources:{'4.16.2':pin('4.16.2')} };
const releases = [{tag_name:'v5.9.9',draft:false},{tag_name:'v4.17.0',draft:false,prerelease:false},
	{tag_name:'v5.10.0',draft:false,prerelease:true},{tag_name:'v5.20.0',draft:true}];
const classic = [{tag_name:'v4.9.0',draft:false,prerelease:false},releases[1],releases[3],
	{tag_name:'v4.18.0',draft:false,prerelease:true}];
assert(channel.latest(releases) === '5.10.0');
assert(channel.latest(releases,true) === '5.10.0');
assert(channel.latest(classic,true) === '4.17.0');
reject(() => channel.latest(classic));
reject(() => channel.latest([],true));
reject(() => channel.latest([{tag_name:'v4.016.0',draft:false,prerelease:false}],true));
assert(channel.validate(data,'5.10.0').target === target);
reject(() => channel.validate(data,'5.9.9'));
for (let entry in [{format:2},{channel:'dev'},{bridge:pin('4.16.0')},{migrator:pin('5.9.9','migrator.json')},
	{target:pin('4.17.0')},{sources:{'4.17.0':pin('4.17.0')}},{sources:{'4.19.1':pin('4.16.9')}},
	{target:{...target,size:2097153}},{target:{...target,url:target.url+'?x'}}])
	reject(() => channel.validate({...data,...entry},null));

// Model only the external verifier and downloads here. The release gate also
// runs the real OpenWrt usign binary against the complete signed candidate.
const signed = io.stringify(data), url = `https://github.com/${repo}/releases/download/v5.10.0/channel.json`;
let checks = 0, requests = 0, downloads = 0, bad = false, listing = classic;
io.exec = args => {
	assert(args[0] === '/usr/bin/usign' && args[1] === '-V');
	assert(index(io.read(args[4],512),'untrusted comment: ') === 0);
	checks++;
	return {success:io.read(args[6],65536) === signed && io.read(args[8],1024) === 'signed'};
};
net.route = () => 'http://127.0.0.1:1234';
net.fetch = (u,p) => {
	assert(p.secure && p.limit <= 262144 && p.proxy === net.route());
	requests++;
	if (u === `https://api.github.com/repos/${repo}/releases?per_page=5`) return {data:io.stringify(listing)};
	assert(u === url || u === url+'.sig');
	return {data:u === url ? signed : bad ? 'wrong' : 'signed'};
};
net.download = () => { downloads++; die('fixture'); };
const reference = channel.release(net.route(),true);
assert(reference.classic_version === '4.17.0' && !reference.url && !reference.sha256 && requests === 1);
assert(update.apply({force:'1',expected:'4.17.0'},true).details === 'No published Tweaker 5.x release');
assert(requests === 2 && !checks && !downloads);
listing = releases;
requests = 0;
assert(channel.release(net.route()).version === target.version && checks === 1 && requests === 3);
const p = {download_url:target.url,expected:target.version,digest:target.sha256};
bad = true;
assert(update.apply(p,true).error && checks === 2 && downloads === 0);
reject(() => channel.release(net.route(),true)); // A broken native signature must not fall back to 4.x.
bad = false;
assert(update.apply({...p,digest:io.sha256('stale')},true).error && checks === 4 && downloads === 0);
assert(update.apply(p,true).error && checks === 5 && requests === 15 && downloads === 1);
print('PASS: display-only classic reference, signed native channel, exact pins and stale check rejection\n');

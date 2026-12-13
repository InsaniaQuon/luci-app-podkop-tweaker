'use strict';
const io = require('pt.io'), api = require('pt.api'), hook = require('pt.hook'), service = require('pt.service');
const out = require('pt.outbound'), bind = require('pt.bindings'), reject = loadfile('tests/checks.uc')().reject;
const path = '/tmp/live.json', candidate = path+'.pt-outbound.Abc123', app = '/etc/config/podkop-tweaker';
const a = 'vless://a@one.test:443#blue', b = 'vless://b@two.test:443#green';
const config = (first,second) => `config settings 'settings'
 option config_path '${path}'
config section 'main'
 option connection_type 'proxy'
 option proxy_config_type 'selector'
 list selector_proxy_links '${first}'
 list selector_proxy_links '${second}'
`;
const one = {type:'vless',server:'one.test',server_port:443,uuid:'a',tls:{enabled:true}};
const two = {...one,server:'two.test',uuid:'b'};
const generated = (x,y) => io.stringify({outbounds:[{...x,tag:'main-1-out'},{...y,tag:'main-2-out'}]});
const policy = {tcp:false,record:true,delay:'500ms',rules:{'removed:node':'podkop-engine','main:green':'fragment'}};
const original = `config settings 'settings'\n option outbound_wrapper_v1 '${trim(io.stringify(policy))}'\n`;
io.exclusive(app,original);
io.exclusive('/etc/config/podkop',config(a,b));
io.exclusive('/etc/config/sing-box',`config sing-box 'main'\n option conffile '${path}'\n`);
io.exclusive(bind.path,bind.bytes({main:[{subscription_url:'https://feed.test/nodes',proxy_name:'blue',
	binding_id:'ab-0',binding_key:bind.key(a)}]}));
io.exclusive(path,generated(one,two));
const read = api.outbound_policy.run, apply = req => api.outbound_policy_apply.run({selection:io.stringify(req)});
let ready = false, feature = false, probes = 0, restarts = 0;
hook.ready = () => ready;
io.exec = argv => {
	assert(join(' ',argv) === '/usr/bin/sing-box version');
	probes++;
	return {success:true,output:'sing-box version 1.14.6-pdk-r30\nTags: podkop_slim\nFeatures: '+(feature ? 'dialer.finalmask' : '')};
};
service.restart = key => {
	assert(key === 'podkop');
	restarts++;
	return {success:false,error:'Synthetic restart failure'};
};
const initial = read(), id = 'main!:ab-0';
assert(initial.count === 2 && initial.rows[0].id === id && !initial.ready && io.read(app,4096) === original);
const assign = {mode:'mask',changes:{[id]:'tlshello-6-98'},revision:initial.revision};
reject(() => apply(assign),'inventory changed');
ready = true;
reject(() => apply(assign),'dialer.finalmask');
assert(probes === 1 && !restarts && io.read(app,4096) === original);
feature = true;
const saved = apply(assign);
assert(!saved.success && saved.applied && saved.settings_saved && restarts === 1);
assert(index(io.read(app,4096),'removed:node') < 0 && io.read(path,4096) === generated(one,two));
const prior = read();
io.publish('/etc/config/podkop',config(b,a),config(a,b));
io.publish(path,generated(two,one),generated(one,two));
reject(() => apply({...assign,revision:prior.revision}),'inventory changed');
reject(() => out.generate(path),'generator path');
io.exclusive(candidate,generated(two,one));
out.generate(candidate);
const rows = io.decode(io.read(candidate,4096)).outbounds;
assert(rows[0].tls.record_fragment && !rows[0].finalmask && !rows[1].tls.record_fragment);
assert(rows[1].finalmask.tcp[0].lengths[0] === '6' && rows[1].finalmask.tcp[1].packets === '1-1');
assert(io.read(path,4096) === generated(two,one));
const current = read();
const fragment = {mode:'fragment',ids:[id],revision:current.revision,record:true,tcp:false,delay:'500ms'};
reject(() => apply(fragment),'Explicit mode replacement');
assert(apply({...fragment,replace:true}).settings_saved);
assert(restarts === 2 && probes === 2 && read().mask.selected === 0);
print('PASS: outbound apply, stale revisions, binding reorder, generator candidate isolation and explicit replacement\n');

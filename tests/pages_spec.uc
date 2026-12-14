'use strict';
const io = require('pt.io'), conf = require('pt.config'), argon = require('pt.argon');
const bundle = require('pt.bundle'), stubby = require('pt.stubby'), api = require('pt.api'), bind = require('pt.bindings');
function reject(fn) {
	let caught = false;
	try { fn(); } catch (e) { caught = true; }
	assert(caught, 'Expected rejection');
}
const init = "#!/bin/sh\nstart_service() {\n  procd_set_param user stubby  # user stubby\n}\n";
assert(stubby.declaration(init).candidate === replace(init,'user stubby  #','user root  #'));
for (let raw in [init + init, init + 'procd_set_param user root\n', replace(init,'user stubby','user $USER'),
	'cat <<EOF\n' + init + 'EOF\n', "data='\n" + init + "'\n"]) reject(() => stubby.declaration(raw));
assert(length(conf.parse(stubby.template)) === 7);
const css = argon.block({ font_family:'custom',font_family_custom:'My Face;{}',menu_padding:'8' });
assert(index(css,'My Face;{}') < 0 && index(css,'padding-top: 8px;') > 0);
const wrapped = 'left' + css + 'right';
assert(argon.replaceBlock(wrapped) === 'leftright');
reject(() => argon.replaceBlock(wrapped + css));
reject(() => argon.replaceBlock(substr(wrapped,0,45)));
reject(() => argon.settings({font_weight:'500; color:red'}));
const app = '/etc/config/podkop-tweaker', defaults = io.read('etc/config/podkop-tweaker',1024);
io.exclusive(app,defaults);
assert(argon.visible() && argon.context().showArgon && api.tweaker_appearance.run().settings.profile === 'soft');
const unset = "config settings 'settings'\n", hidden = unset + " option show_argon_tab '0'\n";
io.publish(app,unset,defaults);
assert(argon.visible() && argon.context().showArgon);
io.publish(app,hidden,unset);
assert(!argon.visible() && !argon.context().showArgon);
assert(api.tweaker_appearance.run().error && api.argon_typography.run().error);
const enabled = defaults + "# preserved\n";
io.publish(app,enabled,hidden);
const settings = { ...api.tweaker_appearance.run().settings,profile:'contrast',color_success_light:'#ABCDEF' };
assert(api.tweaker_appearance_save.run(settings).settings.color_success_light === '#abcdef');
assert(api.tweaker_appearance_reset.run().settings.color_success_light === '#abcdef');
assert(api.tweaker_appearance_colors_reset.run().settings.color_success_light === '#00be00');
assert(index(io.read(app,2048),'# preserved') >= 0);
const podkop = "config settings 'settings'\n option config_path '/etc/sing-box/custom.json'\n";
const service = "config sing-box 'main'\n option conffile '/etc/sing-box/custom.json'\n option user root\n option enabled 1\n";
assert(bundle.validateService(service,podkop) === '/etc/sing-box/custom.json');
reject(() => bundle.validateService(replace(service,'custom','wrong'),podkop));
reject(() => bundle.validateService(replace(service,'root','nobody'),podkop));
io.exclusive('/etc/config/podkop',podkop);
const data = { version:1, '.sync_inventory':{ secret:true }, extra:{ flag:true },
	section:[false,null,{ subscription_url:'https://example.test/one' }] };
io.exclusive(bind.path,bind.bytes(data));
const result = bundle.download({ items:'podkop,tweaker,subs,stubby,argon,fragment' });
const copy = io.decode(result.body);
assert(copy.version === 2 && copy.omitted.argon.reason === 'not_found');
assert(match(result.filename,/^[0-9]{2}\.[0-9]{2}\.[0-9]{4}_[0-9]{2}\.[0-9]{2}-podkop-tweaker-v[0-9.]+-backup\.json$/));
assert(copy.items.podkop.content === podkop && copy.omitted.stubby.reason == 'not_found' && !copy.items.fragment);
assert(!copy.items.subs.data['.sync_inventory'] && copy.items.subs.data.section[2].subscription_url);
copy.items.subs.data['.sync_inventory'] = { injected:true };
copy.items.fragment = { content:'legacy' };
copy.items.tweaker.content = defaults;
// Only the procd session bus is outside this fixture.
const sync = require('pt.sync');
sync.settled = () => true;
const request = { content:io.stringify(copy),items:'subs,tweaker,fragment' };
const review = bundle.preflight(request);
assert(review.ready && review.checks.subs.warning,io.stringify(review));
const restored = bundle.restore({ ...request, revision:review.revision });
assert(restored.complete && restored.results.subs.ok && restored.results.tweaker.ok && 'fragment' in restored.skipped,
	io.stringify(restored));
assert(length(bind.load().state['.sync_inventory'].boot) === 36 && bind.load().state.extra.flag);
assert(io.read(app,2048) === defaults && io.read(app+'.bundle-backup',2048) === enabled);
let restarts = 0;
const finished = bundle.finish({ singbox:{ applied:true,ok:true,service:'singbox' },
	'singbox-uci':{ applied:true,ok:true,service:'singbox' } },key => {
	assert(key == 'singbox'); restarts++; return { success:false,error:'native failure' };
});
assert(restarts === 1 && finished.partial && !finished.success && finished.results['singbox-uci'].restart_required);
print('PASS: Stubby init and template, isolated appearance resets, CSS ownership, bundle portability and restart attribution\n');

'use strict';
import * as fs from 'fs';
const io = require('pt.io'), bind = require('pt.bindings'), schedule = require('pt.schedule');
const subs = require('pt.subscriptions'), net = require('pt.net'), service = require('pt.service');
const journal = require('pt.journal'), api = require('pt.api'), reject = loadfile('tests/checks.uc')().reject;
const path = '/etc/config/podkop', log = '/etc/config/pt-update.log';
const link = 'vless://a@one.test:443#blue', next = 'vless://a@one.test:443#green', feed = 'https://feed.test/nodes';
const raw = `config section 'main'\n option connection_type 'proxy'\n option proxy_config_type 'url'\n option proxy_string '${link}'\n`;
const slot = { subscription_url:feed,proxy_name:'blue',binding_id:'ab-0',binding_key:bind.key(link) };
const initial = bind.bytes({version:1,main:[null,slot],settings:{log_display_count:7},custom:{keep:true}});
const owner = {section:'main',index:'1',previous_link:link,previous_url:feed,previous_name:'blue',previous_binding:'ab-0'};
io.exclusive(path,raw);
io.exclusive('/etc/config/podkop-tweaker',"config settings 'settings'\n");
let restarts = 0, downloads = 0;
service.restart = () => { restarts++; return {success:true}; };
net.fetch = () => { downloads++; return {data:next}; };
for (let invalid in ['', ' ', '{', '{"settings":{"auto_update_on_restart":0}}',io.stringify({main:[slot,slot]})]) {
	io.exclusive(bind.path,invalid);
	reject(() => schedule.save({log_only:'1',log_display_count:'4'}));
	reject(() => api.export_bundle.run({items:'subs'}));
	reject(() => api.subscription_detach.run(owner));
	assert(!subs.run('auto').success && !downloads && !restarts);
	assert(io.read(bind.path,4096) === invalid && fs.unlink(bind.path));
}
io.exclusive(bind.path,initial);
net.fetch = url => {
	downloads++;
	assert(url === feed);
	// This succeeds only outside both update locks. The response is now stale.
	assert(api.subscription_detach.run(owner).success);
	return {data:next};
};
const detached = subs.run('manual');
assert(detached.skipped === 1 && !detached.applied && !restarts && downloads === 1);
assert(!bind.load().state.main[1] && io.read(path,4096) === raw && !io.stat(path+'.sub-backup'));
io.publish(bind.path,initial,bind.load().raw);
net.fetch = () => {
	downloads++;
	if (downloads === 2) return {error:'fixture timeout',code:28};
	assert(schedule.save({log_only:'1',log_display_count:'8'}).success);
	return {data:next};
};
const ok = subs.run('auto'), updated = bind.load().state;
assert(ok.success && ok.updated === 1 && ok.journal.finalized && restarts === 1 && downloads === 3);
assert(updated.main[1].binding_id === slot.binding_id && updated.main[1].proxy_name === 'green');
assert(updated.settings.log_display_count === 8 && updated.custom.keep && io.read(path+'.sub-backup',4096) === raw);

// An external state edit just after config publication must survive. Do not
// restart against a partially committed batch, or claim that nothing changed.
net.fetch = () => ({data:link});
const publish = io.publish;
io.publish = (target,bytes,old,mode) => {
	publish(target,bytes,old,mode);
	if (target === path) publish(bind.path,initial,bind.load().raw);
};
const partial = subs.run('manual');
io.publish = publish;
assert(partial.applied && partial.unknown && !partial.success && partial.restart_required && restarts === 1);
assert(io.read(path,4096) === raw && bind.load().raw === initial && !length(fs.glob(bind.path+'.pt-*')));

function event() {
	return { timestamp:journal.stamp(),mode:'auto',operation_id:io.randomID(),applied:true,
		outcomes:[],updated:1,failed:0,skipped:0,unchanged:0 };
}
const conflict = journal.finish(event(),() => {
	restarts++;
	const before = journal.read();
	assert(journal.automatic(before).last_auto_pending);
	publish(log,'other writer\n',before);
	return {success:true};
});
assert(conflict.journal.recorded && !conflict.journal.finalized && conflict.journal.error);
assert(conflict.service === 'requested' && conflict.outcome === 'partial' && journal.read() === 'other writer\n');
assert(fs.unlink(log) && fs.mkdir(log,0700));
const blocked = journal.finish(event(),() => { restarts++; });
assert(!blocked.journal.recorded && blocked.restart_required && restarts === 2);
reject(() => api.read_update_log.run());
assert(fs.rmdir(log));

assert(fs.mkdir('/etc/hotplug.d',0700) && fs.mkdir('/etc/hotplug.d/iface',0700));
const hook = '/etc/hotplug.d/iface/99-pt-subs';
io.exclusive(hook,'unrelated hook');
const save = schedule.save({auto_update_interval:'4',auto_update_start:'05:15',auto_update_on_restart:'1',log_display_count:'9'});
assert(save.applied && save.settings_saved && save.error && !save.success);
assert(io.read(hook,1024) === 'unrelated hook' && schedule.settings().auto_update_interval === 4);
assert(schedule.save({log_only:'1',log_display_count:'13'}).success && schedule.settings().auto_update_on_restart);
assert(io.read(hook,1024) === 'unrelated hook' && bind.load().state.custom.keep);
print('PASS: invalid subscription state, detach during fetch, transient retry, partial publication, journal and scheduler conflicts\n');

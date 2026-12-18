'use strict';
import * as fs from 'fs';
const sync = require('pt.sync'), schedule = require('pt.schedule'), bind = require('pt.bindings');
const config = require('pt.config'), io = require('pt.io'), journal = require('pt.journal');
const link = 'vless://a@one.test:443#blue', id = 'a-0', k = bind.key(link);
const raw = "config settings 'settings'\nconfig section 'main'\n option connection_type 'proxy'\n" +
	` option proxy_config_type 'url'\n option proxy_string '${link}'\n`;
const sections = config.parse(raw);
sync.verify(raw, sections, config.parse(raw));
let rejected = false;
try { sync.verify(raw, sections, config.parse(replace(raw, 'blue', 'green'))); } catch (e) { rejected = true; }
assert(rejected);
const state = { main: [{ subscription_url: 'https://feed.test/', binding_id: id, binding_key: k },
	{ subscription_url: 'https://stale.test/', proxy_name: 'stale' }] };
const snap = { disk: { sections }, rows: bind.inventory(sections, state), stored: { state } };
const before = sync.capture(snap, 'boot', { rules: {} });
const empty = { boot: 'boot', version: 1, nodes: {}, owners: {}, opaque: {} };
assert(before.owners.main[k] === id);
assert(sync.reconcile(state, before, true) === 0);
assert(sync.reconcile(state, empty, true) === 0);
assert(sync.reconcile(state, before, true) === 0);
assert(sync.reconcile(state, { ...empty, boot: 'after' }, false) === 0);
assert(sync.reconcile(state, before, true) === 0);
assert(sync.reconcile(state, { ...empty, nodes: { alt: { [k]: 1 } }, owners: { alt: {} } }, false) === 0);
assert(sync.reconcile(state, before, true) === 0);
assert(sync.reconcile(state, { ...empty, opaque: { alt: '{}' } }, false) === 0);
assert(sync.reconcile(state, before, true) === 0);
assert(sync.reconcile(state, empty, false) === 1 && state.main[0] === null && state.main[1].proxy_name == 'stale');
assert(sync.wake({ type: 'instance.start', data: { service: 'podkop' } }));
assert(sync.wake({ type: 'config.change', data: { config: 'podkop' } }));
assert(!sync.wake({ type: 'config.change', data: { config: 'other' } }));
const cron = '9 8,12,16,20 * * * /usr/bin/pt-auto-update';
assert(schedule.line({ auto_update_start: '08:09', auto_update_interval: 4 }) === cron);
const rest = `# ${cron}\n* * * * * /usr/bin/pt-auto-update --other\n`;
const duplicate = `${rest}${cron}\n${cron}\n`, jobs = schedule.plan(duplicate, cron);
assert(!jobs.matches && jobs.next === rest + cron + '\n' && schedule.plan(jobs.next, null).next === rest);
assert(io.read('usr/bin/pt-auto-update', 1024) === schedule.script);
io.exclusive(bind.path, bind.bytes({ settings: { auto_update_on_restart: true, extra: 99 } }));
assert(schedule.save({ log_only: '1', log_display_count: '7' }).success);
assert(schedule.settings().auto_update_on_restart && bind.load().state.settings.extra === 99);
const first = '01:00 01.01.2026|auto|updated=1|unchanged=0|failed=0';
const second = first + '|id=' + io.randomID() + '|state=pending|service=pending|skipped=0|outcome=pending';
const facts = journal.automatic(`${first}\n${second}\n${first}|oops\n`);
assert(facts.last_auto.legacy && facts.last_auto_pending.state == 'pending');
assert(!journal.automatic(`${second}\n${first}\n`).last_auto_pending);

// Map only the installed launcher into writable guest storage. Exercise
// the actual crontab readback, WAN file, journal tail and status handler.
const http = loadfile('tests/http.uc')(), check = loadfile('tests/checks.uc')();
const launcher = '/tmp/pt-auto-update', tab = '/etc/crontabs/root', hook = '/etc/hotplug.d/iface/99-pt-subs';
const log = '/etc/config/pt-update.log', read = io.read, stat = io.stat;
const mapPath = path => path == '/usr/bin/pt-auto-update' ? launcher : path;
io.read = (path,limit,optional) => read(mapPath(path),limit,optional);
io.stat = path => stat(mapPath(path));
for (let dir in ['/etc/crontabs','/etc/hotplug.d','/etc/hotplug.d/iface']) io.directory(dir);
io.exclusive(launcher,schedule.script,0755);
io.exclusive(tab,duplicate);
io.exclusive(log,check.bytes(65536)+`\n${first}\n${second}\n`);
let crond = {success:true,output:'123\n'}, writes = 0, install = true;
io.exec = (args,seconds) => {
	if (args[0] == 'pidof') {
		assert(args[1] === 'crond' && seconds === 3);
		return crond;
	}
	assert(args[0] === 'crontab' && seconds === 5);
	writes++;
	if (install) io.publish(tab,read(args[1],65536),read(tab,65536));
	return {success:true};
};
const status = () => http.get('auto_update_status').data;
const save = on => http.send('settings_save',{body:'token=test%2Btoken&log_display_count=7&auto_update_start=08%3A09' +
	`&auto_update_interval=${on ? 4 : 0}&auto_update_on_restart=${on ? 1 : 0}`}).data;
const initial = status();
assert(!initial.cron.enabled && initial.cron.running && !initial.cron.matches && length(initial.cron.actual) === 2);
assert(initial.log_window_bytes === 65536 && initial.last_auto.legacy && initial.last_auto_pending.state === 'pending');
assert(initial.launcher.matches && initial.launcher.executable && !initial.hotplug.exists && !writes);
assert(save(true).success && save(true).success && writes === 1);
const after = status();
assert(after.cron.matches && after.cron.expected === cron && read(tab,1024) === rest+cron+'\n');
assert(after.hotplug.matches && after.hotplug.executable && after.hotplug.enabled && bind.load().state.settings.extra === 99);
assert(fs.chmod(launcher,0644));
crond = {code:1,details:''};
const stopped = status();
assert(stopped.cron.running === false && !stopped.launcher.executable && stopped.launcher.matches);
assert(save(true).details === 'Automatic launcher requires repair' && writes === 1);
assert(fs.chmod(launcher,0755));
install = false;
const failed = save(false);
assert(failed.settings_saved && failed.details === 'Cannot install or verify crontab' && io.stat(hook));
crond = {unknown:true};
const uncertain = status();
assert(!exists(uncertain.cron,'running') && !uncertain.cron.enabled && !uncertain.cron.matches);
install = true;
assert(save(false).success && writes === 3 && !io.stat(hook) && read(tab,1024) === rest);
assert(fs.unlink(log) && fs.mkdir(log,0700));
const damaged = status();
assert(damaged.log_error && damaged.cron.matches && !damaged.last_auto && !damaged.last_auto_pending);
print('PASS: sync ownership, cron and WAN activation, command readback, scheduling status and bounded journal\n');

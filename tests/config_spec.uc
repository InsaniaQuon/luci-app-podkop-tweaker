'use strict';
const io = require('pt.io'), c = require('pt.config'), s = require('pt.service');
const a = "# retain\r" + "\nconfig settings 'settings'\n option config_path '/etc/sing-box/custom.json'\n list nodes 'two\nlines'\n";
const b = replace(a, 'two', 'three');
const spec = { key: 'podkop', path: '/tmp/podkop', backup: '/tmp/saved', cap: 1048576 };
const settings = c.parse(a);
assert(settings.settings.nodes[0] == 'two\nlines');
assert(c.checkedPath(settings, { main: { conffile: '/etc/sing-box/custom.json' } }) == settings.settings.config_path);
function reject(fn) {
	let caught = false;
	try { fn(); } catch (e) { caught = true; }
	assert(caught);
}
reject(() => c.checkedPath(settings, { main: { conffile: '/etc/old.json' } }));
io.exclusive(spec.path, a);
assert(c.write(spec, a, { skip: true }).unchanged && !io.stat(spec.backup));
assert(c.write(spec, b, { restart: false }).applied);
assert(io.read(spec.backup, 1024) === a && io.read(spec.path, 1024) === b);
reject(() => c.write(spec, "config broken '", { restart: false }));
assert(c.write(spec, null, { restore: true, restart: false }).applied);
assert(io.read(spec.path, 1024) === a);
reject(() => c.write(spec, b, { restart: false, recheck: () => io.publish(spec.path, 'external', a) }));
assert(io.read(spec.path, 1024) == 'external');
assert(c.write(spec, b, { restart: false }).warning);
assert(io.read(spec.backup, 1024) === a);
const running = { running: true, pid: 1 };
assert(s.identify({ a: { instances: { one: running, two: running } } }, 'a').error);
assert(s.identify({}, 'a').running === false && s.identify(null, 'a').error);
const before = s.evidence({ running: true, instance: '7:1' }, { success: true, code: 0 });
assert(!s.changed(before, { running: true, instance: '7:1' }));
assert(s.changed(before, { running: true, instance: '7:2' }));
assert(!s.changed(s.evidence({}, { code: 0 }), { running: true, instance: '7:2' }));
print('PASS: native multiline UCI, exact rollback, conflicting writer, restart proof\n');

'use strict';
// The stock x86-64 image provides BusyBox and the bounded timeout adapter.
// Run actual shell children without a service, package manager or external IO.
const io = require('pt.io'), svc = require('pt.service');
const literal = "fixture's value $HOME; *";
const exact = io.exec(['/bin/sh','-c','printf %s "$1"','test',literal],3,length(literal));
assert(exact.success && exact.code === 0 && exact.output === literal);
const before = {running:true,instance:'11:42'};
const failed = io.exec(['/bin/sh','-c','printf out; printf err >&2; exit 7'],3);
const known = svc.evidence(before,failed);
assert(!known.success && known.command_result_known && known.command_exit_code === 7 && known.details === 'outerr');
const clipped = io.exec(['/bin/sh','-c','echo once >>/tmp/runs; printf abcdef'],3,4);
const unknown = svc.evidence(before,clipped);
assert(unknown.unknown && !unknown.command_result_known && !unknown.success && unknown.details === 'abcde');
assert(io.read('/tmp/runs',32) === 'once\n');
const timeout = io.exec(['/bin/busybox','sleep','8'],1);
assert(!timeout.success && timeout.code === 124 && timeout.error === 'Command timed out');
print('PASS: real command quoting, bounded output, stderr, exit, timeout and no replay\n');

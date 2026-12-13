'use strict';
if (ARGV[0] == 'generate') require('pt.outbound').generate(assert(ARGV[1]));
else if (ARGV[0] == 'install') require('pt.io').writer(() => require('pt.hook').install());
else die('Expected generate or install');

'use strict';
exit(require('pt.io').writer(() => require('pt.web').restart(ARGV[0])) ? 0 : 1);

'use strict';
import * as fs from 'fs';
assert(ARGV[0] in ['boot','watch']);
loadfile(fs.dirname(sourcepath()) + '/recovery.uc')().guard(ARGV[0] == 'boot',ARGV[1]);

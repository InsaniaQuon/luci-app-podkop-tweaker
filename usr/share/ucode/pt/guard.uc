'use strict';
import * as fs from 'fs';
const rec = loadfile(fs.dirname(sourcepath()) + '/recovery.uc')();
if (ARGV[0] === 'restore') rec.rewind(ARGV[1]);
else {
	assert(ARGV[0] in ['boot','watch']);
	rec.guard(ARGV[0] == 'boot',ARGV[1]);
}

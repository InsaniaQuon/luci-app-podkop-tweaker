// Only the stock x86 release image omits ucode-mod-digest. Use the image's
// sha256sum on exact binary bytes in its isolated tmpfs. The ARM64 gate runs
// the actual digest module. No dummy hashes or successful command stubs.
import * as fs from 'fs';
export function sha256(data) {
	const fd = assert(fs.open('/tmp/hash-input','wx',0600));
	assert(!length(data) || fd.write(data) === length(data));
	assert(fd.close());
	const child = assert(fs.popen('/usr/bin/sha256sum </tmp/hash-input','r'));
	const value = child.read(128);
	assert(child.close() === 0 && fs.unlink('/tmp/hash-input') && match(value,/^[0-9a-f]{64}  -\n$/));
	return substr(value,0,64);
};

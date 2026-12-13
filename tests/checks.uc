'use strict';

// Each spec runs in a fresh guest with disposable /etc, /var and /tmp.
function reject(fn, reason) {
	try { fn(); }
	catch (e) {
		assert(!reason || index(e.message, reason) >= 0, 'Unexpected rejection: ' + e.message);
		return;
	}
	die('Expected rejection: ' + (reason ?? 'invalid input'));
}

function bytes(n) {
	let block = 'test';
	while (length(block) < n) block += block;
	return substr(block, 0, n);
}

return { reject, bytes };

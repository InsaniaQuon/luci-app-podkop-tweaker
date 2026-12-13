'use strict';
import { sha256 } from 'digest';
import * as fs from 'fs';
const info = require('pt.version');

function inspect(params) {
	return { size: length(params.content), sha256: sha256(params.content) };
}

const methods = {
	app_version: { run: () => info },
	inspect_archive: { post: true, field: 'archive', limit: 2097152, run: inspect },
	inspect_bundle: { post: true, limit: 4194304, run: inspect },
	export_config: { run: () => {
		const fd = assert(fs.open('/etc/config/podkop', 'r'));
		const body = fd.read(1048577);
		assert(fd.close() && length(body) && length(body) <= 1048576);
		return { filename: 'podkop', body };
	} }
};

return methods;

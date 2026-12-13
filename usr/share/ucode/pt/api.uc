'use strict';
import { sha256 } from 'digest';
const info = require('pt.version');

function inspect(params) {
	return { size: length(params.content), sha256: sha256(params.content) };
}

const methods = {
	app_version: { run: () => info },
	inspect_archive: { post: true, field: 'archive', limit: 2097152, run: inspect },
	inspect_bundle: { post: true, limit: 4194304, run: inspect }
};

require('pt.config').routes(methods);
return methods;

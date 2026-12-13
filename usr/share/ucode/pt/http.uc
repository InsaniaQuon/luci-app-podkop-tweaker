'use strict';
const transport = require('pt.transport');
const methods = require('pt.api');

// LuCI supplies the authenticated context as the function's call scope.
return {
	dispatch: function(...args) {
		transport.handle(http, ctx, methods, args);
	}
};

'use strict';
'require view';
'require rpc';

const identity = rpc.declare({
	object: 'luci.podkopTweaker', method: 'identity', reject: true, nobatch: true
});

return view.extend({
	handleSaveApply: null, handleSave: null, handleReset: null,
	load: identity,
	render(info) {
		if (!/^5\.\d+\.\d+$/.test(info.version) || !Number.isInteger(info.revision))
			throw new Error('Cannot identify Podkop Tweaker');
		return E('div', { class: 'cbi-map', id: 'cbi-podkop-tweaker' }, [
			E('h2', {}, ['Podkop Tweaker']),
			E('div', { class: 'cbi-section' }, [
				E('span', { id: 'ps-version' }, [document.createTextNode('Podkop Tweaker v' + info.version)])
			])
		]);
	}
});

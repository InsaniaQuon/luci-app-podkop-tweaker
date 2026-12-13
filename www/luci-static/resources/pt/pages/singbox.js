'use strict';
'require baseclass';

const actions = {
    "policy": "outbound_policy",
    "policyApply": "outbound_policy_apply",
    "policyRepair": "outbound_policy_repair",
    "appVersion": "app_version",
    "read": "read_singbox_config",
    "save": "save_singbox_config",
    "status": "singbox_service_status",
    "toggle": "singbox_service_toggle",
    "rollback": "rollback_singbox"
};

function markup(info, html) {
    return `
<div class="cbi-map" id="cbi-podkop-tweaker">
    <h2 name="content">Podkop Tweaker</h2>

<div data-pt-header></div>

    <div class="cbi-section">
        <div class="ps-config-header">
            <span class="ps-config-path">/etc/sing-box/config.json</span>
            <div class="ps-service-status" id="ps-service-status">
                <span class="ps-status-dot checking" id="ps-status-dot"></span>
                <span class="ps-status-text" id="ps-status-text">Checking...</span>
                <button class="btn cbi-button" id="ps-toggle-btn" style="display:none;margin-left:6px;font-size:11px;padding:2px 8px;"></button>
            </div>
        </div>


        <div id="ps-outbound-wrapper" class="ps-outbound-bar">
            <span class="ps-outbound-group"><strong>Outbound Wrapper</strong><span data-role="health">Checking...</span>
                <button type="button" class="btn cbi-button" data-action="repair" hidden>Repair</button></span>
            <span class="ps-outbound-group"><button type="button" class="btn cbi-button" data-action="fragment" aria-describedby="ps-fragment-state" disabled>Fragment</button> <b id="ps-fragment-state" data-role="fragment">Unknown</b></span>
            <span class="ps-outbound-group"><button type="button" class="btn cbi-button" data-action="mask" aria-describedby="ps-mask-state" disabled>FinalMask</button> <b id="ps-mask-state" data-role="mask">Unknown</b></span>
            <button type="button" class="btn cbi-button" data-action="refresh">Refresh</button>
            <span data-role="message" aria-live="polite"></span>
        </div>
        <div class="ps-editor-wrap">
            <div class="ps-line-numbers" id="ps-line-numbers">1</div>
            <textarea id="ps-config-editor" class="ps-config-editor" spellcheck="false" autocomplete="off"></textarea>
        </div>

        <div class="ps-config-actions">
            <button class="btn cbi-button cbi-button-apply" id="ps-config-save" disabled>
                Save Changes
            </button>
            <button class="btn cbi-button" id="ps-config-undo">
                Undo Changes
            </button>
            <button class="btn cbi-button" id="ps-config-diff" disabled>
                Show Diff
            </button>
            <button class="btn cbi-button ps-rollback-btn" id="ps-rollback-btn" style="display:none">
                Rollback
            </button>
            <span class="ps-config-status" id="ps-config-status"></span>
            <button class="btn cbi-button ps-error-btn" id="ps-error-btn" style="display:none">
                &#9888; Error
            </button>
        </div>

        <div class="ps-warning-box">
            <strong>&#9888; Warning:</strong> Editing this file directly can break your sing-box configuration. A backup will be created automatically before saving. If sing-box fails to start, you can roll back. <kbd>Ctrl+S</kbd> to quick-save.
        </div>
    </div>
</div>

<div class="ps-modal" id="ps-error-modal" style="display:none;">
    <div class="ps-modal-content">
        <h3>Error Details</h3>
        <pre class="ps-error-details" id="ps-error-details"></pre>
        <div class="ps-modal-footer">
            <button class="btn cbi-button" id="ps-error-close">Close</button>
        </div>
    </div>
</div>

<div class="ps-modal" id="ps-diff-modal" style="display:none;">
    <div class="ps-modal-content ps-modal-wide">
        <h3>Configuration Changes</h3>
        <div class="ps-diff-stats" id="ps-diff-stats"></div>
        <div class="ps-diff-body" id="ps-diff-body"></div>
        <div class="ps-modal-footer">
            <button class="btn cbi-button" id="ps-diff-close">Close</button>
        </div>
    </div>
</div>




<div class="ps-modal" id="ps-outbound-dialog" style="display:none">
    <div class="ps-modal-content">
        <div class="ps-outbound-layout">
        <div class="ps-outbound-fields">
        <div class="ps-outbound-heading">
            <h3 data-role="title"></h3>
            <p data-role="instructions"></p>
        </div>
        <div data-role="options" hidden>
            <label><input type="checkbox" data-option="record"> TLS Record Fragment</label>
            <label><input type="checkbox" data-option="tcp"> TCP Fragment</label>
            <label class="ps-fallback-row">Fallback delay <input type="text" data-option="delay" maxlength="12" size="7"></label>
        </div>
        <div data-role="nodes"></div>
        </div>
        <aside class="ps-outbound-guide ps-fragment-guide" aria-label="Fragment guidance">
            <p>Try <strong>TLS Record Fragment</strong> first, with TCP Fragment turned off. If the connection still fails, turn off TLS Record Fragment and try <strong>TCP Fragment</strong> on the same node.</p>
            <table aria-label="Fragment mode comparison">
                <thead><tr><th scope="col">ClientHello</th><th scope="col">TLS Record Fragment</th><th scope="col">TCP Fragment</th></tr></thead>
                <tbody>
                    <tr><th scope="row">Split into</th><td>Smaller TLS records</td><td>Separate TCP writes</td></tr>
                    <tr><th scope="row">Timing</th><td>No deliberate delay</td><td>May slow the handshake</td></tr>
                    <tr><th scope="row">Fallback delay</th><td>Not used</td><td>Used if automatic timing is unavailable</td></tr>
                </tbody>
            </table>
        </aside>
        <aside class="ps-outbound-guide ps-mask-guide" aria-label="FinalMask guidance">
            <label>Preview preset
                <select data-option="preset">
                    <option value="podkop-engine">p-engine</option>
                    <option value="tlshello-0-len">tlshello-0-len</option>
                    <option value="tlshello-6-98">tlshello-6-98</option>
                </select>
            </label>
            <div class="ps-mask-cards" data-role="mask-preview" aria-live="polite"></div>
            <p>The first mask splits the TLS ClientHello into records. The second splits the first TCP write into pieces. A write is not necessarily one network packet.</p>
            <dl class="ps-mask-parameters">
                <dt>Packets</dt><dd><code>tlshello</code> selects a complete ClientHello record in the first write. <code>1-1</code> selects only the first write reaching the second mask.</dd>
                <dt>Lengths</dt><dd>Payload bytes per piece. A range such as 11&ndash;24 draws 11 to 23 bytes. A list is used in order, then its last length repeats. In <code>0, 104, 1</code>, the first TLS record has an empty payload.</dd>
                <dt>Delays</dt><dd>Milliseconds between pieces. Zero adds no pause; a single zero for <code>tlshello</code> sends the records together in one write.</dd>
                <dt>Max split</dt><dd>Maximum number of pieces. The last allowed piece takes all remaining bytes; zero means no limit.</dd>
            </dl>
        </aside>
        </div>
        <p class="ps-warning-box">Apply saves this selection and restarts Podkop once. Temporary edits are discarded by regeneration unless selected for persistence.</p>
        <div class="ps-modal-footer">
            <button type="button" class="btn cbi-button cbi-button-apply" data-action="apply">Apply</button>
            <button type="button" class="btn cbi-button" data-action="close">Cancel</button>
        </div>
    </div>
</div>`;
}

function mount(PT) {
(function() {
    PT.checkStale();

    PT.editorPage({
        urls: {
            read: PT.urls.read,
            save: PT.urls.save,
            status: PT.urls.status,
            rollback: PT.urls.rollback,
            toggle: PT.urls.toggle
        },
        toggleDelay: 1000,
        texts: {
            saving: 'Saving and validating...',
            restarting: 'Restarting sing-box...',
            saved: 'Config saved. sing-box restarted.',
            notStarted: 'sing-box did not start after save.',
            notStartedDetail: 'sing-box did not start within 16 seconds after saving.',
            rollbackStillDown: 'Rollback done but sing-box still not running.',
            unchanged: 'No changes detected.'
        },
        extractError: function(resp) {
            var src = resp.details || '';
            var m = src.match(/line (\d+)/);
            return { msg: resp.error || resp.details, line: m ? parseInt(m[1]) : null };
        }
    });
})();
/* Persistent outbound selection. Opening/refreshing never submits a mutation. */
(function () {
    'use strict';
    var bar = document.getElementById('ps-outbound-wrapper');
    var dialog = document.getElementById('ps-outbound-dialog');
    var model = null, mode = null, busy = false, generation = 0;
    var maskChanges = new Map();
    function get(root, kind, key) { return root.querySelector('[data-' + kind + '="' + key + '"]'); }
    function btn(key) { return get(bar, 'action', key); }
    function msg(value) { get(bar, 'role', 'message').textContent = value; }
    function opt(key) { return get(dialog, 'option', key); }
    function badge(key, text, color) {
        var el = get(bar, 'role', key);
        el.textContent = text; el.style.color = 'var(--ps-' + color + ')';
    }
    function validPreset(profile) {
        function range(value) { return typeof value === 'string' && /^\d+(?:-\d+)?$/.test(value); }
        function ranges(list) { return Array.isArray(list) && list.length > 0 && list.every(range); }
        return profile && Array.isArray(profile.tcp) && profile.tcp.length === 2 && profile.tcp.every(function (step,i) {
            return step && step.type === 'fragment' && step.packets === (i === 0 ? 'tlshello' : '1-1') &&
                (step.lengths === undefined ? range(step.length) : ranges(step.lengths)) &&
                (step.delays === undefined ? step.delay === undefined || range(step.delay) : ranges(step.delays)) &&
                (step.max_split === undefined || range(step.max_split));
        });
    }
    function valid(data) {
        if (!data || data.error || typeof data.ready !== 'boolean' || typeof data.revision !== 'string' ||
            !Number.isInteger(data.count) || data.count < 0 || typeof data.tcp !== 'boolean' ||
            typeof data.record !== 'boolean' || typeof data.delay !== 'string' || !data.mask_presets || data.per_node !== true) return false;
        var ids = Array.from(opt('preset').options, function (option) { return option.value; });
        if (!ids.every(function (id) { return validPreset(data.mask_presets[id]); })) return false;
        if (data.count === 0 && data.rows && !Object.keys(data.rows).length) data.rows = [];
        return Array.isArray(data.rows) && data.rows.length === data.count && data.rows.every(function (r) {
            return r && typeof r.tag === 'string' && typeof r.section === 'string' && typeof r.name === 'string' &&
                typeof r.id === 'string' && typeof r.eligible === 'boolean' && (r.preset === undefined || ids.includes(r.preset)) &&
                (r.missing === true ? !r.eligible && r.preset === undefined :
                    typeof r.mask === 'boolean' && typeof r.fragment === 'boolean' && (!r.preset || r.mask)) &&
                (r.wanted === 'mask' ? ids.includes(r.saved_preset) :
                    (r.wanted === undefined || r.wanted === 'fragment') && r.saved_preset === undefined);
        }) && ['mask','fragment'].every(function (k) {
            var x = data[k]; return x && ['ON','OFF','ERROR','Temporary'].indexOf(x.state) !== -1 &&
                [x.selected,x.applied,x.temporary].every(function (v) { return Number.isInteger(v) && v >= 0; });
        });
    }
    function refresh(done) {
        var seq = ++generation;
        if (mode) { dialog.style.display = 'none'; mode = null; maskChanges.clear(); }
        model = null; btn('fragment').disabled = btn('mask').disabled = true; btn('repair').hidden = true;
        PT.getJson(PT.urls.policy, function (data, status, reason) {
            if (seq !== generation) return;
            if (!valid(data)) {
                badge('health','Unknown','warning'); badge('mask','Unknown','warning'); badge('fragment','Unknown','warning');
                msg(data && data.error || reason || 'Invalid wrapper status'); return;
            }
            model = data;
            badge('health',data.ready ? 'Ready' : 'Repair required',data.ready ? 'success' : 'error');
            btn('repair').hidden = data.ready; btn('repair').disabled = busy;
            ['mask','fragment'].forEach(function (k) {
                var x = data[k], text = x.state;
                if (x.state === 'ON' || x.state === 'ERROR') text += ' \u00b7 ' + x.applied + '/' + x.selected;
                if (x.temporary) text += (x.state === 'Temporary' ? ' \u00b7 ' : ' + temporary: ') + x.temporary;
                badge(k,text,({ON:'success',OFF:'text-dim',Temporary:'warning',ERROR:'error'})[x.state]);
                btn(k).disabled = busy;
            });
            if (done) done();
        });
    }
    function presetName(id) { return id === 'podkop-engine' ? 'p-engine' : id; }
    function renderMaskRow(list,r) {
        var label = document.createElement('label'), name = document.createElement('span');
        var select = document.createElement('select'), status = document.createElement('span');
        var saved = r.saved_preset || 'off';
        var canAssign = r.eligible && !(r.mask && !r.preset);
        label.className = 'ps-mask-node';
        name.textContent = r.name + (r.tag && r.tag !== r.name ? ' (' + r.tag + ')' : '');
        select.setAttribute('aria-label','Assign FinalMask for ' + r.section + ': ' + r.name);
        ['off'].concat(Array.from(opt('preset').options, function (o) { return o.value; })).forEach(function (id) {
            var option = document.createElement('option');
            option.value = id;
            option.textContent = id === 'off' ? 'No assignment' : presetName(id);
            option.disabled = id !== 'off' && !canAssign && id !== saved;
            select.appendChild(option);
        });
        select.value = saved;
        select.disabled = !canAssign && !r.saved_preset;
        var observed = r.preset ? presetName(r.preset) : r.mask ? 'Custom mask' : 'Off';
        status.textContent = r.missing ? 'Node missing' : 'In config: ' + observed;
        if (!r.missing && !r.eligible) status.textContent += ' (unavailable)';
        if (r.preset && r.wanted !== 'mask') status.textContent += ' (not managed)';
        status.className = 'ps-mask-observed';
        if (r.preset && !r.fragment) status.classList.add('ps-mask-applied');
        if (r.fragment) status.textContent += ' / Fragment';
        select.onchange = function () {
            if (select.value === saved) maskChanges.delete(r.id);
            else maskChanges.set(r.id,select.value);
            if (select.value !== 'off') { opt('preset').value = select.value; previewMask(); }
            get(dialog,'action','apply').disabled = !model.ready || !maskChanges.size;
        };
        label.appendChild(name); label.appendChild(select); label.appendChild(status);
        list.appendChild(label);
    }
    function previewMask() {
        var preview = get(dialog,'role','mask-preview');
        preview.textContent = '';
        model.mask_presets[opt('preset').value].tcp.forEach(function (step,i) {
            var card = document.createElement('section'), title = document.createElement('h4');
            title.textContent = 'TCP Mask ' + (i + 1) + ' \u00b7 ' + step.packets;
            card.appendChild(title);
            var lines = [
                'Lengths (bytes): ' + (step.lengths ? step.lengths.join(', ') : step.length),
                'Delays (ms): ' + (step.delays ? step.delays.join(', ') : step.delay || '0'),
                'Max split: ' + (step.max_split && step.max_split !== '0' ? step.max_split : 'Unlimited (0)')
            ];
            lines.forEach(function (line) {
                var p = document.createElement('p'); p.textContent = line; card.appendChild(p);
            });
            preview.appendChild(card);
        });
    }
    function open(k) {
        if (!model || busy) return;
        mode = k;
        get(dialog,'role','title').textContent = k === 'mask' ? 'FinalMask' : 'Fragment';
        get(dialog,'role','instructions').textContent = k === 'mask'
            ? 'Choose a preset for each node. In config shows the current mask; Apply saves your changes.'
            : 'Select the nodes to manage after every Podkop regeneration.';
        get(dialog,'role','options').hidden = k !== 'fragment';
        opt('tcp').checked = model.tcp; opt('record').checked = model.record; opt('delay').value = model.delay;
        opt('delay').disabled = !opt('tcp').checked;
        if (k === 'mask') {
            maskChanges.clear();
            var observed = new Set(model.rows.filter(function (r) { return r.eligible && r.preset; })
                .map(function (r) { return r.preset; }));
            opt('preset').value = observed.size === 1 ? Array.from(observed)[0] : opt('preset').options[0].value;
            previewMask();
        }
        var list = get(dialog,'role','nodes'), section = null;
        list.textContent = '';
        var rows = model.rows.filter(function (r) { return k === 'mask' || r.eligible || !r.wanted || r.wanted === k; });
        rows.forEach(function (r) {
            if (section !== r.section) {
                var h = document.createElement('h4'); h.textContent = section = r.section; list.appendChild(h);
            }
            if (k === 'mask') { renderMaskRow(list,r); return; }
            var label = document.createElement('label'), cb = document.createElement('input'), detail = document.createElement('small');
            cb.type = 'checkbox'; cb.value = r.id;
            cb.checked = r.wanted === k || (!r.wanted && r.eligible && r.fragment);
            cb.disabled = r.wanted !== k && (!r.eligible || (r.mask && !r.preset));
            cb.dataset.conflict = String(!!((r.wanted && r.wanted !== k) || r.mask));
            detail.textContent = (r.tag || 'Missing') + (!r.eligible ? ' (unavailable)' :
                r.mask ? ' (' + (presetName(r.preset) || 'custom mask') + ')' : cb.dataset.conflict === 'true' ? ' (other mode)' : '');
            label.appendChild(cb); label.appendChild(document.createTextNode(r.name)); label.appendChild(detail); list.appendChild(label);
        });
        if (!rows.length) list.textContent = 'No Podkop proxy nodes found.';
        get(dialog,'action','apply').disabled = !model.ready || k === 'mask';
        dialog.style.display = 'flex';
    }
    function post(url, params, success) {
        busy = true; ++generation; model = null; mode = null; dialog.style.display = 'none';
        ['fragment','mask','repair','refresh'].forEach(function (k) { btn(k).disabled = true; });
        msg('Working...');
        PT.postJson(url,params,function (data,err) {
            if (err || !data || data.success !== true) {
                busy = false; btn('refresh').disabled = false;
                msg((err && err.data && err.data.settings_saved ? 'Rules saved. ' : '') +
                    (err && err.message || 'Result unknown') + (err && err.details ? ': ' + err.details : ''));
                refresh(); return;
            }
            success(data);
        },120000);
    }
    function finish(message) { busy = false; btn('refresh').disabled = false; msg(message); refresh(); }
    function verify(result) {
        var attempts = 0;
        function probe() {
            PT.getJson(PT.urls.status,function (s) {
                if (s && !s.error && s.running === true && typeof s.instance === 'string' && result.previous_identity_known === true &&
                    (result.previous_running === false || (result.previous_instance && result.previous_instance !== s.instance))) {
                    finish('New sing-box process confirmed. Reload the editor before further edits.'); return;
                }
                if (++attempts < 30) window.setTimeout(probe,2000);
                else finish('Rules saved; restart unverified. Refresh to inspect status.');
            },4000);
        }
        msg('Rules saved. Checking new sing-box process...'); probe();
    }
    opt('tcp').onchange = function () { opt('delay').disabled = !opt('tcp').checked; };
    opt('preset').onchange = function () { if (mode === 'mask' && model) previewMask(); };
    PT.bindModal(dialog,get(dialog,'action','close'),function () { mode = null; });
    get(dialog,'action','apply').onclick = function () {
        if (busy || !model || !model.ready || !mode) return;
        var req = {revision:model.revision,mode:mode};
        var replace;
        if (mode === 'mask') {
            if (!maskChanges.size) return;
            req.changes = Object.fromEntries(maskChanges);
            replace = model.rows.some(function (r) {
                return maskChanges.has(r.id) && maskChanges.get(r.id) !== 'off' && (r.wanted === 'fragment' || r.fragment);
            });
        } else {
            var picked = Array.from(get(dialog,'role','nodes').querySelectorAll('input:checked'));
            req.ids = picked.map(function (cb) { return cb.value; });
            req.tcp = opt('tcp').checked; req.record = opt('record').checked; req.delay = opt('delay').value;
            replace = picked.some(function (cb) { return cb.dataset.conflict === 'true'; });
        }
        req.replace = replace;
        if (!window.confirm((replace ? 'Replace the other mode on the selected nodes? ' : '') +
            'Save this selection and restart Podkop? Temporary edits not selected for persistence will be lost.')) return;
        post(PT.urls.policyApply,'selection=' + encodeURIComponent(JSON.stringify(req)),verify);
    };
    btn('fragment').onclick = function () { open('fragment'); };
    btn('mask').onclick = function () { open('mask'); };
    btn('refresh').onclick = function () { if (!busy) { msg(''); refresh(); } };
    btn('repair').onclick = function () {
        if (busy || !model || model.ready || !window.confirm('Install the generator hook without regenerating the current config?')) return;
        post(PT.urls.policyRepair,'',function () { finish('Wrapper installed.'); });
    };
    refresh();
})();
}

return baseclass.extend({ actions, markup, mount });

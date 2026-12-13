'use strict';
'require baseclass';

const actions = {
    "appVersion": "app_version",
    "importCfg": "import_config",
    "importStubby": "import_stubby_config",
    "importSingbox": "import_singbox_config",
    "exportBundle": "export_bundle",
    "importBundle": "import_bundle",
    "backup": "download_backup",
    "backupSub": "download_sub_backup",
    "backupStubby": "download_stubby_backup",
    "backupSingbox": "download_singbox_backup",
    "status": "service_status",
    "stubbyStatus": "stubby_service_status",
    "singboxStatus": "singbox_service_status",
    "rollback": "rollback"
};

function markup(info, html) {
    return `
<div class="cbi-map" id="cbi-podkop-tweaker">
    <h2 name="content">Podkop Tweaker</h2>

<div data-pt-header></div>

    <div class="cbi-section">
        <h3>Export &amp; Import</h3>

        <div class="ps-ie-columns">
            <div class="ps-ie-column">
                <h4>Export</h4>
                <div class="ps-ie-block">
                    <div class="ps-ie-desc">
                        <p>Export selected settings as a single JSON bundle file.</p>
                    </div>
                    <div class="ps-ie-actions">
                        <button class="btn cbi-button cbi-button-apply" id="ps-export-open">
                            &#11015; Export Bundle...
                        </button>
                    </div>
                </div>
            </div>

            <div class="ps-ie-column">
                <h4>Import</h4>
                <div class="ps-ie-block">
                    <div class="ps-ie-desc">
                        <p>Upload a bundle file (<code>.json</code>) or a single config file &mdash; contents are reviewed before applying.</p>
                    </div>
                    <div class="ps-ie-actions" style="display:flex;align-items:center;gap:8px;flex-wrap:wrap;">
                        <input type="file" id="ps-import-file" accept=".json,.conf,.config,.txt,.bak" hidden />
                        <button class="btn cbi-button" id="ps-import-pick">&#11014; Choose File</button>
                        <span class="ps-import-fname" id="ps-import-fname">No file selected</span>
                        <button class="btn cbi-button cbi-button-apply" id="ps-import-open" disabled>&#11014; Review &amp; Import...</button>
                        <span class="ps-config-status" id="ps-import-status"></span>
                    </div>
                </div>
            </div>
        </div>
    </div>

    <div class="cbi-section">
        <h3>Auto Backup &amp; Service Status</h3>

        <div class="ps-ie-columns">
            <div class="ps-ie-column">
                <h4>Auto Backup</h4>

                <div class="ps-ie-desc" style="margin-bottom:12px;">
                    <p>Auto backup files created before changes. Each backup replaces the previous one.</p>
                </div>

                <table class="ps-ie-backup-table">
            <tr>
                <td>Podkop &mdash; before config edit</td>
                <td>
                    ${info.auto_backup_time ? `
                        <span class="ps-status-ok">${html(info.auto_backup_time)}</span>
                    ` : `
                        <span class="ps-status-none">Not found</span>
                    `}
                </td>
                <td>
                    ${info.auto_backup_time ? `
                        <button class="btn cbi-button" data-action="backup-auto">&#11015; Download</button>
                    ` : ``}
                </td>
            </tr>
            <tr>
                <td>Podkop &mdash; before sub update</td>
                <td>
                    ${info.auto_sub_backup_time ? `
                        <span class="ps-status-ok">${html(info.auto_sub_backup_time)}</span>
                    ` : `
                        <span class="ps-status-none">Not found</span>
                    `}
                </td>
                <td>
                    ${info.auto_sub_backup_time ? `
                        <button class="btn cbi-button" data-action="backup-sub">&#11015; Download</button>
                    ` : ``}
                </td>
            </tr>
            <tr>
                <td>Stubby &mdash; before config edit</td>
                <td>
                    ${info.stubby_backup_time ? `
                        <span class="ps-status-ok">${html(info.stubby_backup_time)}</span>
                    ` : `
                        <span class="ps-status-none">Not found</span>
                    `}
                </td>
                <td>
                    ${info.stubby_backup_time ? `
                        <button class="btn cbi-button" data-action="backup-stubby">&#11015; Download</button>
                    ` : ``}
                </td>
            </tr>
            <tr>
                <td>Sing-box &mdash; before config edit</td>
                <td>
                    ${info.singbox_backup_time ? `
                        <span class="ps-status-ok">${html(info.singbox_backup_time)}</span>
                    ` : `
                        <span class="ps-status-none">Not found</span>
                    `}
                </td>
                <td>
                    ${info.singbox_backup_time ? `
                        <button class="btn cbi-button" data-action="backup-singbox">&#11015; Download</button>
                    ` : ``}
                </td>
            </tr>
                </table>
                <div id="ps-backup-download-status" role="status"></div>
            </div>

            <div class="ps-ie-column">
                <h4>Service Status</h4>

                <div class="ps-ie-desc" style="margin-bottom:12px;">
                    <p>Target services of this page. Podkop runs sing-box as its worker process.</p>
                </div>

                <div class="ps-svc-list">
                    <div class="ps-svc-row">
                        <span class="ps-status-dot checking" id="ps-podkop-dot"></span>
                        <div class="ps-svc-body">
                            <div class="ps-svc-title">
                                <span class="ps-svc-name">Podkop</span>
                                <span class="ps-svc-proc">process: sing-box</span>
                            </div>
                            <span class="ps-status-text" id="ps-podkop-text">Checking...</span>
                        </div>
                    </div>
                    <div class="ps-svc-row">
                        <span class="ps-status-dot checking" id="ps-stubby-dot"></span>
                        <div class="ps-svc-body">
                            <div class="ps-svc-title">
                                <span class="ps-svc-name">Stubby</span>
                                <span class="ps-svc-proc">process: stubby</span>
                            </div>
                            <span class="ps-status-text" id="ps-stubby-text">Checking...</span>
                        </div>
                    </div>
                </div>

                <div class="ps-svc-footer">
                    <span style="flex:1"></span>
                    <button class="btn cbi-button ps-error-btn" id="ps-error-btn" style="display:none">
                        &#9888; Error
                    </button>
                </div>
            </div>
        </div>
    </div>
</div>

<div class="ps-modal" id="ps-export-modal" style="display:none;">
    <div class="ps-modal-content">
        <h3>Export Bundle</h3>
        <div class="ps-check-list" id="ps-export-list">
            <label class="ps-check-item"><input type="checkbox" value="podkop" checked /><span>Podkop config</span><span class="ps-check-note">contains credentials</span></label>
            <label class="ps-check-item"><input type="checkbox" value="stubby" checked /><span>Stubby config</span></label>
            <label class="ps-check-item"><input type="checkbox" value="singbox" /><span>Sing-box config</span></label>
            <label class="ps-check-item"><input type="checkbox" value="singbox-uci" /><span>Sing-box service settings</span></label>

${info.showArgon ? `
            <label class="ps-check-item"><input type="checkbox" value="argon" checked /><span>Argon typography</span></label>
` : ``}
            <label class="ps-check-item"><input type="checkbox" value="tweaker" checked /><span>Tweaker settings</span><span class="ps-check-note is-neutral">Argon tab visibility</span></label>
            <label class="ps-check-item"><input type="checkbox" value="subs" checked /><span>Subscriptions &amp; auto-update schedule</span></label>
        </div>
        <div class="ps-warning-box">
            <strong>&#9888; Warning:</strong> the bundle may contain proxy credentials (UUIDs, passwords). Do not share it with third parties.
        </div>
        <div class="ps-modal-footer">
            <button class="btn cbi-button" id="ps-export-all">Select all / none</button>
            <span style="flex:1"></span>
            <button class="btn cbi-button" id="ps-export-cancel">Cancel</button>
            <button class="btn cbi-button cbi-button-apply" id="ps-export-confirm">&#11015; Download Bundle</button>
        </div>
        <div id="ps-export-download-status" role="status"></div>
    </div>
</div>

<div class="ps-modal" id="ps-import-modal" style="display:none;">
    <div class="ps-modal-content">
        <h3 id="ps-import-modal-title">Import Bundle</h3>
        <div class="ps-summary-box" id="ps-import-meta" style="display:none;"></div>
        <div class="ps-check-list" id="ps-import-review-list"></div>
        <div id="ps-import-as-row" style="display:none;margin:12px 0;font-size:13px;">
            Import as:
            <select id="ps-import-as-select" class="ps-import-select">
                <option value="podkop">Podkop config</option>
                <option value="stubby">Stubby config</option>
                <option value="singbox">Sing-box config</option>
            </select>
        </div>
        <div class="ps-summary-box" id="ps-import-summary"></div>
        <div class="ps-danger-box">
            <strong>&#10007; Note:</strong> backups are created before applying. Items that fail validation are skipped, the rest are applied.
        </div>
        <div class="ps-import-results" id="ps-import-results"></div>
        <div class="ps-config-status" id="ps-import-modal-status" style="display:block;margin:8px 0;"></div>
        <div class="ps-modal-footer">
            <button class="btn cbi-button ps-rollback-btn" id="ps-import-rollback" style="display:none">Rollback Podkop</button>
            <span style="flex:1"></span>
            <button class="btn cbi-button" id="ps-import-cancel">Cancel</button>
            <button class="btn cbi-button cbi-button-apply" id="ps-import-confirm">&#11014; Import</button>
            <button class="btn cbi-button" id="ps-import-close" style="display:none;">Close</button>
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
</div>`;
}

function mount(PT) {
(function() {
    PT.checkStale();

    var HIDDEN_ITEMS = PT.hiddenItems || [];
    function isHiddenItem(name) { return HIDDEN_ITEMS.indexOf(name) >= 0; }

    var ITEM_LABELS = {
        podkop: 'Podkop config',
        stubby: 'Stubby config',
        singbox: 'Sing-box config',
        'singbox-uci': 'Sing-box service settings',
        argon: 'Argon typography',
        tweaker: 'Tweaker settings',
        subs: 'Subscriptions & schedule'
    };
    var ITEM_CONSEQ = {
        podkop: { replaces: '/etc/config/podkop', restarts: 'Podkop' },
        stubby: { replaces: '/etc/config/stubby', restarts: 'Stubby' },
        singbox: { replaces: PT.configPath || 'Active sing-box JSON', restarts: 'sing-box' },
        'singbox-uci': { replaces: '/etc/config/sing-box', restarts: 'sing-box' },
        argon: { replaces: 'Argon typography (UCI + CSS)' },
        tweaker: { replaces: '/etc/config/podkop-tweaker' },
        subs: { replaces: 'subscriptions file, auto-update schedule' }
    };
    // Items whose restart verification shares one service watcher poll.
    var ITEM_SERVICE = { 'singbox-uci': 'singbox' };
    function serviceOf(name) { return ITEM_SERVICE[name] || name; }

    var errorBtn = document.getElementById('ps-error-btn');
    var errorModal = document.getElementById('ps-error-modal');
    var errorDetails = document.getElementById('ps-error-details');
    var errorClose = document.getElementById('ps-error-close');

    var errors = PT.errorReporter(errorBtn, errorModal, errorDetails, errorClose);

    function pushError(shortMsg, fullDetails) {
        errors.push(shortMsg, fullDetails);
    }

    var podkopWatcher = PT.statusWatcher(PT.urls.status,
        document.getElementById('ps-podkop-dot'),
        document.getElementById('ps-podkop-text'));
    var stubbyWatcher = PT.statusWatcher(PT.urls.stubbyStatus,
        document.getElementById('ps-stubby-dot'),
        document.getElementById('ps-stubby-text'));
    // Podkop and sing-box observe the same worker, but have independent ACKs.
    // Separate watchers prevent a second bundle poll from cancelling the first.
    var singboxWatcher = PT.statusWatcher(PT.urls.singboxStatus || PT.urls.status);
    var serviceWatchers = { podkop: podkopWatcher, stubby: stubbyWatcher, singbox: singboxWatcher, 'singbox-uci': singboxWatcher };
    var serviceNames = { podkop: 'Podkop worker', stubby: 'Stubby', singbox: 'sing-box', 'singbox-uci': 'sing-box' };
    function isService(name) { return Object.prototype.hasOwnProperty.call(serviceWatchers, name); }

    function refreshStubbyStatus() {
        stubbyWatcher.refresh();
    }

    // Each group owns one read. Closing the picker or leaving the page also
    // revokes that request's right to save a file or change the current UI.
    function downloadAction(status, setBusy, limit, onSaved) {
        var active = null;
        function cancel() {
            var xhr = active;
            active = null;
            if (xhr) xhr.abort();
            setBusy(false);
            status.textContent = '';
        }
        window.addEventListener('pagehide', cancel);
        function start(url) {
            if (active) return;
            var xhr = new XMLHttpRequest();
            active = xhr;
            setBusy(true);
            status.style.color = PT.color('info');
            status.textContent = 'Preparing download...';
            function fail(message, details) {
                if (active !== xhr) return;
                active = null;
                setBusy(false);
                PT.setErr(status, message, details);
            }
            xhr.onload = function() {
                if (active !== xhr) return;
                var type = (xhr.getResponseHeader('Content-Type') || '').split(';')[0].trim().toLowerCase();
                var disposition = xhr.getResponseHeader('Content-Disposition') || '';
                var filename = /^attachment;\s*filename="([a-z0-9][a-z0-9_.-]*)"$/i.exec(disposition.trim());
                if (!xhr.response || xhr.response.byteLength > limit) {
                    return fail('Download response is missing or exceeds the size limit.');
                }
                if (xhr.status !== 200 || type !== 'application/octet-stream' || !filename) {
                    var message = 'Expected a file attachment.', details = 'HTTP ' + xhr.status;
                    if (type === 'text/html') message = 'Received an HTML page. Check your LuCI session.';
                    if (type === 'application/json' || type.indexOf('text/') === 0) {
                        var text = new TextDecoder().decode(xhr.response);
                        details += '\n' + text;
                        if (type === 'application/json') {
                            try {
                                var data = JSON.parse(text);
                                if (data && typeof data.error === 'string') message = data.error;
                            } catch (ignore) { /* Keep the original error body. */ }
                        }
                    }
                    return fail('Download failed: ' + message, details);
                }
                try {
                    PT.downloadBlob(filename[1], new Blob([xhr.response], { type: type }));
                } catch (err) {
                    return fail('Cannot start the browser download.', err.message);
                }
                active = null;
                setBusy(false);
                status.textContent = 'Download started: ' + filename[1];
                if (onSaved) onSaved();
            };
            xhr.onerror = function() { fail('Download failed: network error.'); };
            xhr.ontimeout = function() { fail('Download timed out.'); };
            xhr.onabort = function() { fail('Download cancelled.'); };
            xhr.onprogress = function(e) {
                if (active === xhr && e.loaded > limit) {
                    fail('Download exceeds the size limit.');
                    xhr.abort();
                }
            };
            try {
                xhr.open('GET', url, true);
                xhr.responseType = 'arraybuffer';
                xhr.timeout = 30000;
                xhr.send();
            } catch (err) {
                fail('Cannot request the download.', err.message);
            }
        }
        return { start: start, cancel: cancel };
    }

    var backupUrls = { 'backup-auto': PT.urls.backup, 'backup-sub': PT.urls.backupSub,
        'backup-stubby': PT.urls.backupStubby, 'backup-singbox': PT.urls.backupSingbox };
    var backupButtons = document.querySelectorAll('.ps-ie-backup-table [data-action]');
    var backupDownload = downloadAction(document.getElementById('ps-backup-download-status'), function(busy) {
        backupButtons.forEach(function(btn) { btn.disabled = busy; });
    }, 8388608);
    backupButtons.forEach(function(btn) {
        btn.addEventListener('click', function(e) {
            e.preventDefault();
            backupDownload.start(backupUrls[btn.getAttribute('data-action')]);
        });
    });

    /* === Bundle export picker === */

    var exportOpenBtn = document.getElementById('ps-export-open');
    var exportModal = document.getElementById('ps-export-modal');
    var exportList = document.getElementById('ps-export-list');
    var exportAllBtn = document.getElementById('ps-export-all');
    var exportCancelBtn = document.getElementById('ps-export-cancel');
    var exportConfirmBtn = document.getElementById('ps-export-confirm');
    var exportDownload = downloadAction(document.getElementById('ps-export-download-status'), function(busy) {
        exportConfirmBtn.disabled = exportAllBtn.disabled = busy;
        exportList.querySelectorAll('input[type="checkbox"]').forEach(function(box) { box.disabled = busy; });
    }, 4194304, function() { hideExport(); });
    var hideExport = PT.bindModal(exportModal, exportCancelBtn, exportDownload.cancel);

    exportOpenBtn.addEventListener('click', function() {
        exportModal.style.display = 'flex';
    });
    exportAllBtn.addEventListener('click', function() {
        var boxes = exportList.querySelectorAll('input[type="checkbox"]');
        var allChecked = true;
        boxes.forEach(function(b) { if (!b.checked) allChecked = false; });
        boxes.forEach(function(b) { b.checked = !allChecked; });
    });
    exportConfirmBtn.addEventListener('click', function() {
        var selected = [];
        exportList.querySelectorAll('input[type="checkbox"]').forEach(function(b) {
            if (b.checked) selected.push(b.value);
        });
        if (selected.length === 0) return;
        exportDownload.start(PT.urls.exportBundle + '?items=' + encodeURIComponent(selected.join(',')));
    });

    /* === Import: file pick + format detection === */

    var importFile = document.getElementById('ps-import-file');
    var importPickBtn = document.getElementById('ps-import-pick');
    var importFname = document.getElementById('ps-import-fname');
    var importOpenBtn = document.getElementById('ps-import-open');
    var importStatus = document.getElementById('ps-import-status');

    var reviewModal = document.getElementById('ps-import-modal');
    var reviewTitle = document.getElementById('ps-import-modal-title');
    var reviewMeta = document.getElementById('ps-import-meta');
    var reviewList = document.getElementById('ps-import-review-list');
    var reviewSummary = document.getElementById('ps-import-summary');
    var reviewResults = document.getElementById('ps-import-results');
    var reviewStatusEl = document.getElementById('ps-import-modal-status');
    var reviewConfirmBtn = document.getElementById('ps-import-confirm');
    var reviewCancelBtn = document.getElementById('ps-import-cancel');
    var reviewCloseBtn = document.getElementById('ps-import-close');
    var reviewRollbackBtn = document.getElementById('ps-import-rollback');
    var asRow = document.getElementById('ps-import-as-row');
    var asSelect = document.getElementById('ps-import-as-select');

    var _pendingBundle = null;
    var _pendingRaw = null;
    var importPending = false, importUncertain = false, reviewSequence = 0;

    function record(value) { return value && typeof value === 'object' && !Array.isArray(value); }

    function mutationPayload(resp, error) {
        var data = resp || error && error.data;
        return record(data) ? data : null;
    }

    function mutationUncertain(data, error, xhr) {
        if (data && (data.unknown === true || data.error === 'Internal error')) return true;
        if (error && error.kind === 'http' && xhr && xhr.status >= 500 &&
            (!data || typeof data.success !== 'boolean' && typeof data.applied !== 'boolean')) return true;
        if (error && error.kind === 'http' && xhr && xhr.status >= 400 && xhr.status < 500) return false;
        return !data || (typeof data.success !== 'boolean' && typeof data.error !== 'string');
    }

    function mutationDetails(data, error) {
        var lines = [];
        if (data && typeof data.error === 'string') lines.push(data.error);
        else if (error && error.message) lines.push(error.message);
        if (data && typeof data.details === 'string') lines.push(data.details);
        else if (error && error.details) lines.push(String(error.details));
        return lines.join('\n\n');
    }

    function showNotice(el, text, role, details) {
        if (details) PT.setErr(el, text, text + '\n\n' + details); else el.textContent = text;
        el.style.color = PT.color(role);
    }

    function importControls() {
        var busy = importPending || importUncertain;
        importPickBtn.disabled = importFile.disabled = asSelect.disabled = busy;
        importOpenBtn.disabled = busy || !(importFile.files && importFile.files[0]);
        reviewConfirmBtn.disabled = reviewRollbackBtn.disabled = busy;
        reviewList.querySelectorAll('input[type="checkbox"]').forEach(function(box) {
            if (busy) {
                if (box.__ptImportDisabled === undefined) box.__ptImportDisabled = box.disabled;
                box.disabled = true;
            } else if (box.__ptImportDisabled !== undefined) {
                box.disabled = box.__ptImportDisabled;
                delete box.__ptImportDisabled;
            }
        });
    }

    function operationStatus(sequence, text, role, details) {
        showNotice(importStatus, text, role, details);
        if (sequence === reviewSequence) showNotice(reviewStatusEl, text, role, details);
    }

    function finishOperation(sequence, text, role, details, uncertain) {
        importPending = false;
        importUncertain = importUncertain || uncertain === true;
        operationStatus(sequence, text, role, details);
        if (sequence === reviewSequence) finishImportModal();
        importControls();
    }

    function processMessage(name, result) {
        var label = serviceNames[name];
        if (result && result.confirmed === true) return label + ': new process instance confirmed.';
        if (result && result.known === true && result.running === false) return label + ': not running at the latest check; restart unconfirmed.';
        if (result && result.known === true && result.running === true) return label + ': running, but restart unconfirmed.';
        return label + ': status unknown; restart unconfirmed.';
    }

    importPickBtn.addEventListener('click', function() {
        if (importPending || importUncertain) return;
        importFile.click();
    });

    importFile.addEventListener('change', function() {
        if (importPending || importUncertain) return;
        var has = this.files && this.files[0];
        importOpenBtn.disabled = !has;
        importFname.textContent = has ? this.files[0].name : 'No file selected';
        importStatus.textContent = '';
    });

    importOpenBtn.addEventListener('click', function() {
        if (importPending || importUncertain) return;
        var file = importFile.files && importFile.files[0];
        if (!file) return;
        if (file.size > 4194304) {
            importStatus.textContent = 'File too large (max 4 MB)';
            importStatus.style.color = PT.color('error');
            return;
        }
        importStatus.textContent = 'Reading file...';
        importStatus.style.color = PT.color('info');
        var reader = new FileReader();
        reader.onerror = function() {
            if (importPending || importUncertain) return;
            importStatus.textContent = 'File read failed';
            importStatus.style.color = PT.color('error');
        };
        reader.onload = function() {
            if (importPending || importUncertain) return;
            importStatus.textContent = '';
            detectAndOpen(reader.result);
        };
        reader.readAsText(file);
    });

    function detectAndOpen(text) {
        var t = (text || '').replace(/^\uFEFF/, '').trim();
        if (t.charAt(0) === '{') {
            var j = null;
            try { j = JSON.parse(t); } catch (e) { j = null; }
            if (j && j.format === 'podkop-tweaker-bundle' && j.items && typeof j.items === 'object') {
                openBundleReview(j, text);
                return;
            }
            if (j) {
                openRawReview(text, 'singbox');
                return;
            }
        }
        if (/^\s*config\s+/m.test(t)) {
            var guess = 'podkop';
            if (/^\s*config\s+stubby/m.test(t)) guess = 'stubby';
            openRawReview(text, guess);
            return;
        }
        importStatus.textContent = 'Unrecognized file format';
        importStatus.style.color = PT.color('error');
    }

    function resetReviewModal() {
        ++reviewSequence;
        reviewList.innerHTML = '';
        reviewResults.innerHTML = '';
        reviewSummary.textContent = '';
        reviewStatusEl.textContent = '';
        reviewStatusEl.style.color = '';
        reviewMeta.style.display = 'none';
        reviewMeta.textContent = '';
        reviewList.style.display = 'none';
        asRow.style.display = 'none';
        reviewRollbackBtn.style.display = 'none';
        reviewConfirmBtn.style.display = '';
        reviewConfirmBtn.disabled = importPending || importUncertain;
        reviewConfirmBtn.textContent = '\u2B06 Import';
        reviewCancelBtn.style.display = '';
        reviewCloseBtn.style.display = 'none';
    }

    function openBundleReview(bundle, raw) {
        resetReviewModal();
        _pendingBundle = { json: bundle, raw: raw };
        _pendingRaw = null;

        reviewTitle.textContent = 'Import Bundle';
        reviewMeta.style.display = 'block';
        var metaBits = [];
        if (bundle.created) metaBits.push('created: ' + bundle.created);
        if (bundle.tweaker_version) metaBits.push('tweaker: v' + bundle.tweaker_version);
        if (bundle.version) metaBits.push('format v' + bundle.version);
        reviewMeta.textContent = metaBits.join('  |  ');

        var names = Object.keys(bundle.items);
        for (var i = 0; i < names.length; i++) {
            var name = names[i];
            if (isHiddenItem(name)) continue;
            var known = ITEM_LABELS.hasOwnProperty(name);
            var label = document.createElement('label');
            label.className = 'ps-check-item' + (known ? '' : ' is-disabled');
            var cb = document.createElement('input');
            cb.type = 'checkbox';
            cb.value = name;
            cb.checked = known;
            if (!known) cb.disabled = true;
            label.appendChild(cb);
            var span = document.createElement('span');
            span.textContent = ITEM_LABELS[name] || name;
            label.appendChild(span);
            if (!known) {
                var note = document.createElement('span');
                note.className = 'ps-check-note';
                note.textContent = 'unknown item \u2014 will be skipped';
                label.appendChild(note);
            } else if (name === 'podkop') {
                var cred = document.createElement('span');
                cred.className = 'ps-check-note';
                cred.textContent = 'contains credentials';
                label.appendChild(cred);
            } else if (name === 'tweaker') {
                var argonNote = document.createElement('span');
                argonNote.className = 'ps-check-note is-neutral';
                argonNote.textContent = 'Argon tab visibility';
                label.appendChild(argonNote);
            }
            reviewList.appendChild(label);
        }
        reviewList.style.display = 'flex';

        reviewList.addEventListener('change', updateBundleSummary);
        updateBundleSummary();
        reviewModal.style.display = 'flex';
    }

    function updateBundleSummary() {
        var replaces = [];
        var restarts = [];
        var podkopChecked = false, singboxJsonChecked = false;
        reviewList.querySelectorAll('input[type="checkbox"]').forEach(function(b) {
            if (b.checked && !b.disabled) {
                var c = ITEM_CONSEQ[b.value];
                if (b.value === 'podkop') podkopChecked = true;
                if (b.value === 'singbox') singboxJsonChecked = true;
                if (c) {
                    if (c.replaces) replaces.push(c.replaces);
                    if (c.restarts) restarts.push(c.restarts);
                }
            }
        });
        reviewSummary.textContent = '';
        if (replaces.length === 0) {
            reviewSummary.textContent = 'Nothing selected.';
            return;
        }
        var l1 = document.createElement('div');
        l1.textContent = 'Will replace: ' + replaces.join(', ');
        reviewSummary.appendChild(l1);
        if (restarts.length > 0) {
            var l2 = document.createElement('div');
            l2.textContent = 'Will restart: ' + restarts.join(', ');
            reviewSummary.appendChild(l2);
        }
        if (podkopChecked && singboxJsonChecked) {
            var note = document.createElement('div');
            note.style.color = PT.color('warning');
            note.textContent = 'Podkop regenerates the sing-box config on restart; the imported config.json will be overwritten.';
            reviewSummary.appendChild(note);
        }
    }

    var RAW_TARGETS = {
        podkop: { url: function() { return PT.urls.importCfg; }, name: 'Podkop', conseq: '/etc/config/podkop, create backup, restart Podkop' },
        stubby: { url: function() { return PT.urls.importStubby; }, name: 'Stubby', conseq: '/etc/config/stubby, create backup, restart Stubby' },
        singbox: { url: function() { return PT.urls.importSingbox; }, name: 'Sing-box', conseq: '/etc/sing-box/config.json, sing-box check, backup, restart sing-box' }
    };

    function openRawReview(text, guess) {
        resetReviewModal();
        _pendingBundle = null;
        _pendingRaw = { raw: text };

        reviewTitle.textContent = 'Import Single Config';
        asRow.style.display = 'block';
        asSelect.value = guess;
        updateRawSummary();
        reviewModal.style.display = 'flex';
    }

    function updateRawSummary() {
        var t = RAW_TARGETS[asSelect.value];
        if (!t) return;
        reviewSummary.textContent = '';
        var l1 = document.createElement('div');
        l1.textContent = 'Detected: single config file.';
        reviewSummary.appendChild(l1);
        var l2 = document.createElement('div');
        l2.textContent = 'This will: ' + t.conseq;
        reviewSummary.appendChild(l2);
    }

    asSelect.addEventListener('change', updateRawSummary);

    PT.bindModal(reviewModal, [reviewCancelBtn, reviewCloseBtn], function() {
        ++reviewSequence;
        _pendingBundle = null;
        _pendingRaw = null;
        reviewList.removeEventListener('change', updateBundleSummary);
        if (reviewCloseBtn.style.display !== 'none') {
            importFile.value = '';
            importOpenBtn.disabled = true;
            importFname.textContent = 'No file selected';
        }
    });

    function finishImportModal() {
        reviewConfirmBtn.style.display = 'none';
        reviewCancelBtn.style.display = 'none';
        reviewCloseBtn.style.display = '';
        setTimeout(refreshStubbyStatus, 4000);
    }

    function appendResultLine(cls, text, details, role) {
        var div = document.createElement('div');
        div.className = cls;
        showNotice(div, text, role || (cls === 'is-fail' ? 'error' : cls === 'is-ok' ? 'success' : 'warning'), details);
        reviewResults.appendChild(div);
    }

    function restartAck(name, resp) {
        var item = record(resp.results) && resp.results[name];
        if (record(resp.restarts) && Object.prototype.hasOwnProperty.call(resp.restarts, name) && record(resp.restarts[name])) return resp.restarts[name];
        if (record(item) && record(item.restart)) return item.restart;
        if (record(item) && (item.restarting === true || item.verification_required === true)) return item;
        if (name === 'podkop' && resp.restarting === true) return resp;
        return null;
    }

    function itemError(item, ack) {
        if ('error' in item) return String(item.error || 'Item application failed');
        if (ack && (ack.success === false || 'error' in ack)) return 'Configuration saved, but ' + (ack.error || 'checked service restart failed');
        if (item.unknown === true || ack && ack.unknown === true) return 'Item finishing result unknown';
        if (item.restart_required === true) return 'Configuration saved; a service restart is still required';
        if (item.partial === true) return 'Item was only partially applied';
        return item.ok === true ? null : 'Item application failed';
    }

    function skippedItems(resp) {
        if (resp.skipped === undefined) return [];
        if (Array.isArray(resp.skipped) && resp.skipped.every(function(name) { return typeof name === 'string'; })) return resp.skipped;
        if (record(resp.skipped) && Object.keys(resp.skipped).length === 0) return [];
        return null;
    }

    // Hidden items stay in the skipped transport for older tabs; this page
    // filters them from every visible line and counter.
    function visibleSkipped(skipped) {
        return skipped.filter(function(name) { return !isHiddenItem(name); });
    }

    function renderBundleResults(resp, proofs, selected) {
        reviewResults.innerHTML = '';
        var results = record(resp.results) ? resp.results : {};
        var names = Object.keys(results), skipped = visibleSkipped(skippedItems(resp) || []);
        for (var i = 0; i < names.length; i++) {
            var n = names[i], r = results[n];
            var label = Object.prototype.hasOwnProperty.call(ITEM_LABELS, n) ? ITEM_LABELS[n] : n;
            if (!record(r)) {
                appendResultLine('is-fail', '\u2717 ' + label + ': invalid item result');
                continue;
            }
            var ack = restartAck(n, resp), error = itemError(r, ack);
            var details = typeof r.details === 'string' ? r.details : ack && typeof ack.details === 'string' ? ack.details : null;
            if (error) {
                appendResultLine('is-fail', '\u2717 ' + label + ': ' + (r.applied === true ? 'changes saved; ' : '') + error, details);
            } else if (isService(n)) {
                var proof = proofs[n];
                appendResultLine(proof && proof.confirmed === true ? 'is-ok' : 'is-skip', label + ': configuration saved. ' +
                    (proof && proof.pending ? 'Restart requested; verifying process transition...' : processMessage(n, proof)), details);
            } else {
                appendResultLine('is-ok', '\u2713 ' + label + ': applied', details);
            }
            if (typeof r.warning === 'string') appendResultLine('is-skip', label + ': ' + r.warning);
        }
        for (var k = 0; k < skipped.length; k++) {
            appendResultLine('is-skip', '\u2013 skipped: ' + (ITEM_LABELS[skipped[k]] || skipped[k]));
        }
        selected.forEach(function(name) {
            if (!Object.prototype.hasOwnProperty.call(results, name) && skipped.indexOf(name) < 0)
                appendResultLine('is-fail', (ITEM_LABELS[name] || name) + ': no item result returned; outcome unknown');
        });
    }

    reviewConfirmBtn.addEventListener('click', function() {
        if (importPending || importUncertain || reviewConfirmBtn.style.display === 'none') return;
        if (_pendingBundle) confirmBundleImport();
        else if (_pendingRaw) confirmRawImport();
    });

    function confirmBundleImport() {
        var selected = [];
        reviewList.querySelectorAll('input[type="checkbox"]').forEach(function(b) {
            if (b.checked && !b.disabled) selected.push(b.value);
        });
        if (selected.length === 0) return;

        var sequence = reviewSequence;
        importPending = true;
        importControls();
        reviewConfirmBtn.textContent = 'Importing...';
        operationStatus(sequence, 'Applying selected bundle items...', 'info');

        PT.postJson(PT.urls.importBundle,
            PT.contentForm(_pendingBundle.raw, { items: selected.join(',') }, 'bundle.json'),
            function(resp, error, xhr) {
                var data = mutationPayload(resp, error), details = mutationDetails(data, error);
                var results = data && record(data.results) ? data.results : {};
                var names = Object.keys(results), skipped = data && skippedItems(data);
                var unknown = mutationUncertain(data, error, xhr);
                if (data && (names.some(function(name) {
                    var ack = restartAck(name, data);
                    return record(results[name]) && results[name].unknown === true || ack && ack.unknown === true;
                }) || record(data.restarts) && Object.keys(data.restarts).some(function(name) {
                    return record(data.restarts[name]) && data.restarts[name].unknown === true;
                }))) unknown = true;
                var typed = data && typeof data.success === 'boolean' && record(data.results) && skipped !== null &&
                    (data.restarts === undefined || record(data.restarts) && Object.keys(data.restarts).every(function(name) {
                        return isService(name) && record(data.restarts[name]) && typeof data.restarts[name].success === 'boolean';
                    })) && names.every(function(name) {
                        return Object.prototype.hasOwnProperty.call(ITEM_LABELS, name) && record(results[name]) && typeof results[name].ok === 'boolean';
                    });
                if (typed && !selected.every(function(name) { return Object.prototype.hasOwnProperty.call(results, name) || skipped.indexOf(name) >= 0; })) unknown = true;
                if (!typed) {
                    if (data && record(data.results) && sequence === reviewSequence) renderBundleResults(data, {}, selected);
                    var applied = data && data.applied === true;
                    var text = unknown || !error ? (applied ? 'Bundle changes saved; remaining result unknown. ' : 'Bundle result unknown. ') + 'Inspect current configurations and reload before another import; no request was retried.' :
                        applied ? 'Bundle partially applied; finishing failed. Service restarts are unverified.' : 'Bundle import failed: ' + (data && data.error || error.message);
                    finishOperation(sequence, text, 'error', details, unknown || !error);
                    return;
                }
                if (names.length === 0 && skipped !== null && skipped.length > 0 && !data.error) details = '';
                var visSkipped = skipped ? visibleSkipped(skipped) : [];

                var proofs = {};
                var serviceTasks = {};
                names.forEach(function(name) {
                    var item = results[name], ack = restartAck(name, data);
                    if (isService(name) && item.ok === true && !itemError(item, ack) && ack && ack.success !== false &&
                        (ack.restarting === true || item.restarting === true)) {
                        proofs[name] = { pending: true };
                        var svc = serviceOf(name);
                        if (!serviceTasks[svc]) serviceTasks[svc] = { ack: ack, items: [] };
                        serviceTasks[svc].items.push(name);
                    }
                });
                // One poll per service watcher: a second poll on the same
                // watcher would cancel the first and strand the import.
                var taskList = Object.keys(serviceTasks);
                if (sequence === reviewSequence) renderBundleResults(data, proofs, selected);
                var pending = taskList.length;
                function finish() {
                    var completed = 0, failed = 0, applied = data.applied === true, unverified = 0;
                    names.forEach(function(name) {
                        var item = results[name];
                        if (item.ok === true && !itemError(item, restartAck(name, data))) completed++; else failed++;
                        applied = applied || item.applied === true;
                        if (isService(name) && (item.ok === true || item.applied === true) && !(proofs[name] && proofs[name].confirmed === true)) unverified++;
                    });
                    var transportFailed = error && error.kind !== 'application';
                    var partial = data.success !== true || data.partial === true || failed > 0 || !!data.error || transportFailed || data.complete === false && completed > 0;
                    var text = unknown ? (applied || completed > 0 ? 'Bundle partially applied; finishing result incomplete. ' : 'Bundle result incomplete. ') + 'Inspect configurations and reload before another import. ' :
                        names.length === 0 && !data.error ? 'No selected items applied: ' :
                            partial ? (applied || completed > 0 ? 'Bundle partially applied: ' : 'Bundle import failed: ') : 'Bundle item results: ';
                    text += completed + ' accepted, ' + failed + ' failed, ' + visSkipped.length + ' skipped.';
                    if (unverified > 0) text += ' ' + unverified + ' service restart(s) unverified; see per-item results.';
                    else if (taskList.length > 0) text += ' Requested service process transitions confirmed.';
                    if (data.error) text += ' ' + data.error;
                    if (sequence === reviewSequence) {
                        renderBundleResults(data, proofs, selected);
                        if (results.podkop && (results.podkop.applied === true || results.podkop.ok === true) &&
                            (itemError(results.podkop, restartAck('podkop', data)) || !proofs.podkop || proofs.podkop.confirmed !== true)) reviewRollbackBtn.style.display = 'inline-block';
                    }
                    finishOperation(sequence, text, unknown || failed > 0 || data.error || transportFailed ? 'error' : partial || unverified > 0 || visSkipped.length > 0 ? 'warning' : 'success', details, unknown);
                }
                if (pending === 0) { finish(); return; }
                operationStatus(sequence, 'Bundle items saved. Verifying requested service process transitions...', 'info');
                taskList.forEach(function(svc) {
                    var task = serviceTasks[svc];
                    function done(result) {
                        var proof = result && result.confirmed === true ? result : result || { confirmed: false, known: false };
                        task.items.forEach(function(n) { proofs[n] = proof; });
                        if (sequence === reviewSequence) renderBundleResults(data, proofs, selected);
                        pending--;
                        if (pending === 0) finish();
                    }
                    serviceWatchers[svc].poll(done, done, task.ack);
                });
            });
    }

    function confirmRawImport() {
        var name = asSelect.value, t = RAW_TARGETS[name];
        if (!t) return;
        var sequence = reviewSequence;
        importPending = true;
        importControls();
        reviewConfirmBtn.textContent = 'Importing...';
        operationStatus(sequence, 'Importing ' + t.name + ' configuration...', 'info');

        PT.postJson(t.url(), PT.contentForm(_pendingRaw.raw), function(resp, error, xhr) {
            var data = mutationPayload(resp, error), unknown = mutationUncertain(data, error, xhr);
            var details = mutationDetails(data, error);
            if (error || !data || data.success !== true || unknown) {
                var applied = data && data.applied === true;
                var text = unknown ? (applied ? t.name + ' configuration saved; finishing result unknown. ' : 'Import result unknown. ') + 'Inspect the configuration and reload before another import; no request was retried.' :
                    applied ? t.name + ' configuration saved, but import finishing failed; service restart unverified.' :
                        'Import failed: ' + (data && data.error || error && error.message || 'Invalid response');
                if (details) pushError(text, details);
                if (sequence === reviewSequence && name === 'podkop' && applied) reviewRollbackBtn.style.display = 'inline-block';
                serviceWatchers[name].refresh();
                finishOperation(sequence, text, 'error', details, unknown);
                return;
            }
            function finish(result) {
                if (sequence === reviewSequence && name === 'podkop' && !(result && result.confirmed === true)) reviewRollbackBtn.style.display = 'inline-block';
                finishOperation(sequence, t.name + ' configuration imported to disk. ' + processMessage(name, result),
                    result && result.confirmed === true ? 'success' : 'warning', null, false);
            }
            if (data.restarting === true) {
                operationStatus(sequence, t.name + ' configuration saved. Verifying service process transition...', 'info');
                serviceWatchers[name].poll(finish, finish, data);
            } else finish(null);
        });
    }

    reviewRollbackBtn.addEventListener('click', function() {
        if (importPending || importUncertain || reviewRollbackBtn.style.display === 'none') return;
        var sequence = reviewSequence;
        importPending = true;
        importControls();
        reviewRollbackBtn.style.display = 'none';
        operationStatus(sequence, 'Restoring the Podkop backup...', 'info');
        PT.postJson(PT.urls.rollback, '', function(resp, error, xhr) {
            var data = mutationPayload(resp, error), unknown = mutationUncertain(data, error, xhr);
            if (error || !data || data.success !== true || unknown) {
                var text = unknown ? (data && data.applied === true ? 'Podkop backup restored; finishing result unknown. ' : 'Rollback result unknown. ') + 'Inspect the configuration and reload before another mutation.' : data && data.applied === true ?
                    'Podkop configuration restored to disk, but service restart failed or is unverified.' : 'Rollback failed: ' + (data && data.error || error && error.message || 'Invalid response');
                podkopWatcher.refresh();
                finishOperation(sequence, text, 'error', mutationDetails(data, error), unknown);
                return;
            }
            function finish(result) {
                finishOperation(sequence, 'Podkop configuration restored to disk. ' + processMessage('podkop', result),
                    result && result.confirmed === true ? 'success' : 'warning', null, false);
            }
            if (data.restarting === true) {
                operationStatus(sequence, 'Backup restored. Verifying service process transition...', 'info');
                podkopWatcher.poll(finish, finish, data);
            } else finish(null);
        });
    });

    podkopWatcher.refresh();
    refreshStubbyStatus();
})();
}

return baseclass.extend({ actions, markup, mount });

'use strict';
'require baseclass';

const actions = {
    "appVersion": "app_version",
    "systemInfo": "system_info",
    "updateStart": "update_start",
    "tweakerUpdate": "tweaker_git_update",
    "checkUpdates": "check_updates",
    "argonThemeUpdate": "argon_theme_update",
    "clearCache": "clear_cache",
    "restartStatus": "restart_status",
    "engineUpdate": "engine_update"
};

function markup(info, html) {
    return `
<div class="cbi-map" id="cbi-podkop-tweaker">
    <h2 name="content">Podkop Tweaker</h2>

<div data-pt-header></div>

    <div class="cbi-section">
        <div class="ps-sysinfo-header">
            <h3>System Information</h3>
            <button class="btn cbi-button" id="ps-check-updates">Check for updates</button>
            <button class="btn cbi-button" id="ps-refresh-info">Refresh</button>
            <span class="ps-sysinfo-status" id="ps-update-status"></span>
        </div>

        <div class="ps-sysinfo-loading" id="ps-sysinfo-loading">Loading system information...</div>

        <table class="ps-sysinfo-table" id="ps-sysinfo-table" style="display:none;">
            <tbody>
                <tr>
                    <td class="ps-sysinfo-label">Podkop</td>
                    <td class="ps-sysinfo-value" id="ps-info-podkop">-</td>
                </tr>
                <tr>
                    <td class="ps-sysinfo-label">Luci App</td>
                    <td class="ps-sysinfo-value" id="ps-info-luci">-</td>
                </tr>
                <tr>
                    <td class="ps-sysinfo-label">Podkop Tweaker</td>
                    <td class="ps-sysinfo-value" id="ps-info-tweaker">-</td>
                </tr>
                <tr>
                    <td class="ps-sysinfo-label">Stubby</td>
                    <td class="ps-sysinfo-value" id="ps-info-stubby">-</td>
                </tr>
                <tr>
                    <td class="ps-sysinfo-label">Sing-box</td>
                    <td class="ps-sysinfo-value" id="ps-info-singbox">-</td>
                </tr>
                <tr id="ps-row-sb-features" style="display:none;">
                    <td class="ps-sysinfo-label">Sing-box Features</td>
                    <td class="ps-sysinfo-value" id="ps-info-sb-features" style="white-space:normal;word-break:break-word;">-</td>
                </tr>
                <tr id="ps-row-engine" style="display:none;">
                    <td class="ps-sysinfo-label">Podkop Engine</td>
                    <td class="ps-sysinfo-value" id="ps-info-engine" style="white-space:normal;word-break:break-word;">-</td>
                </tr>
                <tr id="ps-row-argon">
                    <td class="ps-sysinfo-label">Argon Theme</td>
                    <td class="ps-sysinfo-value" id="ps-info-argon">-</td>
                </tr>
                <tr>
                    <td class="ps-sysinfo-label">OS</td>
                    <td class="ps-sysinfo-value" id="ps-info-os">-</td>
                </tr>
                <tr>
                    <td class="ps-sysinfo-label">Device</td>
                    <td class="ps-sysinfo-value" id="ps-info-device">-</td>
                </tr>
            </tbody>
        </table>

        <div class="ps-sysinfo-error" id="ps-sysinfo-error" style="display:none;"></div>

        <div class="ps-sysinfo-actions" id="ps-sysinfo-actions" style="display:none;">
            <button class="btn cbi-button cbi-button-apply" id="ps-update-podkop" style="display:none;">
                Update Podkop
            </button>
            <button class="btn cbi-button" id="ps-clear-cache" style="display:none;">
                Clear LuCI Cache
            </button>
        </div>

        <div class="ps-warning-box">
            <strong>&#9888; Update info:</strong>
            <ul style="margin:6px 0 0;padding-left:20px;">
                <li><strong>Podkop:</strong> Opens a terminal window (ttyd) for interactive update. Backup is created automatically. Click Refresh after completion.</li>
                <li><strong>Podkop Tweaker:</strong> LuCI will restart during update. Page reloads automatically. Do not power off the router.</li>
                <li><strong>Argon Theme:</strong> Updates the theme and its installed companion packages, preserving settings and typography (with CSS reinjection). A saved update plan can be resumed explicitly. LuCI restarts after completion; the page reloads automatically.</li>
                <li><strong>Podkop Engine:</strong> Updates the patched sing-box engine package from its GitHub releases, rolls back to the previous release or switches the slim/full flavor at the same version. The package is SHA-256-verified before installation; Podkop restarts, so proxying briefly interrupts. No automatic updates.</li>
                <li><strong>Clear Cache:</strong> Clears LuCI internal cache and restarts the web interface. Use if the page shows outdated information after an update.</li>
                <li><strong>Check for updates:</strong> Forces a fresh check for Podkop, Podkop Tweaker, Argon Theme and the Podkop engine. Otherwise each source is checked automatically once a day.</li>
            </ul>
        </div>
    </div>
</div>`;
}

function mount(PT) {
(function() {
    PT.checkStale();

    var loadingEl = document.getElementById('ps-sysinfo-loading');
    var tableEl = document.getElementById('ps-sysinfo-table');
    var errorEl = document.getElementById('ps-sysinfo-error');
    var actionsEl = document.getElementById('ps-sysinfo-actions');
    var updatePodkopBtn = document.getElementById('ps-update-podkop');
    var clearCacheBtn = document.getElementById('ps-clear-cache');
    var updateStatus = document.getElementById('ps-update-status');
    var refreshBtn = document.getElementById('ps-refresh-info');
    var checkUpdatesBtn = document.getElementById('ps-check-updates');

    var tweakerLatest = null;
    var tweakerDownloadUrl = '';
    var tweakerDigest = '';
    var lastData = null;
    var webPending = false;
    var webGeneration = 0;

    function runWebUpdate(url, params, status, button, expectedVersion, target) {
        if (webPending) return;
        webPending = true;
        webGeneration++;
        checkUpdatesBtn.disabled = refreshBtn.disabled = clearCacheBtn.disabled = true;
        if (button) button.disabled = true;
        PT.restartAction({ target: target, url: url, params: params, status: status, expectedVersion: expectedVersion,
            onFailure: function(error, uncertain) {
                if (uncertain) return;
                webPending = false;
                checkUpdatesBtn.disabled = refreshBtn.disabled = clearCacheBtn.disabled = false;
                if (button) button.disabled = false;
                if (target === 'theme' && error.kind === 'application' && lastData) {
                    lastData.argon_theme_resume_available = error.resume_available === true;
                    lastData.argon_theme_phase = error.phase || null;
                    // Relabel in place: keep the complete installer error/details.
                    if (button) {
                        button.textContent = error.resume_available ? 'Resume Theme Update' : 'Update Theme';
                        button.title = error.phase ? 'Failed stage: ' + error.phase : '';
                    }
                }
            }
        });
    }

    function setUpdateStatus(text, color) {
        updateStatus.textContent = text;
        updateStatus.style.color = PT.color(color);
    }

    function versionLt(a, b) {
        var pa = (a || '').replace(/^v/, '').split('.').map(Number);
        var pb = (b || '').replace(/^v/, '').split('.').map(Number);
        for (var i = 0; i < 3; i++) {
            if ((pa[i] || 0) < (pb[i] || 0)) return true;
            if ((pa[i] || 0) > (pb[i] || 0)) return false;
        }
        return false;
    }

    // Derived build label from the binary's Tags line; describes the binary,
    // not the installed package. Unknown/absent tags carry no label.
    function buildLabel(data) {
        if (typeof data.sing_box_tags !== 'string' || !data.sing_box_tags) return '';
        const tags = data.sing_box_tags.split(',').map(s => s.trim());
        if (tags.includes('podkop_full')) return ' (Podkop engine, full)';
        if (tags.includes('podkop_slim')) return ' (Podkop engine, slim)';
        return ' (upstream build)';
    }

    function renderError(msg) {
        loadingEl.style.display = 'none';
        tableEl.style.display = 'none';
        actionsEl.style.display = 'none';
        errorEl.textContent = msg;
        errorEl.style.display = 'block';
    }

    function renderRows(data) {
        // Podkop: version + "Update available" only when an update exists
        var podkopCell = document.getElementById('ps-info-podkop');
        var pv = data.podkop_version || 'unknown';
        var pl = data.podkop_latest_version;
        if (data.update_available && pl && pl !== 'unknown') {
            podkopCell.innerHTML = PT.escapeHtml(pv) + ' <span class="ps-ver-outdated">(Update available ' + PT.escapeHtml(pl) + ')</span>';
            updatePodkopBtn.style.display = 'inline-block';
        } else {
            podkopCell.textContent = pv;
            updatePodkopBtn.style.display = 'none';
        }

        // Podkop Tweaker
        renderTweakerRow(data);
        // Argon Theme
        renderArgonRow(data);
        // Podkop Engine (only when the engine binary is installed)
        renderEngineRow(data);
    }

    function renderInfo(data) {
        lastData = data;
        loadingEl.style.display = 'none';
        errorEl.style.display = 'none';
        tableEl.style.display = '';
        actionsEl.style.display = '';
        clearCacheBtn.style.display = 'inline-block';

        document.getElementById('ps-info-luci').textContent = data.luci_app_version || 'unknown';
        document.getElementById('ps-info-stubby').textContent = data.stubby_version || 'unknown';
        document.getElementById('ps-info-singbox').textContent = (data.sing_box_version || 'unknown') + buildLabel(data);
        // Additive build facts: the Features line names capabilities the fork
        // adds (absence is normal for upstream sing-box, not a package name).
        var featuresRow = document.getElementById('ps-row-sb-features');
        if (typeof data.sing_box_features === 'string' && data.sing_box_features) {
            // Display-only readability formatting; the API value stays exact.
            document.getElementById('ps-info-sb-features').textContent = data.sing_box_features.split(',').join(', ');
            featuresRow.style.display = '';
        } else {
            featuresRow.style.display = 'none';
        }
        document.getElementById('ps-info-os').textContent = data.openwrt_version || 'unknown';
        document.getElementById('ps-info-device').textContent = data.device_model || 'unknown';

        renderRows(data);

        if (data.error) {
            errorEl.textContent = data.error;
            errorEl.style.display = 'block';
        }
    }

    function olderRepoVersion(data) {
        const repo = data.tweaker_latest || data.tweaker_classic_version;
        return repo && versionLt(repo, data.tweaker_version) ? repo : null;
    }

    function renderTweakerRow(data) {
        var cell = document.getElementById('ps-info-tweaker');
        var ver = data.tweaker_version || 'unknown';
        var latest = data.tweaker_latest || null;
        var older = olderRepoVersion(data);
        tweakerLatest = latest;
        tweakerDigest = data.tweaker_sha256 || '';
        tweakerDownloadUrl = latest && /^[0-9a-f]{64}$/.test(tweakerDigest) ? (data.tweaker_download_url || '') : '';

        if (latest && versionLt(ver, latest)) {
            cell.innerHTML = 'v' + PT.escapeHtml(ver) + ' <span class="ps-ver-outdated">(Update available v' + PT.escapeHtml(latest) + ')</span>' +
                ' <button class="btn cbi-button cbi-button-apply" id="ps-tweaker-update-btn" style="font-size:12px;padding:2px 8px">Update from Git</button>' +
                '<span id="ps-tweaker-status" style="font-size:12px;margin-left:6px"></span>';
            var btn = document.getElementById('ps-tweaker-update-btn');
            if (btn) { btn.disabled = webPending || !tweakerDownloadUrl; btn.addEventListener('click', function() { doUpdateTweaker(false); }); }
        } else if (older) {
            const notice = 'v' + PT.escapeHtml(ver) + ' <span class="ps-ver-outdated">(Newer than repo v' + PT.escapeHtml(older) + ')</span>';
            if (!latest) {
                cell.innerHTML = notice;
                return;
            }
            cell.innerHTML = notice +
                ' <button class="btn cbi-button ps-downgrade-offset" id="ps-tweaker-downgrade-btn" style="font-size:12px;padding:2px 8px">Downgrade from Git</button>' +
                '<span id="ps-tweaker-status" style="font-size:12px;margin-left:6px"></span>';
            var dgBtn = document.getElementById('ps-tweaker-downgrade-btn');
            if (dgBtn) { dgBtn.disabled = webPending || !tweakerDownloadUrl; dgBtn.addEventListener('click', function() { doUpdateTweaker(true); }); }
        } else {
            cell.textContent = 'v' + ver;
        }
    }

    function renderArgonRow(data) {
        var row = document.getElementById('ps-row-argon');
        var cell = document.getElementById('ps-info-argon');
        var ver = data.argon_theme_version;
        var latest = data.argon_theme_latest;
        var resume = data.argon_theme_resume_available === true;

        // no installed theme -> hide the row entirely, keep the table layout intact
        if (!ver) {
            if (row) row.style.display = 'none';
            cell.textContent = '';
            return;
        }
        if (row) row.style.display = '';

        // The backend also considers APK revisions, compat/locales and recovery.
        // Equal theme versions can still need an update; JS semver is not a gate.
        var v = PT.escapeHtml(ver);
        if (!data.argon_theme_error && (data.argon_theme_update_available === true || resume)) {
            var notice = (resume ? 'Resume available' : 'Update available') + (latest ? ' ' + latest : '');
            if (resume && data.argon_theme_phase) notice += '; phase: ' + data.argon_theme_phase;
            cell.innerHTML = v + ' <span class="ps-ver-outdated">(' + PT.escapeHtml(notice) + ')</span>' +
                ' <button class="btn cbi-button cbi-button-apply" id="ps-argon-update-btn" style="font-size:12px;padding:2px 8px">' + (resume ? 'Resume Theme Update' : 'Update Theme') + '</button>' +
                '<span id="ps-argon-status" style="font-size:12px;margin-left:6px"></span>';
            var btn = document.getElementById('ps-argon-update-btn');
            if (btn) { btn.disabled = webPending; btn.addEventListener('click', doUpdateArgon); }
        } else {
            cell.textContent = ver + (data.argon_theme_error ? ' ' : '');
            if (data.argon_theme_error) {
                var status = document.createElement('span');
                cell.appendChild(status);
                PT.setErr(status, data.argon_theme_error, data.argon_theme_details);
            }
        }
    }

    function renderEngineRow(data) {
        var row = document.getElementById('ps-row-engine');
        var cell = document.getElementById('ps-info-engine');
        var e = data.engine;
        if (!e || e.installed !== true) {
            if (row) row.style.display = 'none';
            cell.textContent = '';
            return;
        }
        if (row) row.style.display = '';

        var html = PT.escapeHtml(e.version || 'unknown') +
            ' <span style="font-size:12px;color:var(--ps-muted)">(flavor: ' + PT.escapeHtml(e.flavor || 'slim') + ')</span>';
        if (e.update_available === true && e.latest_version) {
            html += ' <span class="ps-ver-outdated">(Update available ' + PT.escapeHtml(e.latest_version) + ')</span>' +
                ' <button class="btn cbi-button cbi-button-apply" id="ps-engine-update-btn" style="font-size:12px;padding:2px 8px">Update Engine</button>';
        }
        if (e.flavor) {
            var other = e.flavor === 'full' ? 'slim' : 'full';
            html += ' <button class="btn cbi-button" id="ps-engine-switch-btn" style="font-size:12px;padding:2px 8px">Switch to ' + other + '</button>';
        }
        if (e.rollback_version) {
            // Explicit downgrade to the nearest older engine release, set
            // apart behind a tab-like offset; the confirm dialog names the
            // exact target version.
            html += ' <button class="btn cbi-button ps-downgrade-offset" id="ps-engine-downgrade-btn" style="font-size:12px;padding:2px 8px">Downgrade</button>';
        }
        html += '<span id="ps-engine-status" style="font-size:12px;margin-left:6px"></span>';
        if (e.error) {
            cell.textContent = e.version || '';
            var status = document.createElement('span');
            cell.appendChild(status);
            PT.setErr(status, e.error, e.details);
            return;
        }
        cell.innerHTML = html;
        var upBtn = document.getElementById('ps-engine-update-btn');
        if (upBtn) upBtn.addEventListener('click', function() { doEngineUpdate('latest'); });
        var dgBtn = document.getElementById('ps-engine-downgrade-btn');
        if (dgBtn) dgBtn.addEventListener('click', function() { doEngineUpdate('rollback'); });
        var swBtn = document.getElementById('ps-engine-switch-btn');
        if (swBtn) swBtn.addEventListener('click', function() { doEngineUpdate('switch'); });
    }

    function finishEngine(statusEl, text, kind) {
        webPending = false;
        checkUpdatesBtn.disabled = refreshBtn.disabled = clearCacheBtn.disabled = false;
        if (statusEl) {
            statusEl.textContent = text;
            statusEl.style.color = PT.color(kind === 'ok' ? 'success' : kind === 'warn' ? 'warning' : 'error');
        }
        if (kind === 'ok') loadInfo();
    }

    function doEngineUpdate(target) {
        if (webPending) return;
        var e = lastData && lastData.engine;
        if (!e || e.installed !== true || e.error) return;
        var ver = target === 'rollback' ? e.rollback_version : e.latest_version;
        var action, msg;
        if (target === 'switch') {
            var other = e.flavor === 'full' ? 'slim' : 'full';
            action = 'Switch the Podkop engine flavor to ' + other + '?';
            msg = '\n\nThe engine version stays the same (' + e.version + '); only the package is replaced (slim and full differ in supported outbound types).\n' +
                (e.flavor === 'full'
                    ? 'Warning: outbound types available only in full (vmess, tor, snell, ssh, shadowtls, anytls, hysteria, naive) will stop passing sing-box check.\n'
                    : '') +
                '\nThe package is downloaded from GitHub (through the local proxy when podkop list downloads use it) and verified by SHA-256. Proxying briefly interrupts while sing-box restarts.';
            if (!confirm(action + msg)) return;
        } else {
            if (!ver) return;
            action = target === 'rollback' ? 'Roll the Podkop engine back to ' + ver + '?' : 'Update the Podkop engine to ' + ver + '?';
            if (!confirm(action + '\n\nThe package is downloaded from GitHub (through the local proxy when podkop list downloads use it) and verified by SHA-256 before installation.\nProxying briefly interrupts while sing-box restarts.')) return;
        }

        var btn = document.getElementById(target === 'rollback' ? 'ps-engine-downgrade-btn'
            : target === 'switch' ? 'ps-engine-switch-btn' : 'ps-engine-update-btn');
        var statusEl = document.getElementById('ps-engine-status');
        webPending = true;
        webGeneration++;
        var generation = webGeneration;
        checkUpdatesBtn.disabled = refreshBtn.disabled = clearCacheBtn.disabled = true;
        if (btn) btn.disabled = true;
        if (statusEl) { statusEl.textContent = 'Downloading and installing...'; statusEl.style.color = PT.color('info'); }

        const expected = target === 'switch' ? e.version : ver;
        const params = new URLSearchParams({ target, version: e.version, flavor: e.flavor, arch: e.arch, expected });
        PT.postJson(PT.urls.engineUpdate, params.toString(), function(resp, error) {
            if (generation !== webGeneration) return;
            if (error) {
                finishEngine(statusEl, '', null);
                if (statusEl) PT.setErr(statusEl, error.message, error.details);
                if (btn && !error.unknown && !error.applied) btn.disabled = false;
                return;
            }
            const before = resp?.restart;
            if (resp?.success !== true || resp.version_match !== true || resp.version_after !== expected ||
                resp.flavor_match !== true || resp.flavor_after !== (target === 'switch' ? other : e.flavor) ||
                resp.restarted !== true || !/^\d+:\d+$/.test(resp.instance) || before?.previous_identity_known !== true ||
                before.command_result_known !== true || before.command_exit_code !== 0 ||
                !(before.previous_running === false || (before.previous_running === true &&
                    /^\d+:\d+$/.test(before.previous_instance) && before.previous_instance !== resp.instance))) {
                finishEngine(statusEl, 'Engine update or restart not verified. Refresh to check the installed version.', 'warn');
            } else finishEngine(statusEl, 'Engine ' + expected + ' installed and restarted.', 'ok');
        }, 930000);
    }

    function loadInfo() {
        var generation = ++webGeneration;
        checkUpdatesBtn.disabled = true;
        loadingEl.style.display = 'block';
        tableEl.style.display = 'none';
        errorEl.style.display = 'none';
        actionsEl.style.display = 'none';

        PT.getJson(PT.urls.systemInfo, function(data, status) {
            if (generation !== webGeneration) return;
            checkUpdatesBtn.disabled = false;
            if (data) {
                renderInfo(data);
                if (data.check_due === true) doCheckUpdates(false);
            } else if (status === 0) {
                renderError('Network error: failed to connect to server');
            } else {
                renderError('HTTP error: ' + status);
            }
        });
    }

    function doCheckUpdates(force) {
        if (webPending) return;
        var generation = ++webGeneration;
        checkUpdatesBtn.disabled = true;
        if (force) setUpdateStatus('Checking for updates...', 'info');

        PT.postJson(PT.urls.checkUpdates, force ? 'force=1' : '', function(resp, error) {
            // A check begun before installation must not erase its failure or
            // unlock/replace the read-only verification UI after response loss.
            if (generation !== webGeneration) return;
            checkUpdatesBtn.disabled = false;
            if (error || !resp?.checks || !resp.tweaker_version) {
                PT.setErr(updateStatus, error?.message || 'Invalid update response', error?.details);
                return;
            }
            renderInfo(resp);
            if (!force) return;
            const names = { podkop: 'Podkop', tweaker: 'Tweaker', theme: 'Argon', engine: 'Podkop Engine' };
            const bits = [], problems = [];
            for (const [source, label] of Object.entries(names)) {
                const check = resp.checks[source];
                if (!check && (source === 'theme' && !resp.argon_theme_version ||
                    source === 'engine' && !resp.engine?.installed)) continue;
                const failed = check?.error || typeof check?.update_available !== 'boolean';
                if (failed) problems.push(label + ': ' + (check?.error || 'No current release facts'));
                bits.push(label + ': ' + (failed ? 'error' : check.resume_available ? 'resume available' :
                    check.update_available ? 'update available' :
                    source === 'tweaker' && olderRepoVersion(resp) ? 'newer than repo' : 'up to date'));
            }
            if (problems.length) PT.setErr(updateStatus, bits.join('  |  '), problems.join('\n'));
            else setUpdateStatus(bits.join('  |  '), 'success');
        }, 220000);
    }

    function doUpdatePodkop() {
        if (webPending) return;
        if (!confirm('Update Podkop to the latest version?\n\nAn automatic backup of your config will be created.\nA terminal window will open for the interactive update.')) return;

        updatePodkopBtn.disabled = true;
        setUpdateStatus('Starting terminal...', '#2196f3');

        const terminal = window.open('about:blank', '_blank');
        const generation = ++webGeneration;
        webPending = refreshBtn.disabled = checkUpdatesBtn.disabled = clearCacheBtn.disabled = true;
        PT.postJson(PT.urls.updateStart, '', function(resp, error) {
            if (generation !== webGeneration) return;
            webPending = refreshBtn.disabled = checkUpdatesBtn.disabled = clearCacheBtn.disabled = updatePodkopBtn.disabled = false;
            if (!resp?.success || !/^\/pt-[0-9a-f]{32}\/$/.test(resp.path)) {
                terminal?.close();
                PT.setErr(updateStatus, error?.message || 'Terminal unavailable', error?.details);
                return;
            }
            const url = 'http://' + location.hostname + ':7682' + resp.path;
            if (terminal && !terminal.closed) {
                terminal.opener = null;
                terminal.location.replace(url);
                setUpdateStatus('Terminal opened. Complete the update there.', 'success');
            } else {
                updateStatus.replaceChildren(E('a', { href: url, target: '_blank', rel: 'noopener' }, 'Open terminal'));
            }
        }, 70000);
    }

    function doUpdateArgon() {
        if (webPending || !lastData || lastData.argon_theme_error ||
            !(lastData.argon_theme_update_available === true || lastData.argon_theme_resume_available === true)) return;
        var resume = lastData.argon_theme_resume_available === true;
        if (!confirm((resume ? 'Resume the saved Argon theme update?' : 'Update the Argon theme and its installed companion packages?') +
            '\n\nSettings and typography are preserved (including CSS reinjection).\nThe update runs in a background worker; the web interface will restart after completion and the page will reload.')) return;

        var btn = document.getElementById('ps-argon-update-btn');
        var statusEl = document.getElementById('ps-argon-status');
        webPending = true;
        webGeneration++;
        checkUpdatesBtn.disabled = refreshBtn.disabled = clearCacheBtn.disabled = true;
        if (btn) btn.disabled = true;
        if (statusEl) { statusEl.textContent = resume ? 'Resuming...' : 'Updating...'; statusEl.style.color = PT.color('info'); }

        PT.runThemeJob({
            url: PT.urls.argonThemeUpdate,
            resume,
            status: statusEl,
            expectedVersion: lastData && lastData.argon_theme_latest,
            onTerminal: function(error) {
                webPending = false;
                checkUpdatesBtn.disabled = refreshBtn.disabled = clearCacheBtn.disabled = false;
                if (btn) btn.disabled = !!error?.unknown;
                if (error) {
                    if (statusEl) PT.setErr(statusEl, error.message, error.details);
                    if (error.unknown) {
                        var hint = document.createElement('span');
                        hint.style.display = 'block';
                        hint.textContent = 'The result is unknown. Use Refresh later to check the saved update state; do not retry automatically.';
                        hint.style.fontSize = '12px';
                        hint.style.color = PT.color('warning');
                        if (statusEl) statusEl.appendChild(hint);
                    } else if (lastData) {
                        lastData.argon_theme_resume_available = error.resume_available === true;
                        if (btn) {
                            btn.textContent = error.resume_available ? 'Resume Theme Update' : 'Update Theme';
                            btn.title = error.phase ? 'Failed stage: ' + error.phase : '';
                        }
                    }
                }
            }
        });
    }

    function doUpdateTweaker(isDowngrade) {
        if (webPending || !tweakerDownloadUrl) return;
        var confirmed;
        if (isDowngrade) {
            confirmed = confirm('Your version is newer than the repository version (' + tweakerLatest + ').\n\nDowngrade to v' + tweakerLatest + '?\n\nThe web interface will restart during the update.');
        } else {
            confirmed = confirm('Update Podkop Tweaker to v' + tweakerLatest + '?\n\nThe web interface will restart during the update.');
        }
        if (!confirmed) return;

        var btnId = isDowngrade ? 'ps-tweaker-downgrade-btn' : 'ps-tweaker-update-btn';
        var statusEl = document.getElementById('ps-tweaker-status');
        var btn = document.getElementById(btnId);
        if (btn) btn.disabled = true;
        if (statusEl) { statusEl.textContent = 'Downloading...'; statusEl.style.color = PT.color('info'); }

        var params = 'download_url=' + encodeURIComponent(tweakerDownloadUrl) + '&expected=' + encodeURIComponent(tweakerLatest) +
            '&digest=' + tweakerDigest;
        if (isDowngrade) params += '&force=1';

        runWebUpdate(PT.urls.tweakerUpdate, params, statusEl, btn, tweakerLatest, 'tweaker');
    }

    clearCacheBtn.addEventListener('click', function() {
        if (!confirm('Clear LuCI cache and restart web interface?\n\nThe page will become unavailable for a few seconds, then reload automatically.')) return;
        clearCacheBtn.disabled = true;
        setUpdateStatus('Clearing cache, restarting...', '#2196f3');
        runWebUpdate(PT.urls.clearCache, '', updateStatus, clearCacheBtn, null, 'cache');
    });

    updatePodkopBtn.addEventListener('click', doUpdatePodkop);
    checkUpdatesBtn.addEventListener('click', () => doCheckUpdates(true));

    refreshBtn.addEventListener('click', function() {
        if (webPending) return;
        setUpdateStatus('', '');
        loadInfo();
    });

    loadInfo();
})();
}

return baseclass.extend({ actions, markup, mount });

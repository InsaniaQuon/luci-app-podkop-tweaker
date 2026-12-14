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
            <span class="ps-sysinfo-status" id="ps-update-status" role="status"></span>
        </div>

        <div class="ps-sysinfo-loading" id="ps-sysinfo-loading">Loading system information...</div>

        <table class="ps-sysinfo-table" id="ps-sysinfo-table" style="display:none;">
            <tbody>
                <tr>
                    <td class="ps-sysinfo-label">Podkop</td>
                    <td class="ps-sysinfo-value" id="ps-info-podkop">-</td>
                </tr>
                <tr>
                    <td class="ps-sysinfo-label">LuCI App</td>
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
            <p>Tweaker and Argon updates restart LuCI. Keep the router powered on until verification finishes.</p>
            <details class="ps-update-guide">
            <summary>Update info</summary>
            <ul style="margin:6px 0 0;padding-left:20px;">
                <li><strong>Refresh:</strong> Reloads installed versions. Opening or refreshing this page also checks for missing or expired release information. Results are cached for up to 24 hours, errors for 2 minutes.</li>
                <li><strong>Check for updates:</strong> Bypasses the cache for installed components. This does not install updates.</li>
                <li><strong>In progress:</strong> Return to this page to see the current operation, stage and elapsed time. The page follows an existing operation without starting it again.</li>
                <li><strong>Podkop:</strong> Backs up the config and starts the interactive installer in a terminal (ttyd). Click Refresh when it finishes.</li>
                <li><strong>Podkop Tweaker:</strong> Update from Git verifies the signed release information and archive. The page reloads after verification. If prompted, sign in again and use Retry verification.</li>
                <li><strong>Argon Theme:</strong> Updates Argon 3.0.0 or later and installed translations, checks settings and reapplies saved typography. Use Resume to continue a saved update.</li>
                <li><strong>Podkop Engine:</strong> Update or downgrade to the version shown, or switch between slim and full at the same version. Tweaker verifies the package SHA-256 before installation. Restarting Podkop interrupts proxy connections.</li>
                <li><strong>Clear LuCI Cache:</strong> Clears the LuCI menu and release check caches, then restarts the web interface.</li>
            </ul>
            </details>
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
    const paused = new Set();
    const sources = { podkop: 'Podkop', tweaker: 'Tweaker', theme: 'Argon', engine: 'Podkop Engine' };
    const operations = {
        check_updates: 'Checking for updates', argon_theme_update: 'Argon Theme update',
        tweaker_git_update: 'Tweaker Git update', apply_update: 'Tweaker local installation',
        clear_cache: 'Clearing LuCI cache', luci_restart: 'LuCI restart',
        engine_update: 'Podkop Engine update', update_start: 'Starting Podkop installer'
    };
    const variants = {
        automatic:'Checking for updates automatically', manual:'Checking for updates',
        resume:'Resuming Argon Theme update', reinstall:'Tweaker local reinstall',
        downgrade:'Tweaker Git downgrade', switch:'Podkop Engine flavor switch', rollback:'Podkop Engine downgrade'
    };
    const stages = {
        download: 'Downloading and verifying files', backup: 'Backing up settings', install: 'Installing',
        verify: 'Verifying', config: 'Checking settings', css: 'Applying typography',
        rpcd: 'Reloading RPC', cache: 'Clearing cache', restart: 'Restarting LuCI'
    };
    let observer;
    window.addEventListener('pagehide', () => {
        webGeneration++;
        clearTimeout(observer);
    });
    window.addEventListener('pageshow', event => {
        if (event.persisted) loadInfo('restored');
    });

    function pause() {
        webPending = true;
        // Keep controls disabled by an invalid offer or uncertain outcome disabled.
        for (const button of [refreshBtn, checkUpdatesBtn, clearCacheBtn, updatePodkopBtn, ...tableEl.querySelectorAll('.btn')]) {
            if (!button.disabled) paused.add(button);
            button.disabled = true;
        }
    }

    function release() {
        webPending = false;
        for (const button of paused) button.disabled = false;
        paused.clear();
    }

    function showActivity(el, job, refused) {
        if (!Object.hasOwn(operations, job.operation)) return;
        const key = job.phase;
        let stage = Object.hasOwn(stages, key) ? stages[key] : '';
        if (job.state === 'queued') stage = 'Queued';
        else if (job.operation === 'check_updates' && Object.hasOwn(sources, key)) stage = sources[key];
        else if (job.operation === 'luci_restart') stage = key === 'theme' ? 'Argon Theme' : 'Restarting';
        else if (job.operation === 'engine_update' && key === 'restart') stage = 'Restarting Podkop';
        else if (job.operation === 'argon_theme_update' && /^luci-[a-z0-9-]{1,75}$/.test(key)) stage = 'Installing ' + key;
        const parts = [Object.hasOwn(variants, job.mode) ? variants[job.mode] : operations[job.operation]];
        if (stage) parts.push(stage);
        else if (job.state === 'running') parts.push('Running');
        if (Number.isSafeInteger(job.elapsed) && job.elapsed >= 0) parts.push(job.elapsed + ' s');
        if (job.overdue) parts.push('Overdue — still running');
        el.textContent = (refused ? 'Your request was not started. In progress: ' : '') + parts.join(' · ');
        el.style.color = PT.color(job.overdue || refused ? 'warning' : 'info');
    }

    function begin(operation, status, mode) {
        const generation = ++webGeneration;
        pause();
        setUpdateStatus('', '');
        showActivity(status, { operation, mode });
        return job => {
            if (webPending && generation === webGeneration && job.operation === operation) showActivity(status, job);
        };
    }

    // A different tab (or an earlier page load) owns the job. Only read
    // activity, then re-read installed versions. Never adopt its result as ours.
    function follow(job, refused = false) {
        const generation = ++webGeneration, deadline = Date.now() + 1250000;
        pause();
        loadingEl.style.display = 'none';
        let failures = 0;
        function watch(current) {
            if (!current || !Object.hasOwn(operations, current.operation) ||
                !['queued','running','restarting'].includes(current.state) || Date.now() >= deadline)
                return renderError('Cannot confirm the current operation. Use Refresh to check again.');
            showActivity(updateStatus, current, refused);
            observer = setTimeout(() => {
                PT.getJson(PT.urls.systemInfo + '?activity=1', (data, status) => {
                    if (generation !== webGeneration) return;
                    if (!data || data.error || !Object.hasOwn(data, 'activity')) {
                        if ((status === 0 || status >= 500) && ++failures < 5) return watch(current);
                        return renderError(status === 401 || status === 403 ?
                            'Sign in again and refresh to check the operation.' : 'Operation status unavailable. Use Refresh to check again.');
                    }
                    failures = 0;
                    if (data.activity === null) return loadInfo(refused ? 'blocked' : current.operation);
                    watch(data.activity);
                }, 5000);
            }, 1500);
        }
        watch(job);
    }

    function blocked(error, status) {
        if (!error?.data?.activity) return false;
        status.textContent = '';
        follow(error.data.activity, true);
        return true;
    }

    function runWebUpdate(url, params, status, expectedVersion, target) {
        if (webPending) return;
        const onProgress = begin(target === 'cache' ? 'clear_cache' : 'tweaker_git_update', status,
            new URLSearchParams(params).get('force') === '1' ? 'downgrade' : null);
        PT.restartAction({ target: target, url: url, params: params, status: status, expectedVersion: expectedVersion,
            onProgress,
            onFailure: function(error, uncertain) {
                if (uncertain || blocked(error, status)) return;
                release();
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
        setUpdateStatus('', '');
        // An unsuccessful read cannot make a former offer actionable.
        pause();
        webPending = false;
        refreshBtn.disabled = false;
        errorEl.textContent = msg + (lastData ? ' Showing last known versions. Refresh before updating.' : '');
        errorEl.style.display = 'block';
    }

    function renderRows(data) {
        // Podkop: version + "Update available" only when an update exists
        var podkopCell = document.getElementById('ps-info-podkop');
        var pv = data.podkop_version || 'unknown';
        var pl = data.podkop_latest_version;
        if (!data.checks?.podkop?.error && data.update_available && pl && pl !== 'unknown') {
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

        for (const [source, cell] of Object.entries({podkop:'podkop', tweaker:'tweaker', theme:'argon', engine:'engine'})) {
            const check = data.checks?.[source];
            if (check?.error && typeof check.last_version === 'string') {
                const note = document.createElement('span');
                note.textContent = ' (Last known release: ' + check.last_version + ' — stale)';
                note.style.color = PT.color('warning');
                document.getElementById('ps-info-' + cell).appendChild(note);
            }
        }
    }

    function olderRepoVersion(data) {
        const repo = data.tweaker_latest || data.tweaker_classic_version;
        return repo && versionLt(repo, data.tweaker_version) ? repo : null;
    }

    function renderTweakerRow(data) {
        var cell = document.getElementById('ps-info-tweaker');
        var ver = data.tweaker_version || 'unknown';
        var latest = data.checks?.tweaker?.error ? null : data.tweaker_latest || null;
        var older = !data.checks?.tweaker?.error && olderRepoVersion(data);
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

        // The backend also considers APK revisions, translations and recovery.
        // Equal theme versions can still need an update; JS semver is not a gate.
        var v = PT.escapeHtml(ver);
        if (data.checks?.theme?.error) {
            cell.textContent = ver;
        } else if (!data.argon_theme_error && (data.argon_theme_update_available === true || resume)) {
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

        if (data.checks?.engine?.error) {
            cell.textContent = e.version || 'unknown';
            return;
        }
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
        release();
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
        var action;
        var msg = '\n\nTweaker downloads the package from GitHub using the Podkop list download settings and verifies its SHA-256. Restarting Podkop interrupts proxy connections.';
        if (target === 'switch') {
            var other = e.flavor === 'full' ? 'slim' : 'full';
            action = 'Switch the Podkop engine to ' + other + ' at the same version (' + e.version + ')?';
            if (e.flavor === 'full')
                action += '\n\nWarning: if your configuration uses outbound types available only in full, sing-box may fail to start with slim.';
        } else {
            if (!ver) return;
            action = target === 'rollback' ? 'Roll the Podkop engine back to ' + ver + '?' : 'Update the Podkop engine to ' + ver + '?';
        }
        if (!confirm(action + msg)) return;

        var btn = document.getElementById(target === 'rollback' ? 'ps-engine-downgrade-btn'
            : target === 'switch' ? 'ps-engine-switch-btn' : 'ps-engine-update-btn');
        var statusEl = document.getElementById('ps-engine-status');
        const progress = begin('engine_update', statusEl, target), generation = webGeneration;

        const expected = target === 'switch' ? e.version : ver;
        const params = new URLSearchParams({ target, version: e.version, flavor: e.flavor, arch: e.arch, expected });
        PT.postJson(PT.urls.engineUpdate, params.toString(), function(resp, error) {
            if (generation !== webGeneration) return;
            if (error) {
                if (blocked(error, statusEl)) return;
                finishEngine(statusEl, '', null);
                if (statusEl) PT.setErr(statusEl, error.message, error.details);
                if (btn) btn.disabled = !!(error.unknown || error.applied);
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
                if (btn) btn.disabled = true;
            } else finishEngine(statusEl, 'Engine ' + expected + ' installed and restarted.', 'ok');
        }, 930000, progress);
    }

    function installed(data) {
        return data && !data.error && typeof data.tweaker_version === 'string' && data.tweaker_version.length > 0;
    }

    function loadInfo(after) {
        var generation = ++webGeneration;
        pause();
        setUpdateStatus('', '');
        loadingEl.style.display = 'block';
        errorEl.style.display = 'none';

        PT.getJson(PT.urls.systemInfo, function(data, status) {
            if (generation !== webGeneration) return;
            if (installed(data)) {
                release();
                renderInfo(data);
            }
            if (data?.activity) return follow(data.activity);
            if (!installed(data)) return renderError(status === 0 ? 'Network error: failed to connect to server.' :
                status === 200 ? 'Invalid system information.' : 'Cannot read installed versions (HTTP ' + status + ').');
            if (!after && data.check_due === true) return doCheckUpdates(false);
            reportChecks(data, after === 'check_updates' && !data.check_due);
            if (!updateStatus.textContent && after === 'blocked')
                setUpdateStatus('Your request was not started. Review the current versions before trying again.', 'warning');
            else if (!updateStatus.textContent && data.check_due)
                setUpdateStatus('Release information is incomplete. Use Check for updates.', 'warning');
        });
    }

    function reportChecks(resp, force) {
        const bits = [], problems = [], failed = [];
        for (const [source, label] of Object.entries(sources)) {
            const check = resp.checks?.[source];
            if (!check && (!force || source === 'theme' && (!resp.argon_theme_version || resp.argon_theme_error) ||
                source === 'engine' && !resp.engine?.installed)) continue;
            if (check?.error || typeof check?.update_available !== 'boolean') {
                failed.push(label);
                problems.push(label + ': ' + (check?.error || 'No current release facts'));
            } else {
                bits.push(label + ': ' + (check.resume_available ? 'resume available' :
                    check.update_available ? 'update available' :
                    source === 'tweaker' && olderRepoVersion(resp) ? 'newer than repo' : 'up to date'));
            }
        }
        if (failed.length) {
            const list = !bits.length && failed.length > 1 ? 'all sources' : failed.join(', ');
            PT.setErr(updateStatus, 'Release check failed for ' + list + '. Installed versions are shown.',
                [...problems, ...bits].join('\n'));
        } else if (force) setUpdateStatus(bits.join('  |  '), 'success');
        else setUpdateStatus('', '');
    }

    function doCheckUpdates(force) {
        if (webPending) return;
        const progress = begin('check_updates', updateStatus, force ? 'manual' : 'automatic'), generation = webGeneration;

        PT.postJson(PT.urls.checkUpdates, force ? 'force=1' : '', function(resp, error) {
            if (generation !== webGeneration) return;
            if (blocked(error, updateStatus)) return;
            if (error || !installed(resp) || !resp.checks || typeof resp.checks !== 'object' || Array.isArray(resp.checks)) {
                renderError('Release check failed. ' + (error?.message || 'Invalid update response.'));
                if (error?.details) PT.setErr(errorEl, errorEl.textContent, error.details);
                return;
            }
            release();
            renderInfo(resp);
            reportChecks(resp, force);
        }, 220000, progress);
    }

    function doUpdatePodkop() {
        if (webPending) return;
        if (!confirm('Back up the Podkop config and start the interactive update?\n\nFollow the prompts in the terminal, then click Refresh.')) return;

        const terminal = window.open('about:blank', '_blank');
        const progress = begin('update_start', updateStatus), generation = webGeneration;
        PT.postJson(PT.urls.updateStart, '', function(resp, error) {
            if (generation !== webGeneration) return;
            release();
            if (!resp?.success || !/^\/pt-[0-9a-f]{32}\/$/.test(resp.path)) {
                terminal?.close();
                if (blocked(error, updateStatus)) return;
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
        }, 70000, progress);
    }

    function doUpdateArgon() {
        if (webPending || !lastData || lastData.argon_theme_error ||
            !(lastData.argon_theme_update_available === true || lastData.argon_theme_resume_available === true)) return;
        var resume = lastData.argon_theme_resume_available === true;
        if (!confirm((resume ? 'Resume the saved Argon theme update?' : 'Update Argon and its installed translations?') +
            '\n\nThe update runs in the background, checks your settings and reapplies saved typography. LuCI restarts on completion. The page reloads after verification.')) return;

        var btn = document.getElementById('ps-argon-update-btn');
        var statusEl = document.getElementById('ps-argon-status');
        PT.runThemeJob({
            url: PT.urls.argonThemeUpdate,
            resume,
            status: statusEl,
            onProgress: begin('argon_theme_update', statusEl, resume ? 'resume' : null),
            expectedVersion: lastData && lastData.argon_theme_latest,
            onTerminal: function(error) {
                if (blocked(error, statusEl)) return;
                release();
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

        var statusEl = document.getElementById('ps-tweaker-status');

        var params = 'download_url=' + encodeURIComponent(tweakerDownloadUrl) + '&expected=' + encodeURIComponent(tweakerLatest) +
            '&digest=' + tweakerDigest;
        if (isDowngrade) params += '&force=1';

        runWebUpdate(PT.urls.tweakerUpdate, params, statusEl, tweakerLatest, 'tweaker');
    }

    clearCacheBtn.addEventListener('click', function() {
        if (webPending) return;
        if (!confirm('Clear the LuCI menu and release check caches and restart the web interface?\n\nThe page reloads after verification.')) return;
        runWebUpdate(PT.urls.clearCache, '', updateStatus, null, 'cache');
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

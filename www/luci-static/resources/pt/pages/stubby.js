'use strict';
'require baseclass';

const actions = {
    "appVersion": "app_version",
    "read": "read_stubby_config",
    "save": "save_stubby_config",
    "status": "stubby_service_status",
    "toggle": "stubby_service_toggle",
    "rollback": "rollback_stubby",
    "autostart": "stubby_autostart",
    "autostartToggle": "stubby_autostart_toggle",
    "applyTemplate": "apply_recommended_stubby",
    "initCheck": "stubby_init_check",
    "initFix": "stubby_init_fix"
};

function markup(info, html) {
    return `
<div class="cbi-map" id="cbi-podkop-tweaker">
    <h2 name="content">Podkop Tweaker</h2>

<div data-pt-header></div>

    <div class="cbi-section">
        <div class="ps-config-header">
            <span class="ps-config-path">/etc/config/stubby</span>
            <div class="ps-service-status" id="ps-service-status">
                <span class="ps-status-dot checking" id="ps-status-dot"></span>
                <span class="ps-status-text" id="ps-status-text">Checking...</span>
                <button class="btn cbi-button" id="ps-toggle-btn" style="display:none;"></button>
                <button class="btn cbi-button" id="ps-autostart-btn" style="display:none;"></button>
            </div>
        </div>
        <div style="margin-bottom:12px;display:flex;align-items:center;gap:8px;flex-wrap:wrap;">
            <button class="btn cbi-button" id="ps-params-btn">Template</button>
            <button class="btn cbi-button" id="ps-initfix-btn">Fix Init Script</button>
            <span id="ps-initfix-status" style="font-size:12px;font-weight:600;min-width:0;overflow-wrap:anywhere;"></span>
        </div>
        <div id="ps-stubby-action-status" aria-live="polite" style="display:none;margin-bottom:12px;font-size:12px;"></div>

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
            <strong>&#9888; Warning:</strong> Saving changes restarts Stubby and may interrupt DNS. Tweaker backs up the current file if it passes the UCI syntax check. Rollback uses the last available backup. <kbd>Ctrl+S</kbd> to save.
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

<div class="ps-modal" id="ps-params-modal" style="display:none;">
    <div class="ps-modal-content ps-modal-wide">
        <h3>Stubby Recommended Template</h3>
        <table style="width:100%;border-collapse:collapse;font-size:12px;">
            <thead>
                <tr style="border-bottom:2px solid var(--ps-border);">
                    <th style="text-align:left;padding:6px 8px;white-space:nowrap;">Parameter</th>
                    <th style="text-align:left;padding:6px 8px;">Value</th>
                    <th style="text-align:left;padding:6px 8px;">Description</th>
                </tr>
            </thead>
            <tbody>
                <tr style="border-bottom:1px solid var(--ps-border);"><td style="padding:4px 8px;white-space:nowrap;font-family:monospace;">manual '0'</td><td style="padding:4px 8px;">UCI mode</td><td style="padding:4px 8px;">Management via /etc/config/stubby</td></tr>
                <tr style="border-bottom:1px solid var(--ps-border);"><td style="padding:4px 8px;white-space:nowrap;font-family:monospace;">trigger 'wan'</td><td style="padding:4px 8px;">WAN interface events</td><td style="padding:4px 8px;">OpenWrt requests a Stubby restart when the WAN interface changes.</td></tr>
                <tr style="border-bottom:1px solid var(--ps-border);"><td style="padding:4px 8px;white-space:nowrap;font-family:monospace;">triggerdelay '5'</td><td style="padding:4px 8px;">5 sec trigger delay</td><td style="padding:4px 8px;">Delay before acting on the interface event.</td></tr>
                <tr style="border-bottom:1px solid var(--ps-border);"><td style="padding:4px 8px;white-space:nowrap;font-family:monospace;">dns_transport</td><td style="padding:4px 8px;">DNS over TLS only</td><td style="padding:4px 8px;">No fallback to unencrypted DNS upstream.</td></tr>
                <tr style="border-bottom:1px solid var(--ps-border);"><td style="padding:4px 8px;white-space:nowrap;font-family:monospace;">tls_authentication '1'</td><td style="padding:4px 8px;">TLS authentication required</td><td style="padding:4px 8px;">Rejects connections if the resolver cannot be authenticated.</td></tr>
                <tr style="border-bottom:1px solid var(--ps-border);"><td style="padding:4px 8px;white-space:nowrap;font-family:monospace;">tls_query_padding_blocksize '128'</td><td style="padding:4px 8px;">128-byte padding blocks</td><td style="padding:4px 8px;">Pads queries to multiples of 128 bytes to obscure their exact size.</td></tr>
                <tr style="border-bottom:1px solid var(--ps-border);"><td style="padding:4px 8px;white-space:nowrap;font-family:monospace;">tls_min_version '1.3'</td><td style="padding:4px 8px;">Minimum TLS 1.3</td><td style="padding:4px 8px;">Resolvers must support TLS 1.3 or later.</td></tr>
                <tr style="border-bottom:1px solid var(--ps-border);"><td style="padding:4px 8px;white-space:nowrap;font-family:monospace;">tls_ciphersuites</td><td style="padding:4px 8px;">TLS_AES_256_GCM_SHA384<br>TLS_CHACHA20_POLY1305_SHA256<br>TLS_AES_128_GCM_SHA256</td><td style="padding:4px 8px;">Allowed TLS 1.3 cipher suites.</td></tr>
                <tr style="border-bottom:1px solid var(--ps-border);"><td style="padding:4px 8px;white-space:nowrap;font-family:monospace;">idle_timeout '30000'</td><td style="padding:4px 8px;">Up to 30 sec idle TLS hold</td><td style="padding:4px 8px;">Reuses idle connections; the server can shorten the keepalive. This is not a DNS response delay.</td></tr>
                <tr style="border-bottom:1px solid var(--ps-border);"><td style="padding:4px 8px;white-space:nowrap;font-family:monospace;">timeout '5000'</td><td style="padding:4px 8px;">5 sec query timeout</td><td style="padding:4px 8px;">Maximum configured wait for a DNS request, separate from idle connection lifetime.</td></tr>
                <tr style="border-bottom:1px solid var(--ps-border);"><td style="padding:4px 8px;white-space:nowrap;font-family:monospace;">tls_connection_retries '2'</td><td style="padding:4px 8px;">Upstream retry/health setting</td><td style="padding:4px 8px;">Used for connection failures and getdns health checks; not two retries for every DNS query.</td></tr>
                <tr style="border-bottom:1px solid var(--ps-border);"><td style="padding:4px 8px;white-space:nowrap;font-family:monospace;">tls_backoff_time '3600'</td><td style="padding:4px 8px;">Maximum backoff: 1 hour</td><td style="padding:4px 8px;">Backoff grows progressively up to this limit; a failure does not immediately disable the upstream for one hour.</td></tr>
                <tr style="border-bottom:1px solid var(--ps-border);">
                    <td style="padding:4px 8px;white-space:nowrap;font-family:monospace;">log_level '3'</td>
                    <td style="padding:4px 8px;">Error (template default)</td>
                    <td style="padding:4px 8px;">
                        0 Emergency; 1 Alert; 2 Critical; 3 Error; 4 Warning; 5 Notice; 6 Info; 7 Debug.
                        <details id="ps-template-log-help">
                            <summary>How to read Stubby logs</summary>
                            Use 6 for connection statistics or 7 for detailed keepalive logs. Read logs in the terminal with <code>logread -e stubby</code>; storage uses OpenWrt's bounded system log.
                        </details>
                    </td>
                </tr>
                <tr style="border-bottom:1px solid var(--ps-border);"><td style="padding:4px 8px;white-space:nowrap;font-family:monospace;">round_robin_upstreams '0'</td><td style="padding:4px 8px;">Ordered failover</td><td style="padding:4px 8px;">Use one upstream until it is unavailable, then try the next address in the list.</td></tr>
                <tr style="border-bottom:1px solid var(--ps-border);"><td style="padding:4px 8px;white-space:nowrap;font-family:monospace;">dnssec_return_status '0'</td><td style="padding:4px 8px;">Local DNSSEC off</td><td style="padding:4px 8px;">Local validation in Stubby is disabled. Upstream resolvers may still validate DNSSEC; TLS certificate authentication remains required.</td></tr>
                <tr style="border-bottom:1px solid var(--ps-border);"><td style="padding:4px 8px;white-space:nowrap;font-family:monospace;">listen_address</td><td style="padding:4px 8px;">127.0.0.53@53</td><td style="padding:4px 8px;">Loopback port 53</td></tr>
                <tr style="border-bottom:1px solid var(--ps-border);"><td style="padding:4px 8px;white-space:nowrap;font-family:monospace;">tls_auth_name</td><td style="padding:4px 8px;">Certificate hostname</td><td style="padding:4px 8px;">Name to verify against the resolver's certificate.</td></tr>
                <tr><td style="padding:4px 8px;white-space:nowrap;font-family:monospace;">edns_client_subnet_private '1'</td><td style="padding:4px 8px;">ECS privacy request</td><td style="padding:4px 8px;">Requests that the recursive resolver not disclose the client subnet to authoritative servers.</td></tr>
            </tbody>
        </table>
        <div style="margin-top:8px;padding:8px;background:var(--ps-bg-alt);border-radius:6px;font-size:12px;">
            Template order: Cloudflare Standard &rarr; Quad9 Secure &rarr; DNS.SB (two addresses each, all on port 853).
        </div>
        <details id="ps-dns-profiles" style="margin-top:12px;">
            <summary>DNS providers and filtering profiles</summary>
            <div style="overflow-x:auto;">
                <table class="ps-sysinfo-table">
                    <thead><tr><th>Profile</th><th>Filtering</th><th>IPv4 addresses</th><th>TLS authentication name</th><th>DoT port</th></tr></thead>
                    <tbody>
                        <tr><td>Cloudflare Standard</td><td>None</td><td>1.1.1.1, 1.0.0.1</td><td>cloudflare-dns.com</td><td>853</td></tr>
                        <tr><td>Cloudflare Security</td><td>Malware and phishing</td><td>1.1.1.2, 1.0.0.2</td><td>security.cloudflare-dns.com</td><td>853</td></tr>
                        <tr><td>Cloudflare Family</td><td>Malware, phishing and adult content</td><td>1.1.1.3, 1.0.0.3</td><td>family.cloudflare-dns.com</td><td>853</td></tr>
                        <tr><td>Quad9 Secure</td><td>Threats</td><td>9.9.9.9, 149.112.112.112</td><td>dns.quad9.net</td><td>853 or 8853</td></tr>
                        <tr><td>Quad9 Unfiltered</td><td>None</td><td>9.9.9.10, 149.112.112.10</td><td>dns10.quad9.net</td><td>853 or 8853</td></tr>
                        <tr><td>Quad9 Secure + ECS</td><td>Threats</td><td>9.9.9.11, 149.112.112.11</td><td>dns11.quad9.net</td><td>853 or 8853</td></tr>
                        <tr><td>Quad9 Unfiltered + ECS</td><td>None</td><td>9.9.9.12, 149.112.112.12</td><td>dns12.quad9.net</td><td>853 or 8853</td></tr>
                        <tr><td>DNS.SB</td><td>None</td><td>185.222.222.222, 45.11.45.11</td><td>dot.sb</td><td>853</td></tr>
                    </tbody>
                </table>
            </div>
            <p>ECS (EDNS Client Subnet) can share part of the client IP address with authoritative DNS servers. None of these profiles is an ad blocker. Quad9's alternative port 8853 may be unavailable on some networks.</p>
        </details>
        <div class="ps-modal-footer" style="margin-top:12px;display:flex;align-items:center;gap:8px;">
            <button class="btn cbi-button cbi-button-apply" id="ps-apply-template-btn">Apply This Template</button>
            <span id="ps-apply-template-status" style="font-size:12px;"></span>
            <button class="btn cbi-button" id="ps-params-close">Close</button>
        </div>
    </div>
</div>

<div class="ps-modal" id="ps-initfix-modal" style="display:none;">
    <div class="ps-modal-content">
        <h3>Fix Init Script</h3>
        <div style="font-size:13px;line-height:1.6;">
            <p><strong>Run Stubby as root:</strong> changes the user in <code>/etc/init.d/stubby</code> from <code>stubby</code> to <code>root</code> and requests a Stubby restart.</p>
            <p>This is an optional workaround for a verified permission problem, such as failure to bind the intended DNS port. Running as a non-root user is not itself an error.</p>
            <div style="margin-top:8px;display:flex;gap:8px;align-items:center;">
                <button class="btn cbi-button cbi-button-apply" id="ps-initfix-apply" disabled>Apply Fix</button>
                <span id="ps-initfix-apply-status" style="font-size:12px;"></span>
            </div>
            <div id="ps-initfix-reason" style="margin-top:8px;font-size:12px;"></div>
            <details id="ps-initfix-technical" style="margin-top:12px;">
                <summary style="cursor:pointer;">Technical details</summary>
                <div id="ps-initfix-facts" style="margin-top:8px;font-size:12px;white-space:pre-wrap;overflow-wrap:anywhere;"></div>
                <div id="ps-initfix-read-error" style="display:none;">
                    <pre id="ps-initfix-check-details" class="ps-error-details"></pre>
                </div>
                <p style="font-size:12px;">The init declaration, live UID and process-owned sockets are independent observations. Socket presence does not establish a DNS reply. Manual YAML listeners are not inferred from UCI. The fix replaces only one supported literal user declaration; other layouts require manual review.</p>
                <button class="btn cbi-button" id="ps-initfix-refresh">Refresh status</button>
                <p style="font-size:12px;">Read-only procd inspection:</p>
                <pre id="ps-initfix-cmd" style="background:var(--ps-bg-alt);padding:10px;border-radius:4px;font-size:12px;overflow-x:auto;">ubus call service list '{"name":"stubby"}'</pre>
            </details>
        </div>
        <div class="ps-modal-footer" style="margin-top:12px;">
            <button class="btn cbi-button" id="ps-initfix-close">Close</button>
        </div>
    </div>
</div>`;
}

function mount(PT) {
(function() {
    PT.checkStale();

    var ctx = PT.editorPage({
        urls: {
            read: PT.urls.read,
            save: PT.urls.save,
            status: PT.urls.status,
            rollback: PT.urls.rollback,
            toggle: PT.urls.toggle,
            autostart: PT.urls.autostart,
            autostartToggle: PT.urls.autostartToggle
        },
        toggleDelay: 1000,
        texts: {
            saving: 'Checking and saving Stubby config...',
            restarting: 'Verifying Stubby restart...',
            saved: 'Config saved. Stubby restarted.',
            unchanged: 'No changes detected.'
        },
        extractError: function(resp) {
            var m = resp.error && resp.error.match(/line (\d+)/);
            return { msg: resp.error, line: m ? parseInt(m[1]) : null };
        }
    });

    // === Fix Init Script ===
    var initfixStatus = document.getElementById('ps-initfix-status');
    var initCheckSequence = 0;
    var initFacts = null, initPresentation = null;

    function object(value) { return value && typeof value === 'object' && !Array.isArray(value); }
    function integer(value, max) { return typeof value === 'number' && isFinite(value) && value >= 0 && value <= max && Math.floor(value) === value; }
    function factList(value, count, max, valid) {
        if (!integer(count, max)) return false;
        if (count === 0 && object(value) && Object.keys(value).length === 0) return true;
        return Array.isArray(value) && value.length === count && value.every(valid);
    }
    function unknownFact(value) { return value.state === 'unknown' && typeof value.error === 'string' && value.error.length > 0; }
    function validInitFacts(r) {
        if (!object(r) || r.check_version !== 2 || 'error' in r || r.success !== undefined && r.success !== true ||
            r.unknown !== undefined && r.unknown !== false || !object(r.init) || !object(r.runtime) ||
            !object(r.listeners) || !object(r.config) || !object(r.repair)) return false;
        var init = r.init, runtime = r.runtime, sockets = r.listeners, config = r.config, repair = r.repair;
        if (!(unknownFact(init) || init.state === 'missing' || init.state === 'literal' && typeof init.user === 'string' && /^[\w-]{1,32}$/.test(init.user))) return false;
        var pids = {}, uids = {};
        if (!unknownFact(runtime)) {
            if (['root', 'user', 'mixed', 'stopped'].indexOf(runtime.state) < 0 ||
                !factList(runtime.processes, runtime.process_count, 16, function(p) {
                    if (!object(p) || typeof p.pid !== 'string' || !/^[1-9]\d{0,9}$/.test(p.pid) || Number(p.pid) > 2147483647 || pids[p.pid] ||
                        !integer(p.euid, 4294967294) || typeof p.instance !== 'string' || !new RegExp('^' + p.pid + ':\\d+$').test(p.instance)) return false;
                    pids[p.pid] = true; uids[p.euid] = true;
                    return true;
                })) return false;
            var keys = Object.keys(uids);
            if (runtime.state === 'stopped' ? runtime.process_count !== 0 : runtime.process_count < 1) return false;
            if (runtime.state === 'root' && (keys.length !== 1 || keys[0] !== '0') ||
                runtime.state === 'user' && (keys.length !== 1 || keys[0] === '0') || runtime.state === 'mixed' && keys.length < 2) return false;
        }
        if (!unknownFact(sockets)) {
            if (runtime.state === 'unknown' || ['observed', 'none'].indexOf(sockets.state) < 0 ||
                !factList(sockets.entries, sockets.count, 128, function(s) {
                    return object(s) && (s.protocol === 'tcp' || s.protocol === 'udp') && typeof s.address === 'string' && /^[0-9a-fA-F.:]+$/.test(s.address) &&
                        s.address.length <= 64 && integer(s.port, 65535) && s.port > 0 && typeof s.pid === 'string' && pids[s.pid] === true;
                }) || (sockets.state === 'none' ? sockets.count !== 0 : sockets.count < 1)) return false;
        }
        if (!(unknownFact(config) || (config.state === 'uci' || config.state === 'manual') &&
            factList(config.listen_addresses, config.listen_count, 32, function(value) { return typeof value === 'string' && value.length <= 256 && !/[\x00-\x1f\x7f]/.test(value); }))) return false;
        if (typeof repair.available !== 'boolean' || typeof repair.reason !== 'string' ||
            repair.available !== (init.state === 'literal' && init.user === 'stubby')) return false;
        return r.status === (init.state === 'missing' ? 'not_installed' : runtime.state === 'root' ? 'fixed' : 'unknown');
    }

    function renderInitFacts(r) {
        var runtime = r.runtime, problems = [r.init, runtime, r.listeners, r.config].filter(function(v) { return v.state === 'unknown'; });
        var label = r.init.state === 'literal' ? 'Init user: ' + r.init.user : r.init.state === 'missing' ? 'Init script not installed' : 'Init user: Unknown';
        var lines = ['Read-only snapshot; refresh after service or configuration changes.',
            'Init declaration: ' + (r.init.state === 'literal' ? 'user ' + r.init.user : r.init.state === 'missing' ? 'not installed' : 'Unknown')];
        if (runtime.process_count > 0) lines.push('Processes: ' + runtime.processes.map(function(p) { return 'PID ' + p.pid + ', effective UID ' + p.euid; }).join('; '));
        lines.push(r.listeners.state === 'observed' ? 'Listeners observed: ' + r.listeners.entries.map(function(s) { return s.protocol.toUpperCase() + ' ' + s.address + '@' + s.port + ' (PID ' + s.pid + ')'; }).join('; ') :
            r.listeners.state === 'none' ? 'No process-owned listening sockets observed' : 'Listeners: Unknown');
        lines.push(r.config.state === 'manual' ? 'Manual YAML mode; effective listeners are not inferred from UCI' :
            r.config.state === 'uci' ? 'UCI listen_address: ' + (r.config.listen_count ? r.config.listen_addresses.join(', ') : 'not explicitly set') : 'Configured listeners: Unknown');
        document.getElementById('ps-initfix-facts').textContent = lines.join('\n');
        document.getElementById('ps-initfix-reason').textContent = r.repair.available ? 'Available: change stubby to root and restart Stubby.' :
            r.init.state === 'literal' && (r.init.user === 'root' || r.init.user === '0') ? 'Already configured to use root. No change is needed.' :
                'This init script cannot be changed automatically. See Technical details.';
        var diagnostic = document.getElementById('ps-initfix-check-details');
        diagnostic.textContent = problems.length ? JSON.stringify(r, null, 2) : '';
        document.getElementById('ps-initfix-read-error').style.display = problems.length ? '' : 'none';
        initfixStatus.textContent = label;
        initfixStatus.title = 'Configured init user; live process and socket observations are in Technical details.';
        initfixStatus.style.color = PT.color(r.init.state === 'unknown' ? 'warning' : r.init.state === 'missing' ? 'dim' :
            r.init.user === 'root' || r.init.user === '0' ? 'success' : 'info');
    }

    function checkInitFix() {
        var sequence = ++initCheckSequence;
        var owner = initPresentation && initPresentation.owner();
        initFacts = null;
        if (initPresentation) initPresentation.update(owner);
        document.getElementById('ps-initfix-facts').textContent = '';
        document.getElementById('ps-initfix-reason').textContent = 'Waiting for current init observations';
        document.getElementById('ps-initfix-check-details').textContent = '';
        document.getElementById('ps-initfix-read-error').style.display = 'none';
        var xhr = new XMLHttpRequest(), finished = false;
        initfixStatus.textContent = 'Checking...';
        initfixStatus.style.color = PT.color('info');
        function finish(r, error, details) {
            if (finished) return;
            finished = true;
            if (sequence !== initCheckSequence) return;
            if (error) {
                initfixStatus.textContent = 'Init check: Unknown';
                initfixStatus.title = error;
                initfixStatus.style.color = PT.color('warning');
                var diagnostic = document.getElementById('ps-initfix-check-details');
                diagnostic.textContent = error + (details ? '\n\n' + details : '');
                document.getElementById('ps-initfix-read-error').style.display = '';
                document.getElementById('ps-initfix-reason').textContent = 'Current init status is unavailable. See Technical details.';
                return;
            }
            initFacts = r;
            renderInitFacts(r);
            if (initPresentation) initPresentation.update(owner);
        }
        xhr.open('GET', PT.urls.initCheck);
        xhr.timeout = 30000;
        // The shared GET adapter drops non-200 bodies. Retain this read's full
        // HTTP/schema diagnostics without changing mutation or editor transport.
        xhr.onload = function() {
            if (finished) return;
            var r = null, body = xhr.responseText || '';
            try { r = JSON.parse(body); } catch (e) {}
            var parsedObject = object(r);
            var valid = xhr.status === 200 && validInitFacts(r);
            if (valid) { finish(r); return; }
            var message = parsedObject && typeof r.error === 'string' && r.error ||
                (xhr.status !== 200 ? 'Init script status HTTP error: ' + xhr.status : 'Invalid init script status response');
            var details = body;
            if (parsedObject && typeof r.details === 'string' && r.details !== body) details += '\n\nNative details:\n' + r.details;
            if (xhr.status !== 200) details = 'HTTP ' + xhr.status + (details ? '\n\n' + details : '');
            finish(null, message, details);
        };
        xhr.onerror = function() { finish(null, 'Network error'); };
        xhr.ontimeout = function() { finish(null, 'Request timed out', 'Init script status read did not complete within 30 seconds.'); };
        xhr.onabort = function() { finish(null, 'Request aborted'); };
        xhr.send();
    }

    // Modal presentation belongs to an opening; an already sent operation owns
    // its page result/readback independently and is never replayed on reopen.
    var actionStatus = document.getElementById('ps-stubby-action-status');
    var editor = document.getElementById('ps-config-editor');
    var saveBtn = document.getElementById('ps-config-save');
    var undoBtn = document.getElementById('ps-config-undo');
    var actionPending = false, actionUnknown = false, operationSequence = 0;

    function showActionStatus(el, message, role, details) {
        el.style.display = '';
        if (role === 'error' || details) PT.setErr(el, message, details ? message + '\n\n' + details : null);
        else el.textContent = message;
        el.style.color = PT.color(role);
    }

    function bindAction(cfg) {
        var modal = document.getElementById(cfg.modal);
        var apply = document.getElementById(cfg.apply);
        var status = document.getElementById(cfg.status);
        var opening = 0, closeTimer = null;
        var acceptedOperation = false;
        if (cfg.init) initPresentation = {
            owner: function() { return opening; },
            update: function(owner) {
                if (actionPending || actionUnknown || !initFacts || !initFacts.repair.available || acceptedOperation) apply.disabled = true;
                else if (modal.style.display === 'flex' && (owner === opening || operationSequence === 0)) apply.disabled = false;
            }
        };
        function clearClose() {
            if (closeTimer !== null) clearTimeout(closeTimer);
            closeTimer = null;
        }
        var hide = PT.bindModal(modal, document.getElementById(cfg.close), function() {
            ++opening;
            clearClose();
        });
        function ownsOpening(sequence) { return sequence === opening && modal.style.display !== 'none'; }
        document.getElementById(cfg.open).addEventListener('click', function() {
            ++opening;
            clearClose();
            acceptedOperation = false;
            if (cfg.init) document.getElementById('ps-initfix-technical').open = false;
            else {
                document.getElementById('ps-dns-profiles').open = false;
                document.getElementById('ps-template-log-help').open = false;
            }
            apply.disabled = actionPending || actionUnknown || !!cfg.init && (!initFacts || !initFacts.repair.available);
            status.textContent = actionUnknown ? 'Result unknown. Reload the page to verify before another operation.' :
                actionPending ? 'An earlier Stubby operation is in progress. Close and reopen after it completes; see the page result.' : '';
            status.style.color = PT.color('warning');
            modal.style.display = 'flex';
        });

        apply.addEventListener('click', function() {
            if (apply.disabled || actionPending || actionUnknown || modal.style.display === 'none' || cfg.init && (!initFacts || !initFacts.repair.available)) return;
            if (cfg.confirm && !confirm(cfg.confirm)) return;
            clearClose();
            actionPending = true;
            apply.disabled = true;
            var sequence = opening, operation = ++operationSequence;
            var draft = editor.value;
            // Save is enabled only for a dirty typed baseline. Disabled Undo
            // means no usable read (or an editor-owned operation): retain any
            // existing draft conservatively instead of guessing a baseline.
            var preserveDraft = !saveBtn.disabled || undoBtn.disabled && draft !== '';
            var outcome = null, readError = null, finished = false;
            if (!cfg.reload) ++initCheckSequence;

            function present(message, role, details) {
                if (operation !== operationSequence) return;
                outcome = { message: message, role: role, details: details };
                var text = message + (readError ? ' Config read failed: ' + readError + '. Verify the disk baseline before saving.' : '');
                showActionStatus(actionStatus, text, readError ? 'error' : role, details);
                if (ownsOpening(sequence)) showActionStatus(status, text, readError ? 'error' : role, details);
            }
            function complete(message, role, details, accepted) {
                if (finished) return;
                finished = true;
                actionPending = false;
                acceptedOperation = accepted;
                present(message, role, details);
                ctx.refreshStatus();
                if (!cfg.reload) checkInitFix();
                if (!ownsOpening(sequence)) return;
                apply.disabled = actionUnknown || accepted || !!cfg.init && (!initFacts || !initFacts.repair.available);
                if (cfg.reload && accepted) {
                    var timer = setTimeout(function() {
                        if (closeTimer !== timer || !ownsOpening(sequence)) return;
                        closeTimer = null;
                        hide();
                    }, 2000);
                    closeTimer = timer;
                }
            }
            function reloadConfig() {
                ctx.loadConfig({ preserveDraft: preserveDraft || editor.value !== draft, onComplete: function(error) {
                    if (operation !== operationSequence) return;
                    readError = error;
                    if (outcome) present(outcome.message, outcome.role, outcome.details);
                } });
            }

            present('Applying ' + cfg.label + '...', 'info');
            PT.postJson(cfg.url, '', function(resp, error, xhr) {
                var result = resp || error && error.data || {};
                var applied = result.applied === true;
                var malformed = ['applied', 'unknown', 'restarting'].some(function(key) {
                    return result[key] !== undefined && typeof result[key] !== 'boolean';
                });
                var unknown = malformed || result.unknown === true || error && (error.kind === 'transport' || error.kind === 'parse' ||
                    error.message === 'Internal error' || error.kind === 'http' && xhr && xhr.status >= 500 &&
                    typeof result.success !== 'boolean' && typeof result.applied !== 'boolean') || !error && result.success !== true;
                var details = error && error.details !== undefined ? error.details : result.details;
                var prefix = applied ? cfg.applied : cfg.label + ' request completed.';
                if (unknown) {
                    actionUnknown = true;
                    if (cfg.reload && applied) reloadConfig();
                    complete((applied ? prefix + ' Finishing result unknown.' : cfg.label + ' result unknown.') +
                        ' Reload the page to verify before another operation.' + (error ? ' ' + error.message : ''), 'error', details, false);
                } else if (error) {
                    if (cfg.reload && applied) reloadConfig();
                    complete((applied ? prefix + ' Restart failed or is unverified. ' : '') + error.message, 'error', details, false);
                } else if (!cfg.reload && result.message === 'Already fixed' && !applied && result.restarting !== true && result.verification_required !== true) {
                    complete('Already fixed. No restart was requested.', 'success', details, true);
                } else {
                    if (cfg.reload) reloadConfig();
                    if (result.restarting !== true) {
                        complete(prefix + ' Restart is unconfirmed.', 'warning', details, true);
                        return;
                    }
                    present(prefix + ' Verifying Stubby restart...', 'info', details);
                    PT.statusWatcher(PT.urls.status).poll(function(observation) {
                        if (observation && observation.confirmed === true) complete(prefix + ' A new Stubby instance is running.', 'success', details, true);
                        else unconfirmed(observation);
                    }, unconfirmed, result);
                }
                function unconfirmed(observation) {
                    var message = observation && observation.message || 'Service status is unknown; restart is unconfirmed.';
                    var full = details || '';
                    if (result.previous_instance) full += (full ? '\n\n' : '') + 'Previous instance: ' + result.previous_instance;
                    if (observation && observation.instance) full += (full ? '\n' : '') + 'Current instance: ' + observation.instance;
                    if (observation && observation.error) full += (full ? '\n' : '') + observation.error;
                    if (observation && observation.details) full += (full ? '\n\n' : '') + observation.details;
                    complete(prefix + ' ' + message, observation && observation.known && observation.running === false ? 'error' : 'warning', full, true);
                }
            }, 120000);
        });
        window.addEventListener('pagehide', function() { ++opening; clearClose(); });
    }

    bindAction({
        open: 'ps-params-btn', modal: 'ps-params-modal', close: 'ps-params-close',
        apply: 'ps-apply-template-btn', status: 'ps-apply-template-status',
        url: PT.urls.applyTemplate, label: 'Template', applied: 'Template applied to disk.', reload: true,
        confirm: 'Replace the entire Stubby config with this template and restart Stubby?\n\nTweaker backs up the current file only if it passes the UCI syntax check.'
    });
    bindAction({
        open: 'ps-initfix-btn', modal: 'ps-initfix-modal', close: 'ps-initfix-close',
        apply: 'ps-initfix-apply', status: 'ps-initfix-apply-status',
        url: PT.urls.initFix, label: 'Init script fix', applied: 'Init script fix applied to disk.', reload: false, init: true
    });

    document.getElementById('ps-initfix-refresh').addEventListener('click', checkInitFix);
    checkInitFix();
})();
}

return baseclass.extend({ actions, markup, mount });

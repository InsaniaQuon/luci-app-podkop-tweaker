'use strict';
'require baseclass';

const actions = {
    "appVersion": "app_version",
    "chainInfo": "stubby_chain_info",
    "diagDns": "diag_dns",
    "diagProxy": "diag_proxy",
    "diagE2e": "diag_e2e",
    "diagDnsContext": "diag_dns_context",
    "diagDnsRound": "diag_dns_round",
    "dnsObservationStart": "dns_observation_start",
    "dnsObservationResults": "dns_observation_results"
};

function markup(info, html) {
    return `
<div class="cbi-map" id="cbi-podkop-tweaker">
    <h2 name="content">Podkop Tweaker</h2>

<div data-pt-header></div>

    <div class="ps-split-layout ps-split-5050" style="margin-top:12px;">
        <div class="ps-split-left">
            <div class="cbi-section">
                <div style="padding:12px 16px;">

                    <div style="margin-bottom:16px;display:flex;flex-wrap:wrap;gap:10px;align-items:center;">
                        <button class="btn cbi-button" id="ps-run-all" style="font-size:14px;padding:8px 24px;">Run All Diagnostics</button>
                        <a class="btn cbi-button" id="ps-podkop-diagnostics" href="${html(L.url('admin/services/podkop'))}" target="_blank" rel="noopener">Podkop Diagnostics</a>
                    </div>

                    <div style="margin-bottom:8px;">
                        <span style="font-size:15px;font-weight:700;">DNS Chain</span>
                    </div>
                    <div id="ps-chain-content" class="ps-dns-chain">Loading...</div>

                    <hr style="border:none;border-top:1px solid var(--ps-border-strong);margin:20px 0;">

                    <div style="display:flex;align-items:center;gap:12px;margin-bottom:12px;">
                        <span style="font-size:15px;font-weight:700;">Proxy Connectivity Test</span>
                        <button class="btn cbi-button" id="ps-proxy-run">Run Proxy Test</button>
                    </div>
                    <div id="ps-proxy-loading" style="display:none;color:var(--ps-text-dim);">Running proxy test...</div>
                    <table class="ps-diag-table" id="ps-proxy-table" style="display:none;">
                        <thead>
                            <tr>
                                <th>Proxy</th>
                                <th>HTTP Code</th>
                                <th>Time</th>
                                <th>Status</th>
                            </tr>
                        </thead>
                        <tbody id="ps-proxy-body"></tbody>
                    </table>
                    <div id="ps-proxy-error" style="display:none;color:var(--ps-error);font-size:13px;margin-top:6px;"></div>

                    <hr style="border:none;border-top:1px solid var(--ps-border-strong);margin:20px 0;">

                    <div style="display:flex;align-items:center;gap:12px;margin-bottom:12px;">
                        <span style="font-size:15px;font-weight:700;">DNS Resolution Test</span>
                        <button class="btn cbi-button" id="ps-dns-run">Run DNS Test</button>
                    </div>
                    <div id="ps-dns-loading" style="display:none;color:var(--ps-text-dim);">Running DNS tests...</div>
                    <table class="ps-diag-table" id="ps-dns-table" style="display:none;">
                        <thead>
                            <tr>
                                <th>Source</th>
                                <th>Target</th>
                                <th>Resolved IP</th>
                                <th>Status</th>
                            </tr>
                        </thead>
                        <tbody id="ps-dns-body"></tbody>
                    </table>

                    <hr style="border:none;border-top:1px solid var(--ps-border-strong);margin:20px 0;">

                    <div style="display:flex;align-items:center;gap:12px;margin-bottom:12px;">
                        <span style="font-size:15px;font-weight:700;">End-to-End Test</span>
                        <button class="btn cbi-button" id="ps-e2e-run">Run E2E Test</button>
                    </div>
                    <div id="ps-e2e-loading" style="display:none;color:var(--ps-text-dim);">Running end-to-end test...</div>
                    <div id="ps-e2e-result" style="display:none;">
                        <table class="ps-sysinfo-table">
                            <tr><td class="ps-sysinfo-label">External IP</td><td class="ps-sysinfo-value" id="ps-e2e-ip">&mdash;</td></tr>
                            <tr><td class="ps-sysinfo-label">HTTP Status</td><td class="ps-sysinfo-value" id="ps-e2e-http">&mdash;</td></tr>
                            <tr><td class="ps-sysinfo-label">Response Time</td><td class="ps-sysinfo-value" id="ps-e2e-time">&mdash;</td></tr>
                            <tr><td class="ps-sysinfo-label">Status</td><td class="ps-sysinfo-value" id="ps-e2e-status">&mdash;</td></tr>
                        </table>
                    </div>

                    <div class="ps-extended-divider"></div>
                    <h3 class="ps-extended-title">Extended Tools</h3>
                    <div class="ps-extended-sub">Not included in Run All Diagnostics &mdash; each tool runs on demand</div>

                    <div style="display:flex;align-items:center;gap:12px;margin-bottom:12px;">
                        <span style="font-size:15px;font-weight:700;">External DNS Observation</span>
                        <button class="btn cbi-button" id="ps-leak-run">Observe Browser DNS</button>
                    </div>
                    <p class="ps-dns-observation-note">Independent manual browser test via bash.ws. It identifies recursive DNS resolvers observed for this run, not a guarantee that DNS cannot leak.</p>
                    <details class="ps-dns-observation-help" id="ps-dns-observation-help">
                        <summary>How to read results</summary>
                        <div class="ps-dns-observation-guide">
                            <p><strong>When to run:</strong> There is no required order and this is not a prerequisite for other tests. For troubleshooting, start with Podkop Diagnostics, then use Observe Browser DNS to inspect the resolvers observed from this browser.</p>
                            <p>The router creates a test ID, this browser attempts six unique HTTPS probes, and bash.ws reports the recursive resolvers seen by its DNS observer. Browser DoH and Podkop split-routing/FakeIP affect the measured path; other applications and LAN devices can use different paths.</p>
                            <dl>
                                <dt>Observed Resolver IP / ASN</dt>
                                <dd>Source IP addresses of recursive DNS resolvers observed externally. These are not the resolved addresses of the test websites. A resolver's outgoing IP can differ from its configured endpoint, such as 1.1.1.1, and multiple IPs can belong to the same provider. ASN identifies the network that owns an address.</dd>
                                <dt>Country</dt>
                                <dd>Optional IP geolocation supplied by the provider. A different country or ASN alone is not proof of a DNS leak.</dd>
                                <dt>Provider Control Request IP (router)</dt>
                                <dd>The public IP seen for the provider API request made from the router. Its route may be direct or proxied. It is not a measurement of the browser's public IP, and it does not need to match the observed resolver IPs.</dd>
                                <dt>Detail</dt>
                                <dd>The observation summary, or the reason why results could not be collected. Interpret the resolver list against your intended DNS and routing policy.</dd>
                                <dt>OBSERVATIONS COLLECTED</dt>
                                <dd>At least one resolver was observed. This means data was collected, not that all probes succeeded or that DNS leaks are absent.</dd>
                                <dt>INCONCLUSIVE / No observations</dt>
                                <dd>No sufficient observations were received, or a provider/network/request error occurred. This confirms neither a leak nor the absence of leaks.</dd>
                            </dl>
                            <p><strong>Run Log fields:</strong></p>
                            <dl>
                                <dt><code>provider</code> / <code>id</code></dt>
                                <dd>The observation service and its identifier for this test run.</dd>
                                <dt><code>scope: current_browser</code></dt>
                                <dd>The HTTPS probes originate from the browser that opened this page.</dd>
                                <dt><code>control_request_scope: router</code></dt>
                                <dd>The provider API/control request originates from the router.</dd>
                                <dt><code>probes_completed</code></dt>
                                <dd>The number of browser probes that reported a load or an error event. A value of 6 does not mean six successful requests, DNS answers or different resolvers.</dd>
                                <dt><code>complete: true</code></dt>
                                <dd>At least one resolver observation was returned. An empty resolver list is inconclusive.</dd>
                                <dt><code>OK</code> / <code>ERROR</code></dt>
                                <dd>For this test, OK means observations were collected; ERROR means the observation could not be completed. Neither status is an automatic verdict about DNS leaks.</dd>
                            </dl>
                            <p><strong>Keeping the report:</strong> Each new test or Run All Diagnostics clears the previous Run Log. Use Download Log (JSON) before starting another run if you want to keep these observations. A page refresh keeps the current log.</p>
                        </div>
                    </details>
                    <div id="ps-leak-loading" style="display:none;color:var(--ps-text-dim);">Observing DNS from this browser...</div>
                    <div id="ps-leak-result" style="display:none;">
                        <table class="ps-sysinfo-table">
                            <tr><td class="ps-sysinfo-label">Observed Resolver IP / ASN</td><td class="ps-sysinfo-value" id="ps-leak-upstream">&mdash;</td></tr>
                            <tr><td class="ps-sysinfo-label">Provider Control Request IP (router)</td><td class="ps-sysinfo-value" id="ps-leak-dnsmasq">&mdash;</td></tr>
                            <tr><td class="ps-sysinfo-label">Detail</td><td class="ps-sysinfo-value" id="ps-leak-detail">&mdash;</td></tr>
                            <tr><td class="ps-sysinfo-label">Status</td><td class="ps-sysinfo-value" id="ps-leak-status">&mdash;</td></tr>
                        </table>
                    </div>

                    <hr style="border:none;border-top:1px solid var(--ps-border-strong);margin:20px 0;">

                    <div style="display:flex;align-items:center;gap:12px;margin-bottom:12px;">
                        <span style="font-size:15px;font-weight:700;">Repeated DNS Checks</span>
                        <button class="btn cbi-button" id="ps-probe-run">Run Series</button>
                        <button class="btn cbi-button" id="ps-probe-stop" style="display:none;">Stop</button>
                    </div>
                    <p class="ps-dns-observation-note">Repeated A lookups of one target over the DNS paths below, alternating the path order between rounds. Answers may come from cache. The paths share the upstream chain &mdash; this compares resolution layers, not independent providers. A lost HTTP round is recorded as unknown and is never retried automatically.</p>
                    <div id="ps-probe-error" style="display:none;color:var(--ps-error);font-size:13px;margin-bottom:10px;"></div>
                    <div id="ps-probe-form" style="display:none;margin-bottom:12px;">
                        <div style="display:flex;flex-wrap:wrap;gap:10px;align-items:center;font-size:13px;">
                            <label for="ps-probe-target">Target:</label>
                            <select id="ps-probe-target"></select>
                            <input type="text" id="ps-probe-manual" placeholder="manual domain" style="display:none;width:200px;padding:4px 8px;font-size:13px;">
                            <label for="ps-probe-rounds">Rounds:</label>
                            <select id="ps-probe-rounds"></select>
                            <label for="ps-probe-interval">Interval:</label>
                            <select id="ps-probe-interval"></select>
                        </div>
                    </div>
                    <div id="ps-probe-loading" style="display:none;color:var(--ps-text-dim);"></div>
                    <table class="ps-diag-table" id="ps-probe-table" style="display:none;">
                        <thead>
                            <tr>
                                <th>Round</th>
                                <th>Path</th>
                                <th>Status</th>
                                <th>IP</th>
                                <th>TTL</th>
                                <th>dig ms</th>
                            </tr>
                        </thead>
                        <tbody id="ps-probe-body"></tbody>
                    </table>
                    <div id="ps-probe-summary" style="display:none;font-size:13px;line-height:1.6;"></div>

                </div>
            </div>
        </div>

        <div class="ps-split-right ps-run-log">
            <div class="cbi-section">
                <div class="ps-update-block">
                    <div class="ps-sysinfo-header">
                        <h3>Run Log</h3>
                        <div class="ps-header-btns">
                            <button class="btn cbi-button cbi-button-apply" id="ps-diaglog-download" disabled>&#11015; Download Log (JSON)</button>
                        </div>
                    </div>
                    <div class="ps-log-settings-note">
                        <strong>&#9888; Note:</strong> The log is cleared before each run (single test or Run All) and shows only that run. It survives a page refresh until the next run starts.
                    </div>
                    <div class="ps-log-viewer-wrap" id="ps-diaglog-wrap">
                        <div style="padding:10px;font-size:13px;color:var(--ps-text-dim)">No tests run yet.</div>
                    </div>
                </div>
            </div>
        </div>
    </div>
</div>


<style>
.ps-diag-table{width:auto;border-collapse:collapse;margin:0 0 16px;font-size:13px}
.ps-diag-table th{font-size:11px;font-weight:600;text-align:center;padding:6px 10px;border-bottom:2px solid var(--ps-border);color:var(--ps-text-dim);white-space:nowrap}
.ps-diag-table td{padding:5px 10px;border-bottom:1px solid var(--ps-bg-alt);border-right:1px solid var(--ps-bg-alt);white-space:nowrap}
.ps-diag-table td:last-child{border-right:none}
.ps-diag-table tr:last-child td{border-bottom:none}
.ps-diag-table td:first-child{font-weight:600;text-align:left}
.ps-diag-table td:not(:first-child){text-align:center;font-family:'Consolas','Monaco',monospace;font-size:12px}
.ps-chain-line{display:block}
.ps-chain-ok{color:var(--ps-success);font-weight:600}
.ps-chain-fail{color:var(--ps-error);font-weight:600}
.ps-sysinfo-table td{white-space:normal;word-break:break-word}
#ps-diaglog-wrap .ps-log-summary,#ps-diaglog-wrap .ps-log-detail-line{white-space:normal;overflow-wrap:anywhere}
/* In two columns the tests determine the available height. Only excess log
   content scrolls. In a single column the log stays in the normal page flow. */
@media(min-width:769px){
    .ps-run-log{align-self:stretch}
    .ps-run-log,.ps-run-log>.cbi-section{display:grid;grid-template-columns:minmax(0,1fr)}
    .ps-run-log .ps-update-block{display:grid;grid-template-rows:auto auto minmax(0,1fr);margin-bottom:0}
    .ps-run-log .ps-copy-panel{contain:size;margin-bottom:0}
    #ps-diaglog-wrap{height:100%}
}
#ps-leak-upstream{white-space:pre-line}
.ps-dns-observation-note{margin:0 0 12px;font-size:12px;line-height:1.5;color:var(--ps-text-muted)}
.ps-extended-divider{width:100%;height:2px;background:var(--ps-border-strong);border:none;border-radius:1px;margin:24px 0 16px}
.ps-extended-title{margin:0;font-size:20px;font-weight:700;line-height:1.2;color:var(--ps-text)}
.ps-extended-sub{margin:12px 0 16px;font-size:13px;line-height:1.4;color:var(--ps-text-dim)}
#cbi-podkop-tweaker .ps-dns-observation-help{margin:0 0 16px;border:1px solid var(--ps-border);border-radius:6px;background:var(--ps-bg-inset);color:var(--ps-text);font-size:12px;line-height:1.5;overflow-wrap:anywhere}
.ps-dns-observation-help>summary{padding:10px 12px;color:var(--ps-primary);font-weight:600;cursor:pointer}
.ps-dns-observation-help>summary:focus-visible{outline:2px solid var(--ps-primary);outline-offset:2px}
.ps-dns-observation-guide{padding:0 12px 12px}
.ps-dns-observation-guide p{margin:0 0 10px;color:var(--ps-text)}
.ps-dns-observation-guide p:last-child{margin-bottom:0}
.ps-dns-observation-guide dl{margin:0 0 12px}
.ps-dns-observation-guide dt{margin:10px 0 4px;font-weight:600;color:var(--ps-text)}
.ps-dns-observation-guide dd{margin:0;color:var(--ps-text-muted)}
.ps-dns-observation-guide code{white-space:normal;overflow-wrap:anywhere}
</style>`;
}

function mount(PT) {
(function() {
    PT.checkStale();
    document.getElementById('ps-podkop-diagnostics').addEventListener('click', function(event) {
        if (event.ctrlKey || event.metaKey || event.shiftKey || event.altKey || event.button !== 0) return;
        if (PT.openPodkopDiagnostics(this.href)) event.preventDefault();
    });

    var DNS_UNKNOWN_RESOLVERS = 16, MAX_DNS_TIMER_DELAY = 2147483647;
    var _chainUpstreamNames = [], _chainResolverCount = DNS_UNKNOWN_RESOLVERS;
    var pageHidden = false, runSequence = 0, activeRun = null;

    // === Run Log (session-scoped, cleared before each run) ===
    var RUNLOG_KEY = 'pt-diag-run-log';
    var runLog = [];
    var runLogWrap = document.getElementById('ps-diaglog-wrap');
    var runLogDownloadBtn = document.getElementById('ps-diaglog-download');

    function pad2(n) { return n < 10 ? '0' + n : '' + n; }

    function loadRunLog() {
        try {
            var raw = sessionStorage.getItem(RUNLOG_KEY);
            var arr = raw ? JSON.parse(raw) : [];
            runLog = (arr instanceof Array) ? arr : [];
        } catch (e) { runLog = []; }
        renderRunLog();
    }

    function persistRunLog() {
        try { sessionStorage.setItem(RUNLOG_KEY, JSON.stringify(runLog)); } catch (e) {}
    }

    function resetRunLog() {
        runLog = [];
        persistRunLog();
        renderRunLog();
    }

    function appendRunLog(testName, status, data, errorText, tookMs, httpStatus) {
        var d = new Date();
        var entry = {
            ts: pad2(d.getHours()) + ':' + pad2(d.getMinutes()) + ':' + pad2(d.getSeconds()),
            test: testName,
            status: status,
            error: errorText || '',
            took_ms: tookMs || 0,
            data: data || null
        };
        if (status === 'ERROR') entry.http_status = httpStatus || 0;
        runLog.push(entry);
        persistRunLog();
        renderRunLog();
    }

    function formatValue(v) {
        if (v === null || v === undefined || v === '') return '-';
        if (typeof v === 'object') return JSON.stringify(v);
        return String(v);
    }

    function pushDataLines(prefix, obj, out) {
        for (var k in obj) {
            if (!Object.prototype.hasOwnProperty.call(obj, k)) continue;
            var v = obj[k];
            var key = prefix ? prefix + '.' + k : k;
            if (v instanceof Array) {
                if (!v.length) { out.push(key + ': []'); continue; }
                for (var i = 0; i < v.length; i++) {
                    out.push(key + '[' + i + ']: ' + formatValue(v[i]));
                }
            } else if (v !== null && typeof v === 'object') {
                pushDataLines(key, v, out);
            } else {
                out.push(key + ': ' + formatValue(v));
            }
        }
    }

    function entryLines(e) {
        var out = [];
        out.push('took_ms: ' + (e.took_ms || 0));
        if (e.status === 'ERROR') out.push('http_status: ' + (e.http_status || 0));
        if (e.error) out.push('error: ' + e.error);
        if (e.data && typeof e.data === 'object') pushDataLines('', e.data, out);
        return out;
    }

    function statusColor(status) {
        return PT.color(status === 'OK' ? 'success' : 'error');
    }

    function renderRunLog() {
        if (!runLog.length) {
            runLogWrap.innerHTML = '<div style="padding:10px;font-size:13px;color:var(--ps-text-dim)">No tests run yet.</div>';
            runLogDownloadBtn.disabled = true;
            return;
        }
        runLogDownloadBtn.disabled = false;
        var html = '';
        for (var i = 0; i < runLog.length; i++) {
            var e = runLog[i];
            html += '<div class="ps-log-event"><div class="ps-log-summary">'
                + '<span class="ps-log-num">' + (i + 1) + '.</span> '
                + '<span class="ps-log-ts">' + PT.escapeHtml(e.ts) + '</span> '
                + '<strong>' + PT.escapeHtml(e.test) + '</strong> '
                + '<span style="color:' + statusColor(e.status) + ';font-weight:600">' + PT.escapeHtml(e.status) + '</span>'
                + '</div>';
            var lines = entryLines(e);
            if (lines.length) {
                html += '<div class="ps-log-details">';
                for (var j = 0; j < lines.length; j++) {
                    html += '<div class="ps-log-detail-line">' + PT.escapeHtml(lines[j]) + '</div>';
                }
                html += '</div>';
            }
            html += '</div>';
        }
        runLogWrap.innerHTML = html;
    }

    runLogDownloadBtn.addEventListener('click', function() {
        if (!runLog.length) return;
        var d = new Date();
        var fname = pad2(d.getDate()) + '.' + pad2(d.getMonth() + 1) + '.' + d.getFullYear()
            + '_' + pad2(d.getHours()) + '.' + pad2(d.getMinutes())
            + '-diagnostics-log.json';
        PT.downloadJson(fname, {
            format: 'pt-diag-run',
            tweaker_version: PT.version,
            exported: pad2(d.getDate()) + '.' + pad2(d.getMonth() + 1) + '.' + d.getFullYear()
                + ' ' + pad2(d.getHours()) + ':' + pad2(d.getMinutes()) + ':' + pad2(d.getSeconds()),
            entries: runLog
        });
    });

    function statusCell(status) {
        var color = PT.color(status === 'OK' ? 'success' : 'error');
        return '<span style="color:' + color + ';font-weight:600;">' + PT.escapeHtml(status) + '</span>';
    }

    function span(id, text) {
        return '<span class="ps-chain-line" id="' + id + '">' + PT.escapeHtml(text) + '</span>';
    }

    function chainResolvers(data) {
        if (!envelope(data)) return null;
        if (emptyObject(data.resolvers)) return [];
        if (!Array.isArray(data.resolvers)) return null;
        // podkop_dns must be a verified string: "" is the honest "not set"
        // fact of a successful read, while a non-string is a broken response
        // that must never become a configuration statement.
        if (typeof data.podkop_dns !== 'string') return null;
        var rows = data.resolvers;
        // Visit every index: Array.every skips holes, which cannot establish a
        // typed resolver count. Array-like objects never supply the count.
        for (var i = 0; i < rows.length; i++) {
            var row = rows[i];
            if (!Object.prototype.hasOwnProperty.call(rows, i) || !object(row) || typeof row.address !== 'string' ||
                row.tls_auth_name !== undefined && typeof row.tls_auth_name !== 'string') return null;
        }
        return rows;
    }

    // The Stubby branch is drawn only when the configured Podkop DNS is exactly
    // the IP of the first Stubby listener; anything else (public IP, DoH URL)
    // does not flow through this Stubby and must not be drawn as if it did.
    function stubbyBranchDrawn(data) {
        if (!data.podkop_dns) return false;
        if (!/^\d+\.\d+\.\d+\.\d+$/.test(data.podkop_dns)) return false;
        var listen = typeof data.stubby_listen === 'string' ? data.stubby_listen.split(',')[0].trim() : '';
        var stubbyIp = listen.split('@')[0];
        return !!stubbyIp && stubbyIp === data.podkop_dns;
    }

    function buildChainHtml(data, resolvers) {
        var stubbyListen = typeof data.stubby_listen === 'string' && data.stubby_listen
            ? data.stubby_listen : '127.0.0.53@53';
        var podkopDns = data.podkop_dns || 'not set';
        var stubbyDrawn = stubbyBranchDrawn(data);
        _chainResolverCount = resolvers.length;

        var grouped = Object.create(null);
        var orderedNames = [];
        for (var i = 0; i < resolvers.length; i++) {
            var r = resolvers[i];
            var name = r.tls_auth_name || r.address;
            if (!grouped[name]) { grouped[name] = []; orderedNames.push(name); }
            grouped[name].push(r.address + ':' + (r.tls_port || '853'));
        }

        _chainUpstreamNames = stubbyDrawn ? orderedNames : [];

        var html = '';
        html += span('chain-client', 'Client -> dnsmasq (:53)');
        html += span('chain-sep-c1', '              |');
        html += span('chain-sep-c2', '              v');
        html += span('chain-singbox', '         sing-box (FakeIP)');
        html += span('chain-sep-s1', '              |');
        html += span('chain-fakeip', '              +-- domain in list -> FakeIP (instant, no real DNS)');
        html += span('chain-sep-s2', '              |');
        html += span('chain-direct', '              +-- direct / bootstrap -> Podkop DNS: ' + podkopDns);
        if (stubbyDrawn) {
            var stubbyText = '              stubby (' + stubbyListen + ', DoT)';
            // PE7: a stopped-but-configured service is an operationally
            // different picture; the suffix is the only schema change.
            if (data.stubby_running === false) stubbyText += ' \u2014 STOPPED';
            html += span('chain-sep-d1', '                     |');
            html += span('chain-sep-d2', '                     v');
            html += span('chain-stubby', stubbyText);
            html += span('chain-sep-st1', '                     |');
            for (var j = 0; j < orderedNames.length; j++) {
                var n = orderedNames[j];
                var addrs = grouped[n].join('; ');
                var prefix = (j < orderedNames.length - 1) ? '              +-- ' : '              \\-- ';
                html += span('chain-upstream-' + j, prefix + n + ' (' + addrs + ')');
            }
        } else {
            html += span('chain-nostubby', '              (Podkop DNS is not the local Stubby listener; Stubby branch not drawn)');
        }
        html += span('chain-note', '        Configured chain - not live traffic proof');

        return html;
    }

    function loadChain() {
        PT.getJson(PT.urls.chainInfo, function(data, status) {
            if (pageHidden) return;
            var resolvers = chainResolvers(data);
            if (resolvers) {
                document.getElementById('ps-chain-content').innerHTML = buildChainHtml(data, resolvers);
            } else {
                document.getElementById('ps-chain-content').textContent =
                    (status === 0) ? 'Network error' : 'Failed to load chain info';
            }
        });
    }

    loadChain();

    function resetChainColors() {
        var el = document.getElementById('ps-chain-content');
        if (!el) return;
        var spans = el.getElementsByTagName('span');
        for (var i = 0; i < spans.length; i++) {
            spans[i].className = 'ps-chain-line';
        }
    }

    function setChainColor(id, colorClass) {
        var el = document.getElementById(id);
        if (el) el.className = 'ps-chain-line ' + colorClass;
    }

    function setChainColorWithSep(id, sepId, colorClass) {
        setChainColor(id, colorClass);
        if (sepId) setChainColor(sepId, colorClass);
    }

    var _allChainMainIds = ['chain-client','chain-singbox','chain-stubby'];
    var _allChainSepIds = ['chain-sep-c1','chain-sep-c2','chain-sep-s1','chain-sep-s2','chain-sep-d1','chain-sep-d2','chain-sep-st1'];

    function highlightDns(results) {
        for (var i = 0; i < results.length; i++) {
            var r = results[i];
            var colorClass = r.status === 'OK' ? 'ps-chain-ok' : 'ps-chain-fail';
            if (r.source && r.source.indexOf('Via dnsmasq') === 0) {
                setChainColorWithSep('chain-client', 'chain-sep-c1', colorClass);
            } else if (r.source && r.source.indexOf('Via Stubby') === 0) {
                setChainColorWithSep('chain-stubby', 'chain-sep-st1', colorClass);
            } else {
                for (var j = 0; j < _chainUpstreamNames.length; j++) {
                    if (r.source === _chainUpstreamNames[j]) {
                        setChainColor('chain-upstream-' + j, colorClass);
                        break;
                    }
                }
            }
        }
    }

    function highlightProxy(results) {
        if (!results || results.length === 0) return;
        var r = results[0];
        var colorClass = r.status === 'OK' ? 'ps-chain-ok' : 'ps-chain-fail';
        setChainColorWithSep('chain-singbox', 'chain-sep-s1', colorClass);
    }

    function highlightE2e(status) {
        var colorClass = status === 'OK' ? 'ps-chain-ok' : 'ps-chain-fail';
        var allIds = _allChainMainIds.concat(_allChainSepIds);
        for (var i = 0; i < allIds.length; i++) {
            setChainColor(allIds[i], colorClass);
        }
        for (var j = 0; j < _chainUpstreamNames.length; j++) {
            setChainColor('chain-upstream-' + j, colorClass);
        }
    }

    function object(value) { return value !== null && typeof value === 'object' && !Array.isArray(value); }
    function emptyObject(value) { return object(value) && Object.keys(value).length === 0; }
    function text(value) { return typeof value === 'string' && value.length > 0; }
    function nonnegative(value) { return typeof value === 'number' && isFinite(value) && value >= 0; }
    function diagnosticStatus(value) { return value === 'OK' || value === 'FAIL'; }
    function envelope(resp) { return object(resp) && resp.error === undefined && resp.unknown !== true && (resp.success === undefined || resp.success === true); }
    function httpResult(row) {
        return object(row) && nonnegative(row.http_code) && row.http_code <= 599 && row.http_code % 1 === 0 &&
            nonnegative(row.time_ms) && diagnosticStatus(row.status) &&
            (row.status === 'OK') === (row.http_code >= 200 && row.http_code < 400);
    }
    function failure(error, xhr, status) {
        return { status: status || 'ERROR', error: text(error.message) ? error.message : 'Invalid error response', details: error.details,
            data: object(error.data) ? error.data : (error.details ? { details: error.details } : null),
            httpStatus: xhr ? xhr.status : 0 };
    }
    function invalid(resp, xhr, message) {
        return failure({ message: message, data: resp, details: resp && resp.details }, xhr);
    }
    function failureText(outcome) {
        var lines = [outcome.error], original = outcome.data && outcome.data.error;
        if (original && original !== outcome.error) lines.push(formatValue(original));
        if (outcome.details) lines.push(formatValue(outcome.details));
        return lines.join('\n');
    }
    function dnsOutcome(resp, error, xhr) {
        if (error) return failure(error, xhr);
        if (!envelope(resp) || !Array.isArray(resp.results) || !resp.results.length || !resp.results.every(function(row) {
            return object(row) && text(row.source) && text(row.target) && typeof row.ip === 'string' &&
                diagnosticStatus(row.status) && (row.status !== 'OK' || text(row.ip));
        })) return invalid(resp, xhr, 'Invalid DNS response');
        return { status: resp.results.every(function(row) { return row.status === 'OK'; }) ? 'OK' : 'FAIL', data: { rows: resp.results } };
    }
    function proxyOutcome(resp, error, xhr) {
        // Missing mixed inbound/stopped sing-box are diagnostic FAILs, not transport failures.
        if (error) return failure(error, xhr, error.kind === 'application' && object(error.data) && text(error.data.error) ? 'FAIL' : 'ERROR');
        if (!envelope(resp) || !Array.isArray(resp.results) || !resp.results.length || !resp.results.every(function(row) {
            return httpResult(row) && text(row.source);
        })) return invalid(resp, xhr, 'Invalid proxy response');
        var first = resp.results[0];
        // The legacy summary/top-level fields describe the first result; all
        // validated rows still belong to the table and exact run-log payload.
        return { status: first.status,
            data: { http_code: first.http_code, time_ms: first.time_ms, source: first.source, results: resp.results } };
    }
    function e2eOutcome(resp, error, xhr) {
        if (error) return failure(error, xhr);
        if (!envelope(resp) || !httpResult(resp) || !text(resp.external_ip)) return invalid(resp, xhr, 'Invalid end-to-end response');
        return { status: resp.status, data: { external_ip: resp.external_ip, http_code: resp.http_code, time_ms: resp.time_ms } };
    }

    function errorRow(body, message) {
        var row = document.createElement('tr'), cell = document.createElement('td');
        cell.colSpan = 4; cell.style.color = PT.color('error'); cell.style.whiteSpace = 'pre-wrap';
        cell.style.wordBreak = 'break-word';
        cell.textContent = message; row.appendChild(cell); body.appendChild(row);
    }
    function prepareTable(kind) {
        document.getElementById('ps-' + kind + '-table').style.display = 'none';
        document.getElementById('ps-' + kind + '-body').innerHTML = '';
    }
    function renderDns(outcome) {
        var body = document.getElementById('ps-dns-body');
        if (outcome.error) errorRow(body, failureText(outcome));
        else {
            outcome.data.rows.forEach(function(r) {
                var tr = document.createElement('tr');
                tr.innerHTML = '<td>' + PT.escapeHtml(r.source) + '</td><td>' + PT.escapeHtml(r.target) + '</td><td>' +
                    PT.escapeHtml(r.ip || '\u2014') + '</td><td>' + statusCell(r.status) + '</td>';
                body.appendChild(tr);
            });
            highlightDns(outcome.data.rows);
        }
        document.getElementById('ps-dns-table').style.display = '';
    }
    function renderProxy(outcome) {
        var body = document.getElementById('ps-proxy-body');
        if (outcome.error) {
            var errorDiv = document.getElementById('ps-proxy-error');
            errorDiv.textContent = failureText(outcome); errorDiv.style.whiteSpace = 'pre-wrap'; errorDiv.style.wordBreak = 'break-word'; errorDiv.style.display = '';
            highlightProxy([{ status: 'FAIL' }]);
        } else {
            outcome.data.results.forEach(function(r) {
                var tr = document.createElement('tr');
                tr.innerHTML = '<td>' + PT.escapeHtml(r.source) + '</td><td>' + (r.http_code || '\u2014') +
                    '</td><td>' + (r.time_ms || '\u2014') + ' ms</td><td>' + statusCell(r.status) + '</td>';
                body.appendChild(tr);
            });
            document.getElementById('ps-proxy-table').style.display = '';
            highlightProxy(outcome.data.results);
        }
    }
    function resetE2e() {
        document.getElementById('ps-e2e-result').style.display = 'none';
        ['ip','http','time','status'].forEach(function(field) { document.getElementById('ps-e2e-' + field).textContent = '\u2014'; });
    }
    function renderE2e(outcome) {
        resetE2e();
        document.getElementById('ps-e2e-ip').textContent = outcome.error ? failureText(outcome) : outcome.data.external_ip;
        document.getElementById('ps-e2e-ip').style.whiteSpace = outcome.error ? 'pre-wrap' : 'normal';
        if (!outcome.error) {
            document.getElementById('ps-e2e-http').textContent = outcome.data.http_code || '\u2014';
            document.getElementById('ps-e2e-time').textContent = outcome.data.time_ms ? outcome.data.time_ms + ' ms' : '\u2014';
        }
        document.getElementById('ps-e2e-status').innerHTML = statusCell(outcome.status);
        document.getElementById('ps-e2e-result').style.display = '';
        highlightE2e(outcome.status);
    }

    function currentRun(run) { return !pageHidden && activeRun === run && run.sequence === runSequence; }
    function beginOperation(run, name, kind, render, onDone) {
        var finished = false, timers = [], images = [], t0 = Date.now();
        var loading = document.getElementById('ps-' + kind + '-loading');
        function current() { return !finished && currentRun(run); }
        function cleanup() {
            timers.forEach(function(timer) { clearTimeout(timer); });
            images.forEach(function(image) { image.onload = image.onerror = null; image.src = ''; });
            timers = []; images = [];
            loading.style.display = 'none';
        }
        run.cancelStep = function() { finished = true; cleanup(); };
        loading.style.display = 'block';
        return {
            current: current,
            later: function(fn, delay) { var timer = setTimeout(function() { if (current()) fn(); }, delay); timers.push(timer); },
            image: function(image) { images.push(image); },
            finish: function(outcome) {
                if (!current()) return;
                finished = true; cleanup(); run.cancelStep = null;
                render(outcome);
                appendRunLog(name, outcome.status, outcome.data, outcome.error, Date.now() - t0, outcome.httpStatus);
                onDone();
            }
        };
    }
    function localRequest(run, onDone, name, kind, url, timeout, map, render) {
        var op = beginOperation(run, name, kind, render, onDone);
        op.later(function() { op.finish(failure({ message: 'Request timed out' }, null)); }, timeout);
        PT.postJson(url, '', function(resp, error, xhr) {
            if (op.current()) op.finish(map(resp, error, xhr));
        }, timeout);
    }
    function dnsTimeout(count) {
        if (!nonnegative(count) || count % 1 !== 0) count = DNS_UNKNOWN_RESOLVERS;
        var lookups = Math.max(6, count) + 2;
        // The worker budgets four seconds per dig. Leave time for admission and delivery.
        return Math.min(MAX_DNS_TIMER_DELAY, lookups * 5000 + 10000);
    }
    function runDnsTest(run, onDone) {
        prepareTable('dns');
        // Each configured upstream, then Stubby and dnsmasq, is queried serially.
        var timeout = dnsTimeout(_chainResolverCount);
        localRequest(run, onDone, 'DNS Resolution Test', 'dns', PT.urls.diagDns, timeout, dnsOutcome, renderDns);
    }
    function runProxyTest(run, onDone) {
        prepareTable('proxy');
        document.getElementById('ps-proxy-error').style.display = 'none';
        document.getElementById('ps-proxy-error').textContent = '';
        // One curl -m 10, with 5s for local config/process IO and HTTP delivery.
        localRequest(run, onDone, 'Proxy Connectivity Test', 'proxy', PT.urls.diagProxy, 15000, proxyOutcome, renderProxy);
    }
    function runE2eTest(run, onDone) {
        resetE2e();
        // Two sequential curl -m 10 commands, with 5s for IO/delivery.
        localRequest(run, onDone, 'End-to-End Test', 'e2e', PT.urls.diagE2e, 25000, e2eOutcome, renderE2e);
    }

    function observationList(value) { return Array.isArray(value) ? value : (emptyObject(value) ? [] : null); }
    function observedIp(ip) {
        if (!text(ip) || ip.length > 45) return false;
        if (/^\d+\.\d+\.\d+\.\d+$/.test(ip)) return ip.split('.').every(function(part) { return Number(part) <= 255; });
        if (!/^[0-9a-fA-F:]+$/.test(ip) || ip.indexOf(':') === -1 || ip.indexOf(':::') !== -1) return false;
        var groups = ip.split(':').filter(function(part) { return part.length; }), compressed = ip.split('::').length - 1;
        return groups.every(function(part) { return part.length <= 4; }) &&
            (compressed === 1 ? groups.length < 8 : compressed === 0 && groups.length === 8 && ip.charAt(0) !== ':' && ip.charAt(ip.length - 1) !== ':');
    }
    function observationRows(rows) {
        return rows && rows.length <= 128 && rows.every(function(row) {
            return object(row) && observedIp(row.ip) && ['asn','country'].every(function(key) {
                return row[key] === undefined || typeof row[key] === 'string' && row[key].length <= 200;
            });
        });
    }
    function observationEnvelope(resp) { return envelope(resp) && resp.success === true && resp.provider === 'bash.ws' && resp.scope === 'current_browser'; }
    function observationStart(resp) {
        return observationEnvelope(resp) && typeof resp.id === 'string' && /^[a-zA-Z0-9][a-zA-Z0-9-]{0,62}$/.test(resp.id) &&
            resp.id.charAt(resp.id.length - 1) !== '-' && Array.isArray(resp.hosts) && resp.hosts.length === 6 &&
            resp.hosts.every(function(host, i) { return host === (i + 1) + '.' + resp.id + '.bash.ws'; });
    }
    function observationResult(resp, id) {
        return observationEnvelope(resp) && resp.id === id && resp.control_request_scope === 'router' &&
            observationRows(observationList(resp.resolvers)) && observationRows(observationList(resp.control_request_ips)) &&
            typeof resp.complete === 'boolean' && resp.complete === (observationList(resp.resolvers).length > 0) && typeof resp.conclusion === 'string';
    }
    function runLeakTest(run, onDone) {
        var probeDone = 0;
        var noObservations = 'No resolver observations yet; no conclusion about DNS leaks is possible';
        document.getElementById('ps-leak-result').style.display = 'none';
        var op = beginOperation(run, 'External DNS Observation (browser)', 'leak', function(outcome) {
            var resp = outcome.observation, resolvers = resp ? observationList(resp.resolvers) : [], control = resp ? observationList(resp.control_request_ips) : [];
            document.getElementById('ps-leak-upstream').textContent = resolvers.map(function(row) { return row.ip + (row.asn ? ' / ' + row.asn : '') + (row.country ? ' / ' + row.country : ''); }).join('\n') || 'No observations';
            document.getElementById('ps-leak-dnsmasq').textContent = control.map(function(row) { return row.ip; }).join(', ') || '\u2014';
            document.getElementById('ps-leak-detail').textContent = outcome.error ? failureText(outcome) : 'Resolver observations collected; compare with your intended DNS/routing policy';
            var label = document.getElementById('ps-leak-status');
            label.textContent = outcome.status === 'OK' ? 'OBSERVATIONS COLLECTED' : 'INCONCLUSIVE';
            label.style.color = PT.color(outcome.status === 'OK' ? 'info' : 'warning');
            document.getElementById('ps-leak-result').style.display = '';
        }, onDone);
        function finish(outcome) {
            if (!op.current()) return;
            var data = Object.create(null), original = outcome.data || { provider: 'bash.ws', scope: 'current_browser' };
            Object.keys(original).forEach(function(key) { data[key] = original[key]; });
            data.probes_completed = probeDone; outcome.data = data;
            op.finish(outcome);
        }
        function collect(id, attempt) {
            if (!op.current()) return;
            PT.postJson(PT.urls.dnsObservationResults, 'id=' + encodeURIComponent(id), function(resp, error, xhr) {
                if (!op.current()) return;
                if (error) { finish(failure(error, xhr)); return; }
                if (!observationResult(resp, id)) { finish(invalid(resp, xhr, 'Invalid DNS observation response')); return; }
                if (!resp.complete && attempt < 3) { op.later(function() { collect(id, attempt + 1); }, 1500); return; }
                finish({ status: resp.complete ? 'OK' : 'ERROR', data: resp, observation: resp,
                    error: resp.complete ? '' : noObservations, httpStatus: xhr.status });
            }, 15000);
        }
        // Provider curl --max-time 10 + 5s delivery for each request. Total budget:
        // start 15s + probes 6s + settle 1s + 3 * 15s + 2 * 1.5s = 70s, +5s slack.
        op.later(function() { finish(failure({ message: 'DNS observation collection timed out' }, null)); }, 75000);
        PT.postJson(PT.urls.dnsObservationStart, '', function(resp, error, xhr) {
            if (!op.current()) return;
            if (error) { finish(failure(error, xhr)); return; }
            if (!observationStart(resp)) { finish(invalid(resp, xhr, 'Invalid DNS observation start response')); return; }
            var collected = false;
            function afterProbes() {
                if (!op.current() || collected) return;
                collected = true;
                op.later(function() { collect(resp.id, 1); }, 1000);
            }
            resp.hosts.forEach(function(host) {
                var image = new Image(), settled = false;
                op.image(image);
                image.onload = image.onerror = function() {
                    if (settled || !op.current()) return;
                    settled = true; image.onload = image.onerror = null;
                    probeDone++;
                    if (probeDone === 6) afterProbes();
                };
                image.src = 'https://' + host + '/';
            });
            op.later(afterProbes, 6000);
        }, 15000);
    }

    // === Repeated DNS Checks (plan v2: rounds on dig, one accumulating Run Log entry) ===
    var probeCtx = null, probeActive = false, probeStopHandler = null;
    var PROBE_SERIES_BUDGET_MS = 300000;
    var PROBE_ROUND_HTTP_MS = 15000;
    var PROBE_DATA_BUDGET = 65536;
    var PROBE_ROUND_RESERVE = 2048;

    function probeByteLength(s) {
        if (typeof TextEncoder !== 'undefined') return new TextEncoder().encode(s).length;
        return s.length;
    }

    function loadProbeContext() {
        PT.getJson(PT.urls.diagDnsContext, function(data, status) {
            var errEl = document.getElementById('ps-probe-error');
            if (!object(data) || data.error) {
                PT.setErr(errEl, 'DNS context unavailable: ' + (object(data) && data.error ? data.error : 'HTTP error: ' + status),
                    object(data) && data.details);
                document.getElementById('ps-probe-run').disabled = true;
                return;
            }
            probeCtx = data;
            var limits = data.limits || {};
            var sel = document.getElementById('ps-probe-target');
            sel.innerHTML = '';
            (Array.isArray(data.targets) ? data.targets : []).forEach(function(t) {
                var o = document.createElement('option');
                o.value = t; o.textContent = t;
                sel.appendChild(o);
            });
            var m = document.createElement('option');
            m.value = ''; m.textContent = 'Manual entry\u2026';
            sel.appendChild(m);
            sel.addEventListener('change', function() {
                document.getElementById('ps-probe-manual').style.display = sel.value === '' ? '' : 'none';
            });
            var rs = document.getElementById('ps-probe-rounds');
            rs.innerHTML = '';
            for (var i = limits.min_rounds || 1; i <= (limits.max_rounds || 20); i++) {
                var o1 = document.createElement('option');
                o1.value = i; o1.textContent = i;
                if (i === (limits.default_rounds || 10)) o1.selected = true;
                rs.appendChild(o1);
            }
            var iv = document.getElementById('ps-probe-interval');
            iv.innerHTML = '';
            for (var j = limits.min_interval || 1; j <= (limits.max_interval || 5); j++) {
                var o2 = document.createElement('option');
                o2.value = j; o2.textContent = j + ' s';
                if (j === (limits.default_interval || 1)) o2.selected = true;
                iv.appendChild(o2);
            }
            document.getElementById('ps-probe-form').style.display = '';
            document.getElementById('ps-probe-manual').style.display = sel.value === '' ? '' : 'none';
            if (Array.isArray(data.notes) && data.notes.length) {
                errEl.textContent = data.notes.join(' ');
                errEl.style.color = PT.color('warning');
                errEl.style.display = '';
            }
        });
    }

    function appendProbeRow(roundNo, probe) {
        document.getElementById('ps-probe-table').style.display = '';
        var tr = document.createElement('tr');
        var answers = probe.dns && Array.isArray(probe.dns.answers) ? probe.dns.answers : [];
        var ip = answers.length ? answers.map(function(a) { return a.ip; }).join(', ') : '\u2014';
        var ttl = answers.length ? answers[0].ttl : '\u2014';
        var ms = probe.dns && typeof probe.dns.query_time_ms === 'number' ? probe.dns.query_time_ms : '\u2014';
        var stColor = probe.status === 'ok' ? PT.color('success')
            : (probe.status === 'timeout' || probe.status === 'unknown' || probe.status === 'error' || probe.status === 'unparsed')
                ? PT.color('error') : PT.color('warning');
        tr.innerHTML = '<td>' + roundNo + '</td>' +
            '<td style="max-width:220px;overflow:hidden;text-overflow:ellipsis;">' + PT.escapeHtml(probe.path_name || probe.server || '') + '</td>' +
            '<td style="color:' + stColor + ';font-weight:600">' + PT.escapeHtml(probe.status) + '</td>' +
            '<td>' + PT.escapeHtml(String(ip)) + '</td><td>' + PT.escapeHtml(String(ttl)) + '</td><td>' + PT.escapeHtml(String(ms)) + '</td>';
        document.getElementById('ps-probe-body').appendChild(tr);
    }

    function renderProbeSummary(entry, completion) {
        var el = document.getElementById('ps-probe-summary');
        var lines = [];
        Object.keys(entry.data.summary).forEach(function(name) {
            var c = entry.data.summary[name];
            var avg = c.ok_times_ms.length
                ? Math.round(c.ok_times_ms.reduce(function(a, b) { return a + b; }, 0) / c.ok_times_ms.length) : null;
            lines.push(PT.escapeHtml(name) + ': ' + c.ok + ' ok \u00b7 '
                + (c.dns_fail + c.no_record) + ' dns-fail \u00b7 '
                + (c.timeout + c.unknown + c.error + c.unparsed) + ' timeout/unknown'
                + (avg !== null ? ' \u00b7 avg ' + avg + ' ms (successful only)' : ''));
        });
        var compMap = { completed: 'Completed', stopped: 'Stopped by user', deadline: 'Overall deadline reached',
            data_limit: 'Data budget reached', context_changed: 'DNS context changed' };
        lines.push('<strong style="color:var(--ps-warning)">' + (compMap[completion] || completion)
            + '</strong> \u2014 the result reflects only the accepted rounds; it is not a general DNS stability verdict');
        el.innerHTML = lines.join('<br>');
        el.style.display = '';
    }

    function startProbeSeries() {
        if (pageHidden || activeRun || probeActive) return;
        if (!probeCtx || probeCtx.error) return;
        var sel = document.getElementById('ps-probe-target');
        var manual = document.getElementById('ps-probe-manual').value.trim().toLowerCase();
        var domain = sel.value === '' ? manual : sel.value;
        if (!domain || !/^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$/.test(domain) || domain.length > 253) {
            PT.setErr(document.getElementById('ps-probe-error'), 'Enter a valid domain name');
            return;
        }
        var rounds = parseInt(document.getElementById('ps-probe-rounds').value, 10) || 10;
        var interval = parseInt(document.getElementById('ps-probe-interval').value, 10) || 1;
        var paths = probeCtx.paths || [];
        if (!paths.length) return;
        probeActive = true;
        setDiagnosticsBusy(true);
        document.getElementById('ps-probe-stop').style.display = '';
        document.getElementById('ps-probe-error').style.display = 'none';
        resetRunLog();
        document.getElementById('ps-probe-body').innerHTML = '';
        document.getElementById('ps-probe-table').style.display = 'none';
        document.getElementById('ps-probe-summary').style.display = 'none';

        var d = new Date();
        var entry = {
            ts: pad2(d.getHours()) + ':' + pad2(d.getMinutes()) + ':' + pad2(d.getSeconds()),
            test: 'Repeated DNS Checks',
            status: 'FAIL',
            error: '',
            took_ms: 0,
            data: {
                completion: 'running',
                params: { domain: domain, rounds: rounds, interval_s: interval, qtype: probeCtx.qtype },
                context_id: probeCtx.context_id,
                paths: paths.map(function(p) { return p.name + ' (' + p.host + ':' + p.port + ')'; }),
                rounds: [],
                summary: {}
            }
        };
        runLog.push(entry);
        persistRunLog();
        renderRunLog();

        var run = {
            domain: domain, rounds: rounds, interval: interval,
            contextId: probeCtx.context_id,
            started: Date.now(), deadline: Date.now() + PROBE_SERIES_BUDGET_MS,
            entry: entry, round: 0, validRounds: 0, finished: false
        };

        function current() { return probeActive && !run.finished; }

        function finalize(completion) {
            if (run.finished) return;
            run.finished = true;
            if (run.intervalTimer) { clearTimeout(run.intervalTimer); run.intervalTimer = null; }
            entry.data.completion = completion;
            entry.took_ms = Date.now() - run.started;
            var summary = {}, bad = 0;
            entry.data.rounds.forEach(function(rd) {
                (rd.results || []).forEach(function(p) {
                    var key = p.path_name;
                    if (!summary[key]) summary[key] = { ok: 0, dns_fail: 0, no_record: 0, timeout: 0, unknown: 0, error: 0, unparsed: 0, ok_times_ms: [] };
                    var c = summary[key];
                    if (c[p.status] !== undefined) c[p.status]++;
                    if (p.status === 'ok' && p.dns && typeof p.dns.query_time_ms === 'number') c.ok_times_ms.push(p.dns.query_time_ms);
                    if (p.status !== 'ok') bad++;
                });
            });
            entry.data.summary = summary;
            if (run.validRounds === 0 && completion !== 'context_changed') entry.status = 'ERROR';
            else if (completion !== 'completed' || run.validRounds !== rounds || bad > 0) entry.status = 'FAIL';
            else entry.status = 'OK';
            if (completion === 'context_changed') entry.error = 'DNS context changed; series stopped';
            if (run.validRounds === 0 && completion !== 'context_changed') entry.error = entry.error || 'No round completed successfully';
            persistRunLog();
            renderRunLog();
            renderProbeSummary(entry, completion);
            probeActive = false;
            probeStopHandler = null;
            setDiagnosticsBusy(false);
            document.getElementById('ps-probe-stop').style.display = 'none';
            document.getElementById('ps-probe-loading').style.display = 'none';
        }

        function afterRound() {
            if (!current()) return;
            if (run.round >= run.rounds) { finalize('completed'); return; }
            document.getElementById('ps-probe-loading').style.display = 'none';
            run.intervalTimer = setTimeout(function() { if (current()) nextRound(); }, run.interval * 1000);
        }

        function nextRound() {
            if (!current()) return;
            var remaining = run.deadline - Date.now();
            if (remaining < 2000) { finalize('deadline'); return; }
            if (probeByteLength(JSON.stringify(runLog)) + PROBE_ROUND_RESERVE > PROBE_DATA_BUDGET) {
                finalize('data_limit');
                return;
            }
            run.round++;
            if (run.round > run.rounds) { finalize('completed'); return; }
            var loading = document.getElementById('ps-probe-loading');
            loading.textContent = 'Running round ' + run.round + ' of ' + run.rounds + '\u2026';
            loading.style.display = '';
            var order = (paths.length === 1 || run.round % 2 === 1) ? 'AB' : 'BA';
            var params = 'domain=' + encodeURIComponent(run.domain)
                + '&round=' + run.round + '&order=' + order
                + '&context_id=' + encodeURIComponent(run.contextId);
            var timeout = Math.min(PROBE_ROUND_HTTP_MS, Math.max(3000, remaining));
            PT.postJson(PT.urls.diagDnsRound, params, function(resp, error, xhr) {
                if (!current()) return;
                if (error) {
                    var appData = error.kind === 'application' && object(error.data) ? error.data : null;
                    if (appData && appData.error_code === 'context_changed') {
                        run.entry.error = appData.error || 'DNS context changed';
                        persistRunLog(); renderRunLog();
                        finalize('context_changed');
                        return;
                    }
                    run.entry.data.rounds.push({ round: run.round,
                        transport_error: error.message || 'Request failed',
                        application_error: appData ? (appData.error || appData.error_code) : undefined,
                        http_status: xhr ? xhr.status : 0 });
                    persistRunLog(); renderRunLog();
                    afterRound();
                    return;
                }
                if (!object(resp) || resp.context_id !== run.contextId || resp.round !== run.round ||
                    resp.actual_order !== order || !Array.isArray(resp.results) || resp.results.length !== paths.length ||
                    resp.results.some(function(p, i) {
                        return !object(p) || p.order_position !== i + 1 || p.path_name !== paths[order === 'AB' ? i : 1-i].name ||
                            !['ok','dns_fail','no_record','timeout','error','unknown','unparsed'].includes(p.status) ||
                            !object(p.execution) || typeof p.execution.known !== 'boolean' ||
                            p.status === 'ok' && (!p.execution.known || p.execution.exit_code !== 0 ||
                                p.dns?.rcode !== 'NOERROR' || !Array.isArray(p.dns.answers) || !p.dns.answers.length ||
                                !p.dns.answers.every(a => object(a) && observedIp(a.ip) && nonnegative(a.ttl)));
                    })) {
                    run.entry.data.rounds.push({ round: run.round, transport_error: 'Invalid round response' });
                    persistRunLog(); renderRunLog();
                    afterRound();
                    return;
                }
                run.validRounds++;
                run.entry.data.rounds.push(resp);
                (resp.results || []).forEach(function(p) { appendProbeRow(run.round, p); });
                persistRunLog(); renderRunLog();
                afterRound();
            }, timeout);
        }

        probeStopHandler = function() { if (current()) finalize('stopped'); };
        nextRound();
    }

    function setDiagnosticsBusy(busy) {
        ['ps-dns-run','ps-proxy-run','ps-leak-run','ps-e2e-run','ps-run-all','ps-probe-run'].forEach(function(id) { document.getElementById(id).disabled = busy; });
    }
    function startDiagnostics(runners, all) {
        if (pageHidden || activeRun || probeActive) return;
        var run = { sequence: ++runSequence, nextTimer: null, cancelStep: null }, index = 0;
        activeRun = run;
        setDiagnosticsBusy(true);
        resetRunLog();
        if (runners.indexOf(runE2eTest) !== -1) resetE2e();
        if (all) { resetChainColors(); document.getElementById('ps-run-all').textContent = 'Running...'; }
        function next() {
            if (!currentRun(run) || run.cancelStep) return;
            run.nextTimer = null;
            runners[index++](run, function() {
                if (!currentRun(run)) return;
                if (index < runners.length) { run.nextTimer = setTimeout(next, 500); return; }
                activeRun = null;
                setDiagnosticsBusy(false);
                document.getElementById('ps-run-all').textContent = 'Run All Diagnostics';
            });
        }
        next();
    }
    [['ps-dns-run',runDnsTest],['ps-proxy-run',runProxyTest],['ps-e2e-run',runE2eTest],['ps-leak-run',runLeakTest]].forEach(function(item) {
        document.getElementById(item[0]).addEventListener('click', function() { startDiagnostics([item[1]], false); });
    });
    document.getElementById('ps-run-all').addEventListener('click', function() { startDiagnostics([runProxyTest, runDnsTest, runE2eTest], true); });
    window.addEventListener('pagehide', function() {
        pageHidden = true; runSequence++;
        if (activeRun) {
            clearTimeout(activeRun.nextTimer);
            if (activeRun.cancelStep) activeRun.cancelStep();
            activeRun = null;
        }
        if (probeStopHandler) probeStopHandler();
        setDiagnosticsBusy(false);
        document.getElementById('ps-run-all').textContent = 'Run All Diagnostics';
    });
    window.addEventListener('pageshow', function() { pageHidden = false; });

    document.getElementById('ps-probe-run').addEventListener('click', startProbeSeries);
    document.getElementById('ps-probe-stop').addEventListener('click', function() { if (probeStopHandler) probeStopHandler(); });
    loadProbeContext();
    loadRunLog();
})();
}

return baseclass.extend({ actions, markup, mount });

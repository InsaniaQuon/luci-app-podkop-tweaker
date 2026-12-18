'use strict';
'require baseclass';

const actions = {
    "appVersion": "app_version",
    "state": "subscription_state",
    "fetch": "subscription_fetch",
    "attach": "subscription_attach",
    "detach": "subscription_detach",
    "pause": "subscription_pause",
    "service_status": "service_status",
    "settings_read": "settings_read",
    "settings_save": "settings_save",
    "auto_status": "auto_update_status",
    "update_all": "update_all_subs",
    "read_log": "read_update_log"
};

function markup(info, html) {
    return `
<div class="cbi-map" id="cbi-podkop-tweaker">
    <h2 name="content">Podkop Tweaker</h2>

<div data-pt-header></div>

    <div class="ps-split-layout">
        <div class="ps-split-left">
            <div class="cbi-section">
                <div class="ps-sysinfo-header">
                    <h3>Subscriptions</h3>
                    <div class="ps-header-btns">
                        <button class="btn cbi-button" id="ps-subs-refresh">Refresh Sections</button>
                        <button class="btn cbi-button cbi-button-apply" id="ps-subs-update-all">Update All Subs</button>
                        <span class="ps-global-status" id="ps-global-status"></span>
                    </div>
                </div>

                <div class="ps-sysinfo-loading" id="ps-subs-loading">Loading proxy sections...</div>

                <div id="ps-subs-content" style="display:none;"></div>

                <div class="ps-sysinfo-error" id="ps-subs-error" style="display:none;"></div>

                <div id="ps-options-container" style="display:none;"></div>
                <div class="ps-auto-status" id="ps-auto-status" aria-live="polite">Loading auto-update status...</div>

                <div class="ps-warning-box">
                    <strong>Info:</strong> Use Attach subscription or Change to choose a proxy. Change also shows the full URL. Update requires a unique match in the feed. Pause stops manual, scheduled and WAN updates for this connection until you click Resume. Other connections using the same feed stay active. Detach keeps the current proxy link. Only a link change triggers a Podkop backup and restart.
                </div>
            </div>
        </div>

        <div class="ps-split-right">
            <div class="cbi-section">
                <div class="ps-sysinfo-header">
                    <h3>Update Log</h3>
                    <button class="btn cbi-button" id="ps-full-log-btn" style="display:none;">Full Log</button>
                </div>
                <div class="ps-log-settings" id="ps-log-settings">
                    <label class="ps-log-settings-label">Display last
                        <select id="ps-log-display-count" class="ps-log-settings-select">
                            <option value="5">5</option>
                            <option value="10" selected>10</option>
                            <option value="15">15</option>
                            <option value="20">20</option>
                            <option value="25">25</option>
                        </select>
                        entries
                    </label>
                    <button class="btn cbi-button cbi-button-apply" id="ps-log-settings-save">Save</button>
                    <span class="ps-log-settings-status" id="ps-log-settings-status"></span>
                </div>
                <div class="ps-log-settings-note">
                    <strong>Note:</strong> The entry count changes the view immediately. Save remembers it without changing the schedule. Full Log appears when more entries are available.
                </div>
                <div class="ps-sysinfo-error" id="ps-log-error" role="status" style="display:none;"></div>
                <div class="ps-log-viewer-wrap" id="ps-log-wrap">
                    <div style="padding:10px;font-size:13px;color:var(--ps-text-dim)">Loading log...</div>
                </div>
            </div>
        </div>
    </div>
</div>

<div class="ps-modal" id="ps-sub-modal" style="display:none;">
    <div class="ps-modal-content ps-modal-wide">
        <h3 id="ps-sub-modal-title">Attach Subscription</h3>
        <div class="ps-sub-url-row">
            <input type="text" id="ps-sub-url" class="ps-sub-url-input" placeholder="Subscription URL..." autocomplete="off" spellcheck="false" />
            <button class="btn cbi-button cbi-button-apply" id="ps-sub-fetch-btn">Fetch</button>
        </div>
        <div class="ps-sub-fetch-status" id="ps-sub-fetch-status"></div>
        <div id="ps-sub-proxies" style="display:none;">
            <p class="ps-sub-proxies-hint">Select a proxy from the subscription:</p>
            <div class="ps-sub-proxy-list" id="ps-sub-proxy-list"></div>
        </div>
        <div class="ps-modal-footer">
            <button class="btn cbi-button" id="ps-sub-cancel">Cancel</button>
        </div>
    </div>
</div>

<div class="ps-modal" id="ps-full-log-modal" style="display:none;">
    <div class="ps-modal-content ps-modal-wide">
        <h3>Full Update Log</h3>
        <div class="ps-sysinfo-error" id="ps-full-log-error" role="status" style="display:none;"></div>
        <div class="ps-log-viewer-full" id="ps-full-log-body"></div>
        <div class="ps-modal-footer">
            <button class="btn cbi-button" id="ps-full-log-close">Close</button>
        </div>
    </div>
</div>`;
}

function mount(PT) {
(function() {
    PT.checkStale();

    var loadingEl = document.getElementById('ps-subs-loading');
    var contentEl = document.getElementById('ps-subs-content');
    var errorEl = document.getElementById('ps-subs-error');
    var refreshBtn = document.getElementById('ps-subs-refresh');
    var updateAllBtn = document.getElementById('ps-subs-update-all');
    var optionsContainer = document.getElementById('ps-options-container');
    var globalStatus = document.getElementById('ps-global-status');

    var subModal = document.getElementById('ps-sub-modal');
    var subUrlInput = document.getElementById('ps-sub-url');
    var subFetchBtn = document.getElementById('ps-sub-fetch-btn');
    var subFetchStatus = document.getElementById('ps-sub-fetch-status');
    var subProxiesEl = document.getElementById('ps-sub-proxies');
    var subProxyList = document.getElementById('ps-sub-proxy-list');
    var subCancelBtn = document.getElementById('ps-sub-cancel');
    var subModalTitle = document.getElementById('ps-sub-modal-title');

    var currentSection = null;
    var currentIndex = -1;
    var modalOwner = '', fetchedUrl = '';
    var fetchedProxies = [];
    // Only presentation expires on hide; sent mutations and slot watchers keep
    // their own operation gates until completion or an explicit unknown result.
    var modalGeneration = 0;
    var slotTargets = [];
    var busySlots = {};
    var slotNotices = {};
    var allPending = false;
    var optionsLoaded = false, optionsGeneration = 0, stateGeneration = 0;
    var logCount = document.getElementById('ps-log-display-count'), countEdited = false;
    var lastGlobalOutcome = null;

    function showNotice(el, text, role, details) {
        if (!el) return;
        if (details && (role === 'error' || role === 'warning')) {
            PT.setErr(el, text, text + '\n\n' + details);
            // setErr owns error styling; only this notice's summary follows
            // its warning role, without changing the shared error component.
            var summary = el.querySelector('summary');
            if (summary) summary.style.color = PT.color(role);
        } else el.textContent = text;
        el.style.whiteSpace = 'normal';
        el.style.color = PT.color(role);
    }

    // postJson intentionally routes application failures to error. Retain the
    // typed body as well: counters/applied/outcomes are still authoritative.
    function mutationPayload(resp, error) {
        var data = resp || error && error.data;
        return data && typeof data === 'object' && !Array.isArray(data) ? data : null;
    }

    function hasField(record, key) {
        return Object.prototype.hasOwnProperty.call(record, key);
    }

    function validJournalResult(journal) {
        return objectRecord(journal) && typeof journal.recorded === 'boolean' && typeof journal.finalized === 'boolean' &&
            (!hasField(journal, 'unknown') || typeof journal.unknown === 'boolean') &&
            (!hasField(journal, 'error') || typeof journal.error === 'string') &&
            (!hasField(journal, 'details') || typeof journal.details === 'string') &&
            !(journal.finalized === true && journal.recorded === false);
    }

    function mutationMetadataIssue(data) {
        if (!data) return '';
        // Missing additive fields belong to the legacy contract. Present fields
        // must retain their actual types; null and string booleans are not facts.
        if (hasField(data, 'outcome') && (typeof data.outcome !== 'string' || ['pending', 'ok', 'partial', 'failed'].indexOf(data.outcome) === -1)) return 'Invalid result metadata: outcome.';
        if (hasField(data, 'unknown') && typeof data.unknown !== 'boolean') return 'Invalid result metadata: unknown.';
        if (hasField(data, 'service') && (typeof data.service !== 'string' || ['pending', 'requested', 'failed', 'unknown', 'not_required'].indexOf(data.service) === -1)) return 'Invalid result metadata: service.';
        if (hasField(data, 'operation_id') && (typeof data.operation_id !== 'string' || data.operation_id.length !== 32 || !/^[a-f0-9]{32}$/.test(data.operation_id))) return 'Invalid result metadata: operation_id.';
        if (hasField(data, 'journal') && !validJournalResult(data.journal)) return 'Invalid result metadata: journal.';
        // A pending outcome is a valid observation, never a terminal mutation ACK.
        return data.outcome === 'pending' ? 'Completion pending/not recorded.' : '';
    }

    function mutationUncertain(data, error, xhr) {
        if (data && (mutationMetadataIssue(data) || data.unknown === true || data.error === 'Internal error')) return true;
        if (error && error.kind === 'http' && xhr && xhr.status >= 500 &&
            (!data || typeof data.success !== 'boolean' && typeof data.applied !== 'boolean')) return true;
        if (error && error.kind === 'http' && xhr && xhr.status >= 400 && xhr.status < 500) return false;
        return !data || (typeof data.success !== 'boolean' && typeof data.error !== 'string');
    }

    function mutationDetails(data, error, verification) {
        var lines = [];
        if (data && typeof data.error === 'string') lines.push(data.error);
        else if (error && error.message) lines.push(error.message);
        if (data && typeof data.details === 'string') lines.push(data.details);
        else if (error && error.details) lines.push(String(error.details));
        var issue = mutationMetadataIssue(data);
        if (issue) lines.push(issue);
        // Construct complete technical facts only for a problem notice. Keep
        // the received body intact, including applied and prior-instance facts.
        if (data) lines.push('Response:\n' + JSON.stringify(data, null, 2));
        if (verification) lines.push('Restart verification:\n' + JSON.stringify(verification, null, 2));
        return lines.join('\n\n');
    }

    function journalNotice(data) {
        if (!data || data.journal === undefined) return '';
        var j = data.journal;
        if (!validJournalResult(j)) return ' Journal result unknown: invalid journal metadata.';
        if (j.unknown === true) return ' Journal result unknown; the displayed log may be incomplete.';
        if (j.recorded === false) return ' Journal recording failed; the operation may be missing from the log.';
        if (j.finalized === false) return ' Journal finalization failed; a pending record may remain.';
        if (j.error !== undefined) return ' Journal reported an error; inspect the complete diagnostics.';
        return '';
    }

    function journalFailure(data) {
        var j = data.journal;
        return validJournalResult(j) && j.unknown !== true && (j.recorded === false || j.finalized === false || hasField(j, 'error'));
    }

    function restartRequested(data) {
        if (data.service !== undefined) return data.service === 'requested';
        return data.restarting === true || data.restarted === true;
    }

    function restartEvidence(data) {
        return data.restart && typeof data.restart === 'object' && !Array.isArray(data.restart) ? data.restart : data;
    }

    function serviceFailure(data) {
        if (data.service === 'failed') return true;
        var restart = data.restart;
        return data.service !== 'unknown' && objectRecord(restart) && restart.unknown !== true &&
            (restart.success === false || restart.error !== undefined);
    }

    function operationFailure(data) {
        return serviceFailure(data) || journalFailure(data) || data.outcome === 'failed';
    }

    function mutationProblemRole(data, unknown) {
        if (data && mutationMetadataIssue(data)) return 'warning';
        return unknown && !(data && (serviceFailure(data) || journalFailure(data))) ? 'warning' : 'error';
    }

    function operationPartial(data) {
        return data.partial === true || data.outcome === 'partial' || data.skipped > 0;
    }

    function serviceUnverified(data) {
        return data.service !== undefined && data.service !== 'not_required' && data.service !== 'requested' ||
            data.restart !== undefined && (!objectRecord(data.restart) || data.restart.unknown === true || data.restart.command_result_known === false);
    }

    function serviceMessage(data, result) {
        if (data.service === undefined) return processMessage(result);
        if (serviceUnverified(data) && (data.service === 'requested' || data.service === 'not_required')) return 'Service restart result unknown.';
        var labels = {
            pending: 'Restart completion not recorded.',
            requested: processMessage(result),
            failed: 'Service restart failed.',
            unknown: 'Service restart result unknown.',
            not_required: ''
        };
        return Object.prototype.hasOwnProperty.call(labels, data.service) ? labels[data.service] : 'Service metadata unknown; restart unconfirmed.';
    }

    function globalOutcome(text, role, details) {
        lastGlobalOutcome = { text: text, role: role, details: details };
        showNotice(globalStatus, text, role, details);
    }

    function renderSlotNotices() {
        Object.keys(slotNotices).forEach(function(key) {
            var notice = slotNotices[key];
            showNotice(document.getElementById('ps-slot-status-' + notice.section + '-' + notice.index), notice.text, notice.role, notice.details);
        });
    }

    function requestError(el, error) {
        PT.setErr(el, error && error.message || 'Invalid response', error && error.details);
    }

    function ownerFields(link, binding, url, name) {
        return '&previous_link=' + encodeURIComponent(link || '') + '&previous_binding=' + encodeURIComponent(binding || '')
            + '&previous_url=' + encodeURIComponent(url || '') + '&previous_name=' + encodeURIComponent(name || '');
    }

    function feedLabel(raw) {
        // URL() alone also accepts malformed inputs such as https:///token.
        if (typeof raw === 'string' && /^https?:\/\/[^/?#\\\s]+(?:[/?#]|$)/i.test(raw)) {
            try {
                var url = new URL(raw);
                return url.protocol + '//' + url.hostname + '/...';
            } catch (e) { /* Never fall back to displaying the raw feed. */ }
        }
        return 'Subscription URL hidden';
    }

    function slotBusy(section, index, busy) {
        var key = section + ':' + index;
        if (busy) busySlots[key] = true; else delete busySlots[key];
        contentEl.querySelectorAll('[data-sub-slot]').forEach(function(btn) {
            var target = slotTargets[btn.getAttribute('data-sub-slot')];
            btn.disabled = allPending || !target || !!busySlots[target.section + ':' + target.index];
        });
        updateAllBtn.disabled = allPending || Object.keys(busySlots).length > 0;
    }

    function beginSlot(section, index) {
        if (!section || index < 0 || allPending || busySlots[section + ':' + index]) return false;
        slotBusy(section, index, true);
        return true;
    }

    function validProxies(resp) {
        return resp.success === true && Array.isArray(resp.proxies) && resp.proxies.every(function(proxy) {
            return proxy && typeof proxy.link === 'string' && typeof proxy.name === 'string';
        });
    }

    function setFetchStatus(text, color) {
        subFetchStatus.textContent = text;
        subFetchStatus.style.color = PT.color(color);
    }

    function setGlobalStatus(text, color) {
        lastGlobalOutcome = null;
        globalStatus.textContent = text;
        globalStatus.style.color = PT.color(color);
    }

    function renderSections(data) {
        // Release acknowledged changes only once a fresh inventory replaces
        // the old buttons. Unknown writes stay blocked until a page reload.
        Object.keys(busySlots).forEach(function(key) {
            if (busySlots[key] === 'refresh') delete busySlots[key];
        });
        if (data.sync_error) globalOutcome(String(data.sync_error), 'error');
        loadingEl.style.display = 'none';
        errorEl.style.display = 'none';
        contentEl.style.display = '';

        if (!data.sections || data.sections.length === 0) {
            contentEl.innerHTML = '<p>No proxy sections found in Podkop config.</p>';
            slotTargets = [];
            slotBusy('', -1, false);
            return;
        }

        var html = '', targets = [];
        for (var s = 0; s < data.sections.length; s++) {
            html += buildSectionHTML(data.sections[s], targets);
        }

        contentEl.innerHTML = html;
        slotTargets = targets;
        slotBusy('', -1, false);
        renderSlotNotices();
    }

    function renderError(msg) {
        loadingEl.style.display = 'none';
        contentEl.style.display = 'none';
        errorEl.textContent = msg;
        errorEl.style.display = 'block';
    }

    function fetchState(cb) {
        var generation = ++stateGeneration;
        PT.getJson(PT.urls.state, function(data, status) {
            if (generation !== stateGeneration) return;
            // luci.jsonc emits {} for an empty Lua array. Accept it only with
            // the server's explicit zero count, including a removed section.
            function empty(value) {
                return value && typeof value === 'object' && !Array.isArray(value) && !Object.keys(value).length;
            }
            if (data && data.section_count === 0 && empty(data.sections)) data.sections = [];
            if (data && Array.isArray(data.sections)) data.sections.forEach(function(sec) {
                if (sec && sec.slot_count === 0 && empty(sec.slots)) sec.slots = [];
            });
            function validRecord(record) {
                return objectRecord(record) && (!hasField(record, 'paused') || typeof record.paused === 'boolean');
            }
            var valid = data && !data.error && Array.isArray(data.sections) && data.sections.every(function(sec) {
                return sec && typeof sec.name === 'string' && (!sec.unresolved || Array.isArray(sec.unresolved) && sec.unresolved.every(validRecord))
                    && Array.isArray(sec.slots) && sec.slots.every(function(slot) {
                    return slot && typeof slot.index === 'number' && slot.index >= 0
                        && (!slot.proxy || typeof slot.proxy === 'object') && (!slot.subscription || validRecord(slot.subscription));
                });
            });
            cb(valid ? data : null, status, status === 200 && !valid);
        });
    }

    function loadState() {
        loadingEl.style.display = 'block';
        contentEl.style.display = 'none';
        errorEl.style.display = 'none';

        fetchState(function(data, status, parseFailed) {
            if (!data) {
                renderError(parseFailed ? 'Invalid response'
                    : (status ? 'HTTP error: ' + status : 'Network error'));
                return;
            }
            renderSections(data);
        });
    }

    // Every read returns the whole inventory, including changes to unrelated
    // slots. A later slot completion can supersede an earlier full refresh.
    function loadStateSilent() {
        fetchState(function(data, status) {
            if (data) {
                renderSections(data);
                if (lastGlobalOutcome) showNotice(globalStatus, lastGlobalOutcome.text, lastGlobalOutcome.role, lastGlobalOutcome.details);
            }
            else {
                var message = status ? 'Cannot refresh sections (HTTP ' + status + ')' : 'Cannot refresh sections: network error';
                if (loadingEl.style.display === 'block') renderError(message);
                if (lastGlobalOutcome) showNotice(globalStatus, lastGlobalOutcome.text + ' ' + message, 'error', lastGlobalOutcome.details);
                else setGlobalStatus(message, 'error');
            }
        });
    }

    function buildSectionHTML(sec, targets) {
        // Keep the exact association in this render's snapshot, out of the
        // markup. A live slot and an unresolved record can share an index.
        function targetAttr(index, url, owner, paused) {
            var id = targets.length;
            targets.push({ section: sec.name, index: index, url: url, owner: owner, paused: !!paused });
            return ' data-sub-slot="' + id + '"';
        }

        function pauseButton(target, paused, name) {
            var action = paused ? 'Resume' : 'Pause';
            return '<button type="button" class="btn cbi-button ps-sub-btn-pause" aria-label="' + action
                + ' updates for ' + PT.escapeAttr(name) + '"' + target + '>' + action + '</button>';
        }

        var typeLabel = sec.proxy_config_type === 'url' ? 'Single URL'
            : sec.proxy_config_type === 'urltest' ? 'URLTest'
            : sec.proxy_config_type === 'selector' ? 'Selector' : PT.escapeHtml(sec.proxy_config_type);
        var unresolved = Array.isArray(sec.unresolved) ? sec.unresolved : [];
        var countLabel = sec.slots.length + (sec.slots.length === 1 ? ' proxy' : ' proxies');
        if (!sec.slots.length && unresolved.length) {
            countLabel = unresolved.length + (unresolved.length === 1 ? ' saved subscription' : ' saved subscriptions');
        }

        var html = '<div class="ps-sub-section">';
        html += '<div class="ps-sub-section-header">';
        html += '<span class="ps-sub-section-name">' + PT.escapeHtml(sec.name) + '</span>';
        html += '<span class="ps-sub-section-meta">&mdash; ' + typeLabel + ' &middot; ' + countLabel + '</span>';
        html += '</div>';

        for (var i = 0; i < sec.slots.length; i++) {
            var slot = sec.slots[i];
            var p = slot.proxy || {};
            var sub = slot.subscription;
            var url = sub && sub.subscription_url;
            var target = targetAttr(slot.index, url, ownerFields(p.link, sub && sub.binding_id, url, sub && sub.proxy_name), sub && sub.paused);

            html += '<div class="ps-sub-slot">';
            html += '<div class="ps-sub-slot-info">';
            html += '<span class="ps-sub-slot-num">' + (i + 1) + '.</span> ';
            html += '<span class="ps-sub-slot-name">' + PT.escapeHtml(p.name || 'unknown') + '</span>';
            if (url && sub.paused) html += '<span class="ps-sub-paused">Updates paused</span>';
            html += '<span class="ps-sub-slot-detail">' + PT.escapeHtml(p.server) + (p.port ? ':' + p.port : '') + ' &middot; ' + PT.escapeHtml(p.protocol) + ' &middot; ' + PT.escapeHtml(p.security) + '</span>';
            if (sub && sub.last_updated) {
                html += '<span class="ps-sub-slot-updated">Updated: ' + PT.escapeHtml(sub.last_updated) + '</span>';
            }
            html += '</div>';

            html += '<div class="ps-sub-slot-sub">';
            if (url) {
                html += '<span class="ps-sub-linked">' + PT.escapeHtml(feedLabel(url)) + '</span>';
                if (!sub.paused) html += '<button class="btn cbi-button ps-sub-btn-update"' + target + '>Update</button>';
                html += pauseButton(target, sub.paused, p.name || sec.name);
                if (!sub.paused) html += '<button class="btn cbi-button ps-sub-btn-change"' + target + '>Change</button>';
                html += '<button class="btn cbi-button ps-sub-btn-detach"' + target + '>Detach</button>';
            } else {
                html += '<span class="ps-sub-unlinked">Subscription: not set</span>';
                html += '<button class="btn cbi-button cbi-button-apply ps-sub-btn-attach"' + target + '>Attach subscription</button>';
            }
            html += '<span class="ps-sub-slot-status" id="ps-slot-status-' + PT.escapeAttr(sec.name) + '-' + slot.index + '"></span>';
            html += '</div>';
            html += '</div>';
        }
        unresolved.forEach(function(record) {
            var label = record.name && record.name !== record.url ? record.name : feedLabel(record.url);
            var target = targetAttr(Number(record.index), record.url, '&unresolved=1'
                + ownerFields('', record.binding, record.url, record.name), record.paused);
            html += '<div class="ps-sub-slot ps-sub-unresolved"><span>Unresolved: ' + PT.escapeHtml(label) + '</span>'
                + (record.paused ? '<span class="ps-sub-paused">Updates paused</span>' : '')
                + pauseButton(target, record.paused, label)
                + '<button type="button" class="btn cbi-button ps-sub-btn-detach" aria-label="Detach '
                + PT.escapeAttr(label) + '"' + target + '>Detach</button></div>';
        });
        html += '</div>';
        return html;
    }

    function setSlotStatus(section, index, text, color, details) {
        slotNotices[section + ':' + index] = { section: section, index: index, text: text, role: color, details: details };
        showNotice(document.getElementById('ps-slot-status-' + section + '-' + index), text, color, details);
    }

    // Keep one listener across inventory refreshes.
    contentEl.addEventListener('click', function(e) {
        var btn = e.target.closest ? e.target.closest('[data-sub-slot]') : null;
        if (!btn || btn.disabled || !contentEl.contains(btn)) return;
        e.preventDefault();
        var target = slotTargets[btn.getAttribute('data-sub-slot')];
        if (!target) return;

        if (btn.classList.contains('ps-sub-btn-attach') || btn.classList.contains('ps-sub-btn-change')) {
            openModal(target.section, target.index, target.url, target.owner);
        } else if (btn.classList.contains('ps-sub-btn-update')) {
            doUpdate(target.section, target.index, target.owner);
        } else if (btn.classList.contains('ps-sub-btn-pause')) {
            doPause(target);
        } else if (btn.classList.contains('ps-sub-btn-detach')) {
            doDetach(target.section, target.index, target.owner);
        }
    });

    function openModal(section, index, prefillUrl, owner) {
        ++modalGeneration;
        currentSection = section;
        currentIndex = index;
        modalOwner = owner;
        fetchedProxies = [];
        subFetchBtn.disabled = false;
        subFetchBtn.textContent = 'Fetch';
        subModalTitle.textContent = prefillUrl ? 'Change Proxy' : 'Attach Subscription';
        subUrlInput.value = prefillUrl || '';
        subProxiesEl.style.display = 'none';
        subProxyList.innerHTML = '';
        setFetchStatus('', '');
        subModal.style.display = 'flex';
    }

    var closeModal = PT.bindModal(subModal, subCancelBtn, function() {
        ++modalGeneration;
        currentSection = null;
        currentIndex = -1;
        subUrlInput.value = modalOwner = fetchedUrl = '';
        fetchedProxies = [];
        subProxiesEl.style.display = 'none';
        subProxyList.innerHTML = '';
        subFetchBtn.disabled = false;
        subFetchBtn.textContent = 'Fetch';
    });

    function doFetch() {
        if (subFetchBtn.disabled) return;
        var url = subUrlInput.value.trim();
        if (!url) { setFetchStatus('Enter a URL', '#f44336'); return; }

        var generation = modalGeneration;
        subFetchBtn.disabled = true;
        subFetchBtn.textContent = 'Fetching...';
        setFetchStatus('Downloading...', '#2196f3');
        fetchedProxies = [];
        subProxiesEl.style.display = 'none';
        subProxyList.innerHTML = '';

        PT.postJson(PT.urls.fetch, 'url=' + encodeURIComponent(url), function(resp, error) {
            if (generation !== modalGeneration) return;
            subFetchBtn.disabled = false;
            subFetchBtn.textContent = 'Fetch';
            if (!error && validProxies(resp)) {
                fetchedProxies = resp.proxies;
                fetchedUrl = url;
                renderProxyList();
                var warn = resp.http_warning ? ' (HTTP - not encrypted)' : '';
                setFetchStatus(resp.proxies.length + ' proxy(ies) found' + warn, resp.http_warning ? '#e67e22' : '#4caf50');
            } else requestError(subFetchStatus, error);
        });
    }

    subFetchBtn.addEventListener('click', doFetch);

    subUrlInput.addEventListener('keydown', function(e) {
        if (e.key === 'Enter') { e.preventDefault(); doFetch(); }
    });

    function renderProxyList() {
        if (fetchedProxies.length === 0) { subProxiesEl.style.display = 'none'; return; }
        var generation = modalGeneration;
        var html = '';
        for (var i = 0; i < fetchedProxies.length; i++) {
            var p = fetchedProxies[i];
            html += '<div class="ps-sub-proxy-item" data-idx="' + i + '">';
            html += '<div class="ps-sub-proxy-name">' + PT.escapeHtml(p.name) + '</div>';
            html += '<div class="ps-sub-proxy-detail">' + PT.escapeHtml(p.server) + (p.port ? ':' + p.port : '') + ' &middot; ' + PT.escapeHtml(p.protocol) + ' &middot; ' + PT.escapeHtml(p.security) + '</div>';
            html += '</div>';
        }
        subProxyList.innerHTML = html;
        subProxiesEl.style.display = '';

        var items = subProxyList.querySelectorAll('.ps-sub-proxy-item');
        for (var j = 0; j < items.length; j++) {
            (function(item) {
                item.addEventListener('click', function() {
                    if (generation !== modalGeneration) return;
                    var idx = parseInt(item.getAttribute('data-idx'), 10);
                    if (subUrlInput.value.trim() !== fetchedUrl) { setFetchStatus('URL changed. Fetch again.', 'warning'); return; }
                    doAttach(currentSection, currentIndex, fetchedUrl, fetchedProxies[idx]);
                });
            })(items[j]);
        }
    }

    function waitForRestart(ack, callback) {
        PT.statusWatcher(PT.urls.service_status).poll(callback, callback, ack);
    }

    function processMessage(result) {
        if (result && result.confirmed === true) return 'Restart confirmed.';
        if (result && result.known === true && result.running === false) return 'Service not running; restart unconfirmed.';
        if (result && result.known === true && result.running === true) return 'Service running; restart unconfirmed.';
        return 'Service status unknown; restart unconfirmed.';
    }

    function finishAttachment(section, index, resp, error, xhr, generation) {
        var modal = typeof generation === 'number';
        var data = mutationPayload(resp, error);
        var unknown = mutationUncertain(data, error, xhr);
        var success = !error && data && data.success === true && !('error' in data) && !unknown;
        var applied = data && data.applied === true;
        var outcome = data && Array.isArray(data.outcomes) && data.outcomes.length === 1 && data.outcomes[0];
        var moved = outcome && outcome.section === section && Number.isInteger(outcome.slot)
            && outcome.slot >= 0 && outcome.slot <= 999 && outcome.slot !== index;
        function report(text, role, details) {
            if (moved) {
                delete slotNotices[section + ':' + index];
                globalOutcome(section + ', slot ' + (outcome.slot + 1) + ': ' + text, role, details);
            } else {
                setSlotStatus(section, index, text, role, details);
                if (modal) globalOutcome(text, role, details);
            }
        }

        function finish(result) {
            slotBusy(section, index, false);
            var unchanged = data.unchanged === true && !restartRequested(data);
            var text = unchanged ? 'Association saved; proxy link unchanged.' : 'Changes saved. ' + (serviceMessage(data, result) || processMessage(result));
            if (unchanged && serviceUnverified(data)) text += ' ' + serviceMessage(data, result);
            if (data.restart_required === true) text += ' A service restart is still required.';
            var journal = journalNotice(data);
            var unverified = serviceUnverified(data) || data.restart_required === true || !unchanged && (!result || result.confirmed !== true);
            var role = operationFailure(data) ? 'error' : operationPartial(data) || journal || unverified ? 'warning' : unchanged ? 'muted' : 'success';
            if (operationPartial(data)) text = 'Partial result: ' + text;
            var details = role === 'error' || role === 'warning' ? mutationDetails(data, error, result) : null;
            report(text + journal, role, details);
            loadStateSilent();
            loadUpdateLog();
        }

        if (success) {
            if (modal && generation === modalGeneration) closeModal();
            if (restartRequested(data) && !serviceFailure(data)) {
                var journal = journalNotice(data);
                var role = operationFailure(data) ? 'error' : operationPartial(data) || journal || serviceUnverified(data) ? 'warning' : 'info';
                var text = (operationPartial(data) ? 'Partial result: ' : '') + 'Changes saved. Restart requested; verifying...' + journal;
                var details = role === 'info' ? null : mutationDetails(data, error);
                report(text, role, details);
                waitForRestart(restartEvidence(data), finish);
            } else finish(null);
            return;
        }

        if (!unknown) slotBusy(section, index, false);
        if (!unknown && data && data.paused === 1 && !applied && !data.failed && !data.skipped) {
            if (modal && generation === modalGeneration) closeModal();
            delete slotNotices[section + ':' + index];
            globalOutcome('Updates paused. Resume this subscription first.', 'muted');
            loadStateSilent();
            return;
        }
        var text = unknown ? (applied ? 'Changes saved, but finishing result unknown. ' : 'Result unknown. ') + 'Inspect refreshed sections/logs and reload before another change; no request was retried.' :
            applied ? 'Partially applied: changes were saved, but finishing failed.' : 'Change failed: ' + (data && data.error || error && error.message || 'Invalid response');
        if (data && data.restart_required === true) text += ' A service restart is still required; no process transition was confirmed.';
        if (data && data.service !== undefined) text += ' ' + serviceMessage(data, null);
        text += journalNotice(data);
        var role = mutationProblemRole(data, unknown);
        var details = mutationDetails(data, error);
        if (applied || unknown) globalOutcome(text, role, details);
        setSlotStatus(section, index, text, role, details);
        if (modal && generation === modalGeneration) showNotice(subFetchStatus, text, role, details);
        if (applied || unknown) { loadStateSilent(); loadUpdateLog(); }
    }

    function doAttach(section, index, subUrl, proxy) {
        if (!confirm('Apply proxy "' + (proxy.name || 'unknown') + '" to section "' + section + '" slot ' + (index + 1) + '?')) return;
        if (!beginSlot(section, index)) return;

        var generation = modalGeneration;
        setFetchStatus('Applying...', '#2196f3');
        setSlotStatus(section, index, 'Applying...', 'info');

        PT.postJson(PT.urls.attach,
            'section=' + encodeURIComponent(section)
            + '&index=' + index
            + '&subscription_url=' + encodeURIComponent(subUrl)
            + '&proxy_name=' + encodeURIComponent(proxy.name || '')
            + '&link=' + encodeURIComponent(proxy.link || '') + modalOwner,
            function(resp, error, xhr) { finishAttachment(section, index, resp, error, xhr, generation); });
    }

    function doUpdate(section, index, owner) {
        if (!beginSlot(section, index)) return;
        setSlotStatus(section, index, 'Updating...', '#2196f3');
        PT.postJson(PT.urls.attach, 'action=update&section=' + encodeURIComponent(section) + '&index=' + index + owner,
            function(resp, error, xhr) { finishAttachment(section, index, resp, error, xhr); }, 120000);
    }

    function doPause(target) {
        if (!beginSlot(target.section, target.index)) return;
        var key = target.section + ':' + target.index, paused = !target.paused;
        delete slotNotices[key];
        PT.postJson(PT.urls.pause, 'section=' + encodeURIComponent(target.section) + '&index=' + target.index
            + '&paused=' + (paused ? '1' : '0') + target.owner, function(resp, error, xhr) {
            var data = mutationPayload(resp, error);
            var unknown = mutationUncertain(data, error, xhr) || !error && data.paused !== paused;
            if (unknown) {
                globalOutcome('Pause state unknown. Reload before another change.', 'warning', mutationDetails(data, error));
            } else if (error || data.success !== true) {
                slotBusy(target.section, target.index, false);
                globalOutcome('Cannot change pause state.', 'error', mutationDetails(data, error));
            } else {
                busySlots[key] = 'refresh';
                setGlobalStatus('', 'muted');
            }
            loadStateSilent();
        });
    }

    function doDetach(section, index, owner) {
        var unresolved = owner.indexOf('&unresolved=1') === 0;
        if (!confirm(unresolved ? 'Remove this unresolved subscription association? Current proxy links will remain unchanged.'
            : 'Remove subscription association from slot ' + (index + 1) + '?\nThe proxy link will remain in the config.')) return;
        if (!beginSlot(section, index)) return;
        function notice(text, role, details) {
            if (unresolved) globalOutcome(text, role, details);
            else setSlotStatus(section, index, text, role, details);
        }
        notice('Detaching association...', 'info');

        PT.postJson(PT.urls.detach,
            'section=' + encodeURIComponent(section) + '&index=' + index + owner,
            function(resp, error, xhr) {
                var data = mutationPayload(resp, error), unknown = mutationUncertain(data, error, xhr);
                if (!unknown) slotBusy(section, index, false);
                if (!error && data && data.success === true && !unknown) {
                    var journal = journalNotice(data);
                    var role = operationFailure(data) ? 'error' : journal ? 'warning' : 'success';
                    notice('Subscription association removed; proxy link retained.' + journal, role, journal ? mutationDetails(data, error) : null);
                    loadStateSilent();
                } else {
                    var message = unknown ? (data && data.applied === true ? 'Detach applied; finishing result unknown. ' : 'Detach result unknown. ') + 'Inspect sections and reload before another change.' :
                        data && data.applied === true ? 'Detach was applied, but finishing failed.' : data && data.error || error && error.message || 'Invalid response';
                    message += journalNotice(data);
                    var role = mutationProblemRole(data, unknown), details = mutationDetails(data, error);
                    notice(message, role, details);
                    if (unknown || data && data.applied === true) {
                        globalOutcome(message, role, details);
                        loadStateSilent(); loadUpdateLog();
                    }
                }
            });
    }

    // === Options ===
    function loadOptions() {
        var generation = ++optionsGeneration;
        PT.getJson(PT.urls.settings_read, function(r) {
            if (generation !== optionsGeneration) return;
            if (r && !r.error && typeof r.auto_update_interval === 'number' && typeof r.auto_update_start === 'string'
                && typeof r.auto_update_on_restart === 'boolean' && typeof r.log_display_count === 'number') renderOptions(r);
            else { optionsContainer.style.display = ''; PT.setErr(optionsContainer, 'Cannot load options. Use Refresh Sections to retry.'); }
        });
    }

    function renderOptions(settings) {
        optionsLoaded = true;
        var interval = settings.auto_update_interval || 0;
        var startVal = settings.auto_update_start || '00:00';
        var restartVal = !!settings.auto_update_on_restart;
        var logDisplay = settings.log_display_count || 10;
        var cronEnabled = interval > 0;
        var showStyle = cronEnabled ? '' : 'display:none';

        if (!countEdited && Array.from(logCount.options).some(option => Number(option.value) === logDisplay)) {
            logCount.value = String(logDisplay);
            renderRecent();
        }

        var html = '<div class="ps-options-block">';
        html += '<h4>Auto-Update</h4>';
        html += '<div class="ps-options-row">';
        html += '<input type="checkbox" id="ps-opt-cron"' + (cronEnabled ? ' checked' : '') + ' />';
        html += '<label for="ps-opt-cron">Scheduled updates<span id="ps-opt-every" style="' + showStyle + '"> every</span></label>';
        html += '<input type="text" id="ps-opt-interval" value="' + (cronEnabled ? interval : 6) + '" placeholder="6" style="' + showStyle + '" />';
        html += '<span id="ps-opt-cron-fields" style="' + showStyle + '">hours starting at</span>';
        html += '<input type="text" id="ps-opt-start" value="' + PT.escapeAttr(startVal) + '" placeholder="02:30" style="' + showStyle + '" />';
        html += '</div>';
        html += '<div class="ps-options-row" style="font-size:12px;color:var(--ps-text-dim);margin-bottom:0">';
        html += '<span id="ps-cron-preview" style="margin-left:22px"></span>';
        html += '</div>';
        html += '<div class="ps-options-row">';
        html += '<input type="checkbox" id="ps-opt-restart"' + (restartVal ? ' checked' : '') + ' />';
        html += '<label for="ps-opt-restart">Auto-update 30 seconds after WAN connects</label>';
        html += '</div>';
        html += '<div class="ps-options-spacer"></div>';
        html += '<div class="ps-options-row">';
        html += '<button class="btn cbi-button cbi-button-apply" id="ps-opt-save">Save Options</button>';
        html += '<span class="ps-sub-slot-status" id="ps-opt-status"></span>';
        html += '</div>';
        html += '</div>';

        optionsContainer.innerHTML = html;
        optionsContainer.style.display = '';

        function toggleCronFields(show) {
            var els = ['ps-opt-every', 'ps-opt-interval', 'ps-opt-cron-fields', 'ps-opt-start'];
            for (var i = 0; i < els.length; i++) {
                var el = document.getElementById(els[i]);
                if (el) el.style.display = show ? '' : 'none';
            }
        }

        document.getElementById('ps-opt-cron').addEventListener('change', function() {
            toggleCronFields(this.checked);
            updateCronPreview();
        });

        function readSchedule() {
            if (!document.getElementById('ps-opt-cron').checked) return { interval: 0, start: '' };
            var interval = document.getElementById('ps-opt-interval').value.trim();
            var start = document.getElementById('ps-opt-start').value.trim();
            if (!/^\d+$/.test(interval) || +interval < 1 || +interval > 24)
                return { error: 'Enter a whole number of hours from 1 to 24.' };
            if (!/^([01]\d|2[0-3]):[0-5]\d$/.test(start))
                return { error: 'Enter router time as HH:MM (00:00–23:59).' };
            return { interval: Number(interval), start: start };
        }

        function updateCronPreview() {
            var preview = document.getElementById('ps-cron-preview');
            var schedule = readSchedule();
            if (!schedule.interval) { preview.textContent = schedule.error || ''; return; }
            var times = [];
            for (var h = Number(schedule.start.slice(0, 2)); h < 24; h += schedule.interval)
                times.push(String(h).padStart(2, '0') + schedule.start.slice(2));
            preview.textContent = 'Daily (router time): ' + times.join(', ');
        }

        document.getElementById('ps-opt-interval').addEventListener('input', updateCronPreview);
        document.getElementById('ps-opt-start').addEventListener('input', function() {
            this.value = this.value.replace(/[^\d:]/g, '');
            updateCronPreview();
        });
        updateCronPreview();

        document.getElementById('ps-opt-save').addEventListener('click', function() {
            var save = this;
            if (save.disabled) return;
            var schedule = readSchedule();
            var restartChecked = document.getElementById('ps-opt-restart').checked;
            var statusEl = document.getElementById('ps-opt-status');

            if (schedule.error) {
                statusEl.textContent = schedule.error;
                statusEl.style.color = PT.color('error');
                return;
            }

            statusEl.textContent = 'Saving...';
            statusEl.style.color = PT.color('info');

            save.disabled = true;
            PT.postJson(PT.urls.settings_save,
                'auto_update_interval=' + schedule.interval
                + '&auto_update_start=' + encodeURIComponent(schedule.start)
                + '&auto_update_on_restart=' + (restartChecked ? '1' : '0')
                + '&log_display_count=' + (document.getElementById('ps-log-display-count') || {}).value,
                function(resp, error) {
                    save.disabled = false;
                    if (!error && resp.success === true) {
                        statusEl.textContent = 'Saved';
                        statusEl.style.color = PT.color('success');
                    } else requestError(statusEl, error);
                    loadAutoStatus();
                });
        });
    }

    // === Update All Subs ===
    updateAllBtn.addEventListener('click', function() {
        if (allPending || Object.keys(busySlots).length > 0) return;
        if (!confirm('Update all active subscriptions? Paused connections will be skipped.')) return;

        allPending = true;
        slotBusy('', -1, false);
        setGlobalStatus('Updating subscriptions...', '#2196f3');

        PT.postJson(PT.urls.update_all, '', function(resp, error, xhr) {
            var data = mutationPayload(resp, error);
            var counters = data && ['updated', 'unchanged', 'failed'].every(function(key) {
                return typeof data[key] === 'number' && isFinite(data[key]) && data[key] >= 0 && Math.floor(data[key]) === data[key];
            }) && ['skipped', 'paused'].every(function(key) {
                return data[key] === undefined || Number.isSafeInteger(data[key]) && data[key] >= 0;
            });
            var unknown = mutationUncertain(data, error, xhr) || !error && !counters;
            var countSummary = counters ? data.updated + ' updated, ' + data.unchanged + ' unchanged, ' + data.failed + ' failed'
                + (data.skipped > 0 ? ', ' + data.skipped + ' skipped' : '')
                + (data.paused > 0 ? ', ' + data.paused + ' paused' : '') + '.' : '';
            var partial = data && (data.applied === true || counters && data.updated > 0);
            var refreshed = false;
            function refreshResult() {
                if (refreshed) return;
                refreshed = true;
                loadStateSilent(); loadUpdateLog(); loadAutoStatus();
            }

            function finish(result) {
                var failed = !!error || data.success !== true || data.failed > 0 || operationFailure(data);
                var incomplete = operationPartial(data) || failed && (partial || data.unchanged > 0);
                var knownFailure = operationFailure(data) || failed && !incomplete;
                var requested = restartRequested(data);
                var unverified = serviceUnverified(data) || (requested || data.updated > 0 || data.restart_required === true) && (!result || result.confirmed !== true);
                var text = (failed || incomplete ? partial || incomplete ? 'Partial result: ' : 'Update failed: ' :
                    data.updated > 0 ? unverified ? 'Changes saved: ' : 'Update complete: ' : 'No proxy changes: ') + countSummary;
                if (requested || serviceUnverified(data)) text += ' ' + serviceMessage(data, result);
                if (data.restart_required === true) text += ' A service restart is still required; no process transition was confirmed.';
                else if (!requested && !serviceUnverified(data) && data.updated > 0) text += ' ' + processMessage(result);
                if (data.error) text += ' ' + data.error;
                var journal = journalNotice(data);
                text += journal;
                var role = knownFailure ? 'error' : incomplete || unverified || journal ? 'warning' : data.updated > 0 ? 'success' : 'muted';
                allPending = false;
                slotBusy('', -1, false);
                globalOutcome(text, role, role === 'error' || role === 'warning' ? mutationDetails(data, error, result) : null);
                refreshResult();
            }

            if (unknown || !counters) {
                if (!unknown) { allPending = false; slotBusy('', -1, false); }
                var text = unknown ? (partial ? 'Partial result; finishing unknown: ' : 'Update result unknown: ') + countSummary +
                    ' Inspect refreshed sections/logs and reload before another update; no request was retried.' :
                    partial ? 'Partial result: changes were saved, but the update failed.' : 'Update failed: ' + (data && data.error || error && error.message || 'Invalid response');
                if (data && data.restart_required === true) text += ' A service restart is still required.';
                if (data && data.service !== undefined) text += ' ' + serviceMessage(data, null);
                text += journalNotice(data);
                globalOutcome(text, mutationProblemRole(data, unknown), mutationDetails(data, error));
                if (unknown || partial) refreshResult();
                return;
            }
            if (!error && data.success === true && restartRequested(data) && !serviceFailure(data)) {
                var journal = journalNotice(data);
                var incomplete = data.failed > 0 || operationPartial(data);
                var role = operationFailure(data) ? 'error' : incomplete || journal || serviceUnverified(data) ? 'warning' : 'info';
                globalOutcome((incomplete ? 'Partial result: ' : 'Update results: ') + countSummary + ' Restart requested; verifying...' + journal,
                    role, role === 'info' ? null : mutationDetails(data, error));
                refreshResult();
                waitForRestart(restartEvidence(data), finish);
            } else finish(null);
        }, 300000);
    });

    refreshBtn.addEventListener('click', function() { loadStateSilent(); loadAutoStatus(); loadUpdateLog(); if (!optionsLoaded) loadOptions(); });

    // These fixed tables own all lifecycle labels and roles. Journal text never
    // supplies a class, style, service verdict or process-transition evidence.
    var journalFields = {
        id: /^[a-f0-9]{32}$/,
        state: /^(pending|finished)$/,
        service: /^(pending|requested|failed|unknown|not_required)$/,
        skipped: /^\d{1,10}$/,
        outcome: /^(pending|ok|partial|failed)$/
    };
    var journalLabels = {
        service: {
            pending: ['Restart completion not recorded.', 'warning'],
            failed: ['Service restart failed.', 'error'],
            unknown: ['Service restart result unknown.', 'warning']
        },
        outcome: {
            partial: ['Partial update.', 'warning'],
            failed: ['Update failed.', 'error']
        }
    };

    function objectRecord(value) {
        return value && typeof value === 'object' && !Array.isArray(value);
    }

    function validJournalTimestamp(value) {
        return typeof value === 'string' && value.length === 16 && /^\d{2}:\d{2} \d{2}\.\d{2}\.\d{4}$/.test(value);
    }

    function validLogCounter(value) {
        return typeof value === 'string' && value.length > 0 && value.length <= 10 && !/[^0-9]/.test(value);
    }

    function validJournalFields(record) {
        return Object.keys(journalFields).every(function(key) {
            var match = typeof record[key] === 'string' && record[key].match(journalFields[key]);
            return match && match[0] === record[key];
        }) && (record.state === 'pending' ? record.service === 'pending' && record.outcome === 'pending' :
            record.outcome !== 'pending');
    }

    function eventStats(e) {
        return 'updated=' + e.updated + ' unchanged=' + e.unchanged + ' failed=' + e.failed +
            (e.kind === 'extended' && /[1-9]/.test(e.skipped) ? ' skipped=' + e.skipped : '');
    }

    function eventFacts(e) {
        if (e.kind === 'unknown') return [['Unknown lifecycle — invalid or incomplete journal metadata', 'warning']];
        var facts = [];
        if (e.kind === 'extended') {
            if (e.state === 'pending') facts.push(['Completion pending/not recorded', 'muted']);
            else {
                if (Object.prototype.hasOwnProperty.call(journalLabels.service, e.service)) facts.push(journalLabels.service[e.service]);
                if (Object.prototype.hasOwnProperty.call(journalLabels.outcome, e.outcome)) facts.push(journalLabels.outcome[e.outcome]);
            }
            if (/[1-9]/.test(e.skipped)) facts.push(['Some slots were skipped.', 'warning']);
        }
        if (Number(e.failed) > 0 && !(e.kind === 'extended' && e.state === 'finished' && (e.outcome === 'partial' || e.outcome === 'failed'))) {
            facts.push(['Some proxy updates failed.', Number(e.updated) > 0 || Number(e.unchanged) > 0 ? 'warning' : 'error']);
        }
        return facts;
    }

    function eventRole(e) {
        var facts = eventFacts(e);
        if (facts.some(function(fact) { return fact[1] === 'error'; })) return 'error';
        return facts.some(function(fact) { return fact[1] === 'warning'; }) ? 'warning' : 'muted';
    }

    function problemDetails(text, role) {
        // A plain details body keeps the enclosing log's Copy source free of
        // nested copy-button labels and follows the currently displayed text.
        return '<details class="ps-err-details"><summary style="color:' + PT.color(role) + '">Details</summary>' +
            '<div class="ps-error-details" style="margin:0;font-weight:400">' + PT.escapeHtml(text) + '</div></details>';
    }

    function numericCount(value) {
        return typeof value === 'number' && isFinite(value) && value >= 0 && value <= 9999999999 && Math.floor(value) === value;
    }

    function automaticEvent(record, state) {
        if (!objectRecord(record)) return null;
        var e = { kind: 'unknown', ts: typeof record.ts === 'string' ? record.ts : '',
            updated: typeof record.updated === 'string' || numericCount(record.updated) ? String(record.updated) : JSON.stringify(record.updated),
            unchanged: typeof record.unchanged === 'string' || numericCount(record.unchanged) ? String(record.unchanged) : JSON.stringify(record.unchanged),
            failed: typeof record.failed === 'string' || numericCount(record.failed) ? String(record.failed) : JSON.stringify(record.failed) };
        if (!validJournalTimestamp(record.ts) || !['updated', 'unchanged', 'failed'].every(function(key) { return numericCount(record[key]); })) return e;
        var hasMetadata = Object.keys(journalFields).some(function(key) { return record[key] !== undefined; });
        if (record.legacy === true && !hasMetadata && state === 'finished') { e.kind = 'legacy'; return e; }
        if (record.legacy !== undefined && record.legacy !== false) return e;
        Object.keys(journalFields).forEach(function(key) { e[key] = record[key]; });
        // Native JSON counters are numbers; log-file counters remain exact text.
        if (!numericCount(record.skipped)) return e;
        e.skipped = String(record.skipped);
        if (validJournalFields(e) && e.state === state) e.kind = 'extended';
        return e;
    }

    function automaticSummary(record, state) {
        var e = automaticEvent(record, state);
        var role = e ? eventRole(e) : 'warning';
        var facts = e && eventFacts(e).map(function(fact) { return fact[0]; }).join(' ');
        return {
            text: !e || e.kind === 'unknown' ? 'Unknown automatic journal metadata' : e.ts + ' — ' + eventStats(e) + (facts ? '; ' + facts : ''),
            role: role,
            details: role === 'error' || role === 'warning' ? JSON.stringify(record, null, 2) : null
        };
    }

    function autoComponentRole(component, booleanFields, stringFields) {
        if (!objectRecord(component)) return 'warning';
        if (hasField(component, 'error')) return typeof component.error === 'string' ? 'error' : 'warning';
        if (hasField(component, 'unknown') && (typeof component.unknown !== 'boolean' || component.unknown === true) ||
            hasField(component, 'details') && typeof component.details !== 'string' ||
            booleanFields.some(function(key) { return hasField(component, key) && typeof component[key] !== 'boolean'; }) ||
            stringFields.some(function(key) { return hasField(component, key) && typeof component[key] !== 'string'; })) return 'warning';
        return '';
    }

    function autoSetupRow(label, text, role, component, context) {
        var details = null;
        if (role === 'error' || role === 'warning') {
            var lines = [];
            if (objectRecord(component) && typeof component.error === 'string') lines.push(component.error);
            if (objectRecord(component) && typeof component.details === 'string') lines.push(component.details);
            if (component === undefined) lines.push('Component missing from response.');
            lines.push(context ? 'Context:\n' + JSON.stringify(context, null, 2) : 'Component:\n' + JSON.stringify(component, null, 2));
            details = lines.join('\n\n');
        }
        return [label, text, role, details];
    }

    function autoSetupRows(cron, launcher, hook) {
        // These are launch-setup problems, not a second operation history. Keep
        // unknown mode settings distinct from disabled modes and skip unused
        // launcher/daemon facts. Cron/hook reads still guard against old wiring.
        var rows = [], text;
        var context = { cron: cron, launcher: launcher, hotplug: hook };
        var cronMode = objectRecord(cron) && typeof cron.enabled === 'boolean' ? cron.enabled : null;
        var wanMode = objectRecord(hook) && typeof hook.enabled === 'boolean' ? hook.enabled : null;
        var actual = objectRecord(cron) && hasField(cron, 'actual') ? cron.actual : undefined;
        var actualValid = Array.isArray(actual) && actual.every(function(line) { return typeof line === 'string'; }) || objectRecord(actual) && Object.keys(actual).length === 0;
        var actualCount = actualValid ? Array.isArray(actual) ? actual.length : 0 : null;
        var role = autoComponentRole(cron, ['enabled', 'matches'], ['expected']);
        if (role === 'error') text = 'Cannot read crontab';
        else if (role || cronMode === null || typeof cron.matches !== 'boolean' ||
            hasField(cron, 'actual') && !actualValid || cronMode === true && typeof cron.expected === 'string' && !cron.expected.trim()) {
            text = 'Cannot confirm scheduled auto-update setup'; role = 'warning';
        } else if (cronMode === false && (cron.matches === false || actualCount > 0)) {
            text = actualCount === 0 ? 'Cannot confirm cron cleanup while scheduling is disabled' : 'Scheduling is disabled, but an unexpected cron entry may still trigger updates';
            role = 'warning';
        } else if (cronMode === true && (cron.matches === false || actualCount === 0 || actualCount > 1 ||
            actualCount === 1 && typeof cron.expected === 'string' && actual[0] !== cron.expected)) {
            text = 'Scheduled auto-update entry is missing or different'; role = 'warning';
        }
        if (role) rows.push(autoSetupRow('Schedule', text, role, cron, context));

        if (cronMode === true) {
            // pidof supplies presence, not process health or query-error evidence.
            if (typeof cron.running !== 'boolean' || hasField(cron, 'unknown') && (typeof cron.unknown !== 'boolean' || cron.unknown === true)) {
                rows.push(autoSetupRow('Cron daemon', 'Cannot confirm scheduled auto-update: daemon status unknown', 'warning', cron, context));
            } else if (cron.running === false) {
                rows.push(autoSetupRow('Cron daemon', 'Cron daemon not detected; cannot confirm scheduled auto-update', 'warning', cron, context));
            }
        }

        if (cronMode === true || wanMode === true) {
            role = autoComponentRole(launcher, ['exists', 'matches', 'executable'], []);
            if (role === 'error') text = 'Cannot read auto-update launcher';
            else if (role || launcher.exists === false && (launcher.matches === true || launcher.executable === true)) {
                text = 'Cannot confirm the auto-update launcher'; role = 'warning';
            } else if (launcher.exists === false || launcher.matches === false || launcher.executable === false) {
                text = 'Auto-update launcher is missing, changed or not executable'; role = 'warning';
            } else if (launcher.exists !== true || launcher.matches !== true || launcher.executable !== true) {
                text = 'Cannot confirm the auto-update launcher'; role = 'warning';
            }
            if (role) rows.push(autoSetupRow('Launcher', text, role, launcher, context));
        }

        role = autoComponentRole(hook, ['enabled', 'exists', 'matches', 'executable'], []);
        if (role === 'error') text = 'Cannot read hotplug hook';
        else if (role || wanMode === null || hook.exists === false && (hook.matches === true || hook.executable === true)) {
            text = 'Cannot confirm WAN auto-update setup'; role = 'warning';
        } else if (wanMode === false && hook.exists === true) {
            text = 'WAN auto-update is disabled, but its hook may still trigger updates'; role = 'warning';
        } else if (wanMode === false && hook.exists !== false) {
            text = 'Cannot confirm WAN hook cleanup while auto-update is disabled'; role = 'warning';
        } else if (wanMode === true && (hook.exists === false || hook.matches === false || hook.executable === false)) {
            text = 'WAN auto-update hook is missing, changed or not executable'; role = 'warning';
        } else if (wanMode === true && (hook.exists !== true || hook.matches !== true || hook.executable !== true)) {
            text = 'Cannot confirm the WAN auto-update hook'; role = 'warning';
        }
        if (role) rows.push(autoSetupRow('WAN trigger', text, role, hook, context));
        return rows;
    }

    function getAutoStatus(callback) {
        var xhr = null, finished = false, deadline = null;
        function finish(event, reason) {
            if (finished) return;
            finished = true;
            if (deadline !== null) { clearTimeout(deadline); deadline = null; }

            var status = 0, statusKnown = false, body = '', bodyKnown = false, captureErrors = [];
            try {
                var observedStatus = xhr && xhr.status;
                if (typeof observedStatus === 'number' && isFinite(observedStatus) && observedStatus >= 0 && Math.floor(observedStatus) === observedStatus) {
                    status = observedStatus; statusKnown = true;
                } else captureErrors.push('HTTP status unavailable.');
            } catch (e) { captureErrors.push('Cannot read HTTP status: ' + String(e)); }
            try {
                var observedBody = xhr && xhr.responseText;
                if (typeof observedBody === 'string') { body = observedBody; bodyKnown = true; }
                else captureErrors.push('Response body unavailable.');
            } catch (e) { captureErrors.push('Cannot read response body: ' + String(e)); }

            var data = null, parsed = false, parseError = '';
            if (bodyKnown) {
                try { data = JSON.parse(body); parsed = true; }
                catch (e) { parseError = String(e); }
            }
            var kind = statusKnown && status > 0 && status !== 200 ? 'http' : event !== 'load' ? event :
                captureErrors.length ? 'response' : !statusKnown || status !== 200 ? 'network' : !parsed ? 'parse' : 'ok';
            var message = kind === 'http' ? 'Auto-update setup HTTP error: ' + status : kind === 'parse' ? 'Invalid JSON in auto-update setup response' :
                kind === 'response' ? 'Cannot capture the complete auto-update setup response' : reason || (kind === 'network' ? 'No HTTP response received' : '');
            var lines = ['HTTP status: ' + (statusKnown ? status : 'unavailable'), 'Completion: ' + event];
            if (reason) lines.push(reason);
            if (captureErrors.length) lines.push(captureErrors.join('\n'));
            if (parseError) lines.push('JSON parse error: ' + parseError);
            if (objectRecord(data) && typeof data.error === 'string') lines.push('Server error: ' + data.error);
            if (objectRecord(data) && typeof data.details === 'string') lines.push(data.details);
            lines.push(bodyKnown ? 'Response body:\n' + body : 'Response body unavailable.');
            callback(data, { status: statusKnown ? status : null, kind: kind, message: message, details: lines.join('\n\n') });
        }

        try {
            xhr = new XMLHttpRequest();
            xhr.onreadystatechange = function() {
                if (finished || xhr.readyState !== 4) return;
                // Status 0 precedes error/timeout/abort events in real XHR.
                // Let that event retain its cause instead of guessing here.
                var completedStatus;
                try { completedStatus = xhr.status; }
                catch (e) { finish('response', 'Cannot read HTTP completion status: ' + String(e)); return; }
                if (completedStatus > 0) finish('load');
            };
            xhr.onload = function() { finish('load'); };
            xhr.onerror = function() { finish('network', 'Network error while reading auto-update setup'); };
            xhr.ontimeout = function() { finish('timeout', 'Auto-update setup read did not complete within 30 seconds.'); };
            xhr.onabort = function() { finish('abort', 'Auto-update setup read was aborted.'); };
            xhr.open('GET', PT.urls.auto_status);
            xhr.timeout = 30000;
            // Each read owns its deadline. A newer trigger never aborts an older
            // read; generation checks below decide which result may be shown.
            deadline = setTimeout(function() {
                if (finished) return;
                try { finish('timeout', 'Auto-update setup read did not complete within 30 seconds.'); }
                finally { try { xhr.abort(); } catch (e) {} }
            }, 30000);
            xhr.send();
        } catch (e) { finish('request', 'Cannot start auto-update setup read: ' + String(e)); }
    }

    var autoStatusGeneration = 0;
    function loadAutoStatus() {
        var el = document.getElementById('ps-auto-status'), generation = ++autoStatusGeneration;
        if (generation === 1) { el.textContent = ''; el.style.display = 'none'; }
        getAutoStatus(function(r, receipt) {
            if (generation !== autoStatusGeneration) return;
            var malformed = !objectRecord(r) || hasField(r, 'error') && typeof r.error !== 'string' ||
                hasField(r, 'details') && typeof r.details !== 'string' || hasField(r, 'unknown') && typeof r.unknown !== 'boolean' ||
                hasField(r, 'success') && typeof r.success !== 'boolean';
            var readError = !malformed && hasField(r, 'error');
            if (receipt.kind !== 'ok' || malformed || readError || r.unknown === true || r.success === false) {
                var role = receipt.kind === 'http' || receipt.kind === 'ok' && readError ? 'error' : 'warning';
                var message = receipt.kind !== 'ok' ? receipt.message : readError ? r.error || 'Auto-update setup read failed' : 'Invalid or unknown auto-update setup response';
                el.style.display = '';
                showNotice(el, 'Cannot check auto-update setup', role, message + '\n\n' + receipt.details);
                return;
            }
            var rows = autoSetupRows(r.cron, r.launcher, r.hotplug);
            if (r.last_auto_pending !== undefined && r.last_auto_pending !== null) {
                var finished = automaticEvent(r.last_auto, 'finished'), pending = automaticEvent(r.last_auto_pending, 'pending');
                var conflict = finished && finished.kind === 'extended' && pending && finished.id === pending.id;
                var finishedUnknown = r.last_auto !== undefined && r.last_auto !== null && (!finished || finished.kind === 'unknown');
                var context = { last_auto: r.last_auto, last_auto_pending: r.last_auto_pending };
                if (!pending || pending.kind !== 'extended') {
                    rows.push(autoSetupRow('Automatic update', automaticSummary(r.last_auto_pending, 'pending').text, 'warning', r.last_auto_pending, context));
                } else if (conflict || finishedUnknown) {
                    rows.push(autoSetupRow('Automatic update', conflict ? 'Pending automatic record conflicts with a finished record' : 'Cannot confirm newer pending automatic record', 'warning', r.last_auto_pending, context));
                } else {
                    rows.push(autoSetupRow('Automatic update', pending.ts + ' — Completion pending/not recorded', 'muted', r.last_auto_pending));
                }
            }
            el.style.color = '';
            el.style.display = rows.length ? '' : 'none';
            el.innerHTML = rows.map(function(row) {
                if (row[2] === 'muted' && !row[3]) {
                    return '<p class="ps-auto-status-note" style="white-space:normal;overflow-wrap:anywhere;color:' + PT.color('muted') + '">' + PT.escapeHtml(row[0] + ': ' + row[1]) + '</p>';
                }
                return '<div style="margin:8px 0;white-space:normal;overflow-wrap:anywhere;color:' + PT.color(row[2]) + '">' +
                    PT.escapeHtml(row[0] + ': ' + row[1]) + (row[3] ? problemDetails(row[3] + '\n\n' + receipt.details, row[2]) : '') + '</div>';
            }).join('');
        });
    }

    var allLogEvents = [], logLoaded = false, logGeneration = 0;

    function parseLogHeader(line) {
        var parts = line.split('|');
        var e = { summary: line, ts: parts[0] || '', mode: parts[1] || '', kind: 'unknown', detailLines: [] };
        var countersValid = true;
        ['updated', 'unchanged', 'failed'].forEach(function(key, i) {
            var field = parts[i + 2] || '', prefix = key + '=';
            e[key] = field.indexOf(prefix) === 0 ? field.slice(prefix.length) : field;
            if (field.indexOf(prefix) !== 0 || !validLogCounter(e[key])) countersValid = false;
        });
        if (!countersValid || !validJournalTimestamp(e.ts) || e.mode !== 'auto' && e.mode !== 'manual') return e;
        if (parts.length === 5) { e.kind = 'legacy'; return e; }
        var seen = Object.create(null);
        for (var i = 5; i < parts.length; i++) {
            var match = parts[i].match(/^([^=]+)=(.*)$/);
            if (!match || !Object.prototype.hasOwnProperty.call(journalFields, match[1]) || seen[match[1]]) return e;
            seen[match[1]] = true;
            e[match[1]] = match[2];
        }
        if (validJournalFields(e)) e.kind = 'extended';
        return e;
    }

    function parseEvents(lines) {
        var records = [], current = null;
        for (var i = 0; i < lines.length; i++) {
            var line = lines[i];
            if (line && !line.match(/^  /)) {
                if (current) records.push(current);
                current = parseLogHeader(line);
            } else if (current && line) current.detailLines.push(line);
        }
        if (current) records.push(current);
        // The backend snapshot owns replacement and ordering. An ID is a
        // recorded fact, never a reason to merge, suppress or finish a block.
        return records;
    }

    function renderEvents(container, events, maxCount) {
        var show = events.slice(-maxCount).reverse();
        var html = '';
        for (var i = 0; i < show.length; i++) {
            var e = show[i];
            var detailLines = e.detailLines;
            // The writer appends this exact pair after every section. Remove
            // only that final success footer, never a section named service.
            if (e.kind === 'extended' && e.state === 'finished' && e.service === 'requested' &&
                detailLines.length >= 2 && detailLines[detailLines.length - 2] === '  service:' && detailLines[detailLines.length - 1] === '    podkop: requested') {
                detailLines = detailLines.slice(0, -2);
            }
            var role = eventRole(e);
            var num = '<span class="ps-log-num">' + (i + 1) + '.</span>';
            var modeClass = e.kind === 'extended' && e.state === 'pending' || role === 'warning' || role === 'error' ? 'ps-log-ts' : e.mode === 'auto' ? 'ps-log-mode-auto' : 'ps-log-mode-manual';
            var failed = role === 'error' || Number(e.failed) > 0;
            html += '<div class="ps-log-event' + (failed ? ' ps-log-failed' : '') + '">';
            html += '<div class="ps-log-summary">' + num + ' ' +
                '<span class="ps-log-ts">' + PT.escapeHtml(e.ts) + '</span> ' +
                '<span class="' + modeClass + '">' + PT.escapeHtml(e.mode) + '</span> ' +
                '<span class="ps-log-stats">' + PT.escapeHtml(eventStats(e)) + '</span></div>';
            html += '<div class="ps-log-details">' + eventFacts(e).map(function(fact) {
                return '<div class="ps-log-detail-line" style="white-space:normal;overflow-wrap:anywhere;color:' + PT.color(fact[1]) + '">' + PT.escapeHtml(fact[0]) + '</div>';
            }).join('');
            for (var j = 0; j < detailLines.length; j++) {
                var cls = 'ps-log-detail-line';
                if (detailLines[j].indexOf(': updated') !== -1) cls += e.kind === 'extended' && e.state === 'pending' || role === 'warning' || role === 'error' ? ' ps-status-unchanged' : ' ps-status-updated';
                else if (detailLines[j].indexOf(': failed') !== -1) cls += ' ps-status-failed';
                else if (detailLines[j].indexOf(': unchanged') !== -1) cls += ' ps-status-unchanged';
                else cls += ' ps-log-detail-section';
                html += '<div class="' + cls + '">' + PT.escapeHtml(detailLines[j]) + '</div>';
            }
            if (role === 'warning' || role === 'error') html += problemDetails(e.summary + (e.detailLines.length ? '\n' + e.detailLines.join('\n') : ''), role);
            html += '</div></div>';
        }
        container.innerHTML = html || '<div style="padding:10px;font-size:13px;color:var(--ps-text-dim)">No update log entries yet</div>';
    }

    function logReadFailure(message, details) {
        ['ps-log-error', 'ps-full-log-error'].forEach(function(id) {
            var el = document.getElementById(id);
            el.style.display = '';
            PT.setErr(el, 'Cannot read update log: ' + message + (logLoaded ? ' Showing the last successfully loaded snapshot.' : ''), details);
        });
        if (!logLoaded) document.getElementById('ps-log-wrap').textContent = 'Update log unavailable. Use Refresh Sections to retry.';
    }

    function renderRecent() {
        if (!logLoaded) return;
        var count = parseInt(logCount.value, 10) || 10;
        renderEvents(document.getElementById('ps-log-wrap'), allLogEvents, count);
        fullLogBtn.style.display = allLogEvents.length > count ? '' : 'none';
    }

    logCount.addEventListener('change', function() {
        countEdited = true;
        renderRecent();
    });

    function loadUpdateLog() {
        var generation = ++logGeneration;
        PT.getJson(PT.urls.read_log, function(resp, status, reason) {
            if (generation !== logGeneration) return;
            if (!objectRecord(resp) || resp.error !== undefined || resp.success !== undefined && resp.success !== true || resp.unknown === true ||
                !Array.isArray(resp.lines) || !resp.lines.every(function(line) { return typeof line === 'string'; })) {
                logReadFailure(resp && typeof resp.error === 'string' ? resp.error : status && status !== 200 ? 'HTTP error: ' + status : reason || 'Invalid response',
                    resp && typeof resp.details === 'string' ? resp.details : null);
                return;
            }
            allLogEvents = parseEvents(resp.lines);
            logLoaded = true;
            ['ps-log-error', 'ps-full-log-error'].forEach(function(id) {
                var el = document.getElementById(id); el.textContent = ''; el.style.display = 'none';
            });
            renderRecent();
            if (fullLogModal.style.display === 'flex') renderEvents(fullLogBody, allLogEvents, allLogEvents.length);
        });
    }

    var logSettingsSave = document.getElementById('ps-log-settings-save');
    var logSettingsStatus = document.getElementById('ps-log-settings-status');
    logSettingsSave.addEventListener('click', function() {
        if (logSettingsSave.disabled) return;
        var count = parseInt(logCount.value, 10) || 10;
        logSettingsStatus.textContent = 'Saving...';
        logSettingsStatus.style.color = PT.color('info');
        logSettingsSave.disabled = true;
        PT.postJson(PT.urls.settings_save, 'log_only=1&log_display_count=' + count,
                function(resp, error) {
                    logSettingsSave.disabled = false;
                    if (!error && resp.success === true) {
                                logSettingsStatus.textContent = 'Saved';
                                logSettingsStatus.style.color = PT.color('success');
                                loadUpdateLog();
                    } else requestError(logSettingsStatus, error);
                });
    });

    var fullLogModal = document.getElementById('ps-full-log-modal');
    var fullLogBody = document.getElementById('ps-full-log-body');
    var fullLogBtn = document.getElementById('ps-full-log-btn');
    var fullLogClose = document.getElementById('ps-full-log-close');

    fullLogBtn.addEventListener('click', function() {
        if (!logLoaded) return;
        renderEvents(fullLogBody, allLogEvents, allLogEvents.length);
        fullLogModal.style.display = 'flex';
    });
    PT.bindModal(fullLogModal, fullLogClose);

    loadState();
    loadOptions();
    loadAutoStatus();
    loadUpdateLog();
})();
}

return baseclass.extend({ actions, markup, mount });

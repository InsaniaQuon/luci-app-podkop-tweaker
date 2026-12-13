'use strict';
'require baseclass';

const actions = {
    "appVersion": "app_version",
    "read": "read_config",
    "save": "save_config",
    "status": "service_status",
    "rollback": "rollback",
    "toggle": "podkop_service_toggle",
    "autostart": "podkop_autostart",
    "autostartToggle": "podkop_autostart_toggle"
};

function markup(info, html) {
    return `
<div class="cbi-map" id="cbi-podkop-tweaker">
    <h2 name="content">Podkop Tweaker</h2>

<div data-pt-header></div>

    <div class="cbi-section">
        <div class="ps-config-header">
            <span class="ps-config-path">/etc/config/podkop</span>
            <div class="ps-service-status" id="ps-service-status">
                <span class="ps-status-dot checking" id="ps-status-dot"></span>
                <span class="ps-status-text" id="ps-status-text">Checking...</span>
                <button class="btn cbi-button" id="ps-toggle-btn" style="display:none;margin-left:6px;font-size:11px;padding:2px 8px;"></button>
                <button class="btn cbi-button" id="ps-autostart-btn" style="display:none;margin-left:6px;font-size:11px;padding:2px 8px;"></button>
            </div>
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
            <strong>&#9888; Warning:</strong> Editing this file directly can break your Podkop configuration. A backup will be created automatically before saving. If sing-box fails to start, you can roll back. <kbd>Ctrl+S</kbd> to quick-save.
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
            toggle: PT.urls.toggle,
            autostart: PT.urls.autostart,
            autostartToggle: PT.urls.autostartToggle
        },
        toggleDelay: 2000,
        texts: {
            saving: 'Saving and restarting podkop...',
            restarting: 'Restarting podkop...',
            saved: 'Config saved. Podkop restarted.',
            notStarted: 'sing-box did not start after save.',
            notStartedDetail: 'sing-box did not start within 16 seconds after saving.',
            rollbackStillDown: 'Rollback done but sing-box still not running.',
            unchanged: 'No changes detected.'
        },
        extractError: function(resp) {
            var m = resp.error && resp.error.match(/line (\d+)/);
            return { msg: resp.error, line: m ? parseInt(m[1]) : null };
        }
    });
})();
}

return baseclass.extend({ actions, markup, mount });

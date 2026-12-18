'use strict';
'require baseclass';

const actions = {
    "appVersion": "app_version",
    "typography": "argon_typography",
    "save": "argon_typography_save",
    "reset": "argon_typography_reset",
    "reinject": "argon_reinject",
    "appearance": "tweaker_appearance",
    "appearanceSave": "tweaker_appearance_save",
    "appearanceReset": "tweaker_appearance_reset",
    "appearanceColorsReset": "tweaker_appearance_colors_reset"
};

function markup(info, html) {
    return `
<div class="cbi-map" id="cbi-podkop-tweaker">
    <h2 name="content">Podkop Tweaker</h2>

<div data-pt-header></div>

    <div class="cbi-section">
        <div id="ps-argon-stale" style="margin-bottom:12px;display:flex;align-items:center;gap:8px;font-size:13px;">
            <span id="ps-argon-css-status" style="font-weight:600;">CSS status unknown</span>
            <button class="btn cbi-button cbi-button-apply" id="ps-argon-reinject" style="display:none;font-size:11px;padding:2px 8px;" disabled>Reinject CSS</button>
        </div>

        <h3>Typography</h3>
        <div style="font-size:13px;color:var(--ps-text-dim);margin-top:12px;margin-bottom:16px;">
            Save &amp; Apply changes the font across Argon administration pages.
            For Tweaker editors and logs, see <a href="#ps-medeo-mono">Medeo Mono settings</a>.
        </div>

        <div class="pts-grid">

            <label for="ps-font-size">Font Size</label>
            <div style="display:flex;align-items:center;gap:8px;">
                <input type="range" id="ps-font-size" min="13" max="20" step="1" value="18" style="flex:1;" disabled>
                <span id="ps-font-size-val" style="min-width:40px;text-align:right;">18px</span>
            </div>

            <label for="ps-font-family">Font Family</label>
            <select id="ps-font-family" style="width:100%;max-width:250px;" disabled>
                <option value="">(Theme default)</option>
                <option value="Medeo Sans">Medeo Sans</option>
                <option value="Google Sans">Google Sans</option>
                <option value="system-ui">system-ui</option>
                <option value="Arial">Arial</option>
                <option value="Verdana">Verdana</option>
                <option value="Tahoma">Tahoma</option>
                <option value="monospace">monospace</option>
                <option value="custom">Custom...</option>
            </select>

            <label for="ps-font-family-custom" id="ps-font-custom-label" style="display:none;">Custom Font</label>
            <input type="text" id="ps-font-family-custom" placeholder="e.g. 'Roboto', sans-serif" style="width:100%;max-width:250px;display:none;" disabled>

            <label for="ps-font-weight">Font Weight</label>
            <div style="display:flex;align-items:center;gap:8px;">
                <input type="range" id="ps-font-weight" min="300" max="700" step="50" value="400" style="flex:1;" disabled>
                <span id="ps-font-weight-val" style="min-width:40px;text-align:right;">400</span>
            </div>

            <label for="ps-line-height">Line Height</label>
            <div style="display:flex;align-items:center;gap:8px;">
                <input type="range" id="ps-line-height" min="1.0" max="2.0" step="0.1" value="1.5" style="flex:1;" disabled>
                <span id="ps-line-height-val" style="min-width:40px;text-align:right;">1.5</span>
            </div>

            <label for="ps-letter-spacing">Letter Spacing</label>
            <div style="display:flex;align-items:center;gap:8px;">
                <input type="range" id="ps-letter-spacing" min="-0.5" max="2" step="0.1" value="0" style="flex:1;" disabled>
                <span id="ps-letter-spacing-val" style="min-width:40px;text-align:right;">0px</span>
            </div>
        </div>

        <h3 style="margin-top:28px;">Sidebar Menu</h3>
        <div style="font-size:13px;color:var(--ps-text-dim);margin-top:12px;margin-bottom:16px;">
            Menu text scales with the base font size. Menu Padding adjusts the space above and below each link.
        </div>

        <div class="pts-grid">
            <label for="ps-menu-font-size">Menu Font Size</label>
            <div style="display:flex;align-items:center;gap:8px;">
                <input type="range" id="ps-menu-font-size" min="0.7" max="1.2" step="0.05" value="0.9" style="flex:1;" disabled>
                <span id="ps-menu-font-size-val" style="min-width:40px;text-align:right;">0.9rem</span>
            </div>

            <label for="ps-menu-padding">Menu Padding</label>
            <div style="display:flex;align-items:center;gap:8px;">
                <input type="range" id="ps-menu-padding" min="5" max="20" step="1" value="10" style="flex:1;" disabled>
                <span id="ps-menu-padding-val" style="min-width:40px;text-align:right;">10px</span>
            </div>
        </div>

        <div style="margin-top:24px;display:flex;align-items:center;gap:8px;flex-wrap:wrap;">
            <button class="btn cbi-button" id="ps-argon-reset" disabled>Reset to Defaults</button>
            <button class="btn cbi-button cbi-button-apply" id="ps-argon-save" disabled>Save &amp; Apply</button>
            <button class="btn cbi-button" id="ps-argon-retry" style="display:none;">Retry settings read</button>
            <span id="ps-argon-status" style="font-size:12px;">Loading typography settings...</span>
        </div>

        <div class="ps-warning-box" style="margin-top:16px;">
            <strong>Note:</strong> If a theme update removes the CSS, use Reinject CSS to reapply your saved settings. Use Save &amp; Apply for edits made here.
        </div>
    </div>

    <div class="cbi-section">
        <h3>Tweaker Appearance</h3>
        <p class="ps-appearance-description">Applies to Podkop Tweaker only. Preview changes live; save to use them on every tab. Both profiles use your selected status colors.</p>
        <div class="pts-grid">
            <label for="ps-appearance-profile">Appearance Profile</label>
            <select id="ps-appearance-profile" disabled>
                <option value="soft">Soft</option>
                <option value="contrast">High contrast</option>
            </select>
        </div>

        <h4 id="ps-medeo-mono" tabindex="-1">Medeo Mono</h4>
        <p class="ps-appearance-help">Preview the monospace font below. <strong>Save Appearance</strong> applies it to editors, diffs, logs and DNS chains in Tweaker.</p>
        <div class="pts-grid" role="group" aria-labelledby="ps-medeo-mono">
            <label for="ps-mono-size">Font Size</label>
            <div style="display:flex;align-items:center;gap:8px;">
                <input type="range" id="ps-mono-size" min="12" max="18" step="1" value="15" style="flex:1;" disabled>
                <span id="ps-mono-size-val" style="min-width:40px;text-align:right;">15px</span>
            </div>

            <label for="ps-mono-weight">Font Weight</label>
            <select id="ps-mono-weight" disabled>
                <option value="400">400 — Regular</option>
                <option value="500">500 — Medium</option>
            </select>

            <label for="ps-mono-height">Line Height</label>
            <div style="display:flex;align-items:center;gap:8px;">
                <input type="range" id="ps-mono-height" min="1.3" max="1.8" step="0.1" value="1.6" style="flex:1;" disabled>
                <span id="ps-mono-height-val" style="min-width:40px;text-align:right;">1.6</span>
            </div>
        </div>
        <div class="ps-editor-wrap ps-mono-preview">
            <div class="ps-line-numbers" id="ps-appearance-gutter">1<br>2<br>3<br>4</div>
            <textarea class="ps-config-editor" id="ps-appearance-editor" readonly aria-label="Medeo Mono preview" spellcheck="false">config settings 'settings'
    option connection_type 'proxy'
    option dns_type 'udp'
    option enabled '1'</textarea>
        </div>

        <div class="ps-status-color-header">
            <h4>Status Colors</h4>
            <button class="btn cbi-button" id="ps-colors-reset" disabled>Reset Colors</button>
        </div>
        <p class="ps-appearance-help">Choose a #RRGGBB color for each marker. Tweaker uses these colors for borders and highlights in messages, logs and diffs.</p>
        <div class="ps-color-grid">
            <div class="ps-color-row ps-color-head"><span></span><strong>Light theme</strong><strong>Dark theme</strong></div>
            <div class="ps-color-row">
                <strong>Success</strong>
                <div class="ps-color-field"><span class="ps-color-mode-label">Light</span><input type="color" id="ps-color-success-light" aria-label="Success color for light theme" disabled><input type="text" class="ps-color-hex" id="ps-color-success-light-hex" maxlength="7" pattern="#[0-9a-fA-F]{6}" placeholder="#RRGGBB" aria-label="Light success HEX" autocomplete="off" spellcheck="false" disabled></div>
                <div class="ps-color-field"><span class="ps-color-mode-label">Dark</span><input type="color" id="ps-color-success-dark" aria-label="Success color for dark theme" disabled><input type="text" class="ps-color-hex" id="ps-color-success-dark-hex" maxlength="7" pattern="#[0-9a-fA-F]{6}" placeholder="#RRGGBB" aria-label="Dark success HEX" autocomplete="off" spellcheck="false" disabled></div>
            </div>
            <div class="ps-color-row">
                <strong>Error</strong>
                <div class="ps-color-field"><span class="ps-color-mode-label">Light</span><input type="color" id="ps-color-error-light" aria-label="Error color for light theme" disabled><input type="text" class="ps-color-hex" id="ps-color-error-light-hex" maxlength="7" pattern="#[0-9a-fA-F]{6}" placeholder="#RRGGBB" aria-label="Light error HEX" autocomplete="off" spellcheck="false" disabled></div>
                <div class="ps-color-field"><span class="ps-color-mode-label">Dark</span><input type="color" id="ps-color-error-dark" aria-label="Error color for dark theme" disabled><input type="text" class="ps-color-hex" id="ps-color-error-dark-hex" maxlength="7" pattern="#[0-9a-fA-F]{6}" placeholder="#RRGGBB" aria-label="Dark error HEX" autocomplete="off" spellcheck="false" disabled></div>
            </div>
            <div class="ps-color-row">
                <strong>Warning</strong>
                <div class="ps-color-field"><span class="ps-color-mode-label">Light</span><input type="color" id="ps-color-warning-light" aria-label="Warning color for light theme" disabled><input type="text" class="ps-color-hex" id="ps-color-warning-light-hex" maxlength="7" pattern="#[0-9a-fA-F]{6}" placeholder="#RRGGBB" aria-label="Light warning HEX" autocomplete="off" spellcheck="false" disabled></div>
                <div class="ps-color-field"><span class="ps-color-mode-label">Dark</span><input type="color" id="ps-color-warning-dark" aria-label="Warning color for dark theme" disabled><input type="text" class="ps-color-hex" id="ps-color-warning-dark-hex" maxlength="7" pattern="#[0-9a-fA-F]{6}" placeholder="#RRGGBB" aria-label="Dark warning HEX" autocomplete="off" spellcheck="false" disabled></div>
            </div>
        </div>
        <div class="ps-color-samples">
            <div class="ps-color-sample ps-color-sample-light">
                <strong>Light theme preview</strong>
                <div><span class="ps-color-sample-success" id="ps-color-preview-success-light">OK / Running</span><p class="ps-color-metric" id="ps-color-contrast-success-light"></p></div>
                <div><span class="ps-color-sample-error" id="ps-color-preview-error-light">ERROR / Failed</span><p class="ps-color-metric" id="ps-color-contrast-error-light"></p></div>
                <div><span class="ps-color-sample-warning" id="ps-color-preview-warning-light">Update available</span><p class="ps-color-metric" id="ps-color-contrast-warning-light"></p></div>
            </div>
            <div class="ps-color-sample ps-color-sample-dark">
                <strong>Dark theme preview</strong>
                <div><span class="ps-color-sample-success" id="ps-color-preview-success-dark">OK / Running</span><p class="ps-color-metric" id="ps-color-contrast-success-dark"></p></div>
                <div><span class="ps-color-sample-error" id="ps-color-preview-error-dark">ERROR / Failed</span><p class="ps-color-metric" id="ps-color-contrast-error-dark"></p></div>
                <div><span class="ps-color-sample-warning" id="ps-color-preview-warning-dark">Update available</span><p class="ps-color-metric" id="ps-color-contrast-warning-dark"></p></div>
            </div>
        </div>
        <p class="ps-appearance-help">Ratios compare each marker color with the plain and tinted preview backgrounds. The DNS Chain diagram uses these colors for tested paths.</p>

        <div class="ps-appearance-preview">
            <strong>Live preview</strong>
            <p>These examples use the current color scheme.</p>
            <div class="ps-appearance-statuses">
                <span class="ps-status-updated">OK / Running</span>
                <span class="ps-status-failed">ERROR / Failed</span>
                <span class="ps-ver-outdated">Update available</span>
            </div>
        </div>
        <div class="ps-appearance-actions">
            <button class="btn cbi-button" id="ps-appearance-reset" disabled>Reset Appearance</button>
            <button class="btn cbi-button cbi-button-apply" id="ps-appearance-save" disabled>Save Appearance</button>
            <button class="btn cbi-button" id="ps-appearance-retry" style="display:none;">Retry appearance read</button>
            <span id="ps-appearance-status" style="font-size:12px;">Loading settings...</span>
        </div>
        <p class="ps-appearance-help">Appearance settings are saved in <code>/etc/config/podkop-tweaker</code> and included in the Tweaker bundle item.</p>
    </div>
</div>`;
}

function mount(PT) {
(function() {
    PT.checkStale();

    var FONT_FAMILIES = {
        'Medeo Sans': '"Medeo Sans", "Segoe UI", Arial, sans-serif',
        'Google Sans': '"Google Sans", "Microsoft Yahei", "WenQuanYi Micro Hei", sans-serif',
        'system-ui': 'system-ui, -apple-system, sans-serif',
        'Arial': 'Arial, Helvetica, sans-serif',
        'Verdana': 'Verdana, Geneva, sans-serif',
        'Tahoma': 'Tahoma, Geneva, sans-serif',
        'monospace': '"Cascadia Code", "JetBrains Mono", "Fira Code", monospace'
    };

    var els = {
        fontSize: document.getElementById('ps-font-size'),
        fontSizeVal: document.getElementById('ps-font-size-val'),
        fontFamily: document.getElementById('ps-font-family'),
        fontCustom: document.getElementById('ps-font-family-custom'),
        fontCustomLabel: document.getElementById('ps-font-custom-label'),
        fontWeight: document.getElementById('ps-font-weight'),
        fontWeightVal: document.getElementById('ps-font-weight-val'),
        lineHeight: document.getElementById('ps-line-height'),
        lineHeightVal: document.getElementById('ps-line-height-val'),
        letterSpacing: document.getElementById('ps-letter-spacing'),
        letterSpacingVal: document.getElementById('ps-letter-spacing-val'),
        menuFontSize: document.getElementById('ps-menu-font-size'),
        menuFontSizeVal: document.getElementById('ps-menu-font-size-val'),
        menuPadding: document.getElementById('ps-menu-padding'),
        menuPaddingVal: document.getElementById('ps-menu-padding-val'),
        cssStatus: document.getElementById('ps-argon-css-status'),
        reinjectBtn: document.getElementById('ps-argon-reinject'),
        resetBtn: document.getElementById('ps-argon-reset'),
        saveBtn: document.getElementById('ps-argon-save'),
        retryBtn: document.getElementById('ps-argon-retry'),
        status: document.getElementById('ps-argon-status')
    };
    var typographyReady = false, typographyBusy = false, typographyLoading = false;
    var typographyFields = ['fontSize', 'fontFamily', 'fontCustom', 'fontWeight', 'lineHeight', 'letterSpacing', 'menuFontSize', 'menuPadding'];

    function typographyControls() {
        typographyFields.concat(['saveBtn', 'resetBtn', 'reinjectBtn']).forEach(function(key) {
            els[key].disabled = !typographyReady || typographyBusy || typographyLoading;
        });
        els.retryBtn.disabled = typographyBusy || typographyLoading;
    }

    function cssUnknown() {
        els.cssStatus.textContent = 'CSS status unknown';
        els.cssStatus.style.color = PT.color('warning');
        els.reinjectBtn.style.display = 'none';
    }

    function typographyFailure(message, details) {
        typographyReady = false;
        cssUnknown();
        els.retryBtn.style.display = 'inline-block';
        typographyControls();
        PT.setErr(els.status, message + '. Retry the settings read before applying typography.', details);
    }

    // Missing individual fields in an explicit settings object are native
    // first-run defaults. An error, missing settings or invalid field is not.
    function typedTypography(r) {
        if (!r || typeof r !== 'object' || Array.isArray(r) || 'error' in r || r.unknown === true || (r.success !== undefined && r.success !== true) ||
            !r.settings || typeof r.settings !== 'object' || Array.isArray(r.settings) || typeof r.stale !== 'boolean') return null;
        var source = r.settings, settings = {}, valid = true;
        var ranges = { font_size: [13, 20, '16'], font_weight: [300, 700, '400'], line_height: [1, 2, '1.5'],
            letter_spacing: [-0.5, 2, '0'], menu_font_size: [0.7, 1.2, '0.9'], menu_padding: [5, 20, '10'] };
        Object.keys(source).forEach(function(key) {
            if (!Object.prototype.hasOwnProperty.call(ranges, key) && key !== 'font_family' && key !== 'font_family_custom') valid = false;
        });
        Object.keys(ranges).forEach(function(key) {
            var value = source[key], range = ranges[key];
            if (value === undefined || value === '') settings[key] = range[2];
            else if ((typeof value === 'string' && /^-?\d+(?:\.\d+)?$/.test(value) || typeof value === 'number') &&
                isFinite(Number(value)) && Number(value) >= range[0] && Number(value) <= range[1]) settings[key] = String(value);
            else valid = false;
        });
        ['font_family', 'font_family_custom'].forEach(function(key) {
            if (source[key] !== undefined && typeof source[key] !== 'string') valid = false;
        });
        settings.font_family = source.font_family === undefined ? '' : source.font_family;
        settings.font_family_custom = source.font_family_custom === undefined ? '' : source.font_family_custom;
        return valid ? settings : null;
    }

    function updateValDisplays() {
        els.fontSizeVal.textContent = els.fontSize.value + 'px';
        els.fontWeightVal.textContent = els.fontWeight.value;
        els.lineHeightVal.textContent = parseFloat(els.lineHeight.value).toFixed(1);
        els.letterSpacingVal.textContent = parseFloat(els.letterSpacing.value).toFixed(1) + 'px';
        els.menuFontSizeVal.textContent = parseFloat(els.menuFontSize.value).toFixed(2) + 'rem';
        els.menuPaddingVal.textContent = els.menuPadding.value + 'px';
    }

    function applyPreview() {
        if (!typographyReady || typographyBusy || typographyLoading) return;
        var fontSize = els.fontSize.value;
        document.documentElement.style.fontSize = fontSize + 'px';
        els.fontSizeVal.textContent = fontSize + 'px';

        var fam = els.fontFamily.value;
        var familyCss;
        if (fam === 'custom') {
            familyCss = els.fontCustom.value;
            els.fontCustom.style.display = '';
            els.fontCustomLabel.style.display = '';
        } else {
            familyCss = FONT_FAMILIES[fam] || '';
            els.fontCustom.style.display = 'none';
            els.fontCustomLabel.style.display = 'none';
        }
        document.documentElement.setAttribute('data-pt-preview', 'true');
        document.documentElement.style.setProperty('--font-family-sans-serif', familyCss || '');

        document.body.style.fontWeight = els.fontWeight.value;
        els.fontWeightVal.textContent = els.fontWeight.value;
        els.lineHeightVal.textContent = parseFloat(els.lineHeight.value).toFixed(1);
        document.body.style.lineHeight = els.lineHeight.value;
        els.letterSpacingVal.textContent = parseFloat(els.letterSpacing.value).toFixed(1) + 'px';
        document.body.style.letterSpacing = els.letterSpacing.value + 'px';
        els.menuFontSizeVal.textContent = parseFloat(els.menuFontSize.value).toFixed(2) + 'rem';
        els.menuPaddingVal.textContent = els.menuPadding.value + 'px';

        var menuLinks = document.querySelectorAll('.main-left .nav li a');
        for (var i = 0; i < menuLinks.length; i++) {
            menuLinks[i].style.fontSize = els.menuFontSize.value + 'rem';
            menuLinks[i].style.paddingTop = els.menuPadding.value + 'px';
            menuLinks[i].style.paddingBottom = els.menuPadding.value + 'px';
        }
    }

    function restoreFromSaved() {
        document.documentElement.setAttribute('data-pt-preview', 'false');
        document.documentElement.style.fontSize = '';
        document.documentElement.style.setProperty('--font-family-sans-serif', '');
        document.body.style.fontWeight = '';
        document.body.style.lineHeight = '';
        document.body.style.letterSpacing = '';
        var menuLinks = document.querySelectorAll('.main-left .nav li a');
        for (var i = 0; i < menuLinks.length; i++) {
            menuLinks[i].style.fontSize = '';
            menuLinks[i].style.paddingTop = '';
            menuLinks[i].style.paddingBottom = '';
        }
    }

    function updateCssStatus(stale) {
        if (stale) {
            els.cssStatus.textContent = 'Typography CSS missing or out of date';
            els.cssStatus.style.color = PT.color('warning');
            els.reinjectBtn.style.display = 'inline-block';
        } else {
            els.cssStatus.textContent = 'CSS installed';
            els.cssStatus.style.color = PT.color('success');
            els.reinjectBtn.style.display = 'none';
        }
    }

    function loadSettings() {
        if (typographyBusy || typographyLoading) return;
        typographyReady = false;
        typographyLoading = true;
        typographyControls();
        cssUnknown();
        els.status.textContent = 'Loading typography settings...';
        els.status.style.color = PT.color('dim');
        PT.getJson(PT.urls.typography, function(r, status, reason) {
            typographyLoading = false;
            var s = typedTypography(r);
            if (!s) {
                typographyFailure(r && typeof r.error === 'string' && r.error ||
                    (status && status !== 200 ? 'Cannot read typography settings (HTTP ' + status + ')' : reason || 'Invalid typography settings response'),
                    r && typeof r.details === 'string' ? r.details : null);
                return;
            }
            els.fontSize.value = s.font_size;
            // Unknown stored families are retained, never silently replaced by
            // the first dropdown option; option text is not HTML.
            if (!Array.from(els.fontFamily.options).some(option => option.value === s.font_family)) {
                var option = document.createElement('option');
                option.value = s.font_family; option.textContent = s.font_family || '(Theme default)';
                els.fontFamily.appendChild(option);
            }
            els.fontFamily.value = s.font_family;
            els.fontCustom.value = s.font_family_custom;
            els.fontCustom.style.display = els.fontCustomLabel.style.display = s.font_family === 'custom' ? '' : 'none';
            els.fontWeight.value = s.font_weight;
            els.lineHeight.value = s.line_height;
            els.letterSpacing.value = s.letter_spacing;
            els.menuFontSize.value = s.menu_font_size;
            els.menuPadding.value = s.menu_padding;
            updateValDisplays();
            updateCssStatus(r.stale);
            typographyReady = true;
            els.retryBtn.style.display = 'none';
            typographyControls();
            els.status.textContent = '';
        });
    }

    els.retryBtn.addEventListener('click', loadSettings);

    typographyFields.forEach(function(id) {
        var el = els[id];
        if (el) {
            var evt = el.tagName === 'SELECT' ? 'change' : 'input';
            el.addEventListener(evt, applyPreview);
        }
    });

    els.saveBtn.addEventListener('click', function() {
        if (!typographyReady || typographyBusy || typographyLoading) return;
        typographyBusy = true;
        typographyControls();
        els.status.textContent = 'Saving...';
        els.status.style.color = PT.color('info');
        var params = 'font_size=' + encodeURIComponent(els.fontSize.value) +
            '&font_family=' + encodeURIComponent(els.fontFamily.value) +
            '&font_family_custom=' + encodeURIComponent(els.fontCustom.value) +
            '&font_weight=' + encodeURIComponent(els.fontWeight.value) +
            '&line_height=' + encodeURIComponent(els.lineHeight.value) +
            '&letter_spacing=' + encodeURIComponent(els.letterSpacing.value) +
            '&menu_font_size=' + encodeURIComponent(els.menuFontSize.value) +
            '&menu_padding=' + encodeURIComponent(els.menuPadding.value);
        PT.postJson(PT.urls.save, params, function(r, error) {
            if (error || r.success !== true) {
                typographyBusy = false;
                typographyFailure(error ? error.message : 'Invalid typography save response', error && error.details);
                return;
            }
            els.status.textContent = 'Saved. Reloading...';
            els.status.style.color = PT.color('success');
            if (typeof r.stale === 'boolean') updateCssStatus(r.stale); else cssUnknown();
            setTimeout(function() { window.location.reload(true); }, 1500);
        });
    });

    els.resetBtn.addEventListener('click', function() {
        if (!typographyReady || typographyBusy || typographyLoading) return;
        if (!confirm('Return to Argon’s default typography and remove the custom CSS? Tweaker appearance settings are separate.')) return;
        typographyBusy = true;
        typographyControls();
        els.status.textContent = 'Resetting...';
        els.status.style.color = PT.color('info');
        PT.postJson(PT.urls.reset, '', function(r, error) {
            typographyBusy = false;
            if (error || r.success !== true) {
                typographyFailure(error ? error.message : 'Invalid typography reset response', error && error.details);
                return;
            }
            restoreFromSaved();
            typographyReady = false;
            typographyControls();
            els.retryBtn.style.display = 'inline-block';
            els.status.textContent = 'Typography reset. Read settings again or reload the page.';
            els.status.style.color = PT.color('success');
            if (typeof r.stale === 'boolean') updateCssStatus(r.stale); else cssUnknown();
        });
    });

    els.reinjectBtn.addEventListener('click', function() {
        if (!typographyReady || typographyBusy || typographyLoading) return;
        typographyBusy = true;
        typographyControls();
        PT.postJson(PT.urls.reinject, '', function(r, error) {
            typographyBusy = false;
            if (error || r.success !== true || typeof r.stale !== 'boolean') {
                typographyFailure(error ? error.message : 'Invalid CSS reinjection response', error && error.details);
                return;
            }
            typographyControls();
            updateCssStatus(r.stale);
            els.status.textContent = r.stale ? 'CSS reinjection is not confirmed. Check the theme stylesheet.' : 'CSS reinjected.';
            els.status.style.color = PT.color(r.stale ? 'warning' : 'success');
        });
    });

    var appearance = {
        profile: document.getElementById('ps-appearance-profile'),
        size: document.getElementById('ps-mono-size'),
        sizeVal: document.getElementById('ps-mono-size-val'),
        weight: document.getElementById('ps-mono-weight'),
        height: document.getElementById('ps-mono-height'),
        heightVal: document.getElementById('ps-mono-height-val'),
        save: document.getElementById('ps-appearance-save'),
        reset: document.getElementById('ps-appearance-reset'),
        colorsReset: document.getElementById('ps-colors-reset'),
        retry: document.getElementById('ps-appearance-retry'),
        status: document.getElementById('ps-appearance-status')
    };
    var colorControls = [];
    var appearanceSaving = false;
    var appearanceReady = false, appearanceLoading = false;
    ['light', 'dark'].forEach(function(scheme) {
        ['success', 'error', 'warning'].forEach(function(role) {
            var id = 'ps-color-' + role + '-' + scheme;
            colorControls.push({
                key: 'color_' + role + '_' + scheme,
                scheme: scheme, role: role,
                picker: document.getElementById(id),
                hex: document.getElementById(id + '-hex'),
                metric: document.getElementById('ps-color-contrast-' + role + '-' + scheme),
                last: ''
            });
        });
    });

    function colorsValid() {
        return colorControls.every(function(control) { return /^#[0-9a-f]{6}$/i.test(control.hex.value); });
    }

    function appearanceBusy(busy) {
        appearanceSaving = busy;
        ['profile', 'size', 'weight', 'height', 'reset', 'colorsReset'].forEach(function(key) {
            appearance[key].disabled = busy || !appearanceReady || appearanceLoading;
        });
        colorControls.forEach(function(control) {
            control.picker.disabled = busy || !appearanceReady || appearanceLoading;
            control.hex.disabled = busy || !appearanceReady || appearanceLoading;
        });
        appearance.save.disabled = busy || !appearanceReady || appearanceLoading || !colorsValid();
        appearance.retry.disabled = busy || appearanceLoading;
    }

    function typedAppearance(resp) {
        if (!resp || typeof resp !== 'object' || Array.isArray(resp) || 'error' in resp || resp.unknown === true ||
            (resp.success !== undefined && resp.success !== true) || !resp.settings || typeof resp.settings !== 'object' || Array.isArray(resp.settings)) return null;
        var settings = resp.settings;
        if ((settings.profile !== 'soft' && settings.profile !== 'contrast') || typeof settings.mono_font_size !== 'string' || !/^1[2-8]$/.test(settings.mono_font_size) ||
            (settings.mono_font_weight !== '400' && settings.mono_font_weight !== '500') || typeof settings.mono_line_height !== 'string' || !/^1\.[3-8]$/.test(settings.mono_line_height) ||
            !colorControls.every(function(control) { return typeof settings[control.key] === 'string' && /^#[0-9a-f]{6}$/i.test(settings[control.key]); })) return null;
        return settings;
    }

    function appearanceFailure(error, data) {
        if (!data || error && (error.kind === 'transport' || error.kind === 'parse' || error.kind === 'http' || error.unknown) || data.applied === true || data.unknown === true || data.error === 'Internal error') appearanceReady = false;
        appearanceBusy(false);
        appearance.retry.style.display = appearanceReady ? 'none' : 'inline-block';
        PT.setErr(appearance.status, error && error.message || data && data.error || 'Invalid appearance response', error && error.details || data && data.details);
    }

    function appearancePayload(resp, error) {
        if (resp) return resp;
        var data = error && error.data;
        return data && typeof data === 'object' && !Array.isArray(data) ? data : null;
    }

    function appearanceValues() {
        var settings = {
            profile: appearance.profile.value,
            mono_font_size: appearance.size.value,
            mono_font_weight: appearance.weight.value,
            mono_line_height: appearance.height.value
        };
        colorControls.forEach(function(control) { settings[control.key] = control.last; });
        return settings;
    }

    function previewAppearance() {
        var settings = PT.applyAppearance(appearanceValues());
        var css = window.getComputedStyle(document.documentElement);
        colorControls.forEach(function(control) {
            var ratios = PT.colorContrast(settings[control.key], css.getPropertyValue('--ps-color-preview-bg-' + control.scheme).trim(),
                css.getPropertyValue('--ps-' + control.role + '-' + control.scheme + '-alpha'));
            control.metric.textContent = ratios ? 'Marker: ' + ratios.plain.toFixed(2) + ':1; tinted: ' + ratios.tinted.toFixed(2) + ':1' : '';
        });
        appearance.sizeVal.textContent = settings.mono_font_size + 'px';
        appearance.heightVal.textContent = settings.mono_line_height;
    }

    function showBaseAppearance(settings) {
        appearance.profile.value = settings.profile;
        appearance.size.value = settings.mono_font_size;
        appearance.weight.value = settings.mono_font_weight;
        appearance.height.value = settings.mono_line_height;
    }

    function showColors(settings) {
        colorControls.forEach(function(control) {
            control.last = settings[control.key];
            control.picker.value = control.last;
            control.hex.value = control.last;
            control.hex.setCustomValidity('');
            control.hex.setAttribute('aria-invalid', 'false');
        });
    }

    function showAppearance(settings) {
        showBaseAppearance(settings);
        showColors(settings);
        previewAppearance();
    }

    function markAppearancePreview() {
        if (!appearanceReady || appearanceSaving || appearanceLoading) return;
        previewAppearance();
        appearance.save.disabled = appearanceSaving || !colorsValid();
        appearance.status.textContent = colorsValid() ? 'Preview — not saved' : 'Enter colors as #RRGGBB (six HEX digits)';
        appearance.status.style.color = PT.color(colorsValid() ? 'warning' : 'error');
    }

    colorControls.forEach(function(control) {
        control.picker.addEventListener('input', function() {
            control.hex.value = control.picker.value;
            control.last = control.picker.value;
            control.hex.setCustomValidity('');
            control.hex.setAttribute('aria-invalid', 'false');
            markAppearancePreview();
        });
        control.hex.addEventListener('input', function() {
            var valid = /^#[0-9a-f]{6}$/i.test(control.hex.value);
            control.hex.setCustomValidity(valid ? '' : 'Use #RRGGBB');
            control.hex.setAttribute('aria-invalid', valid ? 'false' : 'true');
            if (valid) {
                control.last = control.hex.value.toLowerCase();
                control.picker.value = control.last;
            }
            markAppearancePreview();
        });
    });

    ['profile', 'size', 'weight', 'height'].forEach(function(key) {
        var el = appearance[key];
        el.addEventListener(el.tagName === 'SELECT' ? 'change' : 'input', markAppearancePreview);
    });

    function saveAppearance(reset) {
        if (!appearanceReady || appearanceSaving || appearanceLoading) return;
        if (reset && !confirm('Restore the soft profile and default Medeo Mono settings? Your status colors will stay the same.')) return;
        if (!reset && !colorsValid()) { markAppearancePreview(); return; }
        appearanceBusy(true);
        appearance.status.textContent = reset ? 'Resetting...' : 'Saving...';
        appearance.status.style.color = PT.color('info');
        var settings = appearanceValues();
        var params = reset ? '' : Object.keys(settings).map(function(key) {
            return key + '=' + encodeURIComponent(settings[key]);
        }).join('&');
        PT.postJson(reset ? PT.urls.appearanceReset : PT.urls.appearanceSave, params, function(resp, error) {
            var settings = !error && resp.success === true && typedAppearance(resp);
            if (settings) {
                if (reset) { showBaseAppearance(settings); previewAppearance(); }
                else showAppearance(settings);
                appearanceBusy(false);
                appearance.status.textContent = reset ? 'Appearance reset.' : 'Appearance saved.';
                appearance.status.style.color = PT.color('success');
            } else {
                var data = appearancePayload(resp, error);
                if (!error) appearanceReady = false;
                appearanceFailure(error, data);
            }
        });
    }

    appearance.save.addEventListener('click', function() { saveAppearance(false); });
    appearance.reset.addEventListener('click', function() { saveAppearance(true); });

    appearance.colorsReset.addEventListener('click', function() {
        if (!appearanceReady || appearanceSaving || appearanceLoading) return;
        if (!confirm('Reset the six status colors to defaults?')) return;
        appearanceBusy(true);
        appearance.status.textContent = 'Resetting colors...';
        appearance.status.style.color = PT.color('info');
        PT.postJson(PT.urls.appearanceColorsReset, '', function(resp, error) {
            var settings = !error && resp.success === true && typedAppearance(resp);
            if (settings) {
                showColors(settings);
                previewAppearance();
                appearanceBusy(false);
                appearance.status.textContent = 'Colors reset.';
                appearance.status.style.color = PT.color('success');
            } else {
                var data = appearancePayload(resp, error);
                if (!error) appearanceReady = false;
                appearanceFailure(error, data);
            }
        });
    });

    function loadAppearance() {
        if (appearanceSaving || appearanceLoading) return;
        appearanceReady = false;
        appearanceLoading = true;
        appearanceBusy(false);
        appearance.status.textContent = 'Loading appearance settings...';
        PT.getJson(PT.urls.appearance, function(resp, status, reason) {
            appearanceLoading = false;
            var settings = typedAppearance(resp);
            if (!settings) {
                appearanceFailure({ message: resp && typeof resp.error === 'string' && resp.error ||
                    (status && status !== 200 ? 'Cannot read appearance settings (HTTP ' + status + ')' : reason || 'Invalid appearance settings response'), details: resp && resp.details }, resp);
                return;
            }
            showAppearance(settings);
            appearanceReady = true;
            appearanceBusy(false);
            appearance.retry.style.display = 'none';
            appearance.status.textContent = '';
        });
    }
    appearance.retry.addEventListener('click', loadAppearance);
    loadAppearance();

    loadSettings();
})();
}

return baseclass.extend({ actions, markup, mount });

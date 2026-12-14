'use strict';
'require baseclass';

const actions = {
    "appVersion": "app_version",
    "upload": "upload_update",
    "apply": "apply_update",
    "restartStatus": "restart_status"
};

function markup(info, html) {
    return `
<div class="cbi-map" id="cbi-podkop-tweaker">
    <h2 name="content">Podkop Tweaker</h2>

<div data-pt-header></div>

    <div class="cbi-section">
        <div class="ps-sysinfo-header">
            <h3>Local Update</h3>
        </div>

        <div class="ps-update-block">
            <p style="margin:0 0 12px;font-size:13px;color:var(--ps-text-muted)">Choose a signed Tweaker 5.x archive (.tar.gz, up to 2 MiB). The router verifies its signature offline on upload and again before installation. Select Update for a newer version or Reinstall for the same version.</p>

            <div class="ps-drop-zone" id="ps-drop-zone">
                <input type="file" id="ps-file-input" accept=".tar.gz,.tgz" style="display:none" />
                <div class="ps-drop-zone-icon">&#128194;</div>
                <div class="ps-drop-zone-text">&#11014; Drop archive here or click to browse</div>
            </div>

            <div class="ps-update-result" id="ps-update-result" style="display:none">
                <div class="ps-update-versions">
                    <span class="ps-update-version-label">Current version:</span>
                    <span class="ps-update-version-value" id="ps-current-ver"></span>
                    <span class="ps-update-version-label">Archive version:</span>
                    <span class="ps-update-version-value" id="ps-archive-ver"></span>
                    <span class="ps-update-version-label">Signature:</span>
                    <span class="ps-update-version-value" id="ps-archive-signature"></span>
                </div>
                <div class="ps-update-versions">
                    <span class="ps-update-version-label">SHA-256:</span>
                    <span id="ps-archive-digest"></span>
                </div>
                <div class="ps-update-actions" id="ps-update-actions"></div>
            </div>
        </div>

        <div class="ps-warning-box">
            <strong>&#9888; Warning:</strong> LuCI restarts during installation. Keep the router powered on. The page reloads after verification. If prompted, sign in again and use Retry verification. This checks the result without repeating the installation.
        </div>
    </div>
</div>`;
}

function mount(PT) {
(function() {
    PT.checkStale();

    var dropZone = document.getElementById('ps-drop-zone');
    var fileInput = document.getElementById('ps-file-input');
    var resultEl = document.getElementById('ps-update-result');
    var currentVerEl = document.getElementById('ps-current-ver');
    var archiveVerEl = document.getElementById('ps-archive-ver');
    var signatureEl = document.getElementById('ps-archive-signature');
    var digestEl = document.getElementById('ps-archive-digest');
    var actionsEl = document.getElementById('ps-update-actions');
    var uploading = false;
    var applying = false;
    var archiveVersion = '';
    var archiveDigest = '';
    var uploadMaxSize = 2097152;

    function setStatus(text, color) {
        resultEl.style.display = '';
        actionsEl.innerHTML = '<span class="ps-update-status" style="color:' + PT.color(color) + '">' + PT.escapeHtml(text) + '</span>';
    }

    function showApplyAction(reinstall) {
        actionsEl.innerHTML = (reinstall ? '<span class="ps-update-status" style="color:var(--ps-warning)">Same version as installed</span>' : '')
            + '<button class="btn cbi-button cbi-button-apply" id="ps-apply-btn">' + (reinstall ? '&#8635; Reinstall' : '\u2B06 Update') + '</button>'
            + '<span class="ps-update-status" id="ps-apply-status" style="margin-left:8px"></span>';
        document.getElementById('ps-apply-btn').addEventListener('click', function() { doApply(reinstall); });
    }

    function validDigest(value) {
        return typeof value === 'string' && /^[0-9a-f]{64}$/.test(value);
    }

    function clearPreview() {
        archiveDigest = archiveVersion = '';
        currentVerEl.textContent = archiveVerEl.textContent = signatureEl.textContent = digestEl.textContent = '-';
        archiveVerEl.style.color = signatureEl.style.color = '';
    }

    function showResult(data) {
        if (data.success !== true || data.signature_verified !== true || !validDigest(data.digest) ||
            data.current_version !== PT.version || typeof data.archive_version !== 'string' || !/^5\.\d+\.\d+$/.test(data.archive_version) ||
            typeof data.can_update !== 'boolean' || data.same_version !== (data.archive_version === PT.version) ||
            (data.same_version && data.can_update)) return showError('Invalid update preview');
        archiveDigest = data.digest;
        archiveVersion = data.archive_version;
        resultEl.style.display = '';
        currentVerEl.textContent = 'v' + data.current_version;
        archiveVerEl.textContent = 'v' + data.archive_version;
        signatureEl.textContent = 'Verified';
        signatureEl.style.color = PT.color('success');
        digestEl.textContent = archiveDigest;

        if (data.same_version) {
            archiveVerEl.style.color = PT.color('warning');
            showApplyAction(true);
        } else if (data.can_update) {
            archiveVerEl.style.color = PT.color('success');
            showApplyAction(false);
        } else {
            archiveVerEl.style.color = PT.color('error');
            actionsEl.innerHTML = '<span class="ps-update-status" style="color:var(--ps-error)">Archive version is older than installed</span>';
        }
    }

    function showError(text, details, data) {
        resultEl.style.display = '';
        if (data && data.signature_verified === false) {
            signatureEl.textContent = 'Not verified';
            signatureEl.style.color = PT.color('error');
            if (validDigest(data.digest)) digestEl.textContent = data.digest;
        }
        actionsEl.innerHTML = '';
        var span = document.createElement('span');
        span.className = 'ps-update-status';
        actionsEl.appendChild(span);
        PT.setErr(span, text, details);
    }

    function uploadFile(file) {
        if (uploading || applying) return;
        clearPreview();
        if (file.size > uploadMaxSize) {
            showError('Archive too large (max ' + uploadMaxSize + ' bytes)');
            return;
        }
        uploading = true;
        fileInput.disabled = true;
        setStatus('Uploading...', '#2196f3');

        var form = new FormData();
        form.append('archive', file, file.name);
        PT.postJson(PT.urls.upload, form, function(resp, error) {
            uploading = false;
            fileInput.disabled = false;
            if (error) {
                showError(error.message, error.details, error.data);
            } else if (resp.success) {
                showResult(resp);
            } else {
                showError('Unknown error', resp.details);
            }
        }, 120000);
    }

    function doApply(reinstall) {
        var applyBtn = document.getElementById('ps-apply-btn');
        var statusEl = document.getElementById('ps-apply-status');
        if (!applyBtn || uploading || applying || !archiveDigest) return;

        applying = true;
        fileInput.disabled = true;
        applyBtn.disabled = true;
        statusEl.textContent = reinstall ? 'Reinstalling...' : 'Applying update...';
        statusEl.style.color = PT.color('info');

        var params = 'digest=' + archiveDigest + '&expected=' + encodeURIComponent(archiveVersion) + (reinstall ? '&reinstall=1' : '');
        PT.restartAction({ target: 'tweaker', url: PT.urls.apply, params: params, status: statusEl,
            expectedVersion: archiveVersion, onFailure: function(error, uncertain) {
                if (uncertain) return;
                applying = false;
                fileInput.disabled = false;
                applyBtn.disabled = false;
            }
        });
    }

    dropZone.addEventListener('click', function() { fileInput.click(); });

    fileInput.addEventListener('change', function() {
        if (fileInput.files && fileInput.files.length > 0) {
            uploadFile(fileInput.files[0]);
        }
    });

    dropZone.addEventListener('dragover', function(e) {
        e.preventDefault();
        e.stopPropagation();
        dropZone.classList.add('ps-drop-active');
    });

    dropZone.addEventListener('dragenter', function(e) {
        e.preventDefault();
        e.stopPropagation();
        dropZone.classList.add('ps-drop-active');
    });

    dropZone.addEventListener('dragleave', function(e) {
        e.preventDefault();
        e.stopPropagation();
        dropZone.classList.remove('ps-drop-active');
    });

    dropZone.addEventListener('drop', function(e) {
        e.preventDefault();
        e.stopPropagation();
        dropZone.classList.remove('ps-drop-active');
        if (e.dataTransfer.files && e.dataTransfer.files.length > 0) {
            uploadFile(e.dataTransfer.files[0]);
        }
    });
})();
}

return baseclass.extend({ actions, markup, mount });

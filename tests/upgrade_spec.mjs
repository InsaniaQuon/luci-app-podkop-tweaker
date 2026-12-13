import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

// Exercise the page, form transport, job adapter and restart verifier together.
// Deliver the responses explicitly so a late check can race the update.
function fixture() {
    const requests = [], redirects = [], elements = new Map();
    const window = new EventTarget();
    window.location = { href: 'http://router.test/system-info', replace: url => redirects.push(new URL(url)) };
    const element = () => ({
        style: { setProperty() {} }, setAttribute() {}, getAttribute() { return null; },
        addEventListener(name, fn) { this[name] = fn; },
        appendChild(child) { this.child = child; }
    });
    const document = {
        documentElement: element(), querySelectorAll: () => [], createElement: element,
        getElementById(id) {
            if (id === 'ps-theme-context' || id === 'ps-stale-banner') return null;
            if (!elements.has(id)) elements.set(id, element());
            return elements.get(id);
        }
    };
    class XHR {
        open(method, url) { this.method = method; this.url = new URL(url, window.location.href); }
        setRequestHeader() {}
        send(body) { this.form = new URLSearchParams(body); requests.push(this); }
        abort() { this.onabort?.(); }
        reply(status, data) {
            this.status = status;
            this.responseText = data ? JSON.stringify(data) : '';
            this.onload();
        }
    }
    let confirmed = false;
    function load(name) {
        const code = readFileSync(`www/luci-static/resources/pt/${name}.js`, 'utf8');
        return new Function('baseclass', 'window', 'document', 'XMLHttpRequest', 'confirm', code)(
            { extend: v => v }, window, document, XHR, () => confirmed);
    }
    const page = load('pages/system_info');
    const urls = Object.fromEntries(Object.entries(page.actions).map(([k, v]) => [k, '/api/' + v]));
    const PT = { api: '/api', urls, csrf: 'session' };
    load('common').initialize(PT);
    load('jobs').install(PT, ['tweaker_git_update']);
    page.mount(PT);
    function take(method, action) {
        const xhr = requests.shift();
        assert.equal(xhr?.method, method);
        assert.equal(xhr.url.pathname, '/api/' + action);
        return xhr;
    }
    return { take, requests, redirects, get: document.getElementById, confirm: () => { confirmed = true; } };
}

{
    const { take, requests, get, confirm } = fixture();
    take('GET', 'system_info').reply(200, {
        tweaker_version:'5.0.1', tweaker_latest:'5.0.0', tweaker_sha256:'ab'.repeat(32),
        tweaker_download_url:'https://example.test/previous.tar.gz'
    });
    const oldAction = get('ps-tweaker-downgrade-btn').click;
    get('ps-check-updates').click();
    take('POST', 'check_updates').reply(200, {
        tweaker_version:'5.0.1', tweaker_classic_version:'4.16.0',
        checks: { podkop:{update_available:false}, tweaker:{update_available:false} }
    });
    const row = get('ps-info-tweaker').innerHTML;
    assert.match(row, /v5\.0\.1 .*Newer than repo v4\.16\.0/);
    assert.doesNotMatch(row, /<button/);
    assert.equal(get('ps-update-status').textContent, 'Podkop: up to date  |  Tweaker: newer than repo');
    confirm();
    oldAction();
    assert.equal(requests.length, 0, 'a previous offer cannot install the comparison version');
}

for (const downgrade of [false, true]) {
    const { take, requests, redirects, get, confirm } = fixture();
    const target = downgrade ? '5.0.0' : '5.10.0';
    const offer = {
        tweaker_version: '5.9.9', tweaker_latest: target,
        tweaker_download_url: `https://github.com/InsaniaQuon/luci-app-podkop-tweaker/releases/download/v${target}/luci-app-podkop-tweaker-v${target}.tar.gz`,
        tweaker_sha256: 'ab'.repeat(32)
    };
    const action = downgrade ? 'ps-tweaker-downgrade-btn' : 'ps-tweaker-update-btn';
    take('GET', 'system_info').reply(200, { ...offer, tweaker_sha256: '' });
    assert.equal(get(action).disabled, true);
    get('ps-refresh-info').click();
    take('GET', 'system_info').reply(200, offer);
    assert.equal(get(action).disabled, false);
    get(action).click();
    assert.equal(requests.length, 0, 'cancel must not post');
    get('ps-check-updates').click();
    const stale = take('POST', 'check_updates');
    confirm();
    get(action).click();
    get(action).click();
    const post = take('POST', 'tweaker_git_update'), id = post.form.get('restart_id');
    assert.match(id, /^[0-9a-f]{32}$/);
    assert.deepEqual(Object.fromEntries(post.form), {
        token: 'session', job_id: id, restart_id: id, expected: target,
        download_url: offer.tweaker_download_url, digest: offer.tweaker_sha256,
        ...(downgrade ? { force: '1' } : {})
    });
    post.onerror();
    const job = take('GET', 'job_status');
    assert.deepEqual(Object.fromEntries(job.url.searchParams), { id, operation: 'tweaker_git_update' });
    job.reply(403);
    const verify = () => {
        const xhr = take('GET', 'restart_status');
        assert.equal(xhr.url.searchParams.get('id'), id);
        return xhr;
    };
    verify().reply(403);
    stale.reply(200, { ...offer, tweaker_latest: '5.99.0', checks: {} });
    assert.equal(get(action).disabled, true);
    assert.equal(get('ps-refresh-info').disabled, true);
    assert.equal(redirects.length, 0);
    const retry = get('ps-tweaker-status').child;
    assert.equal(retry.textContent, 'Retry verification');
    retry.click();
    verify().reply(200, { id, state: 'applied', restarted: true, ready: true, command_exit_code: 0,
        before: '27:100', instance: '27:200', installed_version: target, expected_version: target });
    assert.equal(redirects.length, 1);
    assert.equal(redirects[0].searchParams.get('_pt_reload'), id);
    assert.equal(requests.length, 0, 'verification must never replay the update');
}
console.log('PASS: pinned Git offers, explicit downgrade, lost ACK, re-login and read-only Retry verification');

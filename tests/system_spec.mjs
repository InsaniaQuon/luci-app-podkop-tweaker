import assert from 'node:assert/strict';
import { mount } from './view.mjs';

const versions = {
    tweaker_version:'5.1.1',podkop_version:'0.7.24',argon_theme_version:'3.2.1-r1',
    engine:{installed:true,version:'1.14.6-pdk-r30',flavor:'slim',arch:'test'}
};
const offer = {...versions,argon_theme_latest:'3.2.2-r1',argon_theme_update_available:true};
const check = {operation:'check_updates',state:'running',phase:'theme',elapsed:9,mode:'automatic'};
const theme = {operation:'argon_theme_update',state:'running',phase:'luci-theme-argon',elapsed:12};
const checks = Object.fromEntries(['podkop','theme','engine','tweaker'].map(k => [k,{update_available:false}]));

// Refresh during an automatic check previously submitted a second POST.
{
    const f = await mount('system-info',{job:async(operation,id) => ({...check,id,operation})});
    f.get('system_info').reply({...offer,check_due:true});
    f.el('refresh-info').click();
    f.el('check-updates').click();
    f.el('argon-update-btn').click();
    const req = f.post('check_updates'), id = req.form.get('job_id');
    assert(!req.form.has('force'));
    req.reply({id,operation:req.action});
    await Promise.resolve();
    assert.match(f.el('update-status').textContent,/Checking for updates automatically · Argon · 9 s/);
    assert.deepEqual(f.posts,['check_updates']);
    assert.deepEqual(f.requests,[]);
    f.window.emit('pagehide');
    f.tick(300000);
    assert.deepEqual(f.requests,[]);
}

// Both a fresh page and a rejected submission follow the current operation
// across a LuCI outage. The observer never reads someone else's job result.
for (const kind of ['check','install','conflict']) {
    const f = await mount('system-info');
    const read = () => {
        f.tick(1500);
        const req = f.get('system_info');
        assert.equal(req.url.search,'?activity=1');
        return req;
    };
    if (kind === 'conflict') {
        f.get('system_info').reply(offer);
        f.el('argon-update-btn').click();
        f.post('argon_theme_update').reply({error:'System operation in progress',activity:check});
        assert.match(f.el('update-status').textContent,/not started.*Checking for updates/);
        assert.equal(f.el('argon-status').textContent,'');
    } else if (kind === 'check') {
        f.get('system_info').reply({...versions,check_due:true,activity:check});
        assert.match(f.el('update-status').textContent,/Argon · 9 s/);
    } else {
        f.get('system_info').reply({activity:theme});
        assert.match(f.el('update-status').textContent,/Argon Theme update · Installing luci-theme-argon · 12 s/);
    }
    assert(f.el('check-updates').disabled && f.el('refresh-info').disabled);
    read().reply({activity:{...theme,phase:'css',elapsed:17}});
    assert.match(f.el('update-status').textContent,/Applying typography · 17 s/);
    read().reply('',503);
    read().onerror();
    read().reply({activity:{operation:'luci_restart',phase:'theme',state:'restarting',elapsed:2}});
    assert.match(f.el('update-status').textContent,/LuCI restart · Argon Theme · 2 s/);
    read().reply({activity:null});
    const final = f.get('system_info');
    assert.equal(final.url.search,'');
    final.reply({...versions,argon_theme_version:'3.2.2-r1',check_due:true});
    assert.equal(f.el('info-argon').textContent,'3.2.2-r1');
    assert(!f.el('check-updates').disabled && !f.el('refresh-info').disabled);
    assert.doesNotMatch(f.el('update-status').textContent,/confirmed|success|in progress/i);
    f.tick(30000);
    assert.deepEqual(f.posts,kind === 'conflict' ? ['argon_theme_update'] : []);
    assert.deepEqual(f.requests,[]);
}

{
    const f = await mount('system-info');
    f.get('system_info').reply({activity:theme});
    f.tick(1500);
    f.get('system_info').reply('',403);
    assert.match(f.el('sysinfo-error').textContent,/Sign in/);
    assert(!f.el('refresh-info').disabled && f.el('check-updates').disabled);
    f.tick(30000);
    assert.deepEqual(f.requests,[]);
    assert.deepEqual(f.posts,[]);
}

// An unsupported local installation disables only Argon's action. No
// release lookup was attempted for it, even on a manual refresh.
{
    const f = await mount('system-info');
    f.get('system_info').reply(offer);
    f.el('check-updates').click();
    const {theme:unused,...others} = checks;
    await f.finishJob(f.post('check_updates'),{...versions,argon_theme_version:'2.4.8-r1',
        argon_theme_error:'Theme updates require Argon 3.0.0 or later',checks:others});
    assert.match(f.el('info-argon').textContent,/2\.4\.8-r1 .*3\.0\.0/);
    assert(!f.el('info-argon').querySelector('.btn'));
    assert.doesNotMatch(f.el('update-status').textContent,/failed|Argon/);
    assert.deepEqual(f.posts,['check_updates']);
}

// The header describes a release failure, not a failed installation. Stale
// labels cannot authorize any action, even alongside a conflicting old offer.
{
    const f = await mount('system-info');
    f.get('system_info').reply(offer);
    f.el('check-updates').click();
    const req = f.post('check_updates');
    assert.equal(req.form.get('force'),'1');
    const failures = Object.fromEntries(Object.keys(checks).map(k =>
        [k,{error:'GitHub rate limit reached (HTTP 403)',last_version:'3.2.2-r1'}]));
    await f.finishJob(req,{...offer,checks:failures});
    assert.match(f.el('update-status').querySelector('summary').textContent,/Release check failed for all sources\. Installed versions/);
    assert.equal(f.el('update-status').querySelector('pre').textContent.match(/HTTP 403/g).length,4);
    assert.match(f.el('info-argon').textContent,/3\.2\.1-r1 .*3\.2\.2-r1 — stale/);
    assert.match(f.el('info-tweaker').textContent,/5\.1\.1/);
    assert(!f.el('sysinfo-table').querySelector('.btn'));
    f.el('refresh-info').click();
    f.get('system_info').reply({...offer,checks:{...checks,podkop:failures.podkop}});
    assert.match(f.el('update-status').textContent,/failed for Podkop/);
    f.el('argon-update-btn').click();
    assert.equal(f.el('update-status').textContent,'');
    const update = f.post('argon_theme_update'), id = update.form.get('job_id');
    update.reply({id,operation:update.action});
    await Promise.resolve();
    f.get('job_status').reply({...theme,id});
    assert.match(f.el('argon-status').textContent,/Installing luci-theme-argon · 12 s/);
    f.tick(500);
    await Promise.resolve();
    f.get('job_status').reply({...theme,id,operation:'apply_update',elapsed:500});
    assert.doesNotMatch(f.el('argon-status').textContent,/500 s/);
    assert.deepEqual(f.posts,['check_updates','argon_theme_update']);
}

for (const failure of [null,500,200]) {
    const f = await mount('system-info');
    f.get('system_info').reply(offer);
    f.el('refresh-info').click();
    const request = f.get('system_info');
    if (failure) request.reply({error:'Unable to read packages'},failure);
    else request.ontimeout();
    assert.equal(f.el('sysinfo-table').style.display,'');
    assert.match(f.el('info-argon').textContent,/3\.2\.1-r1/);
    assert.match(f.el('sysinfo-error').textContent,/last known versions/);
    assert(f.el('argon-update-btn').disabled && !f.el('refresh-info').disabled);
    f.el('refresh-info').click();
    f.get('system_info').reply(offer);
    assert(!f.el('argon-update-btn').disabled);
    assert.equal(f.el('sysinfo-error').style.display,'none');
    assert.deepEqual(f.posts,[]);
}
console.log('PASS: System Information activity, scoped failures, stale versions and read-only observation across restart');

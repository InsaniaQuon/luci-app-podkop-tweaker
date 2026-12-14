import assert from 'node:assert/strict';
import { mount } from './view.mjs';

{
    const { get, post, el, posts, finishJob } = await mount('system-info');
    get('system_info').reply({
        tweaker_version:'5.0.1', tweaker_latest:'5.0.0', tweaker_sha256:'ab'.repeat(32),
        tweaker_download_url:'https://example.test/previous.tar.gz'
    });
    const oldAction = el('tweaker-downgrade-btn');
    el('check-updates').click();
    await finishJob(post('check_updates'),{
        tweaker_version:'5.0.1', tweaker_classic_version:'4.17.0',
        checks: { podkop:{update_available:false}, tweaker:{update_available:false} }
    });
    const row = el('info-tweaker').innerHTML;
    assert.match(row, /v5\.0\.1 .*Newer than repo v4\.17\.0/);
    assert.doesNotMatch(row, /<button/);
    assert.equal(el('update-status').textContent, 'Podkop: up to date  |  Tweaker: newer than repo');
    oldAction.click();
    assert.deepEqual(posts,['check_updates'],'a previous offer cannot install the comparison version');
}

for (const downgrade of [false, true]) {
    let confirmed = false;
    const { get, post, el, requests, redirects, PT, posts } = await mount('system-info',{confirm:() => confirmed});
    const target = downgrade ? '5.0.0' : '5.10.0';
    const offer = {
        tweaker_version: '5.9.9', tweaker_latest: target,
        tweaker_download_url: `https://github.com/InsaniaQuon/luci-app-podkop-tweaker/releases/download/v${target}/luci-app-podkop-tweaker-v${target}.tar.gz`,
        tweaker_sha256: 'ab'.repeat(32)
    };
    const action = downgrade ? 'tweaker-downgrade-btn' : 'tweaker-update-btn';
    get('system_info').reply({ ...offer, tweaker_sha256: '' });
    assert.equal(el(action).disabled, true);
    el('refresh-info').click();
    get('system_info').reply(offer);
    assert.equal(el(action).disabled, false);
    el(action).click();
    assert.equal(requests.length, 0, 'cancel must not post');
    el('check-updates').click();
    const stale = post('check_updates');
    confirmed = true;
    el(action).click();
    assert.deepEqual(posts,['check_updates'],'a running release check reserves the installation controls');
    const check = {id:stale.form.get('job_id'),operation:stale.action};
    stale.reply(check);
    await Promise.resolve();
    const response = get('job_status');
    response.reply({...check,state:'completed',result:{...offer,checks:{
        podkop:{update_available:false},tweaker:{update_available:!downgrade}
    }}});
    el(action).click();
    el(action).click();
    const apply = post('tweaker_git_update'), id = apply.form.get('restart_id');
    assert.match(id, /^[0-9a-f]{32}$/);
    assert.deepEqual(Object.fromEntries(apply.form), {
        token: PT.csrf, job_id: id, restart_id: id, expected: target,
        download_url: offer.tweaker_download_url, digest: offer.tweaker_sha256,
        ...(downgrade ? { force: '1' } : {})
    });
    apply.onerror();
    await Promise.resolve();
    const job = get('job_status');
    assert.deepEqual(Object.fromEntries(job.url.searchParams), { id, operation: 'tweaker_git_update' });
    job.reply('',403);
    const verify = () => {
        const xhr = get('restart_status');
        assert.equal(xhr.url.searchParams.get('id'), id);
        return xhr;
    };
    verify().reply('',403);
    response.reply({...check,state:'completed',result:{...offer,tweaker_latest:'5.99.0',checks:{}}});
    assert.equal(el(action).disabled, true);
    assert.equal(el('refresh-info').disabled, true);
    assert.equal(redirects.length, 0);
    const retry = el('tweaker-status').querySelector('.ps-restart-retry');
    assert.equal(retry.textContent, 'Retry verification');
    retry.click();
    verify().reply({ id, state: 'applied', restarted: true, ready: true, command_exit_code: 0,
        before: '27:100', instance: '27:200', installed_version: target, expected_version: target });
    assert.equal(redirects.length, 1);
    assert.equal(new URL(redirects[0]).searchParams.get('_pt_reload'), id);
    assert.deepEqual(posts,['check_updates','tweaker_git_update']);
    assert.equal(requests.length, 0, 'verification must never replay the update');
}
{
    const {get,post,el,finishJob,posts,redirects} = await mount('system-info',{info:{showArgon:false}});
    const version = '3.2.1-r2';
    get('system_info').reply({tweaker_version:'5.0.0',argon_theme_version:version,argon_theme_latest:version,argon_theme_update_available:true});
    const button = el('argon-update-btn');
    button.click();
    const first = post('argon_theme_update');
    assert.equal(first.form.get('resume'),'0');
    await finishJob(first,{error:'Reload failed',phase:'rpcd',resume_available:true,details:'fixture failure'},'failed');
    assert.equal(button.textContent,'Resume Theme Update');
    assert.match(button.title,/rpcd/);
    assert.deepEqual(posts,['argon_theme_update']);
    button.click();
    const next = post('argon_theme_update'), id = next.form.get('job_id');
    assert.equal(next.form.get('expected'),version);
    assert.equal(next.form.get('resume'),'1');
    assert.notEqual(id,first.form.get('job_id'));
    await finishJob(next,{success:true,restart_id:id});
    get('restart_status').reply({id,state:'applied',restarted:true,ready:true,command_exit_code:0,
        before:'18:10',instance:'18:11',installed_version:version,expected_version:version});
    assert.equal(redirects.length,1);
}
for (const verified of [false,true]) {
    const {get,post,el,finishJob,requests,posts} = await mount('system-info');
    const version = '1.14.6-pdk-r30';
    get('system_info').reply({tweaker_version:'5.0.0',engine:{installed:true,version,arch:'test',flavor:'full',rollback_version:'1.14.6-pdk-r29'},
        sing_box_tags:'podkop_slim,podkop_full',sing_box_features:'one,two'});
    assert.match(el('info-singbox').textContent,/engine, full/);
    assert.equal(el('info-sb-features').textContent,'one, two');
    el('engine-switch-btn').click();
    el('engine-downgrade-btn').click();
    const swap = post('engine_update');
    assert.equal(swap.form.get('target'),'switch');
    assert.equal(swap.form.get('expected'),version);
    await finishJob(swap,{success:true,version_match:true,flavor_match:true,version_after:version,flavor_after:'slim',
        restarted:true,instance:verified ? '23:31' : '23:30',restart:{previous_running:true,previous_instance:'23:30',
            previous_identity_known:true,command_result_known:true,command_exit_code:0}});
    assert.deepEqual(posts,['engine_update']);
    if (verified) get('system_info');
    else assert.match(el('engine-status').textContent,/not verified/);
    assert.equal(requests.length,0);
}
console.log('PASS: Git pins, downgrade, lost ACK, re-login, read-only Retry, explicit theme Resume and engine proof');

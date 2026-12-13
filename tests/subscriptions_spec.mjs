import assert from 'node:assert/strict';
import { mount } from './view.mjs';

const url = 'https://feed.test/one?a=1&b=2', proxy = {link:'vless://a@one.test:443#blue',name:'blue'};
const subscription = {subscription_url:url,proxy_name:proxy.name,binding_id:'ab-0'};
const section = {name:'fixture',proxy_config_type:'selector',slots:[{index:0,proxy,subscription},
    {index:1,proxy:{link:'vless://b@two.test:443#red',name:'red'}}]};
const state = {sections:[section]};
const owner = {section:section.name,index:'0',previous_binding:'ab-0',previous_url:url,previous_link:proxy.link,previous_name:'blue'};
const page = () => mount('subscriptions');
{
    const f = await page(), {el,get,post,posts,finishJob} = f;
    get('subscription_state').reply(state);
    const button = action => el('subs-content').querySelector('.ps-sub-btn-'+action);
    button('change').click();
    assert.equal(el('sub-url').value,url);
    el('sub-fetch-btn').click();
    const stale = post('subscription_fetch');
    el('sub-cancel').click();
    button('change').click();
    el('sub-url').emit('keydown',{key:'Enter'});
    el('sub-fetch-btn').click();
    const current = post('subscription_fetch');
    stale.reply({success:true,proxies:[{name:'stale',link:'old'}]});
    assert(el('sub-fetch-btn').disabled && !el('sub-proxy-list').textContent);
    current.reply({success:true,proxies:[proxy]});
    const item = el('sub-proxy-list').querySelector('.ps-sub-proxy-item');
    el('sub-url').value = 'https://other.test/';
    item.click();
    assert.match(el('sub-fetch-status').textContent,/Fetch again/);
    el('sub-url').value = url;
    item.click(); item.click();
    const attach = post('subscription_attach');
    assert.deepEqual(Object.fromEntries(attach.form),{...owner,token:f.PT.csrf,job_id:attach.form.get('job_id'),
        subscription_url:url,proxy_name:proxy.name,link:proxy.link});
    el('sub-cancel').click();
    el('subs-refresh').click();
    get('subscription_state').reply(state);
    assert(button('detach').disabled && el('subs-update-all').disabled);
    button('attach').click();
    await finishJob(attach,{success:true,unchanged:true});
    assert.equal(el('sub-modal').style.display,'flex');
    assert.equal(el('sub-url').value,'');
    assert(!el('subs-update-all').disabled);
    get('subscription_state').reply(state);
    el('sub-cancel').click();
    button('detach').click();
    const detach = post('subscription_detach');
    assert.deepEqual(Object.fromEntries(detach.form),{...owner,token:f.PT.csrf});
    detach.ontimeout();
    detach.reply({success:true});
    get('subscription_state').reply(state);
    button('detach').click(); el('subs-update-all').click();
    assert.match(el('global-status').textContent,/result unknown/i);
    assert.deepEqual(posts,['subscription_fetch','subscription_fetch','subscription_attach','subscription_detach']);
}
{
    const {get,post,el} = await page();
    const record = {index:4,name:'old <test>',url,binding:'bb-4'};
    get('subscription_state').reply({sections:[{name:'removed',slots:{},slot_count:0,unresolved:[record]}]});
    const content = el('subs-content');
    assert(!content.querySelector('test'));
    assert.equal(content.querySelectorAll('button').length,1);
    content.querySelector('button').click();
    const detach = post('subscription_detach');
    assert.equal(detach.form.get('unresolved'),'1');
    assert.equal(detach.form.get('index'),'4');
    assert.equal(detach.form.get('previous_binding'),record.binding);
    assert.equal(detach.form.get('previous_link'),'');
    detach.reply({success:true});
    get('subscription_state').reply({section_count:0,sections:{}});
    assert.match(content.textContent,/No proxy sections/);
    assert.match(el('global-status').textContent,/proxy link retained/);
}
{
    const {get,post,el,PT} = await page();
    get('settings_read').reply({error:'Unavailable'});
    el('log-display-count').value = '5';
    el('log-settings-save').click();
    const save = post('settings_save');
    assert.deepEqual(Object.fromEntries(save.form),{token:PT.csrf,log_display_count:'5',log_only:'1'});
    const stale = get('read_update_log');
    save.reply({success:true});
    const header = '10:00 01.01.2026|auto|updated=1|unchanged=0|failed=0|id='+'a'.repeat(32);
    const lines = [header+'|state=pending|service=pending|skipped=0|outcome=pending',
        header+'|state=finished|service=failed|skipped=0|outcome=partial','    <test>detail</test>',
        '10:00 01.01.2026|manual|updated=<test>|unchanged=0|failed=0'];
    get('read_update_log').reply({lines});
    stale.reply({lines:[]});
    el('full-log-btn').click();
    for (const key of ['log-wrap','full-log-body']) {
        const body = el(key);
        assert.equal(body.querySelectorAll('.ps-log-event').length,3);
        assert(!body.querySelector('test'));
        assert.match(body.textContent,/Completion pending/);
        assert.match(body.textContent,/Service restart failed/);
    }
    const old = get('auto_update_status'), snapshot = el('full-log-body').textContent;
    el('subs-refresh').click();
    get('read_update_log').reply({lines:[null]});
    assert.equal(el('full-log-body').textContent,snapshot);
    assert(el('log-error').textContent);
    get('auto_update_status').reply('<html>fixture unavailable</html>',503);
    old.reply({error:'older denial'});
    assert.match(el('auto-status').textContent,/fixture unavailable/);
    assert(!el('auto-status').querySelector('html'));
}
console.log('PASS: Fetch and Attach ownership, busy refresh, lost Detach ACK, removed sections, log-only save and stale reads');

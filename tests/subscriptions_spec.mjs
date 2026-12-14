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
    const {get,post,el} = await page();
    const other = 'https://user:pass@feed.test:8443/group/private-token?key=secret#fragment';
    const saved = 'http://[2001:db8::1]:8080/old-token';
    const urls = [url,other,'https:///bad-token','https://bad host/bad-token'];
    const slots = urls.map((subscription_url,index) => ({index,proxy,subscription:{...subscription,subscription_url}}));
    get('subscription_state').reply({sections:[{...section,slots,unresolved:[{index:1,name:'',url:saved,binding:'bb-1'}]}]});
    const content = el('subs-content');
    assert.deepEqual(content.querySelectorAll('.ps-sub-linked').map(n=>n.textContent),
        ['https://feed.test/...','https://feed.test/...','Subscription URL hidden','Subscription URL hidden']);
    assert.match(content.querySelector('.ps-sub-unresolved').textContent,/http:\/\/\[2001:db8::1\]\/\.\.\./);
    assert.doesNotMatch(content.innerHTML,/private-token|old-token|bad-token|user:pass|secret|8443|fragment|vless/i);
    content.querySelectorAll('.ps-sub-btn-change')[1].click();
    assert.equal(el('sub-url').value,other);
    el('sub-cancel').click();
    assert.equal(el('sub-url').value,'');
    content.querySelector('.ps-sub-unresolved button').click();
    const detach = post('subscription_detach');
    assert.equal(detach.form.get('previous_url'),saved);
    assert.equal(detach.form.get('unresolved'),'1');
    detach.reply({success:true});
    get('subscription_state').reply({sections:[{...section,slots:[slots[1],slots[0]]}]});
    content.querySelector('.ps-sub-btn-update').click();
    const update = post('subscription_attach');
    assert.equal(update.form.get('previous_url'),other);
    assert.equal(update.form.get('index'),'1');
}
{
    const {get,post,el} = await page();
    const initial = get('subscription_state');
    el('subs-refresh').click();
    const first = get('subscription_state');
    el('subs-refresh').click();
    get('subscription_state').reply(state);
    first.reply({sections:[]});
    initial.reply({error:'Old failure'},503);
    assert.equal(el('subs-error').style.display,'none');
    const content = el('subs-content');
    content.querySelector('.ps-sub-btn-detach').click();
    el('subs-refresh').click();
    const before = get('subscription_state');
    post('subscription_detach').reply({success:true});
    get('subscription_state').reply({sections:[]});
    before.reply(state);
    assert.match(content.textContent,/No proxy sections/);
}
{
    const {get,el,post,posts} = await page();
    get('settings_read').reply({auto_update_interval:7,auto_update_start:'05:45',
        auto_update_on_restart:true,log_display_count:5});
    const preview = el('cron-preview'), start = el('opt-start'), interval = el('opt-interval');
    assert.match(preview.textContent,/router time.*05:45, 12:45, 19:45$/);
    for (const [hours,time] of [['7','24:00'],['7','05:60'],['7','5:45'],['0','05:45'],['2.5','05:45']]) {
        interval.value = hours;
        start.value = time;
        start.emit('input');
        el('opt-save').click();
        assert(preview.textContent && !preview.textContent.includes('Daily'));
        assert.equal(el('opt-status').textContent,preview.textContent);
    }
    assert.deepEqual(posts,[]);
    interval.value = '7';
    interval.emit('input');
    el('opt-save').click();
    const sent = post('settings_save').form;
    assert.equal(sent.get('auto_update_start'),'05:45');
    assert.equal(sent.get('auto_update_interval'),'7');
}
for (const order of ['settings-first','log-first','user-first']) {
    const {get,el} = await page();
    const history = () => get('read_update_log').reply({lines:Array.from({length:8},(_,i) =>
        `10:0${i} 01.01.2026|manual|updated=1|unchanged=0|failed=0`)});
    const settings = () => get('settings_read').reply({auto_update_interval:0,auto_update_start:'00:00',
        auto_update_on_restart:false,log_display_count:5});
    const count = el('log-display-count');
    if (order === 'settings-first') settings();
    history();
    if (order === 'user-first') {
        count.value = '15';
        count.emit('change');
    }
    if (order !== 'settings-first') settings();
    assert.equal(count.value,order === 'user-first' ? '15' : '5');
    assert.equal(el('log-wrap').querySelectorAll('.ps-log-event').length,order === 'user-first' ? 8 : 5);
    assert.equal(el('full-log-btn').style.display === 'none',order === 'user-first');
}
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
        assert.equal(body.querySelectorAll('.ps-log-failed').length,1);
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
console.log('PASS: masked feeds, exact slot ownership, busy refresh, lost Detach ACK, removed sections, log-only save and stale reads');

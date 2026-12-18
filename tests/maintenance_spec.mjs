import assert from 'node:assert/strict';
import { mount } from './view.mjs';

const version = '5.3.0', offer = {tweaker_version:version,podkop_version:'0.7.24',
    podkop_latest_version:'0.7.25',update_available:true};
for (const outcome of ['ready','failed','expired']) {
    let consent = false;
    const {get,post,el,finishJob,posts,tick,redirects,requests} = await mount('system-info',{confirm:()=>consent});
    get('system_info').reply(offer);
    const clear = el('clear-cache'), status = el('update-status');
    assert.equal(clear.style.display,'inline-block');
    clear.click();
    assert.deepEqual(posts,[]);
    consent = true;
    clear.click();
    el('update-podkop').click();
    const req = post('clear_cache'), id = req.form.get('restart_id');
    assert.equal(id,req.form.get('job_id'));
    await finishJob(req,{success:true,applied:true,restart_id:id,new_version:version});
    const probe = () => {
        const xhr = get('restart_status');
        assert.equal(xhr.url.searchParams.get('id'),id);
        assert(clear.disabled && el('refresh-info').disabled && !redirects.length);
        return xhr;
    };
    const ready = {id,state:'applied',target:'cache',command_exit_code:0,restarted:true,ready:true,
        before:'18:10',instance:'18:11',installed_version:version,expected_version:version};
    probe().onerror();
    tick(1000);
    if (outcome === 'failed') {
        probe().reply({id,state:'failed',error:'restart failed',command_exit_code:1});
        assert.match(status.textContent,/restart failed/);
        assert(!clear.disabled && !el('refresh-info').disabled && !redirects.length);
    } else {
        for (const bad of [{id:'foreign'},{state:'queued'},{command_exit_code:1},{instance:ready.before},
            {ready:false},{installed_version:'5.2.0',expected_version:'5.2.0'}]) {
            probe().reply({...ready,...bad});
            tick(1000);
        }
        if (outcome === 'expired') {
            probe().reply('<html>login</html>');
            assert.match(status.textContent,/Sign in/);
            status.querySelector('.ps-restart-retry').click();
        }
        probe().reply(ready);
        assert.match(status.textContent,/Operation confirmed/);
        assert.deepEqual(redirects,[`http://router.test/system-info?_pt_reload=${id}`]);
    }
    tick(60000);
    assert.deepEqual(posts,['clear_cache']);
    assert.deepEqual(requests,[]);
}

for (const outcome of ['opened','blocked','failed','invalid']) {
    let consent = false, opens = 0;
    const {window,get,post,el,finishJob,posts,requests} = await mount('system-info',{confirm:()=>consent});
    const navigations = [], popup = {opener:window,closed:false,close() { this.closed = true; },
        location:{replace:url=>navigations.push(url)}};
    window.open = (url,target) => {
        assert.deepEqual([url,target,posts.length],['about:blank','_blank',0]);
        opens++;
        return outcome === 'blocked' ? null : popup;
    };
    get('system_info').reply(offer);
    const button = el('update-podkop'), status = el('update-status');
    assert.equal(button.style.display,'inline-block');
    button.click();
    assert(!opens && !posts.length);
    consent = true;
    button.click();
    button.click();
    assert(opens === 1 && button.disabled && el('clear-cache').disabled);
    const start = post('update_start'), path = `/pt-${'ab'.repeat(16)}/`, url = 'http://router.test:7682'+path;
    if (outcome === 'failed') await finishJob(start,{error:'Cannot start terminal',unknown:true},'failed');
    else await finishJob(start,{success:true,path:outcome === 'invalid' ? '//foreign.test'+path : path});
    assert(!button.disabled && !el('refresh-info').disabled);
    assert.deepEqual(navigations,outcome === 'opened' ? [url] : []);
    if (outcome === 'opened') {
        assert(popup.opener === null && !popup.closed);
        assert.match(status.textContent,/Complete the update there/);
    } else if (outcome === 'blocked') {
        const link = status.querySelector('a');
        assert.equal(link.href,url);
        assert.equal(link.getAttribute('rel'),'noopener');
    } else {
        assert(popup.closed && !status.querySelector('a'));
        assert.match(status.textContent,outcome === 'failed' ? /Cannot start terminal/ : /Terminal unavailable/);
    }
    assert.deepEqual(posts,['update_start']);
    assert.deepEqual(requests,[]);
}
console.log('PASS: Clear Cache restart proof and retry, Podkop terminal consent, popup ownership and failure');

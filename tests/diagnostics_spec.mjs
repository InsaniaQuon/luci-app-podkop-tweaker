import assert from 'node:assert/strict';
import { mount } from './view.mjs';

const log = f => JSON.parse(f.store.get('pt-diag-run-log'));
const paths = ['configured','local'].map((name,i) => ({name,host:`192.0.2.${i+1}`,port:53}));
async function page() {
    const f = await mount('diagnostics');
    f.get('stubby_chain_info').reply({podkop_dns:'127.0.0.53',stubby_listen:'127.0.0.53@53',stubby_running:false,
        resolvers:[{address:'192.0.2.3',tls_auth_name:'dot.test'}]});
    f.get('diag_dns_context').reply({context_id:'ctx',qtype:'A',targets:['node.test'],paths});
    return f;
}

{
    const f = await page(), {el,tick,post,finishJob} = f;
    assert.match(el('chain-content').textContent,/STOPPED/);
    const results = [{source:'first',http_code:503,time_ms:10,status:'FAIL'},
        {source:'<second>',http_code:204,time_ms:13,status:'OK'}];
    el('run-all').click();
    el('leak-run').click();
    await finishJob(post('diag_proxy'),{results});
    assert.equal(log(f)[0].status,'FAIL');
    assert.deepEqual(log(f)[0].data.results,results);
    assert.equal(el('proxy-body').querySelectorAll('tr').length,2);
    assert.equal(el('proxy-body').querySelector('second'),null);
    tick(499);
    assert.deepEqual(f.posts,['diag_proxy']);
    tick(1);
    await finishJob(post('diag_dns'),{results:[{source:'fixture',target:'node.test',status:'OK',ip:''}]});
    assert.match(el('dns-body').textContent,/Invalid DNS response/);
    el('diaglog-download').click();
    const partial = log(f);
    tick(500);
    assert(el('run-all').disabled);
    await finishJob(post('diag_e2e'),{external_ip:'192.0.2.8',status:'OK',http_code:200,time_ms:7});
    assert(!el('run-all').disabled);
    assert.deepEqual(f.posts,['diag_proxy','diag_dns','diag_e2e']);
    assert.deepEqual(log(f).map(entry => entry.status),['FAIL','ERROR','OK']);
    assert.equal(el('e2e-ip').textContent,'192.0.2.8');
    el('diaglog-download').click();
    for (const [i,entries] of [partial,log(f)].entries()) {
        const {name,blob} = f.downloads[i], data = JSON.parse(await blob.text());
        assert.match(name,/-diagnostics-log\.json$/);
        assert.equal(data.format,'pt-diag-run');
        assert.deepEqual(data.entries,entries);
    }
    el('e2e-run').click();
    const late = post('diag_e2e');
    tick(25000);
    late.reply({success:true});
    assert.equal(el('e2e-http').textContent,'—');
    assert.equal(log(f).length,1);
    assert.equal(log(f)[0].status,'ERROR');
    assert.equal(log(f)[0].took_ms,25000);
    assert.deepEqual(f.requests,[]);
}

// These images and provider responses stay entirely inside the fixture.
for (const mode of ['empty','observed','foreign','leave']) {
    const f = await page(), {el,post,finishJob,tick,images} = f;
    const common = {success:true,provider:'bash.ws',scope:'current_browser',id:'synthetic'};
    const hosts = Array.from({length:6},(_,i) => `${i+1}.synthetic.bash.ws`);
    el('leak-run').click();
    await finishJob(post('dns_observation_start'),{...common,hosts});
    assert.deepEqual(images.map(img => img.src),hosts.map(host => `https://${host}/`));
    if (mode === 'leave') {
        f.window.emit('pagehide');
        tick(75000);
        assert.deepEqual(f.posts,['dns_observation_start']);
        assert.deepEqual(log(f),[]);
    } else {
        for (const img of images) img.onerror();
        const attempts = mode === 'empty' ? 3 : 1;
        for (let i=0;i<attempts;i++) {
            tick(i ? 1500 : 1000);
            const read = post('dns_observation_results');
            assert.equal(read.form.get('id'),common.id);
            await finishJob(read,{...common,id:mode === 'foreign' ? 'other' : common.id,
                control_request_scope:'router',control_request_ips:[{ip:'192.0.2.3'}],
                complete:mode !== 'empty',resolvers:mode === 'empty' ? [] : [{ip:'2001:db8::1',asn:'test'}],
                conclusion:'ignored provider verdict'});
        }
        assert.equal(log(f)[0].data.probes_completed,6);
        assert.equal(el('leak-status').textContent,mode === 'observed' ? 'OBSERVATIONS COLLECTED' : 'INCONCLUSIVE');
        assert(!el('leak-detail').textContent.includes('ignored provider verdict'));
        if (mode === 'observed') {
            assert.match(el('leak-upstream').textContent,/2001:db8::1/);
            assert.equal(el('leak-dnsmasq').textContent,'192.0.2.3');
        }
        tick(75000);
        assert.equal(f.posts.length,attempts+1);
    }
    assert(images.every(img => img.src === '' && !img.onload && !img.onerror));
}

{
    const f = await page(), {el,post,finishJob,tick} = f;
    el('probe-run').click();
    const result = {context_id:'ctx',round:1,actual_order:'AB',results:paths.map(({name},i) => ({
        path_name:name,order_position:i+1,status:'ok',execution:{known:true,exit_code:0},
        dns:{rcode:'NOERROR',answers:[{ip:'192.0.2.5',ttl:30}],query_time_ms:5}
    }))};
    await finishJob(post('diag_dns_round'),result);
    tick(1000);
    const second = post('diag_dns_round');
    assert.equal(second.form.get('order'),'BA');
    await finishJob(second,result); // stale first round
    tick(1000);
    await finishJob(post('diag_dns_round'),{error:'Changed',error_code:'context_changed'},'failed');
    tick(300000);
    const [entry] = log(f);
    assert.equal(entry.status,'FAIL');
    assert.equal(entry.data.completion,'context_changed');
    assert.equal(entry.data.rounds[1].transport_error,'Invalid round response');
    assert.equal(entry.data.summary.local.ok,1);
    assert.equal(f.posts.length,3);
    el('probe-run').click();
    const late = post('diag_dns_round');
    el('probe-stop').click();
    await finishJob(late,result);
    assert.equal(log(f)[0].data.completion,'stopped');
    assert.deepEqual(log(f)[0].data.rounds,[]);
}
console.log('PASS: Run All order, partial export, timeout, browser DNS observation, stale and stopped rounds');

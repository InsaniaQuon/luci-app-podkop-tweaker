import assert from 'node:assert/strict';
import { mount } from './view.mjs';

const page = () => mount('import-export',{info:{showArgon:false},backups:{auto_backup_time:'synthetic'}});
const headers = {'Content-Type':'application/octet-stream','Content-Disposition':'attachment; filename="fixture.json"'};
const bytes = new Uint8Array([0,10,128,255]);
const revision = 'ab'.repeat(32);
const checked = (chosen,services={},changes={}) => ({
    available:chosen, chosen, services, revision, conflicts:0, ready:true,
    checks:Object.fromEntries(chosen.map(n=>[n,{ok:true}])), ...changes
});
{
    const {get,el,document,downloads} = await page();
    const backup = document.querySelector('[data-action="backup-auto"]');
    backup.click();
    const tooBig = get('download_backup');
    tooBig.onprogress({loaded:8388609});
    assert(tooBig.aborted && !backup.disabled);
    tooBig.reply(bytes,200,headers);
    backup.click();
    get('download_backup').reply(bytes,200,{...headers,'Content-Disposition':'attachment; filename="../bad"'});
    assert.match(el('backup-download-status').textContent,/Expected a file/);
    assert.deepEqual(downloads,[]);
    el('export-open').click();
    const selected = () => el('export-list').querySelectorAll('input:checked').filter(n=>n!==el('export-wrapper')).map(n => n.value);
    assert.deepEqual(selected(),['tweaker','stubby','podkop','subs','wrapper-fragment','wrapper-finalmask']);
    const wrapper = el('export-wrapper');
    wrapper.checked = false;
    wrapper.emit('change');
    assert.deepEqual(selected(),['tweaker','stubby','podkop','subs']);
    const mask = el('export-list').querySelector('[value="wrapper-finalmask"]');
    mask.checked = true; mask.emit('change');
    assert(wrapper.indeterminate && !wrapper.checked && !selected().includes('wrapper-fragment'));
    el('export-all').click();
    assert.deepEqual(selected(),['tweaker','stubby','podkop','subs','wrapper-fragment','wrapper-finalmask','singbox-uci','singbox']);
    el('export-confirm').click();
    const req = get('export_bundle');
    assert.equal(req.url.searchParams.get('items'),selected().join(','));
    req.reply(new TextEncoder().encode('{"error":"Synthetic read error"}'),500,{'Content-Type':'application/json'});
    assert.match(el('export-download-status').textContent,/Synthetic read error/);
    assert.equal(selected().length,8);
    el('export-confirm').click();
    const late = get('export_bundle');
    el('export-cancel').click();
    el('export-open').click();
    el('export-confirm').click();
    late.reply(bytes,200,headers);
    assert(late.aborted && el('export-confirm').disabled);
    const download = new TextEncoder().encode(JSON.stringify({format:'podkop-tweaker-bundle',version:2,
        items:{podkop:{content:'synthetic'}},omitted:{stubby:{reason:'not_found'}}}));
    get('export_bundle').reply(download,200,headers);
    assert.equal(downloads.length,1);
    assert.equal(downloads[0].name,'fixture.json');
    assert.deepEqual(await downloads[0].blob.bytes(),download);
    assert.match(el('export-report').textContent,/Included 1 of 8.*\nOmitted: .*Stubby config \(not found\)/);
    assert.equal(el('export-modal').style.display,'none');
}

{
    const path = '/tmp/fixture-active.json';
    const {el,post,posts,tick} = await mount('import-export',{backups:{config_path:path}});
    const file = el('import-file'), summary = el('import-summary');
    function review(value) {
        const text = JSON.stringify(value);
        file.files = [{name:'fixture.json',size:text.length,text}];
        file.emit('change');
        el('import-open').click();
    }
    review({outbounds:[]});
    assert(summary.textContent.includes(path));
    const target = el('import-as-select');
    target.value = 'stubby';
    target.emit('change');
    assert.match(summary.textContent,/\/etc\/config\/stubby/);
    assert.doesNotMatch(summary.textContent,/fixture-active|sing-box/);
    el('import-cancel').click();
    review({format:'podkop-tweaker-bundle',version:2,items:{podkop:{},'singbox-uci':{},singbox:{}}});
    assert(el('import-confirm').disabled);
    post('preflight_bundle').reply(checked(['podkop','singbox-uci','singbox'],{podkop:'podkop','singbox-uci':'podkop',singbox:'podkop'}));
    assert(!summary.textContent.includes(path));
    assert.match(summary.textContent,/overwrite.*immediately/);
    assert.equal(summary.children[1].textContent,'Restart after import: Podkop');
    const [podkop,service] = el('import-review-list').querySelectorAll('input');
    podkop.checked = false;
    podkop.emit('change');
    assert(!summary.textContent.includes(path));
    tick(200);
    const late = post('preflight_bundle');
    service.checked = false;
    service.emit('change');
    assert(summary.textContent.includes(path));
    tick(200);
    late.reply(checked(['singbox-uci','singbox']));
    assert(el('import-confirm').disabled);
    post('preflight_bundle').reply(checked(['singbox'],{singbox:'singbox'},{ready:false,checks:{singbox:{ok:false,error:'Invalid file'}}}));
    assert(el('import-confirm').disabled && el('preflight').textContent.includes('Invalid file'));
    assert(!posts.includes('import_bundle'));
}

{
    const {el,post,tick,posts} = await page();
    const text = JSON.stringify({format:'podkop-tweaker-bundle',version:2,
        items:{tweaker:{content:'synthetic'},'wrapper-fragment':{},'wrapper-finalmask':{}}});
    el('import-file').files = [{name:'bundle.json',size:text.length,text}];
    el('import-file').emit('change');
    el('import-open').click();
    const stale = post('preflight_bundle');
    el('import-cancel').click();
    el('import-open').click();
    const names = ['tweaker','wrapper-fragment','wrapper-finalmask'];
    post('preflight_bundle').reply(checked(names));
    stale.reply(checked(['tweaker']));
    const [app,parent,fragment] = el('import-review-list').querySelectorAll('input');
    app.checked = fragment.checked = false;
    fragment.emit('change'); tick(200);
    assert(parent.indeterminate && el('import-confirm').disabled);
    const review = post('preflight_bundle');
    assert.equal(review.form.get('items'),'wrapper-finalmask');
    review.reply(checked(['wrapper-finalmask'],{'wrapper-finalmask':'podkop'},{available:names,conflicts:1}));
    assert(el('import-confirm').disabled && el('replace-row').style.display==='grid');
    el('replace-mode').checked = true; el('replace-mode').emit('change');
    el('import-confirm').click();
    const apply = post('import_bundle');
    assert.equal(apply.form.get('items'),'wrapper-finalmask');
    assert.equal(apply.form.get('replace'),'1');
    assert.equal(apply.form.get('revision'),revision);
    apply.ontimeout();
    el('import-confirm').click();
    assert.equal(posts.filter(n=>n==='import_bundle').length,1);
}

{
    const {el,post,get,requests,tick,posts} = await page();
    get('service_status').reply({running:false});
    get('stubby_service_status').reply({running:false});
    const names = ['stubby','podkop','wrapper-fragment','singbox-uci','singbox'];
    const items = Object.fromEntries(names.map(n=>[n,{}]));
    function open(version) {
        const text = JSON.stringify({format:'podkop-tweaker-bundle',version,items});
        el('import-file').files = [{name:'bundle.json',size:text.length,text}];
        el('import-file').emit('change');
        el('import-open').click();
    }
    for (const version of [1,3,'2']) {
        open(version);
        assert.match(el('import-status').textContent,/unsupported.*Bundle v2/);
        assert.deepEqual(posts,[]);
    }
    open(2);
    const services = Object.fromEntries(names.slice(1).map(n=>[n,'podkop']));
    const response = checked(names,services);
    const warning = 'Stubby is not installed.';
    response.checks.stubby.warning = warning;
    post('preflight_bundle').reply(response);
    assert(!el('import-confirm').disabled && el('preflight').textContent.includes(warning));
    el('import-confirm').click();
    const results = Object.fromEntries(names.map(n=>[n,{ok:true,applied:true,service:services[n] ?? null}]));
    results.stubby.warning = 'Backup skipped: previous configuration failed validation. ' + warning;
    results.stubby.warning_count = 2;
    const podkop = {success:true,restarting:true,verification_required:true,previous_identity_known:true,previous_running:false};
    post('import_bundle').reply({success:true,complete:true,results,restarts:{podkop}});
    tick(2000);
    assert.equal(requests.filter(r=>r.action==='service_status').length,1);
    get('service_status').reply({running:true,pid:'22',instance:'22:21'});
    assert.match(el('import-status').textContent,/5 accepted, 0 failed, 0 skipped, 2 warnings\. .*confirmed/);
    assert.equal(el('import-results').children.length,5);
    assert.match(el('import-results').children[0].textContent,/Backup skipped: .*failed validation\. Stubby is not installed\./);
    assert(!el('import-results').textContent.includes('unconfirmed'));
    assert.equal(el('import-results').textContent.split('new process instance confirmed').length-1,4);
}

{
    const {el,get,post,tick,requests} = await mount('import-export',{backups:{}});
    get('service_status').reply({running:false});
    get('stubby_service_status').reply({running:false});
    const names = ['tweaker','argon','stubby','podkop','subs','wrapper-fragment','wrapper-finalmask'];
    const items = Object.fromEntries(names.map(n=>[n,{}]));
    const text = JSON.stringify({format:'podkop-tweaker-bundle',version:2,items});
    el('import-file').files = [{name:'bundle.json',size:text.length,text}];
    el('import-file').emit('change');
    el('import-open').click();
    const services = {stubby:'stubby',podkop:'podkop','wrapper-finalmask':'podkop'};
    post('preflight_bundle').reply(checked(names,services));
    el('import-confirm').click();
    const results = Object.fromEntries(names.map(n=>[n,{ok:true,applied:true,service:services[n] ?? null}]));
    results['wrapper-fragment'] = {ok:true,unchanged:true,service:null};
    const started = {success:true,restarting:true,verification_required:true,previous_identity_known:true,previous_running:false};
    post('import_bundle').reply({success:true,complete:true,results,restarts:{stubby:started,podkop:started}});
    tick(2000);
    for (const action of ['stubby_service_status','service_status'])
        assert.equal(requests.filter(r=>r.action===action).length,1);
    get('stubby_service_status').reply({running:true,pid:'11',instance:'11:42'});
    get('service_status').reply({running:true,pid:'22',instance:'22:53'});
    const list = el('import-results');
    assert.equal(list.children.length,7);
    assert.equal(list.textContent.match(/Stubby/g).length,1);
    assert.equal(list.children[2].textContent,'✓ Stubby config: saved. New process confirmed.');
    assert.match(el('import-status').textContent,/7 accepted, 0 failed, 0 skipped\. .*confirmed/);
    assert.doesNotMatch(el('import-status').textContent,/warning/i);
}

for (const mode of ['partial','missing','closed']) {
    const {el,get,post,posts,requests,tick} = await page();
    const text = JSON.stringify({format:'podkop-tweaker-bundle',version:2,
        items:{argon:{},singbox:{content:'{}'},'singbox-uci':{},tweaker:{},future:{}}});
    const file = el('import-file');
    file.files = [{name:'fixture.json',size:text.length,text}];
    file.emit('change');
    el('import-open').click();
    post('preflight_bundle').reply(checked(['tweaker','singbox-uci','singbox'],{singbox:'singbox','singbox-uci':'singbox'}));
    const boxes = el('import-review-list').querySelectorAll('input');
    assert.deepEqual(boxes.map(n => n.value),['tweaker','singbox-uci','singbox','future']);
    assert(boxes.at(-1).disabled && !boxes.at(-1).checked);
    el('import-confirm').click(); el('import-confirm').click();
    const req = post('import_bundle');
    assert.equal(req.form.get('items'),'tweaker,singbox-uci,singbox');
    assert.equal(req.form.get('revision'),revision);
    assert.equal(await req.form.get('content_file').text(),text);
    if (mode === 'closed') el('import-cancel').click();
    if (mode === 'missing') {
        req.reply({success:true,results:{tweaker:{ok:true}}});
        assert(file.disabled && el('import-open').disabled);
        assert.match(el('import-status').textContent,/incomplete/);
        el('import-open').click();
    } else {
        const ack = {success:true,restarting:true,verification_required:true,previous_running:true,
            previous_identity_known:true,previous_instance:'17:500'};
        const applied = {ok:true,applied:true,restart:ack};
        req.reply({success:false,partial:true,applied:true,skipped:['argon','future'],
            results:{singbox:applied,'singbox-uci':applied,tweaker:{ok:false,error:'Synthetic conflict'}}});
        assert(file.disabled);
        tick(2000);
        assert.equal(requests.filter(r => r.action === 'singbox_service_status').length,1);
        get('singbox_service_status').reply({running:true,pid:'17',instance:'17:501'});
        assert(!file.disabled);
        assert.match(el('import-status').textContent,/partially applied: 2 accepted, 1 failed, 1 skipped.*confirmed/);
        if (mode === 'closed') assert.equal(el('import-modal').style.display,'none');
        else {
            assert.equal(el('import-results').querySelectorAll('.is-ok').length,2);
            assert.match(el('import-results').textContent,/Synthetic conflict/);
            assert.match(el('import-results').textContent,/skipped: future/);
            assert.doesNotMatch(el('import-results').textContent,/argon/i);
        }
    }
    assert.deepEqual(posts,['preflight_bundle','import_bundle']);
}
console.log('PASS: export reporting, v2-only reviews, stale checks, explicit replacement, incomplete results and shared restart verification');

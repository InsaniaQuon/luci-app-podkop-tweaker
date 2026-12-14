import assert from 'node:assert/strict';
import { mount } from './view.mjs';

const page = () => mount('import-export',{info:{showArgon:false},backups:{auto_backup_time:'synthetic'}});
const headers = {'Content-Type':'application/octet-stream','Content-Disposition':'attachment; filename="fixture.json"'};
const bytes = new Uint8Array([0,10,128,255]);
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
    const selected = () => el('export-list').querySelectorAll('input:checked').map(n => n.value);
    assert.deepEqual(selected(),['podkop','stubby','tweaker','subs']);
    el('export-all').click();
    assert.deepEqual(selected(),['podkop','stubby','singbox','singbox-uci','tweaker','subs']);
    el('export-confirm').click();
    const req = get('export_bundle');
    assert.equal(req.url.searchParams.get('items'),selected().join(','));
    req.reply(new TextEncoder().encode('{"error":"Synthetic read error"}'),500,{'Content-Type':'application/json'});
    assert.match(el('export-download-status').textContent,/Synthetic read error/);
    assert.equal(selected().length,6);
    el('export-confirm').click();
    const late = get('export_bundle');
    el('export-cancel').click();
    el('export-open').click();
    el('export-confirm').click();
    late.reply(bytes,200,headers);
    assert(late.aborted && el('export-confirm').disabled);
    get('export_bundle').reply(bytes,200,headers);
    assert.equal(downloads.length,1);
    assert.equal(downloads[0].name,'fixture.json');
    assert.deepEqual(await downloads[0].blob.bytes(),bytes);
    assert.equal(el('export-modal').style.display,'none');
}

{
    const path = '/tmp/fixture-active.json';
    const {el,posts} = await mount('import-export',{backups:{config_path:path}});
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
    review({format:'podkop-tweaker-bundle',version:1,items:{podkop:{},'singbox-uci':{},singbox:{}}});
    assert(!summary.textContent.includes(path));
    assert.match(summary.textContent,/overwrite.*immediately/);
    assert.equal(summary.children[1].textContent.split('sing-box').length-1,1);
    const [podkop,service] = el('import-review-list').querySelectorAll('input');
    podkop.checked = false;
    podkop.emit('change');
    assert(!summary.textContent.includes(path));
    service.checked = false;
    service.emit('change');
    assert(summary.textContent.includes(path));
    assert.deepEqual(posts,[]);
}

for (const mode of ['partial','missing','closed']) {
    const {el,get,post,posts,requests,tick} = await page();
    const text = JSON.stringify({format:'podkop-tweaker-bundle',version:1,
        items:{argon:{},fragment:{},singbox:{content:'{}'},'singbox-uci':{},tweaker:{},future:{}}});
    const file = el('import-file');
    file.files = [{name:'fixture.json',size:text.length,text}];
    file.emit('change');
    el('import-open').click();
    const boxes = el('import-review-list').querySelectorAll('input');
    assert.deepEqual(boxes.map(n => n.value),['singbox','singbox-uci','tweaker','future']);
    assert(boxes.at(-1).disabled && !boxes.at(-1).checked);
    el('import-confirm').click(); el('import-confirm').click();
    const req = post('import_bundle');
    assert.equal(req.form.get('items'),'singbox,singbox-uci,tweaker');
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
        req.reply({success:false,partial:true,applied:true,skipped:['argon','fragment'],
            results:{singbox:applied,'singbox-uci':applied,tweaker:{ok:false,error:'Synthetic conflict'}}});
        assert(file.disabled);
        tick(2000);
        assert.equal(requests.filter(r => r.action === 'singbox_service_status').length,1);
        get('singbox_service_status').reply({running:true,pid:'17',instance:'17:501'});
        assert(!file.disabled);
        assert.match(el('import-status').textContent,/partially applied: 2 accepted, 1 failed, 0 skipped.*confirmed/);
        if (mode === 'closed') assert.equal(el('import-modal').style.display,'none');
        else {
            assert.equal(el('import-results').querySelectorAll('.is-ok').length,2);
            assert.match(el('import-results').textContent,/Synthetic conflict/);
            assert.doesNotMatch(el('import-results').textContent,/fragment|argon/i);
        }
    }
    assert.deepEqual(posts,['import_bundle']);
}
console.log('PASS: binary downloads, cancellation, hidden bundle items, incomplete results and shared restart verification');

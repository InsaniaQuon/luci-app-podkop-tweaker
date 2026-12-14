import assert from 'node:assert/strict';
import { mount } from './view.mjs';

const current = '5.1.0', digest = 'bc'.repeat(32), limit = 2 ** 21;
const archive = new File([new Uint8Array(limit-2),new Uint8Array([0,255])],'synthetic.tar.gz');
const preview = {success:true,current_version:current,archive_version:current,digest,signature_verified:true,same_version:true,can_update:false};
const page = () => mount('update',{info:{version:current}});
function drop(f,file=archive) {
    f.el('drop-zone').emit('drop',{dataTransfer:{files:[file]}});
}
{
    const f = await page();
    drop(f,new File([archive,'x'],'too-large.tar.gz'));
    assert.match(f.el('update-actions').textContent,/too large/);
    assert.deepEqual(f.posts,[]);
    for (const change of [{signature_verified:undefined},{signature_verified:'true'},{signature_verified:false},
        {digest:''},{digest:digest.toUpperCase()},{same_version:false},{can_update:true},
        {archive_version:'4.17.0'},{current_version:'5.1.1'},{can_update:0}]) {
        drop(f);
        f.post('upload_update').reply({...preview,...change});
        assert.match(f.el('update-actions').textContent,/Invalid update preview/);
        assert.equal(f.document.getElementById('ps-apply-btn'),null);
    }
    drop(f);
    f.post('upload_update').reply({...preview,archive_version:'5.0.9',same_version:false});
    assert.match(f.el('update-actions').textContent,/older/);
    assert.equal(f.document.getElementById('ps-apply-btn'),null);
    assert.equal(f.el('archive-signature').textContent,'Verified');
    assert.equal(f.el('archive-digest').textContent,digest);
    drop(f);
    assert.equal(f.el('archive-signature').textContent,'-');
    assert.equal(f.el('archive-digest').textContent,'-');
    const changed = '09'.repeat(32);
    f.post('upload_update').reply({error:'Cannot verify archive',details:'Missing archive signature',
        signature_verified:false,digest:changed});
    assert.equal(f.el('archive-signature').textContent,'Not verified');
    assert.equal(f.el('archive-digest').textContent,changed);
    assert.match(f.el('update-actions').textContent,/Missing archive signature/);
    assert.equal(f.document.getElementById('ps-apply-btn'),null);
}

for (const reinstall of [false,true]) {
    const f = await page(), target = reinstall ? current : '5.2.0';
    const file = f.el('file-input');
    file.files = [archive];
    file.emit('change');
    drop(f);
    const upload = f.post('upload_update');
    assert(file.disabled && upload.form instanceof FormData);
    assert.deepEqual([...upload.form.keys()],['archive','token']);
    const uploaded = upload.form.get('archive');
    assert.equal(uploaded.name,archive.name);
    assert.deepEqual(await uploaded.bytes(),await archive.bytes());
    upload.reply({...preview,archive_version:target,same_version:reinstall,can_update:!reinstall});
    upload.onerror();
    assert.equal(f.el('archive-signature').textContent,'Verified');
    assert.equal(f.el('archive-digest').textContent,digest);
    const btn = f.el('apply-btn');
    assert.match(btn.textContent,reinstall ? /Reinstall/ : /Update/);
    btn.click(); btn.click(); drop(f);
    const apply = f.post('apply_update'), id = apply.form.get('restart_id');
    assert.deepEqual(Object.fromEntries(apply.form),{token:f.PT.csrf,job_id:id,restart_id:id,digest,expected:target,
        ...(reinstall ? {reinstall:'1'} : {})});
    await f.finishJob(apply,{success:true,restart_id:id,new_version:target});
    const proof = {id,state:'applied',ready:true,restarted:true,before:'41:500',instance:'41:501',
        command_exit_code:0,expected_version:target,installed_version:target};
    for (const change of [{instance:proof.before},{installed_version:'5.0.0'},{expected_version:'5.9.0'},
        {id:'wrong'},{command_exit_code:1},{ready:false}]) {
        f.get('restart_status').reply({...proof,...change});
        assert.equal(f.redirects.length,0);
        f.tick(1000);
    }
    f.get('restart_status').reply('<html>login</html>');
    assert(file.disabled && btn.disabled);
    f.el('apply-status').querySelector('.ps-restart-retry').click();
    const retry = f.get('restart_status');
    assert.equal(retry.url.searchParams.get('id'),id);
    retry.reply(proof);
    assert.equal(new URL(f.redirects[0]).searchParams.get('_pt_reload'),id);
    assert.deepEqual(f.posts,['upload_update','apply_update']);
    assert.equal(f.requests.length,0);
}
{
    const f = await page();
    drop(f);
    f.post('upload_update').reply(preview);
    f.el('apply-btn').click();
    await f.finishJob(f.post('apply_update'),{error:'Staged archive changed'},'failed');
    assert.match(f.el('apply-status').textContent,/archive changed/);
    assert(!f.el('apply-btn').disabled && !f.el('file-input').disabled);
    assert.deepEqual(f.requests,[]);
}
console.log('PASS: Local binary upload limit, invalid previews, update vs reinstall, restart evidence and explicit retry');

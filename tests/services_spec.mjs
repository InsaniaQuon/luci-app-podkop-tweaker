import assert from 'node:assert/strict';
import { mount } from './view.mjs';

const stopped = {running:false}, live = {running:true,pid:'42',instance:'42:10'};
const restart = {success:true,applied:true,restarting:true,verification_required:true,
    previous_running:true,previous_identity_known:true,previous_instance:live.instance};
const failed = {success:false,error:'Command failed',command_exit_code:7,details:'synthetic failure'};
const active = '/tmp/custom.json';
const files = {
    podkop:`config settings 'settings'\n option config_path '${active}'\n# imported\r\n`,
    stubby:"config stubby 'global'\n option manual '0'\n# imported\r\n",
    singbox:'{"outbounds":[], "route":{}}\r\n'
};

for (const [key,text] of Object.entries(files)) {
    const tab = key === 'podkop' ? 'config' : key;
    const prefix = key === 'podkop' ? '' : key+'_';
    const read = `read_${prefix}config`, status = prefix+'service_status', toggle = key+'_service_toggle';
    const delay = key === 'podkop' ? 2000 : 1000;
    {
        const {el,get,post,posts,tick,requests} = await mount(tab);
        const button = el('toggle-btn');
        get(read).reply(text);
        button.click();
        assert.deepEqual(posts,[]);
        get(status).reply(stopped);
        for (const [action,after] of [['start',live],['stop',stopped]]) {
            assert.equal(button.textContent.toLowerCase(),action);
            button.click();
            button.click();
            const command = post(toggle);
            assert.equal(command.form.get('action'),action);
            assert(button.disabled);
            command.reply({success:true,applied:true,requested:action,command_accepted:true,...after});
            tick(delay-1);
            assert(button.disabled && !requests.some(r=>r.action===status));
            tick(1);
            get(status).reply(after);
            assert(!button.disabled);
            assert.equal(el('status-text').textContent,after.running ? 'Running (PID 42)' : 'Stopped');
        }
        button.click();
        post(toggle).reply(failed);
        assert.match(el('config-status').textContent,/Service command failed/);
        get(status).reply(stopped);
        assert(!button.disabled);
        button.click();
        post(toggle).reply({success:false,unknown:true,error:'Requested state not observed',command_exit_code:0});
        get(status).reply(live);
        assert.match(el('config-status').textContent,/result unknown/);
        assert(button.disabled && el('rollback-btn').disabled);
        button.click();
        tick(30000);
        assert.deepEqual(posts,Array(4).fill(toggle));
    }
    {
        const {el,get,post,posts,tick} = await mount(tab);
        get(read).reply(text);
        get(status).reply(live);
        const button = el('toggle-btn'), editor = el('config-editor');
        editor.value = 'draft';
        editor.emit('input');
        button.click();
        const stop = post(toggle);
        assert.equal(stop.form.get('action'),'stop');
        stop.ontimeout();
        stop.reply({success:true,applied:true,running:false});
        get(status).reply(stopped);
        assert.equal(el('status-text').textContent,'Stopped');
        assert.match(el('config-status').textContent,/result unknown/);
        assert.equal(editor.value,'draft');
        assert(button.disabled && el('config-save').disabled && el('rollback-btn').disabled);
        tick(30000);
        assert.deepEqual(posts,[toggle]);
    }

    const action = `import_${prefix}config`;
    for (const outcome of ['new','same','failed','lost']) {
        const {el,get,post,posts,tick,PT} = await mount('import-export',{backups:{config_path:active}});
        get('service_status').reply(live);
        get('stubby_service_status').reply(live);
        const file = el('import-file'), confirm = el('import-confirm'), notice = el('import-status');
        file.files = [{name:'fixture.txt',size:text.length,text}];
        file.emit('change');
        el('import-open').click();
        assert.equal(el('import-as-select').value,key);
        assert(el('import-summary').textContent.includes(key === 'singbox' ? active : '/etc/config/'+key));
        assert.deepEqual(posts,[]);
        confirm.click();
        confirm.click();
        const upload = post(action);
        assert.equal(await upload.form.get('content_file').text(),text);
        assert(file.disabled && confirm.disabled);
        if (outcome === 'lost') {
            upload.ontimeout();
            upload.reply(restart);
            get(status).reply(live);
            assert.match(notice.textContent,/result unknown.*no request was retried/i);
            assert(file.disabled && confirm.disabled && el('import-open').disabled);
        } else if (outcome === 'failed') {
            upload.reply({...failed,applied:true});
            get(status).reply(stopped);
            assert.match(notice.textContent,/configuration saved.*restart unverified/);
            assert.equal(notice.style.color,PT.color('error'));
        } else {
            upload.reply(restart);
            assert.match(notice.textContent,/Verifying service/);
            for (let i=0; i<8; i++) {
                tick(2000);
                const changed = outcome === 'new' && i === 1;
                get(status).reply(changed ? {...live,instance:'42:11'} : live);
                if (changed) break;
                if (i<7) assert(file.disabled && confirm.disabled);
            }
            assert.match(notice.textContent,/configuration imported to disk/);
            assert.match(notice.textContent,outcome === 'new' ? /new process instance confirmed/ : /running, but restart unconfirmed/);
            assert.equal(notice.style.color,PT.color(outcome === 'new' ? 'success' : 'warning'));
            assert(!file.disabled);
        }
        assert.equal(el('import-rollback').style.display === 'inline-block',
            key === 'podkop' && ['failed','same'].includes(outcome));
        tick(30000);
        assert.deepEqual(posts,[action]);
    }
}

const backups = {auto_backup_time:'a',auto_sub_backup_time:'b',stubby_backup_time:'c',singbox_backup_time:'d'};
const downloads = [
    ['auto','download_backup','podkop-auto-backup.conf'],
    ['sub','download_sub_backup','podkop-sub-backup.conf'],
    ['stubby','download_stubby_backup','stubby-backup.txt'],
    ['singbox','download_singbox_backup','singbox-backup.json']
];
for (const [key,action,name] of downloads) {
    const page = await mount('import-export',{backups});
    const buttons = page.document.querySelectorAll('.ps-ie-backup-table [data-action]');
    const button = page.document.querySelector(`[data-action="backup-${key}"]`);
    const bytes = new Uint8Array([0,10,13,128,255]), headers = {'Content-Type':'application/octet-stream',
        'Content-Disposition':`attachment; filename="${name}"`};
    button.click();
    assert.equal(buttons.length,4);
    assert(buttons.every(b=>b.disabled));
    const expired = page.get(action);
    expired.ontimeout();
    assert(buttons.every(b=>!b.disabled));
    assert.match(page.el('backup-download-status').textContent,/timed out/);
    button.click();
    expired.reply(bytes,200,headers);
    assert(!page.downloads.length && button.disabled);
    page.get(action).reply(bytes,200,headers);
    assert.equal(page.downloads[0].name,name);
    assert.deepEqual(await page.downloads[0].blob.bytes(),bytes);
    button.click();
    const pending = page.get(action);
    page.window.emit('pagehide');
    pending.reply(bytes,200,headers);
    assert(pending.aborted && page.downloads.length === 1);
    assert.deepEqual(page.posts,[]);
}
console.log('PASS: service commands, single imports, process transitions, lost replies and all backup buttons');

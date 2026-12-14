import assert from 'node:assert/strict';
import { mount } from './view.mjs';

const ack = {success:true,applied:true,restarting:true,verification_required:true,
    previous_running:true,previous_identity_known:true,previous_instance:'14:30'};
const live = {running:true,pid:'14',instance:'14:30'};
function type(editor,text) { editor.value = text; editor.emit('input'); }
{
    const {el,get,PT} = await mount('config');
    const lines = Array.from({length:2200},(_,i)=>`line ${i}`);
    const original = lines.join('\n');
    get('read_config').reply(original);
    lines[0] = 'first';
    lines[2199] = 'last';
    type(el('config-editor'),lines.join('\n'));
    el('config-diff').click();
    assert.match(el('diff-stats').textContent,/2 added, 2 removed/);
    assert.match(el('diff-body').textContent,/2194 unchanged/);
    el('diff-close').click();
    const changed = lines.map(x=>'new '+x).join('\n');
    type(el('config-editor'),changed);
    el('config-diff').click();
    assert.match(el('diff-stats').textContent,/incomplete/i);
    assert.doesNotMatch(el('diff-body').textContent,/line 500/);
    assert.equal(el('config-editor').value,changed);
    const inserted = PT._diffRows(original,original + '\nextra'.repeat(5000));
    assert.equal(inserted.added,5000);
    assert.match(PT._renderRows(inserted.rows,true),/truncated/);
}
for (const [tab,infix] of [['config',''],['stubby','stubby_'],['singbox','singbox_']]) {
    const read = `read_${infix}config`, save = `save_${infix}config`, status = infix+'service_status';
    const initial = tab === 'singbox' ? '{"outbounds":[]}' : `config ${tab} 'test'\n`;
    for (const [code,body] of [[200,' \n'],[200,'<html>login</html>'],[409,{error:'No configuration'}],[500,{error:'I/O',details:'test'}]]) {
        const {el,get,posts,document} = await mount(tab);
        const request = get(read);
        assert.equal(request.timeout,30000);
        request.reply(body,code);
        request.reply(initial);
        type(el('config-editor'),'unsaved draft');
        document.emit('keydown',{ctrlKey:true,key:'s'});
        for (const name of ['save','diff','undo']) assert(el('config-'+name).disabled);
        assert.match(el('config-status').textContent,/Failed to load/);
        assert.deepEqual(posts,[]);
    }

    const {document,el,get,post,posts,tick} = await mount(tab);
    const editor = el('config-editor'), button = el('config-save');
    const delayedRead = get(status);
    const headers = {'Content-Type':'text/plain'};
    if (tab === 'singbox') headers['X-PT-Config-Path'] = '/tmp/fixture-active.json';
    get(read).reply(initial,200,headers);
    if (tab === 'singbox') assert.equal(el('config-path').textContent,'/tmp/fixture-active.json');
    assert.equal(editor.value,initial);
    const snapshot = initial + '\n' + 'line\n'.repeat(8) + '<fixture> & тест';
    type(editor,snapshot);
    el('config-diff').click();
    assert.match(el('diff-body').innerHTML,/&lt;fixture&gt; &amp;/);
    assert.equal(el('diff-modal').style.display,'flex');
    document.emit('keydown',{key:'Escape',isComposing:true});
    assert.equal(el('diff-modal').style.display,'flex');
    document.emit('keydown',{key:'Escape'});
    assert.equal(el('diff-modal').style.display,'none');
    document.emit('keydown',{ctrlKey:true,key:'s'});
    button.click();
    const write = post(save);
    assert.equal(await write.form.get('content_file').text(),snapshot);
    write.reply(ack);
    assert(!editor.disabled && button.disabled);
    type(editor,'edited during restart');
    delayedRead.reply({...live,instance:'14:29'});
    tick(2000);
    get(status).reply(live);
    assert(button.disabled);
    tick(2000);
    get(status).reply({...live,instance:'14:31'});
    assert.match(el('config-status').textContent,/restarted.*unsaved changes remain/i);
    assert.equal(editor.value,'edited during restart');
    assert(!button.disabled);
    el('config-undo').click();
    assert.equal(editor.value,snapshot);
    assert(button.disabled);

    type(editor,'saved despite restart failure');
    button.click();
    post(save).reply({success:false,applied:true,error:'Service failed',details:'test failure'});
    assert(button.disabled && !el('rollback-btn').disabled);
    get(status).reply({running:false});
    type(editor,'keep this through rollback');
    el('rollback-btn').click();
    post(tab === 'config' ? 'rollback' : 'rollback_'+tab).reply({...ack,previous_running:false,previous_instance:null});
    tick(2000);
    get(status).reply(live);
    get(read).reply(initial);
    assert.equal(editor.value,'keep this through rollback');
    if (tab === 'singbox') assert.equal(el('config-path').textContent,'Active sing-box JSON');
    el('config-undo').click();
    assert.equal(editor.value,initial);
    type(editor,'lost response');
    button.click();
    const lost = post(save);
    lost.ontimeout();
    lost.reply({success:true,unchanged:true});
    type(editor,'latest draft');
    document.emit('keydown',{key:'s',metaKey:true});
    assert(button.disabled && el('rollback-btn').disabled && el('toggle-btn').disabled);
    assert.match(el('config-status').textContent,/result unknown/);
    assert.equal(posts.filter(v => v === save).length,3);
}

for (const [tab,key] of [['config','podkop'],['stubby','stubby']]) {
    const {get,el,post,posts} = await mount(tab);
    const read = key+'_autostart', change = read+'_toggle', button = el('autostart-btn');
    get(read).reply({enabled:false});
    button.click(); button.click();
    const action = post(change);
    assert.equal(action.form.get('action'),'enable');
    action.onerror();
    assert(button.disabled);
    get(read).reply({enabled:true});
    assert.equal(button.textContent,'Autostart: ON');
    assert.match(button.title,/unknown/);
    button.click();
    post(change).reply({success:true,enabled:false});
    get(read).reply({enabled:'0'});
    assert(button.disabled && button.textContent.includes('Unknown'));
    assert.deepEqual(posts,[change,change]);
}

{
    const {get,post,el,tick,posts} = await mount('stubby');
    get('read_stubby_config').reply("config stubby 'global'\n");
    const old = get('stubby_init_check');
    el('initfix-btn').click();
    el('initfix-refresh').click();
    const facts = {check_version:2,status:'unknown',init:{state:'literal',user:'stubby'},
        runtime:{state:'stopped',processes:[],process_count:0},listeners:{state:'none',entries:[],count:0},
        config:{state:'manual',listen_addresses:[],listen_count:0},repair:{available:true,reason:'fixture'}};
    get('stubby_init_check').reply({...facts,listeners:{...facts.listeners,count:1}});
    old.reply(facts);
    assert(el('initfix-apply').disabled);
    el('initfix-refresh').click();
    get('stubby_init_check').reply(facts);
    assert.match(el('initfix-facts').textContent,/Manual YAML/);
    el('initfix-apply').click();
    post('stubby_init_fix').reply({success:true,message:'Already fixed'});
    assert.match(el('stubby-action-status').textContent,/No restart was requested/);
    el('initfix-close').click();
    type(el('config-editor'),'local draft');
    el('params-btn').click();
    el('dns-profiles').open = true;
    el('apply-template-btn').click();
    el('params-close').click();
    el('params-btn').click();
    assert(!el('dns-profiles').open && el('apply-template-btn').disabled);
    const pending = el('apply-template-status').textContent;
    post('apply_recommended_stubby').reply({success:true,applied:true,restarting:false});
    get('read_stubby_config').reply('template snapshot');
    tick(3000);
    assert.equal(el('params-modal').style.display,'flex');
    assert.equal(el('apply-template-status').textContent,pending);
    assert.match(el('stubby-action-status').textContent,/Restart is unconfirmed/);
    assert.equal(el('config-editor').value,'local draft');
    assert.deepEqual(posts,['stubby_init_fix','apply_recommended_stubby']);
}

{
    const {get,el,window,document,PT,tick} = await mount('config');
    get('read_config').reply("config settings 'settings'\n");
    const editor = el('config-editor'), copied = [];
    type(editor,"draft <fixture>\nline two\n");
    editor.focus();
    editor.setSelectionRange(2,7,'backward');
    editor.scrollTop = 90;
    window.navigator.clipboard = {writeText:async () => { throw Error('denied'); }};
    document.execCommand = cmd => {
        assert.equal(cmd,'copy');
        copied.push(document.activeElement.value);
        editor.setSelectionRange(0,0);
        editor.scrollTop = 0;
        return true;
    };
    PT.initCopyButtons();
    const buttons = document.querySelectorAll('[data-pt-copy-for="ps-config-editor"]');
    assert.equal(buttons.length,1);
    const [copy] = buttons;
    copy.emit('pointerdown',{button:0}); copy.emit('pointercancel');
    assert.equal(copy.getAttribute('data-pt-copy-pressed'),'false');
    assert.deepEqual(copied,[]);
    copy.click(); copy.click();
    await Promise.resolve(); await Promise.resolve();
    assert.deepEqual(copied,[editor.value]);
    assert.equal(document.activeElement,editor);
    assert.deepEqual([editor.selectionStart,editor.selectionEnd,editor.selectionDirection,editor.scrollTop],[2,7,'backward',90]);
    assert(!el('config-save').disabled && copy.title === 'Copied');
    tick(2000);
    assert.equal(copy.getAttribute('data-pt-copy-state'),'copy');
    assert.equal(document.querySelector('.ps-copy-fallback'),null);
}
console.log('PASS: three editors, snapshots, rollback, unknown outcomes, autostart, Stubby modal ownership and copy fallback');

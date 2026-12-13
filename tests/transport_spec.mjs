import assert from 'node:assert/strict';
import { mount } from './view.mjs';

const tabs = ['config','stubby','singbox','diagnostics','subscriptions','argon','import-export','system-info','update','about'];
for (const tab of tabs) {
    const {root,document,posts} = await mount(tab);
    assert.deepEqual(root.querySelectorAll('.cbi-tabmenu a').map(a => a.href.split('/').pop()),tabs);
    assert.equal(root.querySelector('li.cbi-tab a').href,`/admin/services/podkop-tweaker/${tab}`);
    assert.equal(document.head.querySelector('link').href,'/static/pt/common.css?v=5.0.0-1');
    assert.deepEqual(posts,[],`opening ${tab} must be read-only`);
}
await assert.rejects(mount('missing'),/Unavailable tab/);
await assert.rejects(mount('about',{info:{version:'4.17.0'}}),/Cannot identify/);
await assert.rejects(mount('import-export',{backups:{error:true}}),/backup metadata/);
assert.deepEqual((await mount('argon',{info:{showArgon:false}})).redirects,['/admin/services/podkop-tweaker/config']);
assert.deepEqual((await mount('config',{detached:true})).requests,[]);
const {PT,post,get,el,root} = await mount('about',{info:{showArgon:false},liveVersion:'5.0.1'});
assert.equal(root.querySelectorAll('.cbi-tabmenu a').length,9);
assert(el('stale-banner').classList.contains('ps-stale-visible'));
assert.match(root.textContent,/Podkop Tweaker v5\.0\.0/);

const payload = {success:false,error:'Synthetic failure',applied:true,unknown:true,partial:true,
    details:'diagnostic\n'.repeat(100),phase:'cleanup',resume_available:true,
    results:{podkop:{restart:{previous_instance:'41:800',command_exit_code:1}}}};
for (const [status,body,kind] of [
    [200,payload,'application'],[503,payload,'http'],[403,'<html>login</html>','http'],
    [200,'<html>login</html>','parse'],[200,[],'parse'],[200,null,'parse'],[200,'true','parse'],
    [200,{results:{ok:true}},null]
]) {
    const replies = [];
    PT.postJson('/admin/services/podkop-tweaker/api/synthetic','action=save',(...args) => replies.push(args),1234);
    const req = post('synthetic');
    assert.equal(req.timeout,1234);
    req.reply(body,status);
    req.ontimeout(); req.onerror(); req.abort();
    assert.equal(replies.length,1);
    const [data,error,xhr] = replies[0];
    assert.equal(xhr,req);
    if (!kind) {
        assert.deepEqual(data,body);
        assert.equal(error,null);
    } else {
        assert.equal(data,null);
        assert.equal(error.kind,kind);
        assert.deepEqual(error.data,body === payload ? payload : undefined);
        if (body === payload) assert(error.applied && error.unknown && error.details === payload.details);
    }
}
for (const end of ['onabort','ontimeout','onerror']) {
    const replies = [];
    PT.getJson(PT.urls.appVersion,(...args) => replies.push(args));
    const req = get('app_version');
    req[end]();
    req.reply({version:'5.0.1'});
    assert.equal(replies.length,1);
    assert.equal(replies[0][0],null);
    assert.equal(replies[0][1],0);
}

for (const end of ['timeout','pagehide','foreign','rejected','partial']) {
    let resolve;
    const rpc = new Promise(done => { resolve = done; });
    const f = await mount('about',{job:() => rpc}), replies = [];
    f.PT.postJson(f.PT.api+'/diag_dns','',(...args) => replies.push(args),2500);
    const req = f.post('diag_dns'), id = req.form.get('job_id');
    if (end === 'rejected') req.reply({error:'Read-only'},403);
    else if (end === 'foreign') req.reply({id:'f'.repeat(32),operation:'diag_proxy'});
    else {
        req.onerror();
        if (end === 'pagehide') f.window.emit('pagehide');
        if (end === 'timeout') f.tick(2500);
        resolve({id,operation:'diag_dns',state:'completed'});
        await rpc;
        if (end === 'partial') f.get('job_status').reply({id,operation:'diag_dns',state:'failed',result:payload});
    }
    f.tick(3000);
    assert.deepEqual(f.posts,['diag_dns']);
    assert.deepEqual(f.requests,[]);
    assert.equal(replies.length,end === 'pagehide' ? 0 : 1);
    if (end === 'pagehide') continue;
    const [data,error] = replies[0];
    assert.equal(data,null);
    if (end === 'rejected') assert.equal(error.kind,'http');
    else if (end === 'partial') assert.deepEqual(error.data,payload);
    else assert(error.unknown && error.job_id === id);
}
console.log('PASS: LuCI tab mounting and visibility, typed transport, lost ACK, RPC expiry and page teardown');

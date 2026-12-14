import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const code = readFileSync('www/luci-static/resources/pt/jobs.js', 'utf8');
const jobs = new Function('baseclass', 'window', code)({ extend: v => v }, new EventTarget());
for (const state of ['interrupted','completed','failed']) {
    let posts = 0, reads = 0, callbacks = 0;
    const PT = {
        api: '/api', newOperationId: () => 'a'.repeat(32),
        postJson(url, params, cb) {
            assert(params.includes('job_id='));
            posts++;
            cb(null, { kind: 'transport' });
        },
        getJson(url, cb) {
            reads++;
            cb({ id: PT.newOperationId(), operation: 'save', state, result: state === 'failed'
                ? { error: 'failed', applied: true } : { success: true } }, 200);
        }
    };
    jobs.install(PT, ['save']);
    PT.postJson('/api/save', '', (data, error) => {
        callbacks++;
        if (state === 'completed') assert.equal(data.success, true);
        if (state === 'failed') assert.equal(error.data.applied, true);
        if (state === 'interrupted') assert.equal(error.unknown, true);
    });
    assert.deepEqual([posts, reads, callbacks], [1, 1, 1]);
}
{
    let posts = 0, reads = 0;
    const id = 'c'.repeat(32);
    const PT = {
        api: '/api', newOperationId: () => id,
        postJson(url, params, cb) { posts++; cb(null, {kind:'transport'}); },
        getJson(url, cb) {
            assert.equal(url, '/api/job_status?operation=apply_update&id='+id);
            reads++;
            cb({id, operation:reads === 1 ? 'clear_cache' : 'apply_update', state:'completed', result:{read:reads}},200);
        }
    };
    jobs.install(PT,['apply_update']);
    const result = await new Promise(resolve => PT.postJson('/api/apply_update','',resolve,3000));
    assert.deepEqual(result,{read:2});
    assert.equal(posts,1);
}
console.log('PASS: lost job ACK, read-only verification and terminal operation ownership');

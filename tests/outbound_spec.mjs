import assert from 'node:assert/strict';
import { mount } from './view.mjs';

const prompts = [];
let accept = true;
const {get,post,el,posts,tick} = await mount('singbox',{confirm:text => { prompts.push(text); return accept; }});
const bar = el('outbound-wrapper'), dialog = el('outbound-dialog');
const button = key => (['apply','close'].includes(key) ? dialog : bar).querySelector(`[data-action="${key}"]`);
const profile = {tcp:[{type:'fragment',packets:'tlshello',length:'11-24'},{type:'fragment',packets:'1-1',length:'100-200'}]};
const mask_presets = {'podkop-engine':profile,'tlshello-0-len':profile,'tlshello-6-98':profile};
const summary = {state:'ON',selected:1,applied:1,temporary:0};
const rows = [
    {section:'test',id:'test:a',name:'a',tag:'a-out',eligible:true,mask:false,fragment:true,wanted:'fragment'},
    {section:'test',id:'test:b',name:'b',tag:'b-out',eligible:true,mask:true,fragment:false,wanted:'mask',
        preset:'podkop-engine',saved_preset:'tlshello-6-98'},
    {section:'test',id:'test:c',name:'c',tag:'c-out',eligible:true,mask:true,fragment:false}
];
const model = {rows,mask_presets,tcp:false,record:true,delay:'500ms',count:3,ready:true,revision:'synthetic',
    per_node:true,mask:summary,fragment:summary};
get('singbox_service_status').reply({running:true,pid:'41',instance:'41:50'});
get('outbound_policy').reply({...model,count:1});
assert(button('mask').disabled && button('fragment').disabled);
button('refresh').click();
get('outbound_policy').reply({...model,ready:false});
button('mask').click();
assert(button('apply').disabled);
button('close').click();
assert.deepEqual(posts,[]);
button('repair').click();
post('outbound_policy_repair').reply({success:true});
get('outbound_policy').reply(model);
button('mask').click();
const selects = dialog.querySelectorAll('.ps-mask-node select');
assert.equal(selects[1].value,'tlshello-6-98');
assert.match(dialog.querySelector('.ps-mask-applied').textContent,/In config: p-engine/);
assert(selects[2].disabled && button('apply').disabled);
selects[0].value = 'tlshello-0-len';
selects[0].emit('change');
accept = false;
button('apply').click();
assert.match(prompts.at(-1),/Replace the other mode/);
assert.deepEqual(posts,['outbound_policy_repair']);
accept = true;
button('apply').click();
const apply = post('outbound_policy_apply');
assert.deepEqual(JSON.parse(apply.form.get('selection')),{mode:'mask',revision:model.revision,replace:true,
    changes:{'test:a':'tlshello-0-len'}});
apply.reply({success:true,previous_running:true,previous_identity_known:true,previous_instance:'41:50'});
get('singbox_service_status').reply({running:true,instance:'41:50'});
assert(button('refresh').disabled);
tick(2000);
get('singbox_service_status').reply({running:true,instance:'41:51'});
assert.match(bar.textContent,/process confirmed/);
get('outbound_policy').reply({...model,revision:'next'});
button('fragment').click();
const boxes = dialog.querySelectorAll('[data-role="nodes"] input');
assert(boxes[0].checked && !boxes[1].checked && boxes[2].disabled);
boxes[1].checked = true;
button('apply').click();
const fragment = post('outbound_policy_apply');
assert.deepEqual(JSON.parse(fragment.form.get('selection')),{mode:'fragment',revision:'next',replace:true,
    ids:['test:a','test:b'],record:true,tcp:false,delay:'500ms'});
fragment.reply({success:false,error:'Restart failed',settings_saved:true});
assert.match(bar.textContent,/Rules saved.*Restart failed/);
assert.deepEqual(posts,['outbound_policy_repair','outbound_policy_apply','outbound_policy_apply']);
console.log('PASS: wrapper repair, saved vs observed preset, explicit replacement, custom mask and restart evidence');

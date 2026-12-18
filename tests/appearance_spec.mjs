import assert from 'node:assert/strict';
import { mount } from './view.mjs';

const {get,post,el,posts,window,document} = await mount('argon',{info:{mode:'dark',uiSize:'17',uiFamily:'Verdana'}});
const html = document.documentElement, dark = () => html.getAttribute('data-pt-dark') === 'true';
assert.equal(html.style['--ps-base-size'],'17px');
assert.equal(html.style['--ps-interface-font'],'Verdana');
assert.equal(html.style['--ps-mono-size'],'15px');
assert(dark());
html.setAttribute('data-argon-mode','light');
assert(!dark());
html.setAttribute('data-argon-mode','normal');
const media = window.matchMedia('(prefers-color-scheme: dark)');
media.matches = true;
media.emit('change');
assert(dark());
html.setAttribute('data-darkmode','false');
html.setAttribute('data-argon-mode','dark');
assert(!dark());
assert.equal(html.getAttribute('data-pt-scheme-source'),'bootstrap');
const settings = {profile:'soft',mono_font_size:'13',mono_font_weight:'400',mono_line_height:'1.6',
    color_success_light:'#00be00',color_success_dark:'#00ff00',color_error_light:'#ff0000',
    color_error_dark:'#ff8080',color_warning_light:'#ff8c42',color_warning_dark:'#ffbd42'};
get('tweaker_appearance').reply({settings:{...settings,mono_font_size:19}});
get('argon_typography').reply({settings:{},stale:'false'});
for (const id of ['appearance-save','colors-reset','argon-save','argon-reset','argon-reinject']) {
    assert(el(id).disabled);
    el(id).click();
}
assert.deepEqual(posts,[]);
el('appearance-retry').click();
get('tweaker_appearance').reply({settings});
el('argon-retry').click();
get('argon_typography').reply({settings:{font_size:'16'},stale:true});
assert(!el('argon-save').disabled && !el('appearance-save').disabled);
assert.equal(html.style.fontSize,undefined);
function preview(id,value) {
    el(id).value = value;
    el(id).emit('input');
}
preview('font-size','18');
assert.equal(html.style.fontSize,'18px');
el('font-family').value = 'Medeo Sans';
el('font-family').emit('change');
assert.match(html.style['--font-family-sans-serif'],/^"Medeo Sans"/);
el('font-family').value = '';
el('font-family').emit('change');
assert.equal(html.style['--font-family-sans-serif'],'');
assert.equal(html.getAttribute('data-pt-preview'),'true');
preview('mono-size','17');
assert.equal(html.style['--ps-mono-size'],'17px');
const color = 'color-success-light-hex';
preview(color,'#abc');
assert(el('appearance-save').disabled);
assert.equal(html.style['--ps-success-light'],settings.color_success_light);
preview(color,'#A1B2C3');
assert.equal(html.style['--ps-success-light'],'#a1b2c3');
el('colors-reset').click();
post('tweaker_appearance_colors_reset').reply({success:true,settings});
assert.equal(el('mono-size').value,'17');
assert.equal(el(color).value,settings.color_success_light);
preview(color,'#112233');
el('appearance-reset').click();
post('tweaker_appearance_reset').reply({success:true,settings});
assert.equal(el('mono-size').value,'13');
assert.equal(el(color).value,'#112233');
assert.equal(html.style.fontSize,'18px');
el('appearance-save').click();
const save = post('tweaker_appearance_save');
assert.equal(save.form.get('color_success_light'),'#112233');
save.ontimeout();
assert(el('appearance-save').disabled && !el('argon-save').disabled);
el('argon-save').click();
const typography = post('argon_typography_save');
assert.equal(typography.form.get('font_size'),'18');
typography.reply({error:'CSS unavailable',applied:true,details:'fixture'});
assert(el('argon-save').disabled && !el('argon-retry').disabled);

for (const action of ['reset','reinject']) {
    let consent = false;
    const {el,get,post,posts,document,PT} = await mount('argon',{confirm:()=>consent});
    const button = el('argon-'+action), root = document.documentElement;
    const operation = action === 'reset' ? 'argon_typography_reset' : 'argon_reinject';
    const status = el('argon-status'), css = el('argon-css-status');
    const current = {settings:{font_size:'16'},stale:true};
    get('tweaker_appearance').reply({settings});
    get('argon_typography').reply(current);
    el('mono-size').value = '17';
    el('mono-size').emit('input');
    assert.notEqual(button.style.display,'none');
    if (action === 'reset') {
        button.click();
        assert.deepEqual(posts,[]);
        consent = true;
    }
    button.click();
    assert(el('argon-save').disabled && el('argon-reset').disabled && el('argon-reinject').disabled);
    assert(!el('appearance-save').disabled);
    const interrupted = post(operation);
    interrupted.ontimeout();
    interrupted.reply({success:true,stale:false});
    assert.match(status.textContent,/Retry the settings read/);
    assert.match(css.textContent,/unknown/);
    button.click();
    assert.deepEqual(posts,[operation]);
    el('argon-retry').click();
    get('argon_typography').reply(current);
    el('font-size').value = '19';
    el('font-size').emit('input');
    button.click();
    const retry = post(operation);
    assert.deepEqual([...retry.form.keys()],['token']);
    retry.reply({success:true,stale:true});
    if (action === 'reset') {
        assert.match(status.textContent,/Typography reset/);
        assert.equal(root.getAttribute('data-pt-preview'),'false');
        assert.equal(root.style.fontSize,'');
        assert(button.disabled && !el('argon-retry').disabled);
        el('argon-retry').click();
        get('argon_typography').reply({settings:{font_family:'',font_size:'16'},stale:true});
        assert.equal(el('font-family').value,'');
        assert(!button.disabled);
    } else {
        assert.match(status.textContent,/not confirmed/);
        assert.equal(status.style.color,PT.color('warning'));
        assert.equal(button.style.display,'inline-block');
        button.click();
        post(operation).reply({success:true,stale:false});
        assert.equal(button.style.display,'none');
        assert.equal(css.textContent,'CSS installed');
        assert.equal(root.style.fontSize,'19px');
    }
    assert.equal(root.style['--ps-mono-size'],'17px');
    assert.deepEqual(posts,Array(action === 'reset' ? 2 : 3).fill(operation));
}
console.log('PASS: live scheme precedence, typed settings, independent previews, resets, reinjection and failed writes');

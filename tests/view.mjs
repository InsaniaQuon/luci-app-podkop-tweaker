// Small, synchronous DOM for LuCI event/transport tests. Resolve controls in
// the actual page markup. No browser profile, clipboard, timers or network.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const decode = s => s.replace(/&(?:amp|lt|gt|quot|#39|#\d+);/g, e =>
    ({ '&amp;':'&', '&lt;':'<', '&gt;':'>', '&quot;':'"' })[e] ?? String.fromCodePoint(+e.slice(2,-1)));
const escape = s => s.replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;');

class Element {
    constructor(tag, doc) {
        this.tagName = tag.toUpperCase();
        this.ownerDocument = doc;
        this.children = [];
        this.attributes = {};
        this.dataset = {};
        this.listeners = new Map();
        this.className = this.value = this.text = '';
        this.checked = this.disabled = false;
        this.style = {
            backgroundColor: 'rgba(0,0,0,0)',
            setProperty(k,v) { this[k] = v; },
            getPropertyValue(k) { return this[k] ?? ''; }
        };
        this.classList = {
            contains: name => this.className.split(/\s+/).includes(name),
            add: name => { if (!this.classList.contains(name)) this.className += ' ' + name; },
            remove: name => { this.className = this.className.split(/\s+/).filter(n => n !== name).join(' '); }
        };
    }
    setAttribute(k,v) {
        this.attributes[k] = String(v);
        if (k === 'class') this.className = v;
        if (['id','type','value','href','name'].includes(k)) this[k] = String(v);
        if (['disabled','checked','hidden','selected'].includes(k)) this[k] = true;
        if (k === 'style') this.style.display = /display:\s*([^;]+)/.exec(v)?.[1] ?? '';
        this.attributeObserver?.(k);
    }
    getAttribute(k) { return this.attributes[k] ?? (k === 'type' ? this.type : null); }
    get options() { return this.children.filter(n => n.tagName === 'OPTION'); }
    get firstChild() { return this.children[0] ?? null; }
    get nextSibling() { return this.parentNode.children[this.parentNode.children.indexOf(this)+1] ?? null; }
    get isConnected() { return this.ownerDocument.contains(this); }
    contains(n) { return !!n && (n === this || this.contains(n.parentNode)); }
    insertBefore(child, ref) {
        child.parentNode?.removeChild(child);
        child.parentNode = this;
        const index = ref ? this.children.indexOf(ref) : this.children.length;
        assert(index >= 0);
        this.children.splice(index,0,child);
        if (child.tagName === 'OPTION' && (child.selected || this.options.length === 1)) this.value = String(child.value);
        return child;
    }
    appendChild(child) { return this.insertBefore(child,null); }
    replaceChildren(...nodes) {
        this.textContent = '';
        for (const node of nodes) this.appendChild(node);
    }
    removeChild(child) {
        assert.equal(child.parentNode,this);
        this.children.splice(this.children.indexOf(child),1);
        child.parentNode = null;
    }
    replaceWith(...nodes) {
        for (const node of nodes) this.parentNode.insertBefore(node,this);
        this.parentNode.removeChild(this);
    }
    replaceChild(node,prev) { prev.replaceWith(node); }
    get textContent() { return this.text + this.children.map(n => n.textContent).join(''); }
    set textContent(value) {
        for (const n of this.children) n.parentNode = null;
        this.children = [];
        this.text = String(value ?? '');
        this.markup = null;
    }
    get innerHTML() { return this.markup ?? escape(this.textContent); }
    set innerHTML(html) {
        this.textContent = '';
        this.markup = html;
        let parent = this;
        // Only the explicit tags and quoted attributes used in these views.
        for (const [part] of html.matchAll(/<!--[\s\S]*?-->|<\/?[\w-]+(?:[^>"']|"[^"]*"|'[^']*')*>|[^<]+/g)) {
            if (part.startsWith('<!--')) continue;
            if (part.startsWith('</')) { parent = parent.parentNode ?? this; continue; }
            if (!part.startsWith('<')) { parent.text += decode(part); continue; }
            const name = /^<([\w-]+)/.exec(part)[1], node = this.ownerDocument.createElement(name);
            for (const [,key,a,b] of part.slice(name.length+1).matchAll(/([\w:-]+)(?:="([^"]*)"|='([^']*)')?/g))
                node.setAttribute(key,decode(a ?? b ?? ''));
            parent.appendChild(node);
            if (!part.endsWith('/>') && !['input','br','hr','img','link'].includes(name)) parent = node;
        }
    }
    matches(selector) {
        const parts = selector.split(/\s+/), token = parts.pop();
        const m = /^([\w-]*)(?:([.#])([\w-]+))?(?:\[([\w-]+)(?:~?="([^"]*)")?\])?(:checked)?$/.exec(token);
        assert(m, `Unsupported fixture selector: ${token}`);
        if (m[1] && this.tagName !== m[1].toUpperCase() || m[2] === '.' && !this.classList.contains(m[3]) ||
            m[2] === '#' && this.id !== m[3] || m[6] && !this.checked) return false;
        if (m[4] && (this.getAttribute(m[4]) == null || m[5] != null && this.getAttribute(m[4]) !== m[5])) return false;
        return !parts.length || !!this.parentNode?.closest(parts.join(' '));
    }
    closest(s) { return this.matches(s) ? this : this.parentNode?.closest(s); }
    querySelectorAll(s) {
        const selectors = s.split(/,\s*/), result = [];
        function visit(node) {
            for (const child of node.children) {
                if (selectors.some(selector => child.matches(selector))) result.push(child);
                visit(child);
            }
        }
        visit(this);
        return result;
    }
    querySelector(s) { return this.querySelectorAll(s)[0] ?? null; }
    getElementsByTagName(tag) { return this.querySelectorAll(tag); }
    addEventListener(type,fn) {
        if (!this.listeners.has(type)) this.listeners.set(type,new Set());
        this.listeners.get(type).add(fn);
    }
    removeEventListener(type,fn) { this.listeners.get(type)?.delete(fn); }
    emit(type,props={}) {
        const event = { type, target:this, preventDefault() { this.defaultPrevented = true; },
            stopPropagation() { this.stopped = true; }, ...props };
        for (let node = this; node && !event.stopped; node = node.parentNode) {
            node['on'+type]?.(event);
            for (const fn of node.listeners.get(type) ?? []) fn.call(node,event);
        }
        return event;
    }
    click() { if (!this.disabled) this.emit('click'); }
    focus() { this.ownerDocument.activeElement = this; }
    select() { this.setSelectionRange(0,this.value.length); }
    setSelectionRange(start,end,direction) {
        this.selectionStart = start; this.selectionEnd = end; this.selectionDirection = direction;
    }
    setCustomValidity(message) { this.validationMessage = message; }
}

function clock() {
    const tasks = new Map();
    let time = Date.UTC(2026,0,1), id = 0;
    return {
        Date: class extends Date {
            constructor(...args) { super(...(args.length ? args : [time])); }
            static now() { return time; }
        },
        setTimeout(fn,ms) { tasks.set(++id,{fn,at:time+ms}); return id; },
        clearTimeout(key) { tasks.delete(key); },
        tick(ms) {
            const end = time + ms;
            for (;;) {
                const next = [...tasks].sort((a,b) => a[1].at-b[1].at)[0];
                if (!next || next[1].at > end) break;
                time = next[1].at;
                tasks.delete(next[0]);
                next[1].fn();
            }
            time = end;
        }
    };
}

export async function mount(tab, opts={}) {
    const info = { version:'5.2.0', revision:2, showArgon:true, ...opts.info };
    const document = new Element('document'), window = new Element('window'), media = new Element('media');
    const requests = [], posts = [], images = [], downloads = [], redirects = [], store = new Map();
    const location = Object.assign(new URL(`http://router.test/${tab}`),
        { replace:url => redirects.push(url), reload:() => redirects.push('reload') });
    const time = clock(), token = 'synthetic+token&1', base = '/admin/services/podkop-tweaker';
    const sessionStorage = { getItem:k => store.get(k), setItem:(k,v) => store.set(k,v) };
    class MutationObserver {
        constructor(callback) { this.callback = callback; }
        observe(node,options) {
            node.attributeObserver = key => { if (options.attributeFilter?.includes(key)) this.callback(); };
        }
    }
    Object.assign(window,time,{ location, navigator:{}, confirm:opts.confirm ?? (() => true), getComputedStyle:n => n.style,
        MutationObserver, matchMedia:() => media });
    document.createElement = tag => new Element(tag,document);
    document.createTextNode = value => Object.assign(document.createElement('text'),{textContent:value});
    document.getElementById = id => document.querySelector('#'+id);
    document.documentElement = document.appendChild(document.createElement('html'));
    for (const tag of ['body','head']) document[tag] = document.documentElement.appendChild(document.createElement(tag));
    function E(tag,attrs={},children=[]) {
        const el = document.createElement(tag);
        for (const [k,v] of Object.entries(attrs)) typeof v === 'function' ? el.addEventListener(k,v) : el.setAttribute(k,v);
        for (const n of [children].flat()) el.appendChild(typeof n === 'string' ? document.createTextNode(n) : n);
        return el;
    }
    class XHR {
        headers = {};
        open(method,path) {
            this.method = method;
            this.url = new URL(path,location.href);
            assert.equal(this.url.origin,'http://router.test');
            assert(this.url.pathname.startsWith(base+'/api/'),path);
            this.action = this.url.pathname.split('/').pop();
        }
        setRequestHeader(k,v) { this.headers[k] = v; }
        getResponseHeader(k) { return this.responseHeaders?.[k] ?? null; }
        send(body) {
            if (this.method === 'POST') {
                this.form = body instanceof FormData ? body : new URLSearchParams(body);
                assert.deepEqual(this.form.getAll('token'),[token]);
                assert.equal(this.headers['Content-Type'],body instanceof FormData ? undefined : 'application/x-www-form-urlencoded');
                posts.push(this.action);
            }
            requests.push(this);
        }
        abort() { this.aborted = true; this.onabort?.(); }
        reply(value,status=200,headers={}) {
            this.status = status;
            this.responseHeaders = headers;
            if (value instanceof Uint8Array) this.response = value.slice().buffer;
            else this.responseText = typeof value === 'string' ? value : JSON.stringify(value);
            this.onload();
        }
    }
    function take(method,action) {
        const i = requests.findIndex(r => r.method === method && r.action === action);
        assert(i >= 0, `Missing ${method} ${action}; pending: ${requests.map(r => r.action)}`);
        return requests.splice(i,1)[0];
    }
    const get = name => take('GET',name), post = name => take('POST',name);
    const el = id => {
        const node = document.getElementById('ps-'+id);
        assert(node, `Missing #ps-${id} on ${tab}`);
        return node;
    };
    let frame, PT;
    const L = {env:{requestpath:[...base.slice(1).split('/'),tab],token,media:'argon'},url:(...parts) => '/'+parts.join('/'),
        resource:name => '/static/'+name, require:name => load(name.replaceAll('.','/'))};
    const rpc = { declare:({method}) => method === 'identity' ? async () => info : (opts.job ?? (async () => null)) };
    const baseclass = {extend:v => v};
    const bindings = {window,document,L,E,rpc,location,baseclass,view:baseclass,sessionStorage,confirm:window.confirm,MutationObserver,
        ...time,XMLHttpRequest:XHR,requestAnimationFrame:fn => { frame = fn; },
        Image:class { constructor() { images.push(this); } },
        FileReader:class { readAsText(file) { this.result = file.text; this.onload(); } },
        fetch:async (url,options) => {
            assert.equal(url,base+'/api/backup_info');
            assert.equal(options.cache,'no-store');
            return {ok:!opts.backups?.error,json:async () => opts.backups ?? {}};
        }};
    function load(name) {
        const code = readFileSync(`www/luci-static/resources/${name}.js`,'utf8');
        return new Function(...Object.keys(bindings),code)(...Object.values(bindings));
    }
    const common = load('pt/common');
    bindings.common = {initialize(ctx) {
        common.initialize(ctx);
        PT = ctx;
        PT.downloadBlob = (name,blob) => downloads.push({name,blob});
    }};
    bindings.jobs = load('pt/jobs');
    const main = load('view/pt/main'), data = await main.load();
    const root = main.render(data);
    if (!opts.detached) document.body.appendChild(root);
    frame?.();
    if (data && !opts.detached) {
        assert(PT, `View did not mount: ${tab}`);
        get('app_version').reply({version:opts.liveVersion ?? info.version});
    }
    // Let the real adapter resolve its lightweight RPC observation and then
    // send the authoritative HTTP result for this specific operation ID.
    async function finishJob(xhr,result,state='completed') {
        const id = xhr.form.get('job_id'), operation = xhr.action;
        assert.match(id,/^[a-f0-9]{32}$/);
        xhr.reply({id,operation,accepted:true});
        await Promise.resolve();
        const read = get('job_status');
        assert.deepEqual(Object.fromEntries(read.url.searchParams),{operation,id});
        read.reply({id,operation,state,result});
    }
    return { document,window,root,PT,el,requests,posts,get,post,finishJob,redirects,images,downloads,store,tick:time.tick };
}

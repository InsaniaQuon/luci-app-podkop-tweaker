'use strict';
import request from 'luci.http';
const transport = require('pt.transport'), api = require('pt.api'), io = require('pt.io');
const check = loadfile('tests/checks.uc')();
const form = 'application/x-www-form-urlencoded', multi = 'multipart/form-data; boundary=fixture';
const read = ['read'], access = ['read','write'];
let calls = 0, chunks = 0;

// Exercise the LuCI parser and real route descriptors, replacing only the final
// writer. A rejection must not hand even a partial file to an operation.
function send(action, opt) {
	const body = opt.body ?? '', methods = { ...api };
	let offset = 0, output = '';
	chunks = 0;
	if (opt.run && methods[action]) methods[action] = { ...methods[action], run: p => { calls++; return opt.run(p); } };
	const http = request({
		REQUEST_METHOD:opt.verb ?? 'POST', QUERY_STRING:opt.query ?? '',
		CONTENT_TYPE:opt.mime ?? form, CONTENT_LENGTH:opt.size ?? length(body)
	}, () => {
		if (offset >= length(body)) return null;
		chunks++;
		const data = substr(body,offset,opt.chunk ?? 8179);
		offset += length(data);
		return data;
	}, s => { output += s; });
	const ctx = { authsession:opt.session ?? 'fixture', authtoken:'test+token',
		authacl:{ 'access-group':{ 'luci-app-podkop-tweaker-v5':opt.acl ?? access } } };
	transport.handle(http,ctx,methods,opt.args ?? [action]);
	http.close();
	const end = index(output,'\r\n\r\n'), headers = lc(substr(output,0,end));
	assert(end > 0 && index(headers,'cache-control: no-store') >= 0);
	const raw = substr(output,end+4);
	return { headers, raw, data:index(headers,'application/json') >= 0 ? json(raw) : null };
}
function denied(code, name, opt) {
	const before = calls;
	const response = send(name,{ run:() => ({success:true}), ...opt });
	assert(response.data?.status === code && response.data.error && calls === before, `Expected ${code}: ${name}`);
	assert(index(response.headers,`status: ${code} `) >= 0 && index(response.headers,'content-disposition:') < 0);
}

const encoded = 'token=test%2Btoken&action=enable', toggle = 'podkop_autostart_toggle';
const observe = {verb:'GET',query:'activity=1',acl:read};
denied(403,'system_info',{...observe,session:''});
const idle = send('system_info',observe);
assert(length(idle.data) === 1 && exists(idle.data,'activity') && idle.data.activity == null);
const jobs = require('pt.jobs'), key = io.randomID();
assert(jobs.admit('releases',key,'check_updates',{force:'1'},() => true).accepted);
const busy = send('system_info',observe);
assert(busy.data.activity.operation === 'check_updates' && busy.data.activity.mode === 'manual' &&
	busy.data.activity.state === 'queued' && index(busy.raw,key) < 0);
assert(jobs.work('releases',key,{check_updates:{lane:'releases',timeout:210,run:() => ({success:true})}}).result.success);
for (let name, route in api) {
	if (!route.post) continue;
	denied(403,name,{ acl:read,body:encoded });
	assert(!chunks);
	denied(405,name,{ verb:'GET' });
}
denied(403,toggle,{ acl:['write'],body:encoded });
denied(403,toggle,{ session:'',body:encoded });
denied(404,toggle,{ args:[toggle,'extra'] });
denied(404,'missing',{ verb:'GET' });
denied(405,'app_version',{ body:encoded });
denied(400,toggle,{ body:encoded,query:'action=disable' });
denied(400,toggle,{ body:encoded,size:length(encoded)+1 });
denied(415,toggle,{ body:encoded,mime:'text/plain' });
denied(413,toggle,{ body:encoded,size:102401 });
assert(!chunks);
for (let body in ['action=enable','token=invalid',encoded+'&token=other'])
	denied(403,toggle,{body});
denied(400,toggle,{body:encoded+'&action=disable'});
const posted = send(toggle,{ body:encoded,run:p => p });
assert(calls === 1 && posted.data.action === 'enable' && !exists(posted.data,'token'));
const failure = send(toggle,{ body:encoded,run:() => die('synthetic write error') });
assert(failure.data.status === 500 && failure.data.unknown && failure.data.details === 'synthetic write error');

function part(name, value, file) {
	return `--fixture\r\nContent-Disposition: form-data; name="${name}"` +
		(file ? '; filename="synthetic.bin"' : '') + '\r\n\r\n' + value + '\r\n';
}
const token = part('token','test+token'), end = '--fixture--\r\n', file = part('archive','abc',true);
const upload = 'upload_update';
denied(415,upload,{body:encoded});
denied(413,upload,{body:file,mime:multi,size:2097152+8193});
assert(!chunks);
for (let raw in [part('content_file','abc',true),file+file,part('archive','abc'),part('archive','',true),
	file+part('other','extra',true)]) denied(400,upload,{mime:multi,body:token+raw+end,chunk:7});
denied(403,upload,{mime:multi,body:file+end});
for (let name, limit in {save_config:1048576,save_stubby_config:1048576,save_singbox_config:2097152,
	upload_update:2097152,preflight_bundle:4194304,import_bundle:4194304}) {
	const field = name == upload ? 'archive' : 'content_file';
	const sample = '\x00\xff\r\n' + check.bytes(limit-4);
	const body = part(field,sample,true) + token + end;
	const before = calls;
	const ok = send(name,{mime:multi,body,run:p => ({exact:p.content === sample && length(p) == 1})});
	assert(ok.data?.exact && calls == before + 1,name);
	denied(413,name,{mime:multi,body:token+part(field,sample+'x',true)+end});
}

const path = '/etc/config/podkop';
denied(404,'download_backup',{verb:'GET',run:null});
io.exclusive(path,' \n');
denied(409,'export_config',{verb:'GET',run:null});
const data = 'synthetic\r\n\r\n\x00\xff\n';
io.publish(path,data,' \n');
const attachment = send('export_config',{verb:'GET',acl:read});
assert(attachment.raw === data && index(attachment.headers,'application/octet-stream') >= 0);
assert(index(attachment.headers,`content-length: ${length(data)}`) >= 0);
assert(index(attachment.headers,'attachment; filename="podkop-config-export.conf"') >= 0);
const plain = send('read_config',{verb:'GET',acl:read});
assert(plain.raw === data && index(plain.headers,'text/plain') >= 0 && index(plain.headers,'attachment') < 0);
assert(index(plain.headers,'x-pt-config-path:') < 0);

const active = '/tmp/fixture-active.json', content = '{"outbounds":[]}\n';
const podkop = `config settings 'settings'\n option config_path '${active}'\n`;
const service = `config sing-box 'main'\n option conffile '${active}'\n`;
io.publish(path,podkop,data);
io.exclusive('/etc/config/sing-box',service);
io.exclusive(active,content);
const editor = send('read_singbox_config',{verb:'GET',acl:read});
assert(editor.raw === content && index(editor.headers,`x-pt-config-path: ${active}`) >= 0);
const download = send('export_singbox_config',{verb:'GET',acl:read});
assert(download.raw === content && index(download.headers,'x-pt-config-path:') < 0);
const settings = '/etc/config/podkop-tweaker';
io.exclusive(settings,"config settings 'settings'\n option show_argon_tab '0'\n");
const pack = send('export_bundle',{verb:'GET',query:'items=tweaker%2Cwrapper-fragment',acl:read});
const dataSet = io.decode(pack.raw);
assert(dataSet.version === 2 && length(dataSet.items) === 2 && dataSet.items['wrapper-fragment']);
assert(index(pack.headers,`content-length: ${length(pack.raw)}`) >= 0);
const uploadPart = token + part('items','tweaker') + part('content_file',pack.raw,true);
const review = send('preflight_bundle',{mime:multi,body:uploadPart+end,chunk:13}).data;
assert(review.ready && length(review.revision) === 64 && !io.stat(settings+'.bundle-backup'));
const missing = send('import_bundle',{mime:multi,body:uploadPart+end}).data;
assert(missing.error && !missing.applied && !io.stat(settings+'.bundle-backup'));
const result = send('import_bundle',{mime:multi,body:uploadPart+part('revision',review.revision)+end}).data;
assert(result.complete && result.results.tweaker.ok && io.read(settings+'.bundle-backup',1024) === dataSet.items.tweaker.content);
io.publish('/etc/config/sing-box',replace(service,active,'/tmp/other.json'),service);
const mismatch = send('read_singbox_config',{verb:'GET',acl:read});
assert(mismatch.data?.status === 500 && index(mismatch.headers,'x-pt-config-path:') < 0);
io.publish(path,check.bytes(1048577),podkop);
denied(500,'export_config',{verb:'GET',run:null});
print('PASS: LuCI method/ACL gates, CSRF, exact multipart caps, handler isolation and binary downloads\n');

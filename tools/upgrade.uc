'use strict';
// v2.0.0 | Pinned Terminal installer. Load only authenticated bootstrap modules.
import * as fs from 'fs';
import { cursor } from 'uci';
import { sha256 } from 'digest';

const repo = 'InsaniaQuon/luci-app-podkop-tweaker';
const key = 'untrusted comment: Podkop Tweaker 5.x release index\nRWSUWis0o378KI2uXNQ2YpNrLmIih+o5UWpg+Evdj+Y7vS1uHyUjFV8H\n';
const kit = '/root/pt-tweaker-upgrade', home = '/etc/podkop-tweaker-v5';
const action = ARGV[0] ?? 'install', id = hexenc(fs.readfile('/dev/urandom',16));
assert(action in ['install','dry-run'] && match(id,/^[a-f0-9]{32}$/),'Invalid install request');

function stat(path) {
	fs.error();
	const st = fs.lstat(path);
	assert(st || fs.error() === 'No such file or directory','Cannot inspect '+path);
	return st;
}

function read(path,limit) {
	const st = stat(path);
	assert(st?.type === 'file' && st.size > 0 && st.size <= limit,'Missing or invalid file: '+path);
	fs.error();
	const fd = assert(fs.open(path,'r'));
	const raw = fd.read(limit+1), err = fd.error();
	assert(fd.close() && !err && length(raw) === st.size,'Cannot read '+path);
	return raw;
}

function write(path,raw) {
	fs.error();
	const fd = assert(fs.open(path,'wx',0600));
	const ok = fd.write(raw) === length(raw) && fd.flush() && !fd.error();
	assert(fd.close() && ok && read(path,length(raw)) === raw,'Staging failed');
}

function route() {
	const c = assert(cursor()), settings = assert(c.get_all('podkop','settings'),'Cannot read Podkop settings');
	const setting = settings.download_lists_via_proxy;
	assert(setting == null || setting in ['0','1'],'Invalid download policy');
	if (setting !== '1') return ['--noproxy','*'];
	const path = settings.config_path;
	assert(path && path === c.get('sing-box','main','conffile') && substr(path,0,1) === '/',
		'Podkop and sing-box paths disagree');
	const options = [];
	for (let row in json(read(path,2097152)).inbounds) {
		const port = row.listen_port;
		if (row.type !== 'mixed' || type(port) !== 'int' || port < 1 || port > 65535 ||
			!(row.listen in ['0.0.0.0','127.0.0.1','::','::1']) || length(row.users)) continue;
		const host = index(row.listen,':') < 0 ? '127.0.0.1' : '[::1]';
		push(options,`http://${host}:${port}`);
	}
	assert(length(options) === 1,'Expected one usable local mixed inbound');
	return ['--proxy',options[0],'--noproxy',''];
}

function latest(rows) {
	assert(type(rows) === 'array' && length(rows) <= 5,'Invalid release list');
	let newest, rank = -1;
	for (let row in rows) {
		if (row?.draft !== false || type(row.tag_name) !== 'string') continue;
		const v = match(row.tag_name,/^v5\.(0|[1-9][0-9]{0,5})\.(0|[1-9][0-9]{0,5})$/);
		if (!v) continue;
		const n = int(v[1],10)*1000000+int(v[2],10);
		if (n > rank) { newest = v[0]; rank = n; }
	}
	return assert(newest,'No published Tweaker 5.x release');
}

function start(dir) {
	assert(!stat(home+'/pending.json'),'Pending recovery must finish first');
	assert(!stat('/usr/lib/lua/luci/controller/podkop-tweaker.lua'),'Unsupported installation');
	const manifest = stat(home+'/manifest.json'), module = stat('/usr/share/ucode/pt/version.uc');
	if (manifest || module) {
		const entry = '/usr/share/ucode/pt/bootstrap.uc';
		assert(manifest?.type === 'file' && module?.type === 'file' && stat(entry)?.type === 'file',
			'Incomplete installation');
		return system(['/usr/bin/ucode',entry,action,id],60000);
	}
	const offline = stat(kit);
	if (offline) assert(offline.type === 'directory' && offline.uid === 0 && offline.mode === 0700,
		'Unsafe offline kit');
	const proxy = offline ? [] : route();
	function fetch(name,url,limit) {
		if (offline) write(name,read(kit+'/'+name,limit));
		else assert(system(['/usr/bin/curl','--disable','-fsSL','--globoff','--proto','=https',
			'--proto-redir','=https','--max-redirs','5','--max-time','45','--max-filesize',''+limit,
			'-A','PodkopTweaker',...proxy,'-o',name,'--',url],48000) === 0,'Cannot download '+name);
		return read(name,limit);
	}
	const tag = offline ? null : latest(json(fetch('list',`https://api.github.com/repos/${repo}/releases?per_page=5`,262144)));
	const url = `https://github.com/${repo}/releases/download/${tag}/`;
	const raw = fetch('channel.json',url+'channel.json',65536);
	fetch('channel.json.sig',url+'channel.json.sig',1024);
	write('key',key);
	assert(system(['/usr/bin/usign','-V','-q','-p','key','-m','channel.json','-x','channel.json.sig'],5000) === 0,
		'Tweaker index signature verification failed');
	const data = json(raw), m = data.migrator, v = data.target?.version;
	assert(data.format === 1 && data.channel === 'tweaker-5' && type(v) === 'string' &&
		match(v,/^5\.(0|[1-9][0-9]{0,5})\.(0|[1-9][0-9]{0,5})$/) && (offline || tag === 'v'+v) &&
		m?.name === 'migrator.json' && m.url === `https://github.com/${repo}/releases/download/v${v}/migrator.json` &&
		type(m.size) === 'int' && m.size > 0 && m.size <= 1048576,'Invalid signed bootstrap descriptor');
	const bytes = fetch('migrator.json',m.url,m.size);
	assert(length(bytes) === m.size && sha256(bytes) === m.sha256,'Bootstrap digest mismatch');
	const modules = json(bytes);
	assert(type(modules) === 'object' && modules['bootstrap.uc'] && length(modules) <= 128);
	assert(fs.mkdir('pt',0700));
	for (let name, source in modules) {
		assert(match(name,/^[a-z][a-z0-9_]{0,48}\.uc$/) && type(source) === 'string');
		write('pt/'+name,source);
	}
	return system(['/usr/bin/ucode','-L',dir,dir+'/pt/bootstrap.uc',action,id,offline?'offline':'online'],900000);
}

const dir = assert(fs.mkdtemp('/tmp/pt-install.XXXXXX'));
assert(fs.chdir(dir));
let status, failure;
try { status = start(dir); } catch (e) { failure = e.message; }
if (stat('pt')) {
	for (let name in assert(fs.lsdir('pt'))) assert(fs.unlink('pt/'+name));
	assert(fs.rmdir('pt'));
}
for (let name in assert(fs.lsdir(dir))) assert(fs.unlink(name));
assert(fs.chdir('/') && fs.rmdir(dir));
if (failure) warn('Tweaker: '+substr(split(failure,'\n')[0],0,480)+'\n');
exit(!failure && status === 0 ? 0 : 1);

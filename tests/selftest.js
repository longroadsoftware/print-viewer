// Runs inside the Mac app's page (build.sh test). __FIX__ is the fixtures folder.
const out = [], el = i => document.getElementById(i)?.innerText ?? '', wait = ms => new Promise(r => setTimeout(r, ms));
const native = (op, path, data) => webkit.messageHandlers.native.postMessage({op, path, data}).then(v => ({v}), e => ({e: e.message || String(e)}));
const check = (name, ok, got) => out.push((ok ? 'pass ' : 'FAIL ') + name + (ok ? '' : ': ' + got));
await window.openDisk('__FIX__/two-plates-two-colors.3mf'); await wait(600);
check('3MF facts', el('facts').includes('20 × 30 × 30 mm') && el('facts').includes('P3C'), el('facts'));
check('two plates', document.querySelectorAll('#plates button').length === 2, el('plates'));
for (const f of ['binary.stl', 'ascii.stl']) { await window.openDisk('__FIX__/' + f); await wait(300); check(f, el('facts').includes('20 × 30 × 10 mm'), el('facts')); }
for (const f of ['cura.gcode', 'bambu.gcode']) { await window.openDisk('__FIX__/' + f); await wait(300); check(f, el('facts').includes('10 layers') && el('facts').includes('20 × 30 × 2 mm'), el('facts')); }
await window.openDisk('__FIX__/damaged.3mf'); await wait(300);
const paint = getComputedStyle(document.body), shade = c => c.match(/\d+/g).slice(0, 3).reduce((t, n) => t + +n, 0);
check('page colors', paint.backgroundColor !== 'rgba(0, 0, 0, 0)' && Math.abs(shade(paint.backgroundColor) - shade(paint.color)) > 400 && getComputedStyle(document.documentElement).getPropertyValue('--part').trim().startsWith('#'), paint.backgroundColor + ' ' + paint.color);
check('damaged file is reported', el('msg').includes('No preview'), el('msg'));
document.getElementById('dir').value = '__FIX__'; document.getElementById('scan').click(); await wait(800);
check('folder list', document.querySelectorAll('#disk button').length === 6, el('disk'));
document.getElementById('dir').value = '__LOCK__'; document.getElementById('scan').click(); await wait(500);
check('locked folder explains permission', el('note').includes('needs permission for that folder'), el('note'));
document.getElementById('dir').value = '__FIX__'; document.getElementById('choose').click(); await wait(800);
check('choose folder fills the field and lists files', el('note') === '' && document.querySelectorAll('#disk button').length === 6, el('note'));
const picked = await native('choose', '__FIX__'), none = await native('choose', '');
check('choose folder returns a path', picked.v === '__FIX__', JSON.stringify(picked));
check('cancelled choose folder returns nothing', !none.e && !none.v, JSON.stringify(none));
await window.openDisk('__FIX__/missing.stl'); await wait(300);
check('missing file is explained', el('facts').includes('no longer there'), el('facts'));
check('save outside its folder is refused', !!(await native('save', '~/Downloads/3D prints/../x.3mf', 'AAAA')).e, 'saved');
check('launch of another file type is refused', !!(await native('launch', '/etc/hosts')).e, 'opened');
check('read of another file type is refused', await fetch('/file?path=/etc/hosts').then(async r => !r.ok && !(await r.text()).includes('localhost'), () => true), 'read');
// Search every subfolder
const $ = i => document.getElementById(i), until = async (f, ms = 8000) => { const t = Date.now(); while (!f() && Date.now() - t < ms) await wait(50); };
$('dir').value = '__TREE__'; $('deep').click(); await until(() => el('deep') === 'Stop'); check('an unfinished search does not say there are no files', !el('disk').includes('No 3MF'), el('disk')); await until(() => /^(Found|No |Stopped)/.test(el('hunt')));
check('search counts every file, and the folder it could not read', el('hunt').startsWith('Found 323 files in 4 folders. 1 folder could not be read'), el('hunt'));
check('search shows 300, then the rest', $('disk').children.length === 300 && el('more') === 'Show more (23 left)', $('disk').children.length + ' ' + el('more'));
$('more').click(); check('show more', $('disk').children.length === 323 && $('more').hidden, $('disk').children.length);
const titles = () => [...$('disk').children].map(b => b.title);
check('hidden folders and apps are left out', !titles().some(t => t.includes('/no.stl')), 'listed');
$('find').value = 'e/f'; $('find').dispatchEvent(new Event('input')); await wait(50);
check('filter matches the folder, seven levels down', titles().length === 1 && titles()[0].endsWith('/a/b/c/d/e/f/deep.STL'), titles().join());
$('disk').children[0].click(); await wait(500); check('found file opens', el('facts').includes('20 × 30 × 10 mm') && !$('show').hidden, el('facts'));
$('find').value = ''; $('find').dispatchEvent(new Event('input'));
$('sort').value = 'name'; $('sort').onchange(); check('sort by name', titles()[0].endsWith('/deep.STL') && titles()[1].endsWith('/m1.stl') && titles()[2].endsWith('/m2.stl'), titles().slice(0, 3).join());
$('sort').value = 'size'; $('sort').onchange(); check('sort by size', /\/(top\.stl|deep\.STL|plates\.3mf|m\d+\.stl)$/.test(titles()[0]) && titles()[0].endsWith('/a/b/plates.3mf'), titles()[0]);
$('dir').value = '__LOCK__'; $('deep').click(); await wait(500); check('search of a locked folder explains permission', el('note').includes('needs permission for that folder'), el('note'));
check('a cloud file that cannot download is explained', (await native('explainonline')).v.startsWith('This file is stored online'), 'generic');
check('show in Finder refuses other file types', !!(await native('reveal', '/etc/hosts')).e, 'shown');
// Help and feedback
await window.openSupport(); check('help opens and shows what is added', $('sup').open && el('sent').includes('App: Brimlook') && el('sent').includes('macOS: '), el('sent'));
const reqs = async () => (await native('requests')).v;
$('send').click(); await wait(200); check('empty message is refused', el('supnote').includes('Write a message'), el('supnote'));
$('words').value = 'Hello\nSecond line'; $('reply').value = 'not an address'; $('send').click(); await wait(200); check('bad address is refused', el('supnote').includes('Check the email'), el('supnote'));
$('reply').value = 'jo@example.com'; await native('agree', 'no'); $('send').click(); await wait(200);
check('nothing is sent without consent', el('supnote') === 'Not sent.' && (await reqs()).length === 0 && $('words').value !== '', el('supnote'));
await native('agree', 'yes'); $('send').click(); await until(() => el('supnote').startsWith('Sent'));
check('message is sent, with its reference', el('supnote').includes('R-12') && $('words').value === '', el('supnote'));
const all = await reqs(), body = JSON.parse(all.at(-1).body);
check('a key the service lost is replaced once', all.map(r => r.path).join() === 'enrol,report,enrol,report', all.map(r => r.path).join());
check('message fields', body.product === 'Brimlook' && body.kind === 'help' && body.title === 'Hello' && body.reply_to === 'jo@example.com', all.at(-1).body);
check('no file, folder or computer name is sent', !/fixtures|build.tree|\/Users\/|deep|\.local/i.test(JSON.stringify(all)), JSON.stringify(all));
$('sup').close();
return (out.every(l => l.startsWith('pass')) ? 'ALL PASS\n' : 'FAILED\n') + out.join('\n');

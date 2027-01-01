// Runs inside the Mac app's page (build.sh test). __FIX__ is the fixtures folder.
const out = [], el = i => document.getElementById(i)?.innerText ?? '', wait = ms => new Promise(r => setTimeout(r, ms));
const native = (op, path, data) => webkit.messageHandlers.native.postMessage({op, path, data}).then(v => ({v}), e => ({e: e.message || String(e)}));
const check = (name, ok, got) => out.push((ok ? 'pass ' : 'FAIL ') + name + (ok ? '' : ': ' + got));
await window.openDisk('__FIX__/two-plates-two-colors.3mf'); await wait(600);
check('3MF facts', el('facts').includes('20 × 30 × 30 mm') && el('facts').includes('P3C'), el('facts'));
check('two plates', document.querySelectorAll('#plates button').length === 2, el('plates'));
for (const f of ['binary.stl', 'ascii.stl']) { await window.openDisk('__FIX__/' + f); await wait(300); check(f, el('facts').includes('20 × 30 × 10 mm'), el('facts')); }
await window.openDisk('__FIX__/damaged.3mf'); await wait(300);
check('damaged file is reported', el('msg').includes('No preview'), el('msg'));
document.getElementById('dir').value = '__FIX__'; document.getElementById('scan').click(); await wait(800);
check('folder list', document.querySelectorAll('#disk button').length === 4, el('disk'));
document.getElementById('dir').value = '__LOCK__'; document.getElementById('scan').click(); await wait(500);
check('locked folder explains permission', el('note').includes('needs permission for that folder'), el('note'));
document.getElementById('dir').value = '__FIX__'; document.getElementById('choose').click(); await wait(800);
check('choose folder fills the field and lists files', el('note') === '' && document.querySelectorAll('#disk button').length === 4, el('note'));
const picked = await native('choose', '__FIX__'), none = await native('choose', '');
check('choose folder returns a path', picked.v === '__FIX__', JSON.stringify(picked));
check('cancelled choose folder returns nothing', !none.e && !none.v, JSON.stringify(none));
await window.openDisk('__FIX__/missing.stl'); await wait(300);
check('missing file is explained', el('facts').includes('no longer there'), el('facts'));
check('save outside its folder is refused', !!(await native('save', '~/Downloads/3D prints/../x.3mf', 'AAAA')).e, 'saved');
check('launch of another file type is refused', !!(await native('launch', '/etc/hosts')).e, 'opened');
check('read of another file type is refused', await fetch('/file?path=/etc/hosts').then(async r => !r.ok && !(await r.text()).includes('localhost'), () => true), 'read');
return (out.every(l => l.startsWith('pass')) ? 'ALL PASS\n' : 'FAILED\n') + out.join('\n');

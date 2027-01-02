"""Makes the two standalone pages from web/index.html. Standard library only.
Each edit asserts that its text occurs once, so a change in the page fails loudly here."""
import re
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
OUT=ROOT/'build'; DIST=ROOT/'dist'; OUT.mkdir(exist_ok=True); DIST.mkdir(exist_ok=True)
src=(ROOT/'web/index.html').read_text()
def base(s):
  def r(a,b):
    nonlocal s; assert s.count(a)==1,(s.count(a),a); s=s.replace(a,b)
  r(s[s.index('<meta name="claude:search"'):s.index('<style>\n:root')],'')
  r(s[s.index('<section><div class="bar"><h2>Library'):s.index('</main>')],'')
  r("rows('lib',lib,'The library is empty. Ask Claude to add a print.');",'')
  r(s[s.index("lists();(async()=>{try{const r=await fetch('prints.json')"):s.index("(async()=>{const c=window.claude;if")],"lists();$('msg').textContent='Drop a 3MF, STL or G-code file here';\n")
  r('<button id="inst" class="btn main" hidden>Install for one-click opening</button>','')
  r(s[s.index("const inst=s=>"):s.index("lists();$('msg')")],'')
  r("else if(desk?.install)inst(await desk.install.state().catch(()=>'unavailable'))",'')
  r('<button id="save" class="btn" disabled>Download</button>',''); r("$('open').disabled=$('save').disabled=true","$('open').disabled=true"); r("$('open').disabled=$('save').disabled=false","$('open').disabled=false")
  r(s[s.index("$('save').onclick="):s.index("// The installed app")],''); r("let desk=null,dl=null,","let desk=null,"); r("c.use('downloads').then(d=>dl=d).catch(()=>{});",'')
  r(s[s.index("const crc="):s.index("// Zip reader")],''); r(s[s.index("// Zip writer"):s.index("// Zip reader")],'')
  return s
b=base(src)
def sub(s,*p):
  for a,c in p: assert s.count(a)==1,(s.count(a),a); s=s.replace(a,c)
  return s
mac=sub(b,
 ("<script>\n(()=>{\n","""<script>
{const n=(op,path,data)=>webkit.messageHandlers.native.postMessage({op,path,data}).catch(e=>{throw Error(e.message||e)});
const b64=b=>{let s='';for(let i=0;i<b.length;i+=32768)s+=String.fromCharCode(...b.subarray(i,i+32768));return btoa(s)};
const d={fs:{readdir:p=>n('readdir',p),stat:p=>n('stat',p),exists:p=>n('exists',p),mkdir:async()=>{},writeFile:(p,b)=>n('save',p,b64(b)),readFile:async p=>{const r=await fetch('/file?path='+encodeURIComponent(p));if(!r.ok)throw Error(await r.text());return new Uint8Array(await r.arrayBuffer())}},native:n,launch:p=>n('launch',p),choose:p=>n('choose',p),app:{dock:{setIcon:async()=>{}}},permissions:{state:async()=>'granted'}};
window.claude={use:async k=>k==='desktop'?d:null}}
</script><script>
(()=>{
"""),
 (b[b.index("async function launch(p)"):b.index("$('open').onclick")],"const launch=p=>desk.launch(p);window.openDisk=p=>pick({file:p.split('/').pop(),name:p.split('/').pop().replace(/\\.\\w+$/,''),path:p,get:()=>desk.fs.readFile(p)});\n"),
 ('<button id="scan" class="btn">Browse folder</button>','<button id="choose" class="btn">Choose folder</button><button id="scan" class="btn">Refresh</button>'),
 ("$('scan').onclick=scan;","$('scan').onclick=scan;$('choose').onclick=async()=>{try{const p=await desk.choose($('dir').value);if(p){$('dir').value=p;scan()}}catch(x){say('Could not choose a folder. '+denied(x))}};"),
 ('id="find" type="search" placeholder="Filter by name" aria-label="Filter by name"></div>','id="find" type="search" placeholder="Filter by name or folder" aria-label="Filter by name or folder"><select id="sort" aria-label="Sort by"><option value="new">Newest first</option><option value="name">Name</option><option value="folder">Folder</option><option value="size">Largest first</option></select><button id="deep" class="btn main">Search all subfolders</button></div><p id="hunt" role="status"></p>'),
 ('<div class="list" id="disk"><p>Browse a folder to list its 3MF, STL and G-code files, newest first.</p></div>','<div class="list" id="disk"><p>Choose a folder to list its 3MF, STL and G-code files, or search all its subfolders.</p></div><button id="more" class="btn" hidden>Show more</button>'),
 ("rows('disk',disk.filter(e=>e.file.toLowerCase().includes(q)),","rows('disk',shown(),"),
 ("disk=all.map(({d,n,s})=>({file:n,","disk=all.map(({d,n,s})=>({at:s.mtimeMs,size:s.size,in:d===root?'':d.slice(root.length+1),file:n,"),
 ("b.append(n,s);","b.append(n,s);if(e.path)b.title=e.path;"),
 ("async function scan(){","async function scan(){endHunt();"),
 ("async function pick(e){cur=e;","async function pick(e){cur=e;$('show').hidden=!e.path;"),
 ('Open in Bambu Studio</button>','Open in Bambu Studio</button><button id="show" class="btn" hidden>Show in Finder</button>'),
 ("</main>",(ROOT/'mac/page.html').read_text()+"</main>"),
 ("\n})()\n</script></body></html>","\n"+(ROOT/'mac/page.js').read_text()+"})()\n</script></body></html>"),
 ("$('facts').textContent=x.message","$('facts').textContent=denied(x)"),
 ("This app needs permission to read, save and open files. Allow it, or use Download.","This app needs permission for that folder. Allow it in System Settings, Privacy and Security, Files and Folders."),
 ("Files stay in this browser tab until you close or reload it.","They stay listed until you quit."))
html=sub(b,('<button id="open" class="btn main" hidden disabled>Open in Bambu Studio</button>','<button id="open" hidden disabled>Open</button>'),
 ("</main>",'<section><p class="dim">Questions or ideas? Write to <a href="mailto:support@longroadsoftware.com?subject=Brimlook" style="color:inherit">support@longroadsoftware.com</a>.</p></section></main>'),
 ("Files stay in this browser tab until you close or reload it.","They stay on your computer and are listed until you close or reload the page. To print one, open it in Bambu Studio."))
i=html.index("// The installed app"); j=html.index("lists();$('msg')"); html=html[:i]+html[j:]
k=html.index("(async()=>{const c=window.claude;if"); html=html[:k]+"})()\n</script></body></html>\n"
html=re.sub(r'<section id="mac".*?</section>\n','',html,flags=re.S)
# macOS 13's WebKit (16.6) loses a plain block's constants inside functions declared in it, so the page must be wrapped in a function
for p in (mac,html): assert 'light-dark(' not in p  # needs Safari 17.5; macOS 13 can have 16
for p in (mac,html): assert not re.search(r'<script>\n\{\s*\n',p) and '\n(()=>{\nconst $=' in p and '})()\n</script>' in p
(OUT/'index.html').write_text(mac); (DIST/'Brimlook.html').write_text(html); print('pages made')

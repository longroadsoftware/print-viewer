// Mac app only. tools/package.py puts this at the end of the page's script.
// Search every subfolder, and sort the list
var huntId=0,hunting=false,most=300,held=false;
const count=(n,w)=>n.toLocaleString()+' '+w+(n===1?'':'s'),where=p=>p.slice(0,p.lastIndexOf('/'))||'/';
function shown(){const q=$('find').value.toLowerCase(),by={new:(a,b)=>b.at-a.at,name:(a,b)=>a.name.localeCompare(b.name,undefined,{numeric:true}),folder:(a,b)=>where(a.path).localeCompare(where(b.path))||a.name.localeCompare(b.name,undefined,{numeric:true}),size:(a,b)=>b.size-a.size}[$('sort').value];
 const all=disk.filter(e=>(e.file+' '+(e.in||'')).toLowerCase().includes(q)).sort(by);$('more').hidden=all.length<=most;$('more').textContent=`Show more (${(all.length-most).toLocaleString()} left)`;return all.slice(0,most)}
function endHunt(){huntId++;if(hunting)desk.native('findstop').catch(()=>{});hunting=false;$('deep').textContent='Search all subfolders';$('hunt').textContent='';most=300}
// Redraw without losing a click in progress or the keyboard's place
function redraw(){if(held)return;const i=[...$('disk').children].indexOf(document.activeElement),e=i<0?null:$('disk').children[i].title;lists();if(e)[...$('disk').children].find(b=>b.title===e)?.focus()}
$('disk').onpointerdown=()=>held=true;addEventListener('pointerup',()=>setTimeout(()=>held=false));addEventListener('pointercancel',()=>held=false);
async function hunt(){while($('scan').disabled)await new Promise(r=>setTimeout(r,50));const root=$('dir').value.trim()||'~';mem.set('print-dir',root);endHunt();const id=huntId;say('');
 try{await desk.native('find',root)}catch(x){return say('Could not read that folder. '+denied(x))}
 if(id!==huntId)return;hunting=true;$('deep').textContent='Stop';const list=[];list.scanned=true;disk=list;$('disk').replaceChildren();$('more').hidden=true;let drawn=0,last=0;
 for(;;){let r;try{r=await desk.native('found',String(list.length))}catch(x){if(id===huntId){endHunt();say(x.message)}return}if(id!==huntId)return;
  for(const f of r.items){const file=f.path.split('/').pop(),d=where(f.path),rel=d===r.root?'':d.startsWith(r.root+'/')?d.slice(r.root.length+1):d.replace(/^\//,'');list.push({file,name:file.replace(/\.\w+$/,''),path:f.path,at:f.at,size:f.size,in:rel,note:[rel,new Date(f.at).toLocaleDateString(),(f.size/1048576).toFixed(1)+' MB',f.online&&'stored online'].filter(Boolean).join(', '),get:()=>desk.fs.readFile(f.path)})}
  const now=Date.now();if(r.done){hunting=false;$('deep').textContent='Search all subfolders';held=false;redraw();const n=new Set(list.map(e=>where(e.path))).size;
   $('hunt').textContent=(r.stopped?'Stopped. ':'')+(list.length?`Found ${count(list.length,'file')} in ${count(n,'folder')}.`:'No 3MF, STL or G-code files found.')+(r.blocked?` ${count(r.blocked,'folder')} could not be read, so anything in ${r.blocked===1?'it':'them'} is missing here.`:'');return}
  $('hunt').textContent=`Searching. Found ${count(list.length,'file')} so far, ${count(r.checked,'item')} checked.`;if(list.length!==drawn&&now-last>800){drawn=list.length;last=now;redraw()}
  await new Promise(r=>setTimeout(r,250))}}
$('deep').onclick=()=>hunting?desk.native('findstop').catch(()=>{}):hunt();$('sort').value=mem.get('print-sort','new');if(!$('sort').value)$('sort').value='new';$('sort').onchange=()=>{mem.set('print-sort',$('sort').value);most=300;lists()};
$('more').onclick=()=>{most+=300;lists()};
$('show').onclick=async()=>{try{await desk.native('reveal',cur.path)}catch(x){say('Could not show it. '+denied(x))}};
// Help and feedback
let can=false;
window.openSupport=async()=>{const s=await desk.native('support');can=s.send;$('send').hidden=!can;$('mail').classList.toggle('main',!can);$('sent').textContent=(can?'Nothing is sent until you press Send. ':'Email instead opens a message in your mail app. ')+(can?'Brimlook adds these lines, and a random number that stands for this copy:':'Brimlook adds these lines:')+'\n'+s.details;$('supnote').textContent='';$('reply').value||=mem.get('reply','');if(!$('sup').open)$('sup').showModal()};
$('help').onclick=()=>window.openSupport();$('shut').onclick=()=>$('sup').close();
$('send').onclick=async()=>{$('send').disabled=true;$('supnote').textContent='Sending';try{const r=await desk.native('send',$('kind').value,JSON.stringify({text:$('words').value,reply:$('reply').value}));
  if(r===false)$('supnote').textContent='Not sent.';else{mem.set('reply',$('reply').value.trim());$('words').value='';$('supnote').textContent='Sent. Thank you.'+(r?` Your reference is ${r}.`:'')+($('reply').value.trim()?' We will reply by email.':'')}}catch(x){$('supnote').textContent=x.message}$('send').disabled=false};
$('mail').onclick=()=>desk.native('email',$('kind').value,JSON.stringify({text:$('words').value})).catch(x=>$('supnote').textContent=x.message);

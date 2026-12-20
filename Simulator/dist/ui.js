'use strict';
const el=id=>document.getElementById(id);
const profiles=['Totale','Standard','Halbnah','Nah'];
let key=sessionStorage.getItem('key')||'', state=null, pending=false, online=false;
function render(s){
  if(state && s.rev<state.rev)return;
  state=s;
  el('login').hidden=true;el('desk').hidden=false;
  el('tally').textContent='Testbild · '+s.cam;

  el('id').textContent=s.home?'Übersicht':profiles[s.profile];
  el('mode').textContent=s.mode+' · Programm '+s.program;
  el('preview').textContent='Vorschau · '+s.preview;
  el('status').textContent=s.left>0?'Ziel verloren · Prüfung in '+s.left.toFixed(1).replace('.',',')+' s':s.msg;
  el('person').textContent=s.person?'Person verlässt Bild':'Person tritt ein';
  el('person').dataset.cmd=s.person?'Verlassen':'Eintritt';
  const scale=s.home ? 0.48 : [.774,1.147,2.77,5.02][s.profile];
  const x=s.mode!=='Tracking'||s.home?180:180+({'Steht':0,'Nach links':28,'Nach rechts':-28}[s.move]||0);
  const y=s.home?43:[46,24,14,15][s.profile];
  const duration={'Ruhig':'.85s','Normal':'.45s','Sport':'.16s'}[s.speed];
  el('actor').style.transitionDuration=duration;
  el('actor').setAttribute('transform','translate('+x+' '+y+') scale('+scale+')');
  const box=el('box');
  box.style.transitionDuration=duration;
  box.style.display=s.mode==='Tracking'&&s.person?'':'none';
  box.setAttribute('transform','translate('+x+' '+y+')');
  Object.entries({x:-16*scale-4,y:-4,width:32*scale+8,height:Math.min(100*scale+8,174-y)}).forEach(([k,v])=>box.setAttribute(k,v));
  el('ac').dataset.cmd=s.autoCut?'Regie aus':'Regie an';
  el('az').dataset.cmd=s.autoSize?'Größe aus':'Größe an';
  el('diag').textContent=s.cameras.map(c=>c.name+' · '+(c.home?'Übersicht':c.profile)+' · '+c.speed).join('\n')+'\nProgramm · '+s.program+'\nLetzte HTTP-Antwort · '+rtt+' ms (Hin- und Rückweg)\nVideolatenz, FPS und Erkennung · kein Videosignal';

  el('actor').style.display=s.person?'':'none';
  document.querySelectorAll('[data-cmd]').forEach(b=>{
    b.setAttribute('aria-pressed',String([s.mode,s.cam,s.speed,s.move,profiles[s.profile],s.live?'Live':'Vorschau',s.autoCut?'Regie aus':'',s.autoSize?'Größe aus':'','Schnitt '+s.program].includes(b.dataset.cmd)));
    b.disabled=(b.id==='live' && s.mode!=='Tracking')||(b.id==='recall' && (!s.saved||s.visible));
  });
}
let rtt=0;
el('addr').textContent=location.origin;
if(location.hostname==='127.0.0.1'){
  el('addr').textContent='Für das iPhone mit --ip und der LAN-Adresse starten.';
}else{
  el('qr').onload=()=>el('qr').hidden=false;
  el('qr').onerror=()=>el('addr').textContent=location.origin+' · Für QR bitte ReportLab installieren.';
  el('qr').src='/qr.svg';
}
async function request(path,data={}){
  const before=performance.now();
  const controller=new AbortController(),timeout=setTimeout(()=>controller.abort(),2500);
  try{
    const r=await fetch(path,{method:'POST',headers:{'Content-Type':'application/json','X-Session':key},body:JSON.stringify(data),signal:controller.signal});
    if(r.status===401){key='';state=null;sessionStorage.removeItem('key');el('desk').hidden=true;el('login').hidden=false;throw Error('Bitte neu verbinden.');}
    if(r.status===403)throw Error('Testcode oder Adresse prüfen.');
    if(r.status===429)throw Error('Bitte eine Minute warten.');
    if(!r.ok && r.status!==409)throw Error('Aktion abgelehnt.');
    const d=await r.json();
    rtt=Math.round(performance.now()-before);online=true;
    el('net').textContent=r.status===409?'Zustand geändert. Aktion bei Bedarf wiederholen.':'';
    if(path==='/pair'){key=d.key;sessionStorage.setItem('key',key);el('code').value='';}
    else render(d);
  }catch(e){
    online=false;
    el('net').textContent=e.name==='Error'?e.message:'Keine Verbindung. Status möglicherweise veraltet.';
    document.querySelectorAll('[data-cmd]').forEach(b=>b.disabled=true);
  }finally{clearTimeout(timeout);}
}
el('login').onsubmit=async e=>{e.preventDefault();await request('/pair',{code:el('code').value});if(key)await request('/state');};
async function send(cmd){
  if(!state || !online || (pending && cmd!=='Stopp'))return;
  if(cmd==='Live' && (state.live || !confirm('Live-Automatik für die Simulation einschalten?')))return;
  if(cmd.startsWith('Schnitt ') && !confirm('Jetzt im Test auf '+cmd.slice(8)+' schneiden?'))return;
  pending=true;await request('/command',{rev:state.rev,cmd});pending=false;
}
el('desk').onclick=e=>{const b=e.target.closest('button');if(b)send(b.dataset.cmd);};
window.onkeydown=e=>{
  if(!key||e.repeat||e.metaKey||e.ctrlKey||e.altKey)return;
  if(e.key==='Escape')send('Stopp');
  if(/^[1-4]$/.test(e.key))send(profiles[Number(e.key)-1]);
};
async function sync(){
  if(key&&!pending&&!document.hidden)await request('/state');
  setTimeout(sync,350);
}
sync();
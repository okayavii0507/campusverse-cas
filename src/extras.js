import './extras.css';
const DEF={countdown:true,newweek:true,saved:true,share:true,calc:true,timer:true,dark:true,attendance:75};
const get=(k,d)=>{try{return JSON.parse(localStorage.getItem(k))??d}catch(e){return d}},put=(k,v)=>{try{localStorage.setItem(k,JSON.stringify(v))}catch(e){}};

export async function initExtras({S,esc,supabase,fmt}){
 const read=async k=>{try{const r=await supabase.from('site_settings').select('value').eq('key',k).maybeSingle();return r?.data?.value}catch(e){return null}};
 const F={...DEF,...(await read('features'))},exams=(await read('exams'))?.items||[];
 const app=document.getElementById('app'),$=(s,el=document)=>el.querySelector(s);
 const el=(tag,cls,html='')=>{const n=document.createElement(tag);n.className=cls;n.innerHTML=html;return n};
 let saved=get('cv-saved',[]);
 const subject=id=>S.subjects.find(s=>String(s.id)===id),res=id=>S.res.find(r=>String(r.id)===id);
 const info=key=>{const [t,id]=[key[0],key.slice(2)];const o=t==='s'?subject(id):res(id);return o&&{t,id,title:t==='s'?o.name:o.title}};
 const link=k=>`${location.origin}${location.pathname}#${k[0]==='s'?'subject/'+k.slice(2):'res-'+k.slice(2)}`;
 const actions=k=>{const i=info(k);if(!i)return '';const on=saved.includes(k);
  return (F.saved?`<button class="x-b" data-star="${k}" aria-pressed="${on}" title="${on?'Remove from saved':'Save'}">${on?'★ Saved':'☆ Save'}</button>`:'')+(F.share?` <a class="x-b" target="_blank" rel="noopener" href="https://wa.me/?text=${encodeURIComponent(i.title+' — CampusVerse CAS\n'+link(k))}">WhatsApp</a>`:'')};
 const openBtns=r=>r.external_url?`<button class="x-b" data-open="${r.id}">Open link</button>`:r.storage_path?`<button class="x-b" data-open="${r.id}">View</button> <button class="x-b" data-dl="${r.id}">Download</button>`:esc(r.description||'');

 /* one shared pop-up window */
 const dlg=el('dialog','x-dlg');document.body.appendChild(dlg);
 const open=(title,html)=>{dlg.innerHTML=`<div class="x-row"><span><b>${title}</b></span><button class="x-b" data-x="close">Close</button></div>${html}`;if(!dlg.open)dlg.showModal()};

 function savedView(){
  const list=saved.map(k=>({k,i:info(k)})).filter(x=>x.i);
  open('Saved items',list.length?list.map(({k,i})=>`<div class="x-row"><span>${i.t==='s'?`<a href="#subject/${i.id}" data-x="close">${esc(i.title)}</a>`:esc(i.title)}</span>${i.t==='r'?openBtns(res(i.id)):''} ${actions(k)}</div>`).join(''):'<p>Nothing saved yet. Tap ☆ Save on any subject or file. It stays in this browser only.</p>');
 }

 /* calculators: everything stays on this device */
 const sem=()=>'<div class="x-row x-sem"><input type="number" min="0" max="10" step="0.01" placeholder="SGPA"><input type="number" min="1" placeholder="Credits"></div>';
 function calcView(){
  open('Calculators',`<h3>CGPA</h3><div id="xSems">${sem()+sem()}</div><button class="x-b" data-x="sem">+ Add semester</button><p id="xCg">Enter SGPA and credits for each semester.</p>
  <h3>Attendance</h3><div class="x-row"><input id="xAt" type="number" min="0" placeholder="Attended"><input id="xHe" type="number" min="0" placeholder="Held"><input id="xRq" type="number" min="1" max="100" value="${Number(F.attendance)||75}" aria-label="Required percent"></div><p id="xAr">Classes attended, classes held, required %.</p>`);
 }
 dlg.addEventListener('input',()=>{
  if(!$('#xSems',dlg))return;let p=0,c=0;
  dlg.querySelectorAll('.x-sem').forEach(r=>{const [g,n]=[...r.children].map(i=>i.value);if(g!==''&&+g>=0&&+g<=10&&+n>0){p+=g*n;c+=+n}});
  $('#xCg',dlg).textContent=c?`CGPA: ${(p/c).toFixed(2)}`:'Enter SGPA and credits for each semester.';
  const a=$('#xAt',dlg).value,h=+$('#xHe',dlg).value,q=$('#xRq',dlg).value/100,o=$('#xAr',dlg);
  if(a===''||!(h>0)||+a<0||+a>h||!(q>0&&q<=1)){o.textContent='Classes attended, classes held, required %.';return}
  const now=(a/h*100).toFixed(1);
  if(a/h>=q-1e-9)o.textContent=`${now}% — you can miss ${Math.floor(a/q-h+1e-9)} more class(es).`;
  else o.textContent=q<1?`${now}% — attend the next ${Math.ceil((q*h-a)/(1-q)-1e-9)} class(es) in a row.`:`${now}% — 100% can no longer be reached.`;
 });

 /* study timer: keeps running when the window is closed */
 let end=0,left=25*60,tmr=null,tBtn=null;
 const clock=()=>`${Math.floor(left/60)}:${String(left%60).padStart(2,'0')}`;
 const paintT=()=>{if(tBtn)tBtn.textContent=tmr?`⏱ ${clock()}`:'Timer';const b=$('#xClock',dlg);if(b){b.textContent=clock();$('[data-x=go]',dlg).textContent=tmr?'Pause':'Start'}};
 const stop=()=>{clearInterval(tmr);tmr=null};
 let ac=null;
 function beep(){try{const o=ac.createOscillator();o.connect(ac.destination);o.start();o.stop(ac.currentTime+.8)}catch(e){}}
 function go(){if(tmr){stop()}else{if(!left)left=25*60;try{ac=ac||new AudioContext();ac.resume()}catch(e){}end=Date.now()+left*1000;tmr=setInterval(()=>{left=Math.max(0,Math.round((end-Date.now())/1000));if(!left){stop();beep();timerView('Time is up!')}paintT()},500)}paintT()}
 function timerView(msg=''){open('Study timer',`<p>${msg}</p><div class="x-big" id="xClock"></div><div class="x-row">${[[25,'Study 25'],[50,'Study 50'],[5,'Break 5']].map(([m,n])=>`<button class="x-b" data-min="${m}">${n}</button>`).join('')}<button class="x-b" data-x="go"></button></div>`);paintT()}

 /* menu buttons */
 const bar=$('#mainNav .wrap');const theme=()=>document.documentElement.classList.contains('x-dark')?'☀ Light':'🌙 Dark';
 if(F.dark&&get('cv-dark',false))document.documentElement.classList.add('x-dark');
 [['saved','★ Saved',F.saved],['calc','Calculators',F.calc],['timer','Timer',F.timer],['dark',theme(),F.dark]].filter(x=>x[2]).forEach(([id,label],n)=>{
  const b=el('button','x-nav'+(n?'':' x-first'));b.textContent=label;bar.appendChild(b);if(id==='timer')tBtn=b;
  b.onclick=()=>{if(id==='saved')savedView();else if(id==='calc')calcView();else if(id==='timer')timerView();else{put('cv-dark',document.documentElement.classList.toggle('x-dark'));b.textContent=theme()}};
 });

 document.addEventListener('click',e=>{
  const t=e.target.closest('[data-star],[data-x],[data-min]');if(!t)return;
  if(t.dataset.star){const k=t.dataset.star;saved=saved.includes(k)?saved.filter(x=>x!==k):[...saved,k];put('cv-saved',saved);
   const on=saved.includes(k);document.querySelectorAll(`[data-star="${CSS.escape(k)}"]`).forEach(b=>{b.textContent=on?'★ Saved':'☆ Save';b.setAttribute('aria-pressed',on);b.title=on?'Remove from saved':'Save'})}
  else if(t.dataset.min){stop();left=t.dataset.min*60;paintT()}
  else if(t.dataset.x==='go')go();
  else if(t.dataset.x==='sem')$('#xSems',dlg).insertAdjacentHTML('beforeend',sem());
  else if(t.dataset.x==='close')dlg.close();
 });

 /* add the new pieces to whatever page is showing, without changing what is already there */
 const block=(title,body)=>el('section','block x-block',`<div class="wrap"><div class="sh"><h2>${title}</h2></div>${body}</div>`);
 function decorate(){
  app.querySelectorAll('.rrow .racts, details.tip .tb').forEach(box=>{if(box.dataset.x)return;const b=box.closest('.rrow,details').querySelector('[data-open],[data-dl]');
   let id=b?.dataset.open||b?.dataset.dl;if(!id){const t=box.closest('details')?.querySelector('summary')?.firstChild?.textContent;id=S.res.find(r=>r.resource_type==='tips'&&r.title===t)?.id}
   if(!id)return;box.dataset.x=1;box.insertAdjacentHTML('beforeend',' '+actions('r:'+id))});
  const m=location.hash.match(/^#subject\/(.+)$/),head=$('.pagehead h1',app);
  if(m&&head&&!$('.x-row',head.parentNode))head.after(el('div','x-row',actions('s:'+m[1])));
  const hero=$('.hero',app);if(!hero||hero.dataset.x)return;hero.dataset.x=1;let after=hero;
  const today=new Date().setHours(0,0,0,0);
  const up=exams.map(x=>({...x,days:Math.round((new Date(x.date+'T00:00')-today)/864e5)})).filter(x=>x.days>=0).sort((a,b)=>a.days-b.days).slice(0,4);
  if(F.countdown&&up.length){const c=block('Exam countdown',`<div class="x-cards">${up.map(x=>`<div class="x-card"><b>${x.days||'Today'}</b>${x.days?(x.days===1?'day to ':'days to '):''}${esc(x.name)}<br><small>${fmt(x.date+'T00:00')}</small></div>`).join('')}</div>`);after.after(c);after=c}
  const week=S.res.filter(r=>r.resource_type!=='tips'&&Date.now()-new Date(r.created_at)<7*864e5).slice(0,6);
  if(F.newweek&&week.length)after.after(block('New this week',week.map(r=>`<div class="x-row"><span>${esc(r.title)}<br><small>${fmt(r.created_at)}</small></span>${openBtns(r)} ${actions('r:'+r.id)}</div>`).join('')));
 }
 // a shared file link (#res-ID) opens that file in the pop-up
 const shared=()=>{const m=location.hash.match(/^#res-(.+)$/),r=m&&res(m[1]);if(r)open(esc(r.title),`<div class="x-row">${openBtns(r)}</div>`)};
 new MutationObserver(decorate).observe(app,{childList:true,subtree:true});
 window.addEventListener('hashchange',shared);decorate();shared();
}

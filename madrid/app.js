'use strict';
(function(){
const APP=document.getElementById('app');
const LS_CODE='madrid.code', LS_TASKS='madrid.tasks', LS_WX='madrid.wx', LS_VIEW='madrid.view';
const esc=s=>String(s==null?'':s).replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const safeUrl=u=>{u=String(u||'');return /^(https?:|img:|blob:|data:image\/)/.test(u)?u:'';};
const ls={get(k,d){try{const v=localStorage.getItem(k);return v==null?d:JSON.parse(v);}catch(e){return d;}},set(k,v){try{localStorage.setItem(k,JSON.stringify(v));}catch(e){}}};

if('serviceWorker' in navigator){window.addEventListener('load',()=>navigator.serviceWorker.register('sw.js').catch(()=>{}));}

/* ---------- unlock ---------- */
const b64=s=>Uint8Array.from(atob(s),c=>c.charCodeAt(0));
async function fetchEnc(){
  const r=await fetch('data.enc',{cache:'no-cache'}).catch(()=>caches.match('data.enc'));
  if(!r||!r.ok&&r.type!=='opaque')throw new Error('net');
  return new Uint8Array(await r.arrayBuffer());
}
async function decrypt(buf,code){
  const hl=new DataView(buf.buffer,buf.byteOffset,4).getUint32(0);
  const head=JSON.parse(new TextDecoder().decode(buf.subarray(4,4+hl)));
  const ct=buf.subarray(4+hl);
  const base=await crypto.subtle.importKey('raw',new TextEncoder().encode(code.trim()),'PBKDF2',false,['deriveKey']);
  const key=await crypto.subtle.deriveKey({name:'PBKDF2',salt:b64(head.salt),iterations:head.iter,hash:'SHA-256'},base,{name:'AES-GCM',length:256},false,['decrypt']);
  const pt=new Uint8Array(await crypto.subtle.decrypt({name:'AES-GCM',iv:b64(head.iv)},key,ct));
  const jl=new DataView(pt.buffer,pt.byteOffset,4).getUint32(0);
  const data=JSON.parse(new TextDecoder().decode(pt.subarray(4,4+jl)));
  const blobBase=4+jl, urls={};
  for(const [k,[off,len,type]] of Object.entries(data.blobs||{})){
    urls[k]=URL.createObjectURL(new Blob([pt.subarray(blobBase+off,blobBase+off+len)],{type}));
  }
  data.blobUrls=urls;
  return data;
}
function codeFromHash(){const m=/[#&]k=([^&]+)/.exec(location.hash);return m?decodeURIComponent(m[1]):'';}

function lockScreen(msg){
  APP.innerHTML='<div class="lock"><h1>מדריד</h1><p>כדי לפתוח את התכנית צריך את הקוד.</p>'+
   '<form id="lf"><input id="code" autocomplete="off" autocapitalize="off" spellcheck="false" placeholder="קוד" inputmode="text">'+
   '<div class="err" id="err">'+esc(msg||'')+'</div><button class="btn" type="submit">פתיחה</button></form></div>';
  document.getElementById('lf').addEventListener('submit',e=>{e.preventDefault();tryOpen(document.getElementById('code').value,true);});
}
let ENC=null;
async function tryOpen(code,typed){
  if(!code){lockScreen();return;}
  try{
    if(!ENC)ENC=await fetchEnc();
  }catch(e){lockScreen('אין חיבור לאינטרנט. צריך לפתוח את האפליקציה פעם אחת עם אינטרנט.');return;}
  try{
    const data=await decrypt(ENC,code);
    ls.set(LS_CODE,code.trim());
    if(typed&&!codeFromHash()){try{history.replaceState(null,'',location.pathname+location.search+'#k='+encodeURIComponent(code.trim()));}catch(e){}}
    start(data);
  }catch(e){lockScreen(typed?'הקוד לא נכון. אפשר לנסות שוב.':'');}
}

/* ---------- app ---------- */
let D, PH, view;
const MAD_TZ='Europe/Madrid';
function placeOf(s){
  if(s.place)return s.place;
  const n=s.nav&&s.nav[0];if(!n)return '';
  try{return new URL(n[1]).searchParams.get('destination')||'';}catch(e){return '';}
}
function titleHtml(s){
  const q=placeOf(s);
  if(!q)return esc(s.title);
  return '<a class="place" href="https://www.google.com/maps/search/?api=1&query='+encodeURIComponent(q)+'" target="_blank" rel="noopener" onclick="event.stopPropagation()">'+esc(s.title)+'</a>';
}
function madridNow(){
  const t=/[#&]at=(\d{4}-\d\d-\d\d)T(\d\d):(\d\d)/.exec(location.hash);if(t)return {date:t[1],min:+t[2]*60+(+t[3])};
  const p=Object.fromEntries(new Intl.DateTimeFormat('en-CA',{timeZone:MAD_TZ,year:'numeric',month:'2-digit',day:'2-digit',hour:'2-digit',minute:'2-digit',hour12:false}).formatToParts(new Date()).map(x=>[x.type,x.value]));
  return {date:p.year+'-'+p.month+'-'+p.day,min:(+p.hour%24)*60+(+p.minute)};
}
const DAY_DATES={wed:'2026-12-16',thu:'2026-12-17',fri:'2026-12-18',sat:'2026-12-19',sun:'2026-12-20'};
function defaultView(){
  const d=madridNow().date;
  for(const [id,dt] of Object.entries(DAY_DATES))if(dt===d)return id;
  return d>'2026-12-20'?'sun':'wed';
}
const toMin=t=>{const m=/(\d{1,2}):(\d{2})/.exec(t||'');return m?+m[1]*60+(+m[2]):null;};

function photoSrc(key){
  if(!key)return '';
  if(key==='img/hotel.jpg')key='hotel';
  if(D.blobUrls[key])return D.blobUrls[key];
  const p=PH[key];
  if(p&&p.src)return p.src;
  return /^https:/.test(key)?key:'';
}
function figure(key){
  const src=photoSrc(key);if(!src)return '';
  const p=PH[key]||{};
  const cap=(p.name?'<span>'+esc(p.name)+'</span>':'')+(p.credit?'<a href="'+esc(safeUrl(p.creditUrl))+'" target="_blank" rel="noopener">'+esc(p.credit)+'</a>':'');
  return '<figure class="photo"><img loading="lazy" decoding="async" alt="'+esc(p.name||'')+'" src="'+esc(src)+'" onerror="this.closest(\'figure\').remove()">'+(cap?'<figcaption>'+cap+'</figcaption>':'')+'</figure>';
}
const link=(l,u,cls)=>'<a'+(cls?' class="'+cls+'"':'')+' href="'+esc(safeUrl(u))+'" target="_blank" rel="noopener">'+esc(l)+'</a>';
function tagCls(t){return /^(מאושר|ברשימת)/.test(t)?'tag ok':/^גמיש/.test(t)?'tag flex':'tag';}

function heroHtml(){
  return '<header class="hero" style="background-image:url(\''+esc(photoSrc('sol'))+'\')">'+
   '<span class="offline-pill" id="offpill" hidden>בלי אינטרנט · הכול שמור</span>'+
   '<div class="hero-text"><h1>מדריד עם מאיה</h1><p>16–20 בדצמבר 2026</p>'+
   '<p class="hotel">'+link('CoolRooms Palacio de Atocha','https://coolrooms.com/palaciodeatocha/en/contact/')+'</p></div></header>';
}

function weatherHtml(id){
  const wx=ls.get(LS_WX,null), dt=DAY_DATES[id];
  let s='';
  if(wx&&wx.daily){const i=wx.daily.time.indexOf(dt);if(i>=0)s='<span>'+Math.round(wx.daily.temperature_2m_min[i])+'°–'+Math.round(wx.daily.temperature_2m_max[i])+'°</span> תחזית';}
  if(!s)s='<span>4°–10°</span> ממוצע דצמבר';
  return '<div class="weather" id="wx">'+s+' '+link('AEMET',D.AEMET)+'</div>';
}
function refreshWeather(){
  if(!navigator.onLine)return;
  const last=ls.get(LS_WX,null);
  if(last&&Date.now()-last.at<3*3600e3)return;
  fetch('https://api.open-meteo.com/v1/forecast?latitude=40.4168&longitude=-3.7038&daily=temperature_2m_max,temperature_2m_min&timezone=Europe%2FMadrid&start_date=2026-12-16&end_date=2026-12-20')
   .then(r=>r.ok?r.json():null).then(j=>{if(j&&j.daily){j.at=Date.now();ls.set(LS_WX,j);if(DAY_DATES[view])render();}}).catch(()=>{});
}

function dayHtml(day){
  const now=madridNow(), isToday=DAY_DATES[day.id]===now.date;
  const seen=new Set();
  let h='<section class="day-head"><h2>'+esc(day.title)+'</h2><p>'+esc(day.summary)+'</p>'+weatherHtml(day.id)+'</section>';
  h+='<div class="toolbar"><button class="ghost" id="toggleAll" type="button">פתיחת כל הפרטים</button></div><ol class="line">';
  day.stops.forEach((s,i)=>{
    let cls='st';
    if(isToday){
      const late=x=>x!=null&&i>0&&x<300?x+1440:x;
      const a=late(toMin(s.tm)), next=day.stops[i+1], b=late(toMin(s.end)!=null?toMin(s.end):(next?toMin(next.tm):null));
      if(a!=null){if(b!=null&&b>a&&now.min>=b)cls+=' past';else if(now.min>=a&&(b==null||b<=a||now.min<b))cls+=' now';}
      if(!cls.includes('now')&&!h.includes('class="st now')&&!h.includes('class="st next')&&a!=null&&a>now.min)cls+=' next';
    }
    let body='';
    if(s.note)body+=String(s.note).split(/\n+/).map(p=>'<p>'+esc(p)+'</p>').join('');
    if(s.photo&&!seen.has(s.photo)){seen.add(s.photo);body+=figure(s.photo);}
    const ls_=(s.nav||[]).map(n=>link(n[0],n[1],'nav-link')).concat((s.links||[]).map(n=>link(n[0],n[1])));
    if(ls_.length)body+='<div class="links">'+ls_.join('')+'</div>';
    h+='<li class="'+cls+'"><div class="tm">'+esc(s.tm)+(s.end?' <span>עד '+esc(s.end)+'</span>':'')+(cls.includes('now')?' <span>· עכשיו</span>':cls.includes('next')?' <span>· הבא</span>':'')+'</div>'+
      '<details'+(cls.includes('now')?' open':'')+'><summary><h3>'+titleHtml(s)+'</h3>'+(s.route?'<p class="route">'+esc(s.route)+'</p>':'')+(s.tag?'<span class="'+tagCls(s.tag)+'">'+esc(s.tag)+'</span>':'')+'</summary>'+
      (body?'<div class="body">'+body+'</div>':'')+'</details></li>';
  });
  h+='</ol><section class="block"><h2>הערות</h2>';
  if(day.comments&&day.comments.length)h+=day.comments.map(c=>'<div class="comment"><div class="who">'+esc(c.a)+' · '+esc(c.t)+'</div><p>'+esc(c.b)+'</p></div>').join('');
  else h+='<p class="note">אין עדיין הערות על החלק הזה.</p>';
  return h+'</section>';
}

function lodgingHtml(){
  let h='<section class="day-head"><h2>בחירת לינה</h2><p>16–20 בדצמבר · מחירים לארבעה לילות לשניים</p></section><div id="lodging-map"><div class="msg">המפה נטענת…</div></div><div class="cards">';
  D.HOTELS.forEach((x,i)=>{
    const src=photoSrc(x.photo);
    h+='<article class="card">'+(src?'<img loading="lazy" alt="'+esc(x.name)+'" src="'+esc(src)+'" onerror="this.remove()">':'')+'<div class="in"><div class="kicker">'+esc(x.type)+'</div>'+
     '<h3><span class="rank">'+(i+1)+'</span>'+link(x.name,x.url)+'</h3><div class="price">'+esc(x.price)+'</div><div class="g">'+esc(x.address)+'</div>'+
     '<ul>'+x.info.map(t=>'<li>'+esc(t)+'</li>').join('')+'</ul><div class="links">'+
     link('Google Maps','https://www.google.com/maps/search/?api=1&query='+encodeURIComponent(x.name+' '+x.address+', Madrid'),'nav-link')+'</div></div></article>';
  });
  return h+'</div>';
}
let leafletP=null;
function loadLeaflet(){
  if(window.L)return Promise.resolve();
  if(leafletP)return leafletP;
  leafletP=new Promise((res,rej)=>{
    const c=document.createElement('link');c.rel='stylesheet';c.href='https://unpkg.com/leaflet@1.9.4/dist/leaflet.css';c.crossOrigin='';document.head.appendChild(c);
    const s=document.createElement('script');s.src='https://unpkg.com/leaflet@1.9.4/dist/leaflet.js';s.crossOrigin='';s.onload=res;s.onerror=()=>{leafletP=null;rej();};document.head.appendChild(s);
  });
  return leafletP;
}
function initMap(){
  const el=document.getElementById('lodging-map');if(!el)return;
  const fail=()=>{el.innerHTML='<div class="msg">המפה צריכה אינטרנט. הכתובות והקישורים למפות מופיעים בכרטיסים.</div>';};
  if(!navigator.onLine){fail();return;}
  loadLeaflet().then(()=>{
    if(!document.body.contains(el))return;
    el.innerHTML='';
    const m=L.map(el,{scrollWheelZoom:false,attributionControl:true});
    L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png',{maxZoom:19,attribution:'© OpenStreetMap'}).addTo(m);
    const pts=D.HOTELS.map((x,i)=>{L.marker(x.coords,{icon:L.divIcon({className:'',html:'<div class="lodging-mark">'+(i+1)+'</div>',iconSize:[28,28],iconAnchor:[14,14]})}).addTo(m).bindPopup(esc(x.name));return x.coords;});
    m.fitBounds(pts,{padding:[30,30]});
  }).catch(fail);
}

function diningHtml(){
  const W=D.CRIT.reduce((a,c)=>a+c[1],0);
  const DAYN=[['רביעי','יום רביעי · 16.12'],['חמישי','יום חמישי · 17.12'],['שישי','יום שישי · 18.12'],['שבת','יום שבת · 19.12'],['ראשון','יום ראשון · 20.12']];
  const dayOf=tag=>{for(let i=0;i<DAYN.length;i++)if(tag.includes(DAYN[i][0]))return i;return 99;};
  const tmOf=tag=>{const m=/(\d{1,2}):(\d\d)/.exec(tag);return m?+m[1]*60+(+m[2]):9999;};
  const rows=D.DINING.map(r=>({r,score:Math.round(10*r[6].reduce((a,v,i)=>a+v*D.CRIT[i][1],0)/W),day:dayOf(r[1]),ok:/מאושר/.test(r[1])?0:1,tm:tmOf(r[1])}))
    .sort((a,b)=>a.day-b.day||a.ok-b.ok||a.tm-b.tm||b.score-a.score);
  let h='<section class="day-head"><h2>מסעדות וברים</h2><p>לפי סדר הימים. בכל יום ההזמנה המאושרת קודם.</p></section>';
  let cur=-1;
  rows.forEach(({r,score,day})=>{
    if(day!==cur){if(cur!==-1)h+='</div>';cur=day;h+='<h3 class="dining-day">'+(day===99?'בלי יום קבוע':DAYN[day][1])+'</h3><div class="cards">';}
    const [name,tag,note,url,extra,photo,vals,google,price,rSrc,pSrc]=r;
    const ls_=[link('פרטים והזמנות',url),link('Google Maps','https://www.google.com/maps/search/?api=1&query='+encodeURIComponent(name+', Madrid'),'nav-link'),link('מקור הדירוג',rSrc),link('מקור המחיר',pSrc)];
    if(extra)ls_.push(link('עוד',extra));
    const src=photoSrc(photo);
    h+='<article class="card">'+(src?'<img loading="lazy" alt="'+esc(name)+'" src="'+esc(src)+'" onerror="this.remove()">':'')+'<div class="in"><div class="kicker">'+esc(tag)+'</div>'+
     '<h3>'+esc(name)+'</h3><div class="price">'+esc(price)+' לאדם</div><div class="g">דירוג Google: '+esc(google)+'</div>'+
     '<p>'+esc(note)+'</p><details><summary>התאמה '+score+'/100</summary><div class="g">'+D.CRIT.map((c,j)=>esc(c[0])+' '+vals[j]+'/10').join(' · ')+'</div></details>'+
     '<div class="links">'+ls_.join('')+'</div></div></article>';
  });
  if(cur!==-1)h+='</div>';
  h+='<p class="note">משקל בציון: '+D.CRIT.map(c=>esc(c[0])+' '+(Math.round(c[1]/W*1000)/10)+'%').join(' · ')+'</p>';
  return h;
}

function moreHtml(){
  const done=ls.get(LS_TASKS,{});
  const n=D.TASKS.filter(t=>done[t[0]]).length;
  const open=D.TASKS.filter(t=>!done[t[0]]);
  let h='<section class="block"><h2>מה נשאר לסגור</h2>'+(open.length?'<ul class="tasklist">'+
    open.map(t=>'<li><label><input type="checkbox" data-task="'+esc(t[0])+'"><span>'+esc(t[1])+'</span></label></li>').join('')+'</ul>':'<p class="note">הכול סגור.</p>')+
    (n?'<p class="note">'+n+' הושלמו והוסרו מהרשימה. <button type="button" class="ghost" data-restore="1">החזרה</button></p>':'')+'</section>';
  h+='<section class="block"><h2>הזמנות מאושרות</h2><ul class="bookings">'+D.BOOKINGS.map(b=>'<li><span>'+esc(b[0])+'</span><span>'+esc(b[1])+'</span></li>').join('')+'</ul></section>';
  h+='<section class="block"><h2>מקורות לתחבורה ולתאריכים</h2><p class="note">'+esc(D.SOURCES.text)+'</p><div class="links">'+D.SOURCES.links.map(l=>link(l[0],l[1])).join('')+'</div></section>';
  return h;
}

function navHtml(){
  const days=D.DAYS.map(d=>'<button type="button" data-view="'+d.id+'"'+(view===d.id?' aria-current="true"':'')+'><b>'+esc(DAY_DATES[d.id].slice(8))+'</b><span>'+esc(d.short.split(' ')[0])+'</span></button>').join('');
  const ex=[['dining','אוכל','✦'],['more','עוד','⋯']].map(x=>'<button type="button" data-view="'+x[0]+'"'+(view===x[0]?' aria-current="true"':'')+'><b>'+x[2]+'</b><span>'+x[1]+'</span></button>').join('');
  return '<nav class="nav" aria-label="ניווט"><div class="nav-inner">'+days+'<span class="sep"></span>'+ex+'</div></nav>';
}

function render(keepScroll){
  const y=window.scrollY;
  let main;
  const day=D.DAYS.find(d=>d.id===view);
  if(day)main=dayHtml(day);else if(view==='lodging'){view=defaultView();main=dayHtml(D.DAYS.find(d=>d.id===view));}else if(view==='dining')main=diningHtml();else main=moreHtml();
  APP.innerHTML=heroHtml()+'<main>'+main+'</main>'+navHtml();
  updateOnline();
  if(view==='lodging')initMap();
  if(keepScroll)window.scrollTo(0,y);
}
function scrollToNow(){
  if(!DAY_DATES[view]||DAY_DATES[view]!==madridNow().date)return;
  const el=document.querySelector('.st.now')||document.querySelector('.st.next');
  if(!el)return;
  // one stop of context above, unless it is the first stop
  const prev=el.previousElementSibling;
  const target=prev&&el.classList.contains('next')?prev:el;
  requestAnimationFrame(()=>target.scrollIntoView({block:'start'}));
}
function goNow(){view=defaultView();render();window.scrollTo(0,0);scrollToNow();}
function updateOnline(){const p=document.getElementById('offpill');if(p)p.hidden=navigator.onLine;}

function start(data){
  D=data;PH=data.PHOTOS||{};
  view=defaultView();
  document.title='מדריד עם מאיה';
  APP.addEventListener('click',e=>{
    const b=e.target.closest('[data-view]');
    if(b){view=b.dataset.view;render();window.scrollTo(0,0);return;}
    if(e.target.id==='toggleAll'){
      const ds=[...document.querySelectorAll('.line details')];const open=!ds.every(d=>d.open);
      ds.forEach(d=>d.open=open);e.target.textContent=open?'סגירת כל הפרטים':'פתיחת כל הפרטים';
    }
  });
  APP.addEventListener('click',e=>{if(e.target.dataset&&e.target.dataset.restore){ls.set(LS_TASKS,{});render(true);}});
  APP.addEventListener('change',e=>{
    const t=e.target.dataset&&e.target.dataset.task;if(!t)return;
    const done=ls.get(LS_TASKS,{});done[t]=e.target.checked;ls.set(LS_TASKS,done);render(true);
  });
  window.addEventListener('online',()=>{updateOnline();refreshWeather();if(view==='lodging')initMap();});
  window.addEventListener('offline',updateOnline);
  let hiddenAt=0;
  document.addEventListener('visibilitychange',()=>{
    if(document.hidden){hiddenAt=Date.now();return;}
    // back after a while: jump to where we are now; a short switch away keeps the place
    if(hiddenAt&&Date.now()-hiddenAt>15*60e3)goNow();else if(DAY_DATES[view])render(true);
  });
  window.addEventListener('pageshow',e=>{if(e.persisted)goNow();});
  render();scrollToNow();refreshWeather();
}

tryOpen(codeFromHash()||ls.get(LS_CODE,''),false);
window.addEventListener('hashchange',()=>{if(!D&&codeFromHash())tryOpen(codeFromHash(),true);});
})();

const V='madrid-v15';
const CORE=['./','index.html','app.js','style.css','manifest.webmanifest','data.enc','icons/icon-192.png','icons/icon-512.png','icons/apple-touch-icon.png',
'fonts/rubik-hebrew-400-normal.woff2','fonts/rubik-hebrew-500-normal.woff2','fonts/rubik-hebrew-700-normal.woff2','fonts/rubik-latin-400-normal.woff2','fonts/rubik-latin-500-normal.woff2','fonts/rubik-latin-700-normal.woff2'];
self.addEventListener('install',e=>{e.waitUntil(caches.open(V).then(c=>c.addAll(CORE)).then(()=>self.skipWaiting()));});
self.addEventListener('activate',e=>{e.waitUntil(caches.keys().then(ks=>Promise.all(ks.filter(k=>k.startsWith('madrid-')&&k!==V&&k!=='madrid-ext').map(k=>caches.delete(k)))).then(()=>self.clients.claim()));});
self.addEventListener('fetch',e=>{
  const r=e.request;if(r.method!=='GET')return;
  const u=new URL(r.url);
  if(u.origin===location.origin){
    // network first so updates arrive, cache fallback offline
    e.respondWith(fetch(r).then(res=>{if(res.ok){const c=res.clone();caches.open(V).then(x=>x.put(r.mode==='navigate'?'index.html':r,c));}return res;})
      .catch(()=>caches.match(r.mode==='navigate'?'index.html':r,{ignoreSearch:true})));
    return;
  }
  if(u.hostname==='api.open-meteo.com'||u.hostname.endsWith('tile.openstreetmap.org'))return;
  if(r.destination==='image'||u.hostname==='unpkg.com'){
    e.respondWith(caches.open('madrid-ext').then(c=>c.match(r).then(hit=>hit||fetch(r).then(res=>{if(res.ok||res.type==='opaque')c.put(r,res.clone());return res;}))));
  }
});

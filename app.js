/* מילים — synced lyrics for whatever Spotify is playing, with an offline library.
 * Free parts only: Spotify Web API (Authorization Code + PKCE, no server, no secret)
 * and LRCLIB (free, open lyrics database with time-synced LRC lyrics).
 */
'use strict';

/* ---------- pure helpers (also tested in node) ---------- */

function parseLRC(lrc) {
  const out = [];
  if (!lrc) return out;
  for (const raw of lrc.split(/\r?\n/)) {
    const tags = [...raw.matchAll(/\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]/g)];
    if (!tags.length) continue;
    const text = raw.replace(/\[[^\]]*\]/g, '').trim();
    for (const m of tags) {
      const frac = m[3] ? parseInt(m[3], 10) / Math.pow(10, m[3].length) : 0;
      out.push({ t: parseInt(m[1], 10) * 60 + parseInt(m[2], 10) + frac, text });
    }
  }
  out.sort((a, b) => a.t - b.t);
  return out;
}

// Index of the line being sung at time t (seconds), -1 before the first line.
function lineAt(lines, t) {
  let lo = 0, hi = lines.length - 1, ans = -1;
  while (lo <= hi) {
    const mid = (lo + hi) >> 1;
    if (lines[mid].t <= t) { ans = mid; lo = mid + 1; } else hi = mid - 1;
  }
  return ans;
}

function norm(s) {
  return (s || '').toLowerCase()
    .replace(/\(.*?\)|\[.*?\]/g, ' ')          // (feat. ...), [Live]
    .replace(/\s+-\s+.*$/, ' ')                // " - Remastered 2011"
    .replace(/\bfeat\.?.*$|\bft\.?.*$/, ' ')
    .replace(/[^\p{L}\p{N}]+/gu, ' ')
    .trim();
}
function songKey(title, artist) { return norm(artist) + '|' + norm(title); }

if (typeof module !== 'undefined') { module.exports = { parseLRC, lineAt, norm, songKey }; }

/* ---------- browser app ---------- */
if (typeof window !== 'undefined') (function () {

const $ = id => document.getElementById(id);
const LRCLIB = 'https://lrclib.net/api';
const SCOPES = 'user-read-currently-playing user-read-playback-state user-read-recently-played user-library-read playlist-read-private playlist-read-collaborative';
const REDIRECT = location.origin + location.pathname;
const S = localStorage;
let toastT;
function toast(t) { const el = $('toast'); el.textContent = t; el.classList.add('show'); clearTimeout(toastT); toastT = setTimeout(() => el.classList.remove('show'), 4000); }
const PAL = [['#ff9f6b','#ffe2a8','#c94c63'],['#7fe3d4','#d9fbf6','#2b7fa3'],['#ffd27a','#fff1c9','#c9733f'],['#9ec9ff','#eef6ff','#35588f'],['#b7f08a','#f1ffe3','#3d8f5c']];
function coverHTML(k) { let h = 5381; for (const c of k) h = (h * 33 + c.charCodeAt(0)) % 1000003; const p = PAL[h % PAL.length];
  return `<div class="cover" aria-hidden="true" style="background:${p[0]}"><i style="background:${p[1]}"></i><i style="background:${p[2]}"></i></div>`; }
function setCover(k) { $('cover').outerHTML = coverHTML(k || 'מילים').replace('class="cover"', 'class="cover" id="cover"'); }
function setSrc(text, on) { $('src').textContent = text; $('srcChip').className = 'chip' + (on ? ' on' : ''); }
function fmt(t) { t = Math.max(0, Math.floor(t || 0)); return Math.floor(t / 60) + ':' + String(t % 60).padStart(2, '0'); }

/* ----- IndexedDB: the offline library ----- */
let dbp;
function db() {
  if (!dbp) dbp = new Promise((res, rej) => {
    const r = indexedDB.open('milim', 1);
    r.onupgradeneeded = () => r.result.createObjectStore('songs', { keyPath: 'key' });
    r.onsuccess = () => res(r.result); r.onerror = () => rej(r.error);
  });
  return dbp;
}
async function dbGet(key) {
  const d = await db();
  return new Promise(res => { const q = d.transaction('songs').objectStore('songs').get(key); q.onsuccess = () => res(q.result); q.onerror = () => res(null); });
}
async function dbPut(v) {
  const d = await db();
  return new Promise(res => { const tx = d.transaction('songs', 'readwrite'); tx.objectStore('songs').put(v); tx.oncomplete = () => res(); tx.onerror = () => res(); });
}
async function dbAll() {
  const d = await db();
  return new Promise(res => { const q = d.transaction('songs').objectStore('songs').getAll(); q.onsuccess = () => res(q.result || []); q.onerror = () => res([]); });
}

/* ----- lyrics lookup: library first, then LRCLIB ----- */
async function findLyrics({ title, artist, album, duration, spotifyId }) {
  const key = songKey(title, artist);
  const byId = spotifyId && await dbGet('sp:' + spotifyId);
  if (byId) return byId;
  const cached = await dbGet(key);
  if (cached) { if (spotifyId) await dbPut({ ...cached, key: 'sp:' + spotifyId }); return cached; }
  if (!navigator.onLine) return null;

  let hit = null;
  try {
    const p = new URLSearchParams({ track_name: title, artist_name: artist });
    if (album) p.set('album_name', album);
    if (duration) p.set('duration', Math.round(duration));
    const r = await fetch(`${LRCLIB}/get?${p}`);
    if (r.ok) hit = await r.json();
  } catch (e) { /* fall through to search */ }

  if (!hit || !hit.syncedLyrics) {
    try {
      const r = await fetch(`${LRCLIB}/search?${new URLSearchParams({ q: `${norm(title)} ${norm(artist)}` })}`);
      if (r.ok) {
        const list = await r.json();
        const close = x => !duration || Math.abs((x.duration || 0) - duration) < 6;
        hit = list.find(x => x.syncedLyrics && close(x)) || list.find(x => x.syncedLyrics) || hit || list[0] || null;
      }
    } catch (e) { /* offline or blocked */ }
  }
  if (!hit) return null;
  return saveHit(hit, { title, artist, duration, spotifyId });
}
async function saveHit(hit, { title, artist, duration, spotifyId }) {
  const key = songKey(title, artist);
  const rec = {
    key, title, artist, duration: duration || hit.duration || null,
    synced: parseLRC(hit.syncedLyrics), plain: hit.plainLyrics || '',
    instrumental: !!hit.instrumental, savedAt: Date.now(),
  };
  await dbPut(rec);
  if (spotifyId) await dbPut({ ...rec, key: 'sp:' + spotifyId });
  return rec;
}

/* ----- Spotify auth (PKCE) ----- */
const b64url = buf => btoa(String.fromCharCode(...new Uint8Array(buf))).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
async function connectSpotify() {
  const clientId = $('clientId').value.trim();
  if (!clientId) { toast('צריך להדביק Client ID קודם'); return; }
  S.setItem('clientId', clientId);
  const verifier = b64url(crypto.getRandomValues(new Uint8Array(48)));
  S.setItem('pkce', verifier);
  const challenge = b64url(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(verifier)));
  location.href = 'https://accounts.spotify.com/authorize?' + new URLSearchParams({
    response_type: 'code', client_id: clientId, scope: SCOPES, redirect_uri: REDIRECT,
    code_challenge_method: 'S256', code_challenge: challenge,
  });
}
async function tokenRequest(body) {
  const r = await fetch('https://accounts.spotify.com/api/token', {
    method: 'POST', headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ client_id: S.getItem('clientId'), ...body }),
  });
  if (!r.ok) throw new Error('token ' + r.status);
  const j = await r.json();
  S.setItem('access', j.access_token);
  S.setItem('expires', String(Date.now() + (j.expires_in - 60) * 1000));
  if (j.refresh_token) S.setItem('refresh', j.refresh_token);
  if (j.scope) S.setItem('scope', j.scope);
}
async function finishLoginIfReturning() {
  const p = new URLSearchParams(location.search);
  if (!p.get('code')) return;
  history.replaceState(null, '', REDIRECT);
  try {
    await tokenRequest({ grant_type: 'authorization_code', code: p.get('code'), redirect_uri: REDIRECT, code_verifier: S.getItem('pkce') });
  } catch (e) { toast('ההתחברות ל-Spotify לא הצליחה. כדאי לבדוק את ה-Client ID ואת כתובת החזרה.'); }
}
async function accessToken() {
  if (!S.getItem('refresh')) return null;
  if (Date.now() < +S.getItem('expires')) return S.getItem('access');
  try { await tokenRequest({ grant_type: 'refresh_token', refresh_token: S.getItem('refresh') }); }
  catch (e) { return null; }
  return S.getItem('access');
}
async function spotify(path) {
  const tok = await accessToken();
  if (!tok) return { status: 401 };
  const r = await fetch('https://api.spotify.com/v1' + path, { headers: { Authorization: 'Bearer ' + tok } });
  if (r.status === 204) return { status: 204 };
  return { status: r.status, json: r.ok ? await r.json() : null };
}

/* ----- playback clock ----- */
// mode: 'spotify' (position from Spotify), 'manual' (user-started clock), 'demo'
const st = { mode: 'spotify', song: null, playing: false, basePos: 0, baseAt: 0, cur: -2, trackId: undefined };
const offset = () => parseFloat(S.getItem('offset') || '0') || 0;
const now = () => performance.now() / 1000;
function position() { return st.playing ? st.basePos + (now() - st.baseAt) : st.basePos; }
function setClock(pos, playing) { st.basePos = pos; st.baseAt = now(); st.playing = playing; }

/* ----- rendering ----- */
function showMessage(html) { $('lyrics').innerHTML = `<p class="msg">${html}</p>`; st.cur = -2; }
function setHeader(title, artist) { $('song').textContent = title || 'מילים'; $('artist').textContent = artist || ''; setCover((artist || '') + (title || '')); }
function renderSong(rec) {
  st.song = rec; st.cur = -2;
  $('progress').classList.toggle('hide', !(rec && rec.synced && rec.synced.length));
  const box = $('lyrics');
  if (!rec) { showMessage('לא מצאתי מילים לשיר הזה.<br>אפשר לנסות "חיפוש שיר".'); return; }
  if (rec.instrumental) { showMessage('השיר הזה בלי מילים.'); return; }
  if (!rec.synced.length) {
    box.innerHTML = rec.plain ? rec.plain.split('\n').map(l => `<p class="line">${esc(l) || '&nbsp;'}</p>`).join('') + '<p class="msg">לשיר הזה יש רק מילים לא מסונכרנות.</p>'
      : '<p class="msg">אין מילים לשיר הזה.</p>';
    return;
  }
  box.innerHTML = rec.synced.map((l, i) =>
    `<p class="line${l.text ? '' : ' gap'}" data-i="${i}">${l.text ? esc(l.text) : '♪'}</p>`).join('');
}
function rowHTML(t, a, badge, attr) { return `<div class="item" ${attr}>${coverHTML(a + t)}<div class="tx"><div>${esc(t)}</div><small>${esc(a)}</small></div>${badge}</div>`; }
function esc(s) { return s.replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c])); }
function tick() {
  const rec = st.song;
  if (rec && rec.synced && rec.synced.length) {
    const i = lineAt(rec.synced, position() - offset());
    if (i !== st.cur) {
      const nodes = $('lyrics').querySelectorAll('.line');
      const FALL = [1, .8, .62, .46, .34, .24];
      nodes.forEach((n, k) => { n.classList.toggle('cur', k === i); n.classList.toggle('past', k < i); n.style.opacity = k > i ? (FALL[k - i - 1] ?? .2) : ''; });
      const el = nodes[Math.max(i, 0)];
      if (el) el.scrollIntoView({ block: 'center', behavior: 'smooth' });
      st.cur = i;
    }
  }
  const rec2 = st.song, d = (rec2 && rec2.duration) || 0;
  if (d) { const p = Math.min(d, Math.max(0, position() - offset())), sec = Math.floor(p);
    if (sec !== st.sec) { st.sec = sec; $('tNow').textContent = fmt(p); $('tDur').textContent = fmt(d); $('barFill').style.width = (100 * p / d) + '%'; } }
  requestAnimationFrame(tick);
}
// Tapping a line says "this line is being sung right now": re-syncs the manual clock,
// or adjusts the offset in Spotify mode.
$('lyrics').addEventListener('click', e => {
  const n = e.target.closest('.line'); if (!n || !st.song || !st.song.synced.length) return;
  const t = st.song.synced[+n.dataset.i].t;
  if (st.mode === 'spotify') { const o = +(position() - t).toFixed(2); S.setItem('offset', String(o)); $('offset').value = o; }
  else setClock(t, true);
  st.cur = -2;
});

function netPill() {
  $('net').textContent = navigator.onLine ? 'מחובר' : 'בלי אינטרנט';
  $('netChip').className = 'chip ' + (navigator.onLine ? 'on' : 'off');
}
window.addEventListener('online', netPill); window.addEventListener('offline', netPill);

/* ----- Spotify polling ----- */
// Shows why no lyrics are on screen, once per state.
function status(id, title, msg) {
  if (st.trackId === id) return;
  st.trackId = id; setHeader('מילים', title); showMessage(msg);
}
async function poll() {
  if (st.mode !== 'spotify') return;
  setSrc('Spotify', !!S.getItem('refresh'));
  if (!S.getItem('refresh')) { setHeader('מילים', 'לא מחובר'); showMessage('כדי לראות מילים לשיר שמתנגן ב-Spotify, נכנסים ל"הגדרות" ומתחברים.<br><br>בלי חיבור אפשר להשתמש ב"חיפוש שיר" וב"השירים שלי".'); return; }
  if (!navigator.onLine) {
    setSrc('Spotify', false);
    if (st.trackId !== 'offline') { st.trackId = 'offline'; setHeader('אין אינטרנט', 'בחר שיר מ"השירים שלי"'); showMessage('Spotify לא יכול לומר מה מתנגן בלי אינטרנט.<br>פותחים את "השירים שלי", בוחרים את השיר ולוחצים "התחלה".'); }
    return;
  }
  let r;
  try { r = await spotify('/me/player/currently-playing?additional_types=track,episode'); }
  catch (e) { return status('err', 'לא הצלחתי לשאול את Spotify מה מתנגן', 'בודק שוב בעוד כמה שניות. (' + (e.message || e) + ')'); }
  if (r.status === 401) return status('401', 'צריך להתחבר מחדש', 'נכנסים ל"הגדרות", לוחצים "להתנתק" ואז "להתחבר ל-Spotify".');
  if (r.status === 403) return status('403', 'Spotify לא נותן גישה', 'בדרך כלל זה כי החשבון לא מופיע ב-Users and Management של האפליקציה באתר המפתחים של Spotify.');
  if (r.status === 429) return status('429', 'Spotify מבקש להאט', 'אני מנסה שוב בעוד כמה שניות.');
  if (r.status !== 200 && r.status !== 204) return status('s' + r.status, 'Spotify החזיר שגיאה', 'קוד ' + r.status + '. אני מנסה שוב בעוד כמה שניות.');
  if (r.status === 204 || !r.json || !r.json.item) {
    const kind = r.json && r.json.currently_playing_type;
    if (kind === 'ad') return status('ad', 'פרסומת ב-Spotify', 'המילים יופיעו כשהשיר יתחיל.');
    return status(null, 'שום דבר לא מתנגן ב-Spotify', 'Spotify לא מדווח על שיר שמתנגן. אם שיר מתנגן, כדאי לבדוק שהוא לא ב"הפעלה פרטית" (Private session) ולהשהות ולהפעיל אותו שוב.');
  }
  const j = r.json, it = j.item;
  // position as of the moment the answer arrived
  setClock(j.progress_ms / 1000, j.is_playing);
  if (it.id !== st.trackId) {
    st.trackId = it.id;
    const artist = (it.artists || []).map(a => a.name).join(', ');
    setHeader(it.name, artist);
    showMessage('מחפש מילים…');
    const rec = await findLyrics({ title: it.name, artist: ((it.artists || [])[0] || {}).name || artist || (it.show && it.show.name) || '', album: it.album && it.album.name, duration: it.duration_ms / 1000, spotifyId: it.id });
    if (st.trackId === it.id) renderSong(rec);
  }
}
setInterval(poll, 3000);

/* ----- whole library: lyrics for every saved song, playlist and album ----- */
// Spotify doesn't tell apps which songs are downloaded, so we cover everything the
// downloads come from: Liked Songs, the user's playlists and saved albums.
async function spotifyAll(path, pick) {
  const out = [];
  let url = path;
  while (url) {
    let r;
    for (let tries = 0; tries < 4; tries++) {
      r = await spotify(url);
      if (r.status !== 429) break;
      await new Promise(res => setTimeout(res, 3000 * (tries + 1)));
    }
    if (r.status === 401 || r.status === 403) { const e = new Error('scope'); e.status = r.status; throw e; }
    if (!r.json) break;
    out.push(...pick(r.json));
    url = r.json.next ? r.json.next.replace('https://api.spotify.com/v1', '') : null;
  }
  return out;
}
const isSong = x => !x.key.startsWith('sp:') && !x.key.startsWith('miss:');
const asTrack = (t, albumName) => t && t.id && t.name && t.artists ? {
  id: t.id, title: t.name, artist: (t.artists[0] || {}).name || '', album: (t.album && t.album.name) || albumName || '',
  duration: (t.duration_ms || 0) / 1000 } : null;
async function libraryTracks(onPhase) {
  onPhase('קורא את השירים שאהבת…');
  const liked = await spotifyAll('/me/tracks?limit=50', j => j.items.map(x => asTrack(x.track || x.item)));
  onPhase('קורא את הפלייליסטים…');
  let lists = [];
  try { lists = await spotifyAll('/me/playlists?limit=50', j => j.items.filter(Boolean)); } catch (e) {}
  const fromLists = [];
  for (const [i, pl] of lists.entries()) {
    onPhase(`קורא פלייליסט ${i + 1} מתוך ${lists.length}…`);
    try { fromLists.push(...await spotifyAll(`/playlists/${pl.id}/items?limit=50&additional_types=track`, j => j.items.map(x => asTrack(x.item || x.track)))); }
    catch (e) { /* playlists you only follow can be closed to apps */ }
  }
  onPhase('קורא את האלבומים…');
  let albums = [];
  try { albums = await spotifyAll('/me/albums?limit=50', j => j.items.flatMap(x => ((x.album && x.album.tracks && x.album.tracks.items) || []).map(t => asTrack(t, x.album.name)))); } catch (e) {}
  const seen = new Set();
  return [...liked, ...fromLists, ...albums].filter(t => t && !seen.has(t.id) && seen.add(t.id));
}
let syncing = false;
async function syncLibrary({ quiet } = {}) {
  const btn = $('btnPrefetch'), note = $('syncNote'), bar = $('syncBar'), fill = $('syncFill');
  if (syncing) return;
  if (!S.getItem('refresh')) { if (!quiet) toast('צריך להתחבר ל-Spotify קודם, ב"הגדרות"'); return; }
  if (!navigator.onLine) { if (!quiet) toast('ההורדה צריכה אינטרנט'); return; }
  if (!(S.getItem('scope') || '').includes('user-library-read')) {
    if (!quiet) { toast('צריך להתחבר שוב ל-Spotify כדי לאשר גישה לשירים שלך'); openSheet('sheetSettings'); }
    return;
  }
  syncing = true; btn.disabled = true; bar.classList.remove('hide'); fill.style.width = '0%';
  const phase = t => { note.textContent = t; };
  let tracks;
  try { tracks = await libraryTracks(phase); }
  catch (e) { syncing = false; btn.disabled = false; bar.classList.add('hide'); phase('Spotify לא אישר גישה לשירים. כדאי להתחבר מחדש ב"הגדרות".'); return; }
  const missUntil = Date.now() - 14 * 86400e3;
  const todo = [];
  for (const t of tracks) {
    if (await dbGet('sp:' + t.id)) continue;
    const m = await dbGet('miss:' + t.id);
    if (m && m.at > missUntil) continue;
    todo.push(t);
  }
  let done = 0, found = 0, i = 0;
  const show = () => { phase(`מוריד מילים: ${done} מתוך ${todo.length}. כדאי להשאיר את המסך פתוח.`); fill.style.width = (todo.length ? 100 * done / todo.length : 100) + '%'; };
  show();
  async function worker() {
    while (i < todo.length && navigator.onLine) {
      const t = todo[i++];
      const rec = await findLyrics({ title: t.title, artist: t.artist, album: t.album, duration: t.duration, spotifyId: t.id });
      if (rec) found++; else if (navigator.onLine) await dbPut({ key: 'miss:' + t.id, at: Date.now() });
      done++; show();
    }
  }
  await Promise.all([worker(), worker(), worker(), worker()]);
  const total = (await dbAll()).filter(x => x.key.startsWith('sp:')).length;
  S.setItem('lastSync', String(Date.now()));
  syncing = false; btn.disabled = false; btn.textContent = 'לעדכן'; bar.classList.add('hide');
  phase(done < todo.length ? `ההורדה נעצרה ב-${done} מתוך ${todo.length}. לוחצים "לעדכן" כדי להמשיך.`
    : `מוכן: ${total} שירים זמינים בלי אינטרנט. לשירים חדשים לוחצים "לעדכן".`);
  if (!quiet && found) toast(`נוספו מילים ל-${found} שירים`);
  renderLibrary();
}
async function syncNoteInit() {
  const total = (await dbAll()).filter(x => x.key.startsWith('sp:')).length;
  if (total) { $('syncNote').textContent = `${total} שירים מ-Spotify זמינים בלי אינטרנט`; $('btnPrefetch').textContent = 'לעדכן'; }
}

/* ----- library & search sheets ----- */
function openSheet(id) { $(id).classList.add('open'); }
document.querySelectorAll('.sheet').forEach(sh => sh.addEventListener('click', e => {
  if (sh.id !== 'sheetManual' && (e.target === sh || e.target.hasAttribute('data-close'))) { sh.classList.remove('open'); navOn('btnNow'); }
}));
async function renderLibrary() {
  const f = norm($('libFilter').value);
  const all = (await dbAll()).filter(isSong)
    .filter(x => !f || norm(x.title + ' ' + x.artist).includes(f))
    .sort((a, b) => b.savedAt - a.savedAt);
  $('libList').innerHTML = all.length ? all.map(x =>
    rowHTML(x.title, x.artist, x.synced.length ? '<span class="ok">מסונכרן</span>' : '<span class="no">בלי סנכרון</span>', `data-k="${esc(x.key)}"`)).join('')
    : '<p class="note">עוד אין שירים שמורים. כל שיר שהמילים שלו מוצגות נשמר כאן אוטומטית.</p>';
}
$('libList').addEventListener('click', async e => {
  const it = e.target.closest('.item'); if (!it) return;
  startManual(await dbGet(it.dataset.k));
});
$('libFilter').addEventListener('input', renderLibrary);

async function doSearch() {
  const q = $('q').value.trim(); if (!q) return;
  // library first (works offline)
  const local = (await dbAll()).filter(x => isSong(x) && norm(x.title + ' ' + x.artist).includes(norm(q)));
  let remote = [];
  if (navigator.onLine) {
    $('searchList').innerHTML = '<p class="note">מחפש…</p>';
    try { const r = await fetch(`${LRCLIB}/search?${new URLSearchParams({ q })}`); if (r.ok) remote = await r.json(); } catch (e) {}
  }
  window.__remote = remote;
  $('searchList').innerHTML =
    local.map(x => rowHTML(x.title, x.artist, '<span class="ok">שמור</span>', `data-k="${esc(x.key)}"`)).join('') +
    remote.slice(0, 20).map((x, i) => rowHTML(x.trackName || '', (x.artistName || '') + ' · ' + fmt(x.duration), x.syncedLyrics ? '<span class="ok">מסונכרן</span>' : '<span class="no">בלי סנכרון</span>', `data-r="${i}"`)).join('') ||
    `<p class="note">${navigator.onLine ? 'לא נמצאו תוצאות.' : 'אין אינטרנט, ולא מצאתי את השיר בשירים השמורים.'}</p>`;
}
$('searchList').addEventListener('click', async e => {
  const it = e.target.closest('.item'); if (!it) return;
  if (it.dataset.k) return startManual(await dbGet(it.dataset.k));
  const x = window.__remote[+it.dataset.r];
  const rec = { key: songKey(x.trackName, x.artistName), title: x.trackName, artist: x.artistName, duration: x.duration,
    synced: parseLRC(x.syncedLyrics), plain: x.plainLyrics || '', instrumental: !!x.instrumental, savedAt: Date.now() };
  await dbPut(rec);
  startManual(rec);
});
$('btnDoSearch').onclick = doSearch;
$('q').addEventListener('keydown', e => { if (e.key === 'Enter') doSearch(); });

/* ----- manual mode: any player, or a flight with no internet ----- */
function startManual(rec) {
  if (!rec) return;
  document.querySelectorAll('.sheet').forEach(s => s.classList.remove('open'));
  st.mode = 'manual'; st.trackId = 'manual'; navOn('btnNow');
  setHeader(rec.title, rec.artist); setSrc(navigator.onLine ? 'מצב ידני' : 'מצב טיסה', true);
  setClock(0, false); renderSong(rec); playIcon();
  document.body.classList.add('manual');
  $('manualTitle').textContent = (navigator.onLine ? 'מצב ידני · ' : 'מצב טיסה · ') + rec.title;
  $('btnManualExit').textContent = S.getItem('refresh') ? 'חזרה ל-Spotify' : 'סגירה';
  openSheet('sheetManual');
}
function playIcon() { $('playPath').setAttribute('d', st.playing ? 'M6 4h4v16H6zM14 4h4v16h-4z' : 'M7 4v16l13-8z'); $('btnManualStart').setAttribute('aria-label', st.playing ? 'עצירה' : 'נגן'); }
$('btnManualStart').onclick = () => { setClock(position(), !st.playing); playIcon(); };
$('btnManualPause').onclick = () => setClock(position(), false);
$('btnBack5').onclick = () => setClock(Math.max(0, position() - 5), st.playing);
$('btnFwd5').onclick = () => setClock(position() + 5, st.playing);
$('btnManualExit').onclick = () => { st.mode = 'spotify'; st.trackId = undefined; document.body.classList.remove('manual'); $('sheetManual').classList.remove('open'); poll(); };
$('songRow').addEventListener('click', () => { if (st.mode !== 'spotify') openSheet('sheetManual'); });

/* ----- demo: shows the sync with made-up lyrics, no account needed ----- */
function demo() {
  const lrc = ['[00:00.50]♪', '[00:02.00]זאת הדגמה של מילים מסונכרנות', '[00:05.00]כל שורה נדלקת בזמן שלה', '[00:08.00]והמסך גולל לבד',
    '[00:11.00]לוחצים על שורה כדי ליישר את הזמן', '[00:14.00]כל שיר שהוצג נשמר לטיסה', '[00:17.00]וזהו, תהנה מהנסיעה', '[00:20.00]♪'].join('\n');
  document.querySelectorAll('.sheet').forEach(s => s.classList.remove('open'));
  st.mode = 'demo'; st.trackId = 'demo'; document.body.classList.remove('manual'); navOn('btnNow');
  setHeader('שיר הדגמה', 'מילים'); setSrc('הדגמה', true);
  renderSong({ key: 'demo', title: 'שיר הדגמה', artist: 'מילים', duration: 22, synced: parseLRC(lrc), plain: '' });
  setClock(0, true);
  setTimeout(() => { if (st.mode === 'demo') { setClock(0, true); st.cur = -2; } }, 22000);
}

/* ----- settings ----- */
function navOn(id) { ['btnLibrary', 'btnNow', 'btnSearch'].forEach(b => $(b).classList.toggle('on', b === id)); }
$('btnLibrary').onclick = () => { renderLibrary(); navOn('btnLibrary'); openSheet('sheetLibrary'); };
$('btnNow').onclick = () => { document.querySelectorAll('.sheet').forEach(s => { if (s.id !== 'sheetManual') s.classList.remove('open'); }); navOn('btnNow'); };
$('btnSearch').onclick = () => { navOn('btnSearch'); openSheet('sheetSearch'); setTimeout(() => $('q').focus(), 50); };
$('btnSettings').onclick = () => openSheet('sheetSettings');
$('btnConnect').onclick = connectSpotify;
$('btnDisconnect').onclick = () => { ['access', 'refresh', 'expires', 'pkce', 'scope'].forEach(k => S.removeItem(k)); st.trackId = undefined; poll(); };
$('btnPrefetch').onclick = () => syncLibrary();
$('btnDemo').onclick = demo;
$('offset').addEventListener('change', e => S.setItem('offset', e.target.value || '0'));

(async function init() {
  $('clientId').value = S.getItem('clientId') || '';
  $('offset').value = S.getItem('offset') || '0';
  $('redirectShow').textContent = REDIRECT;
  netPill();
  if ('serviceWorker' in navigator && location.protocol === 'https:') {
    navigator.serviceWorker.register('sw.js', { updateViaCache: 'none' }).then(r => r.update()).catch(() => {});
    // When a new version takes over, reload once so the page and its script match.
    let reloaded = false;
    navigator.serviceWorker.addEventListener('controllerchange', () => { if (!reloaded) { reloaded = true; location.reload(); } });
  }
  if (navigator.storage && navigator.storage.persist) navigator.storage.persist().catch(() => {});
  await finishLoginIfReturning();
  if (new URLSearchParams(location.search).has('demo')) demo(); else poll();
  requestAnimationFrame(tick);
  syncNoteInit();
  // Keeps the offline library current: new likes and playlist songs, once a day.
  if (Date.now() - (+S.getItem('lastSync') || 0) > 86400e3) setTimeout(() => syncLibrary({ quiet: true }), 4000);
})();

})();

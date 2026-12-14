# Writes the four design canvas boards (round 2+). Run, then dc2static + render.
import math, os, sys
OUT = sys.argv[1]
FONTLINK = '<link rel="preconnect" href="https://fonts.googleapis.com">\n<link href="https://fonts.googleapis.com/css2?family=Rubik:wght@400;500;600;700;800&display=swap" rel="stylesheet">'
def head(title, extra=''):
    return f'''<!doctype html>
<html lang="he" dir="rtl">
<head>
<meta charset="utf-8">
<title>{title}</title>
<script src="./support.js"></script>
</head>
<body>
<x-dc>
<helmet>
{FONTLINK}
<style>
body{{margin:0;background:#06131d}}
button{{font-family:inherit}}
.num{{font-variant-numeric:tabular-nums;font-feature-settings:"tnum"}}
.bal{{text-wrap:balance}}
{extra}
</style>
</helmet>
'''
TAIL = '\n</x-dc>\n</body>\n</html>\n'
def bg(tint):
    return f"background: radial-gradient(130% 55% at 88% -8%, {tint} 0%, #0f3a4f00 62%), radial-gradient(90% 40% at 0% 100%, #0e4a5a55 0%, #06131d00 70%), linear-gradient(180deg, #0f3a4f 0%, #0a2433 44%, #06131d 100%)"
ICON = {
 'play': '<svg width="19" height="19" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round" aria-hidden="true"><path d="M9 18V5l12-2v13"></path><circle cx="6" cy="18" r="3"></circle><circle cx="18" cy="16" r="3"></circle></svg>',
 'lib': '<svg width="19" height="19" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round" aria-hidden="true"><path d="M4 6h16"></path><path d="M4 12h10"></path><path d="M4 18h7"></path><circle cx="18" cy="17" r="3"></circle></svg>',
 'plane': '<svg width="19" height="19" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M17.8 19.2 16 11l3.5-3.5C21 6 21.5 4 21 3c-1-.5-3 0-4.5 1.5L13 8 4.8 6.2c-.5-.1-.9.1-1.1.5l-.3.5c-.2.5-.1 1 .3 1.3L9 12l-2 3H4l-1 1 3 2 2 3 1-1v-3l3-2 3.5 5.3c.3.4.8.5 1.3.3l.5-.2c.4-.3.6-.7.5-1.2z"></path></svg>',
}
def nav(active):
    items = [('Main.dc.html', 'play', 'מתנגן'), ('Library.dc.html', 'lib', 'השירים שלי'), ('Flight.dc.html', 'plane', 'טיסה')]
    out = '''  <div style="position: absolute; left: 0; right: 0; bottom: 0; height: 150px; background: linear-gradient(180deg, #06131d00 0%, #06131dee 55%); pointer-events: none"></div>
  <div style="position: absolute; left: 20px; right: 20px; bottom: 30px">
    <nav style="display: flex; background: #12303fd9; backdrop-filter: blur(18px); -webkit-backdrop-filter: blur(18px); border: 1px solid #ffffff1f; border-radius: 99px; padding: 6px; box-shadow: 0 10px 30px #0008">'''
    for href, ic, label in items:
        on = href.startswith(active)
        st = 'background: #f2f7f8; color: #0a2433; font-weight: 700' if on else 'color: #c3d6dc; font-weight: 500'
        out += f'''
      <a href="{'#' if on else href}" style="flex: 1; display: flex; align-items: center; justify-content: center; gap: 7px; min-height: 48px; border-radius: 99px; text-decoration: none; font-size: 14px; {st}">{ICON[ic]}{label}</a>'''
    return out + '\n    </nav>\n  </div>\n'
def energy(t):
    e = .3
    for a, b, v in [(0,.18,.30),(.18,.38,.52),(.38,.55,.92),(.55,.72,.48),(.72,.9,.97),(.9,1,.25)]:
        if a <= t <= b: e = v
    return e
def wave(w, h, pad=14, seed=1.0, smooth=1):
    # smoothed energy envelope, normalized to stay inside [pad, h-6]
    xs = [i * w / 60 for i in range(61)]
    raw = []
    for x in xs:
        t = x / w
        acc = sum(energy(min(1, max(0, t + d / 60))) for d in range(-4, 5)) / 9
        raw.append(acc + math.sin(t * 34 * seed) * .035 + math.sin(t * 87 * seed) * .01)
    lo, hi = min(raw), max(raw)
    ys = [h - 6 - (r - lo) / (hi - lo) * (h - 6 - pad) for r in raw]
    d = f'M0 {ys[0]:.1f}'
    for i in range(1, len(xs)):
        mx = (xs[i-1] + xs[i]) / 2
        d += f' Q{xs[i-1]:.1f} {ys[i-1]:.1f} {mx:.1f} {(ys[i-1]+ys[i])/2:.1f}'
    d += f' L{w} {ys[-1]:.1f}'
    return d, d + f' L{w} {h} L0 {h} Z', ys, xs
def art(c1, c2, motif, size=48, radius=14):
    m = {
     'sun': f'<circle cx="{size*.32}" cy="{size*.38}" r="{size*.2}" fill="#fff" fill-opacity=".55"></circle><rect y="{size*.66}" width="{size}" height="{size*.34}" fill="#000" fill-opacity=".18"></rect>',
     'wave': f'<path d="M0 {size*.62} Q{size*.25} {size*.48} {size*.5} {size*.62} T{size} {size*.62} V{size} H0Z" fill="#fff" fill-opacity=".35"></path><path d="M0 {size*.78} Q{size*.25} {size*.66} {size*.5} {size*.78} T{size} {size*.78} V{size} H0Z" fill="#fff" fill-opacity=".3"></path>',
     'road': f'<path d="M{size*.42} {size} L{size*.5} {size*.3} L{size*.58} {size}Z" fill="#fff" fill-opacity=".5"></path><rect y="0" width="{size}" height="{size*.3}" fill="#fff" fill-opacity=".12"></rect>',
     'moon': f'<circle cx="{size*.62}" cy="{size*.4}" r="{size*.2}" fill="#fff" fill-opacity=".7"></circle><circle cx="{size*.7}" cy="{size*.34}" r="{size*.17}" fill="{c2}"></circle>',
     'palm': f'<rect x="{size*.47}" y="{size*.38}" width="{size*.06}" height="{size*.62}" fill="#000" fill-opacity=".25"></rect><circle cx="{size*.5}" cy="{size*.36}" r="{size*.18}" fill="#fff" fill-opacity=".35"></circle>',
     'arch': f'<path d="M{size*.15} {size} V{size*.55} A{size*.35} {size*.35} 0 0 1 {size*.85} {size*.55} V{size}Z" fill="#000" fill-opacity=".2"></path>',
    }[motif]
    return f'<svg width="{size}" height="{size}" viewBox="0 0 {size} {size}" aria-hidden="true" style="flex: none; border-radius: {radius}px; overflow: hidden; display: block"><defs><linearGradient id="g{motif}{size}" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="{c1}"></stop><stop offset="1" stop-color="{c2}"></stop></linearGradient></defs><rect width="{size}" height="{size}" fill="url(#g{motif}{size})"></rect>{m}</svg>'
CHECK = '<svg width="24" height="24" viewBox="0 0 24 24" role="img" aria-label="שמור לטיסה" style="flex: none"><circle cx="12" cy="12" r="11" fill="#4fd1c5" fill-opacity=".18"></circle><path d="m7.5 12.3 3 3 6-6.5" fill="none" stroke="#8ff0e6" stroke-width="2.3" stroke-linecap="round" stroke-linejoin="round"></path></svg>'
PENDING = '<svg width="24" height="24" viewBox="0 0 24 24" role="img" aria-label="ממתין להורדה" style="flex: none"><circle cx="12" cy="12" r="11" fill="#ffd27a" fill-opacity=".16"></circle><path d="M12 7.5v8m-3.5-3.5 3.5 3.5 3.5-3.5" fill="none" stroke="#ffd27a" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"></path></svg>'
def rows(items):
    out = '<div style="border-radius: 24px; background: #ffffff0d; border: 1px solid #ffffff12; overflow: hidden">'
    for k, (t, a, dur, c1, c2, motif, ok) in enumerate(items):
        sep = '' if k == 0 else '<div style="height: 1px; background: #ffffff0f; margin-right: 76px"></div>'
        out += f'''{sep}
      <div style="display: flex; align-items: center; gap: 14px; padding: 11px 14px">
        {art(c1, c2, motif)}
        <div style="flex: 1; min-width: 0">
          <div style="font-size: 16px; font-weight: 600; color: #f2f7f8">{t}</div>
          <div style="font-size: 13px; color: #86a3ae; margin-top: 3px"><span>{a}</span> · <span class="num">{dur}</span></div>
        </div>
        {CHECK if ok else PENDING}
      </div>'''
    return out + '\n    </div>'
SONGS = [("אור ראשון","אמן לדוגמה","3:42","#ffb36b","#e0566b","sun",True),("עוד יום של ים","להקה לדוגמה","4:05","#7fe3d4","#2b7fa3","wave",True),("כביש החוף","אמנית לדוגמה","3:58","#ffd27a","#c9733f","road",True),("שקט בלילה","אמן לדוגמה","3:21","#9ec9ff","#35588f","moon",False),("רחוב הדקלים","להקה לדוגמה","2:59","#b7f08a","#3d8f5c","palm",True)]

def moon(R=56, frac=.92, size=136):
    c = size / 2
    rx = R * (2 * frac - 1)
    lit = f'M{c} {c-R} A{R} {R} 0 0 1 {c} {c+R} A{rx:.1f} {R} 0 0 1 {c} {c-R} Z'
    maria = [(c-8, c-18, 17, 11, -25, .2), (c+16, c-6, 11, 8, 20, .17), (c+2, c+20, 18, 10, 8, .15), (c+24, c+24, 6, 5, 0, .14), (c-22, c+6, 7, 6, 0, .12), (c+6, c-30, 5, 4, 0, .12), (c-14, c+32, 4, 3.5, 0, .1)]
    m = ''.join(f'<ellipse cx="{x}" cy="{y}" rx="{a}" ry="{b}" transform="rotate({r} {x} {y})" fill="#8f7a52" fill-opacity="{o*1.3:.2f}"></ellipse>' for x, y, a, b, r, o in maria)
    return f'''<svg width="{size}" height="{size}" viewBox="0 0 {size} {size}" role="img" aria-label="312 מתוך 340 שירים שמורים" style="flex: none">
      <defs>
        <radialGradient id="mLit" cx=".64" cy=".34" r=".78"><stop offset="0" stop-color="#fff8e4"></stop><stop offset=".55" stop-color="#f1dfb3"></stop><stop offset="1" stop-color="#c7ae7c"></stop></radialGradient>
        <radialGradient id="mDark" cx=".3" cy=".4" r=".8"><stop offset="0" stop-color="#2c5a6b"></stop><stop offset="1" stop-color="#1b4253"></stop></radialGradient>
        <filter id="mSoft" x="-10%" y="-10%" width="120%" height="120%"><feGaussianBlur stdDeviation=".45"></feGaussianBlur></filter>
        <filter id="mBlur" x="-30%" y="-30%" width="160%" height="160%"><feGaussianBlur stdDeviation=".9"></feGaussianBlur></filter><radialGradient id="mGlow" cx=".5" cy=".5" r=".5"><stop offset=".72" stop-color="#ffe9b0" stop-opacity=".28"></stop><stop offset="1" stop-color="#ffe9b0" stop-opacity="0"></stop></radialGradient>
        <mask id="mMask"><path d="{lit}" fill="#fff" filter="url(#mSoft)"></path></mask>
        <clipPath id="mDisc"><circle cx="{c}" cy="{c}" r="{R}"></circle></clipPath>
      </defs>
      <circle cx="{c}" cy="{c}" r="{c}" fill="url(#mGlow)"></circle>
      <circle cx="{c}" cy="{c}" r="{R}" fill="url(#mDark)"></circle>
      <g clip-path="url(#mDisc)"><g mask="url(#mMask)"><rect width="{size}" height="{size}" fill="url(#mLit)"></rect><g filter="url(#mBlur)">{m}</g></g></g>
      <circle cx="{c}" cy="{c}" r="{R-.5}" fill="none" stroke="#ffffff" stroke-opacity=".12"></circle>
    </svg>'''

# S01 now playing (interactive)
W, H = 358, 96
main = head('מתנגן עכשיו', '.ln{transition:all .5s cubic-bezier(.2,.8,.2,1)}') + f'''<div dir="rtl" style="width: 390px; height: 844px; box-sizing: border-box; {bg('#ff8f6b40')}; color: #f2f7f8; font-family: Rubik, Arial, sans-serif; display: flex; flex-direction: column; overflow: hidden; position: relative">

  <div style="display: flex; align-items: center; justify-content: space-between; padding: 60px 22px 0">
    <span style="display: inline-flex; align-items: center; gap: 8px; font-size: 13px; font-weight: 500; color: #e3eef1; background: #ffffff17; border: 1px solid #ffffff1f; padding: 7px 13px 7px 12px; border-radius: 99px">
      <span style="width: 8px; height: 8px; border-radius: 99px; background: #5fe3a1" aria-hidden="true"></span>
      מתנגן ב-Spotify
    </span>
    <span style="display: inline-flex; align-items: center; gap: 6px; font-size: 13px; font-weight: 500; color: #8ff0e6; background: #4fd1c51f; border: 1px solid #4fd1c533; padding: 7px 12px; border-radius: 99px">
      <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="m6 12.5 4 4 8-9"></path></svg>
      שמור לטיסה
    </span>
  </div>

  <div style="display: flex; align-items: center; gap: 14px; padding: 26px 22px 0">
    {art('#ffb36b', '#e0566b', 'sun', 58, 16)}
    <div style="min-width: 0">
      <div style="font-size: 26px; font-weight: 800; line-height: 1.05; letter-spacing: -0.5px">אור ראשון</div>
      <div style="font-size: 15px; color: #a9c1c9; margin-top: 6px">אמן לדוגמה</div>
    </div>
  </div>

  <div style="flex: 1; padding: 34px 24px 0; display: flex; flex-direction: column; gap: 18px; overflow: hidden">
    <sc-for list="{{{{lines}}}}" as="item" hint-placeholder-count="7">
      <sc-if value="{{{{item.past}}}}" hint-placeholder-val="{{{{false}}}}">
        <p class="ln bal" style="margin: 0; font-size: 21px; line-height: 1.3; font-weight: 600; color: #557785">{{{{item.text}}}}</p>
      </sc-if>
      <sc-if value="{{{{item.cur}}}}" hint-placeholder-val="{{{{false}}}}">
        <p class="ln bal" style="margin: 0; font-size: 30px; line-height: 1.2; font-weight: 800; color: #ffffff; letter-spacing: -0.4px; text-shadow: 0 2px 18px #4fd1c540">{{{{item.text}}}}</p>
      </sc-if>
      <sc-if value="{{{{item.next}}}}" hint-placeholder-val="{{{{true}}}}">
        <p class="ln bal" style="margin: 0; font-size: 21px; line-height: 1.3; font-weight: 600; color: #b6cbd2; opacity: {{{{item.op}}}}">{{{{item.text}}}}</p>
      </sc-if>
    </sc-for>
  </div>

  <div style="padding: 0 16px 112px">
    <div style="position: relative; height: {H}px">
      <svg width="{W}" height="{H}" viewBox="0 0 {W} {H}" aria-hidden="true" style="position: absolute; inset: 0; transform: scaleX(-1)">
        <defs>
          <linearGradient id="tideDim" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#4fd1c5" stop-opacity=".05"></stop><stop offset="1" stop-color="#4fd1c5" stop-opacity="0"></stop></linearGradient>
          <linearGradient id="tideLit" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#5fe0d2" stop-opacity=".8"></stop><stop offset="1" stop-color="#1f7f93" stop-opacity=".05"></stop></linearGradient>
          <clipPath id="played"><rect x="0" y="0" width="{{{{px}}}}" height="{H}"></rect></clipPath>
        </defs>
        <path d="{{{{area}}}}" fill="url(#tideDim)"></path>
        <path d="{{{{area}}}}" fill="url(#tideLit)" clip-path="url(#played)"></path>
        <path d="{{{{curve}}}}" fill="none" stroke="#4fd1c5" stroke-opacity=".22" stroke-width="2" stroke-dasharray="1 5" stroke-linecap="round"></path>
        <path d="{{{{curve}}}}" fill="none" stroke="#9af3ea" stroke-width="2.5" stroke-linecap="round" clip-path="url(#played)"></path>
        <circle cx="{{{{px}}}}" cy="{{{{py}}}}" r="7.5" fill="#ffd27a" stroke="#0b2433" stroke-width="3.5"></circle>
      </svg>

    </div>
    <div style="display: flex; justify-content: space-around; font-size: 12px; color: #86a3ae; margin-top: 8px">
      <span>פתיחה</span><span>פזמון</span><span>גשר</span><span>פזמון</span>
    </div>
    <div style="display: flex; align-items: center; justify-content: space-between; margin-top: 18px; padding: 0 6px">
      <span class="num" style="font-size: 14px; font-weight: 600; color: #ffd27a; width: 44px">{{{{elapsed}}}}</span>
      <div style="display: flex; align-items: center; gap: 26px">
        <button aria-label="15 שניות קדימה" style="width: 44px; height: 44px; border: 0; background: none; color: #d6e6ea; display: flex; align-items: center; justify-content: center"><svg width="26" height="26" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M20 12a8 8 0 1 1-2.3-5.6"></path><path d="M20 4v4h-4"></path><text x="12" y="15.5" font-size="7.5" font-weight="700" text-anchor="middle" fill="currentColor" stroke="none" font-family="Rubik">15</text></svg></button>
        <button aria-label="השהיה" style="width: 60px; height: 60px; border: 0; border-radius: 99px; background: #f2f7f8; color: #0a2433; display: flex; align-items: center; justify-content: center; box-shadow: 0 8px 22px #0007"><svg width="22" height="22" viewBox="0 0 24 24" fill="currentColor"><rect x="6" y="4.5" width="4" height="15" rx="1.4"></rect><rect x="14" y="4.5" width="4" height="15" rx="1.4"></rect></svg></button>
        <button aria-label="15 שניות אחורה" style="width: 44px; height: 44px; border: 0; background: none; color: #d6e6ea; display: flex; align-items: center; justify-content: center"><svg width="26" height="26" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 12a8 8 0 1 0 2.3-5.6"></path><path d="M4 4v4h4"></path><text x="12" y="15.5" font-size="7.5" font-weight="700" text-anchor="middle" fill="currentColor" stroke="none" font-family="Rubik">15</text></svg></button>
      </div>
      <span class="num" style="font-size: 13px; color: #86a3ae; width: 44px; text-align: left; direction: ltr">-2:26</span>
    </div>
  </div>
''' + nav('Main') + '''</div>''' + TAIL.replace('</x-dc>', '''</x-dc>
<script type="text/x-dc" data-dc-script data-props='{"$preview":{"width":390,"height":844}}'>
class Component extends DCLogic {
  constructor(props) { super(props); this.state = { idx: 2 }; }
  componentDidMount() { this.t = setInterval(() => this.setState({ idx: (this.state.idx + 1) % 9 }), 2600); }
  componentWillUnmount() { clearInterval(this.t); }
  renderVals() {
    const all = ['הבוקר עולה לאט על הגגות', 'ואני עוד מחפש את המילים', 'כל רמזור אדום הוא שיר קטן', 'שאני שר לעצמי בדרך הביתה', 'פותח חלון ונותן לרוח', 'לקחת איתה את כל מה שנשאר', 'אור ראשון, אור ראשון', 'תישאר איתי עד הפזמון', 'עוד שורה אחת ואני בבית'];
    const i = this.state.idx;
    const from = Math.max(0, Math.min(i - 1, all.length - 7));
    const lines = all.slice(from, from + 7).map((text, k) => { const n = from + k; return { text, past: n < i, cur: n === i, next: n > i, op: [1, .8, .62, .46, .34, .24][Math.max(0, n - i - 1)] }; });
    const xs = XS, ys = YS;
    const px = Math.round(((i + 1) / all.length) * 300 + 22);
    let k = 0; while (k < xs.length - 2 && xs[k + 1] < px) k++;
    const f = (px - xs[k]) / (xs[k + 1] - xs[k]);
    const py = ys[k] + (ys[k + 1] - ys[k]) * f;
    const sec = Math.round((px / 358) * 222);
    return { lines, curve: CURVE, area: AREA, px, py: py.toFixed(1), tipX: px, tipY: Math.max(0, Math.round(py) - 34), elapsed: Math.floor(sec / 60) + ':' + String(sec % 60).padStart(2, '0') };
  }
}
</script>''')
curve, area, ys, xs = wave(W, H, pad=26)
main = main.replace('XS', str([round(x, 1) for x in xs])).replace('YS', str([round(y, 1) for y in ys])).replace('CURVE', repr(curve)).replace('AREA', repr(area))
open(os.path.join(OUT, 'Main.dc.html'), 'w').write(main)

# S02 library
lib = head('השירים שלי') + f'''<div dir="rtl" style="width: 390px; height: 844px; box-sizing: border-box; {bg('#ffd27a22')}; color: #f2f7f8; font-family: Rubik, Arial, sans-serif; display: flex; flex-direction: column; overflow: hidden; position: relative">

  <div style="padding: 62px 22px 0">
    <h1 style="margin: 0; font-size: 34px; font-weight: 800; letter-spacing: -0.6px">השירים שלי</h1>
    <p style="margin: 6px 0 0; font-size: 15px; color: #9fb7c1">כל מה ששמרת ב-Spotify, עם המילים</p>
  </div>

  <div style="margin: 18px 16px 0; padding: 16px 18px 16px 12px; border-radius: 28px; background: linear-gradient(160deg, #1a5266 0%, #0f3445 100%); border: 1px solid #ffffff1f; box-shadow: inset 0 1px 0 #ffffff1a, 0 14px 30px #0006; display: flex; align-items: center; gap: 12px">
    <div style="flex: 1; min-width: 0">
      <div class="num" style="font-size: 44px; font-weight: 700; line-height: 1; letter-spacing: -1px">312</div>
      <div style="font-size: 15px; color: #c6dce2; margin-top: 7px">מוכנים לטיסה, מתוך 340</div>
      <button style="margin-top: 14px; height: 42px; padding: 0 18px; border: 0; border-radius: 99px; background: #ffd27a; color: #2b1d05; font-size: 15px; font-weight: 700; box-shadow: 0 6px 16px #ffd27a33">להוריד עוד 28</button>
    </div>
    {moon()}
  </div>

  <div style="display: flex; gap: 8px; padding: 18px 16px 12px">
    <span style="padding: 8px 15px; border-radius: 99px; background: #f2f7f8; color: #0a2433; font-size: 14px; font-weight: 600">הכול</span>
    <span style="padding: 8px 15px; border-radius: 99px; background: #ffffff12; color: #c3d6dc; font-size: 14px">שמורים</span>
    <span style="padding: 8px 15px; border-radius: 99px; background: #ffffff12; color: #c3d6dc; font-size: 14px">ממתינים · 28</span>
  </div>

  <div style="padding: 0 16px">
    {rows(SONGS)}
  </div>
''' + nav('Library') + '</div>' + TAIL
open(os.path.join(OUT, 'Library.dc.html'), 'w').write(lib)

# S03 flight
fc, fa, fys, _ = wave(322, 52, pad=10, seed=0.6)
fl = head('טיסה') + f'''<div dir="rtl" style="width: 390px; height: 844px; box-sizing: border-box; {bg('#ffd27a26')}; color: #f2f7f8; font-family: Rubik, Arial, sans-serif; display: flex; flex-direction: column; overflow: hidden; position: relative">

  <div style="padding: 62px 22px 0; display: flex; align-items: center; justify-content: space-between">
    <h1 style="margin: 0; font-size: 34px; font-weight: 800; letter-spacing: -0.6px">טיסה</h1>
    <span style="display: inline-flex; align-items: center; gap: 7px; font-size: 13px; font-weight: 600; color: #ffd27a; background: #ffd27a26; padding: 7px 13px; border-radius: 99px">{ICON['plane'].replace('width="19" height="19"', 'width="15" height="15"')}בלי אינטרנט</span>
  </div>
  <p style="margin: 8px 22px 0; font-size: 15px; color: #9fb7c1; line-height: 1.4">בוחרים שיר, לוחצים להתחיל, והמילים רצות יחד איתו.</p>

  <div style="margin: 18px 16px 0; display: flex; align-items: center; gap: 10px; height: 50px; padding: 0 16px; border-radius: 16px; background: #ffffff17; border: 1px solid #ffffff24; box-shadow: inset 0 1px 0 #ffffff12; color: #a9c1c9; font-size: 16px">
    <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" aria-hidden="true"><circle cx="11" cy="11" r="7"></circle><path d="m20 20-3.5-3.5"></path></svg>
    לחפש בין 312 השירים השמורים
  </div>

  <div style="margin: 14px 16px 0; padding: 18px; border-radius: 28px; background: linear-gradient(160deg, #1a5266 0%, #0f3445 100%); border: 1px solid #ffffff1f; box-shadow: inset 0 1px 0 #ffffff1a, 0 14px 30px #0006">
    <div style="display: flex; align-items: center; gap: 14px">
      {art('#ffd27a', '#c9733f', 'road', 56, 16)}
      <div style="flex: 1; min-width: 0">
        <div style="font-size: 19px; font-weight: 700">כביש החוף</div>
        <div style="font-size: 14px; color: #a9c1c9; margin-top: 3px">אמנית לדוגמה · <span class="num">3:58</span></div>
      </div>
    </div>
    <svg width="322" height="52" viewBox="0 0 322 52" aria-hidden="true" style="display: block; margin-top: 14px; transform: scaleX(-1)">
      <defs><linearGradient id="fl" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#4fd1c5" stop-opacity=".45"></stop><stop offset="1" stop-color="#4fd1c5" stop-opacity="0"></stop></linearGradient>
      <linearGradient id="flFade" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#fff" stop-opacity="0"></stop><stop offset=".08" stop-color="#fff"></stop><stop offset=".92" stop-color="#fff"></stop><stop offset="1" stop-color="#fff" stop-opacity="0"></stop></linearGradient>
      <mask id="flMask"><rect width="322" height="52" fill="url(#flFade)"></rect></mask></defs>
      <g mask="url(#flMask)"><path d="{fa}" fill="url(#fl)"></path><path d="{fc}" fill="none" stroke="#8ff0e6" stroke-width="2"></path></g><circle cx="10" cy="{fys[2]:.1f}" r="6" fill="#ffd27a" stroke="#0f3445" stroke-width="3"></circle>
    </svg>
    <button style="margin-top: 14px; width: 100%; height: 54px; border: 0; border-radius: 99px; background: #ffd27a; color: #2b1d05; font-size: 17px; font-weight: 700; display: flex; align-items: center; justify-content: center; gap: 9px; box-shadow: 0 8px 20px #ffd27a33">
      <svg width="18" height="18" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M7 4.5v15a1 1 0 0 0 1.5.86l12.5-7.5a1 1 0 0 0 0-1.72L8.5 3.64A1 1 0 0 0 7 4.5Z"></path></svg>
      להתחיל עם השיר
    </button>
    <div style="display: flex; align-items: center; justify-content: center; gap: 8px; margin-top: 13px; font-size: 14px; color: #b6cbd2">
      <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="#ffd27a" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M9 11V5.5a1.5 1.5 0 0 1 3 0V10"></path><path d="M12 10V9a1.5 1.5 0 0 1 3 0v2"></path><path d="M15 11a1.5 1.5 0 0 1 3 0v3.5a6.5 6.5 0 0 1-6.5 6.5h-.4a6 6 0 0 1-4.7-2.3L4.3 15.8a1.6 1.6 0 0 1 2.4-2.1L9 16"></path></svg>
      שורה לא בזמן? מקישים עליה, והמילים מתיישרות.
    </div>
  </div>

  <h2 style="margin: 22px 22px 10px; font-size: 18px; font-weight: 700">נשמרו לאחרונה</h2>
  <div style="padding: 0 16px">
    {rows([SONGS[0], SONGS[1], SONGS[4]])}
  </div>
''' + nav('Flight') + '</div>' + TAIL
open(os.path.join(OUT, 'Flight.dc.html'), 'w').write(fl)

# S04 CarPlay
cc, ca, cys, cxs = wave(440, 44, pad=8)
px = 196; k = max(i for i, x in enumerate(cxs) if x <= px); py = cys[k]
dock = lambda bgc, path: f'<div style="width: 50px; height: 50px; border-radius: 13px; background: {bgc}; display: flex; align-items: center; justify-content: center">{path}</div>'
cp = head('מילים במסך הרכב') + f'''<div dir="rtl" style="width: 800px; height: 480px; box-sizing: border-box; background: #03090e; color: #f2f7f8; font-family: Rubik, Arial, sans-serif; display: flex; gap: 16px; padding: 18px">

  <div style="width: 64px; flex: none; display: flex; flex-direction: column; align-items: center; gap: 16px; padding-top: 8px" aria-hidden="true">
    <div class="num" style="font-size: 16px; font-weight: 700; direction: ltr">9:57</div>
    {dock('linear-gradient(160deg,#5fe3a1,#1f9d6a)', '<svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#fff" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 21s-6-5.3-6-10a6 6 0 0 1 12 0c0 4.7-6 10-6 10z"></path><circle cx="12" cy="11" r="2.2"></circle></svg>')}
    {dock('linear-gradient(160deg,#4fd1c5,#1c6f86)', ICON['play'].replace('width="19" height="19"', 'width="24" height="24"').replace('currentColor', '#fff'))}
    {dock('#16303c', '<svg width="22" height="22" viewBox="0 0 24 24" fill="#c3d6dc"><rect x="4" y="4" width="6" height="6" rx="1.5"></rect><rect x="14" y="4" width="6" height="6" rx="1.5"></rect><rect x="4" y="14" width="6" height="6" rx="1.5"></rect><rect x="14" y="14" width="6" height="6" rx="1.5"></rect></svg>')}
  </div>

  <div style="flex: 1; min-width: 0; border-radius: 26px; {bg('#ff8f6b38')}; border: 1px solid #ffffff14; padding: 26px 30px 22px; display: flex; flex-direction: column; overflow: hidden">
    <div style="display: flex; align-items: center; gap: 12px">
      {art('#ffb36b', '#e0566b', 'sun', 40, 10)}
      <div style="font-size: 22px; font-weight: 600; color: #e3eef1">אור ראשון <span style="color: #93afba; font-weight: 400">· אמן לדוגמה</span></div>
    </div>
    <div style="flex: 1; display: flex; flex-direction: column; justify-content: center; gap: 12px; padding-top: 10px">
      <p class="bal" style="margin: 0; font-size: 44px; line-height: 1.14; font-weight: 800; letter-spacing: -0.6px">כל רמזור אדום הוא שיר קטן</p>
      <p class="bal" style="margin: 0; font-size: 28px; line-height: 1.25; font-weight: 600; color: #93afba">שאני שר לעצמי בדרך הביתה</p>
    </div>
    <svg width="100%" height="44" viewBox="0 0 440 44" aria-hidden="true" style="display: block; transform: scaleX(-1); overflow: visible; margin-bottom: 6px">
      <defs>
        <linearGradient id="cp" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#5fe0d2" stop-opacity=".8"></stop><stop offset="1" stop-color="#4fd1c5" stop-opacity="0"></stop></linearGradient>
        <clipPath id="cpPlayed"><rect width="{px}" height="44"></rect></clipPath>
      </defs>
      <path d="{cc}" fill="none" stroke="#4fd1c5" stroke-opacity=".22" stroke-width="2" stroke-dasharray="1 5" stroke-linecap="round"></path>
      <path d="{ca}" fill="url(#cp)" clip-path="url(#cpPlayed)"></path>
      <path d="{cc}" fill="none" stroke="#9af3ea" stroke-width="2.5" clip-path="url(#cpPlayed)"></path>
      <circle cx="{px}" cy="{py:.1f}" r="7" fill="#ffd27a" stroke="#0b2433" stroke-width="3"></circle>
    </svg>
  </div>

  <div style="width: 220px; flex: none; display: flex; flex-direction: column; gap: 16px">
    <div style="flex: 1; border-radius: 26px; background: #10232e; border: 1px solid #ffffff17; box-shadow: inset 0 1px 0 #ffffff12; padding: 14px; display: flex; flex-direction: column; gap: 10px; overflow: hidden">
      <svg width="184" height="236" viewBox="0 0 184 236" preserveAspectRatio="xMidYMid meet" aria-hidden="true" style="border-radius: 14px; display: block">
        <rect width="184" height="236" fill="#13303e"></rect><g transform="translate(0 29)">
        <g fill="#183a4a"><rect x="8" y="10" width="54" height="38" rx="5"></rect><rect x="72" y="10" width="40" height="38" rx="5"></rect><rect x="122" y="10" width="54" height="60" rx="5"></rect><rect x="8" y="58" width="104" height="44" rx="5"></rect><rect x="8" y="112" width="40" height="58" rx="5"></rect><rect x="58" y="112" width="54" height="26" rx="5"></rect><rect x="122" y="80" width="54" height="90" rx="5"></rect><rect x="58" y="148" width="54" height="22" rx="5"></rect></g>
        <path d="M0 140 Q90 130 184 150" fill="none" stroke="#1f4a5c" stroke-width="10"></path>
        <path d="M30 168 L30 107 L117 107 L117 53 L150 53" fill="none" stroke="#5fe3a1" stroke-width="6" stroke-linecap="round" stroke-linejoin="round"></path>
        <circle cx="150" cy="53" r="7" fill="#fff"></circle><circle cx="150" cy="53" r="3" fill="#13303e"></circle>
        <path d="M30 160 l-7 12 h14 z" fill="#fff"></path></g>
      </svg>
      <div style="display: flex; align-items: baseline; justify-content: space-between; padding: 0 4px"><div style="font-size: 24px; font-weight: 700"><span class="num">12</span> דק׳</div><div style="font-size: 15px; color: #93afba">הביתה</div></div>
    </div>
    <div style="height: 110px; flex: none; border-radius: 26px; background: #10232e; border: 1px solid #ffffff17; box-shadow: inset 0 1px 0 #ffffff12; display: flex; align-items: center; justify-content: center; gap: 14px" dir="ltr">
      <button aria-label="לשיר הקודם" style="width: 52px; height: 52px; border: 0; border-radius: 99px; background: #ffffff14; color: #e3eef1; display: flex; align-items: center; justify-content: center"><svg width="22" height="22" viewBox="0 0 24 24" fill="currentColor"><path d="M17 5.5v13a1 1 0 0 1-1.5.86L6 13.7V18a1 1 0 0 1-2 0V6a1 1 0 0 1 2 0v4.3l9.5-5.66A1 1 0 0 1 17 5.5Z"></path></svg></button><button aria-label="השהיה" style="width: 64px; height: 64px; border: 0; border-radius: 99px; background: #f2f7f8; color: #0a2433; display: flex; align-items: center; justify-content: center"><svg width="24" height="24" viewBox="0 0 24 24" fill="currentColor"><rect x="6" y="4.5" width="4" height="15" rx="1.4"></rect><rect x="14" y="4.5" width="4" height="15" rx="1.4"></rect></svg></button><button aria-label="לשיר הבא" style="width: 52px; height: 52px; border: 0; border-radius: 99px; background: #ffffff14; color: #e3eef1; display: flex; align-items: center; justify-content: center"><svg width="22" height="22" viewBox="0 0 24 24" fill="currentColor" style="transform: scaleX(-1)"><path d="M17 5.5v13a1 1 0 0 1-1.5.86L6 13.7V18a1 1 0 0 1-2 0V6a1 1 0 0 1 2 0v4.3l9.5-5.66A1 1 0 0 1 17 5.5Z"></path></svg></button>
    </div>
  </div>
</div>''' + TAIL
open(os.path.join(OUT, 'CarPlay.dc.html'), 'w').write(cp)
print('boards written')

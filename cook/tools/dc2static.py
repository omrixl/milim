# Turns the design canvas boards into plain pages that can be rendered here.
import re, sys, os, math
src, dst = sys.argv[1], sys.argv[2]
FONT = """<style>
@font-face{font-family:Rubik;src:url(fonts/rubik-hebrew-wght-normal.woff2) format('woff2');font-weight:300 900;unicode-range:U+0590-05FF,U+200C-2010,U+20AA,U+25CC,U+FB1D-FB4F}
@font-face{font-family:Rubik;src:url(fonts/rubik-latin-wght-normal.woff2) format('woff2');font-weight:300 900}
</style>"""
def energy(x):
    t = x/358
    e = .3
    for a,b,v in [(0,.18,.30),(.18,.38,.52),(.38,.55,.92),(.55,.72,.48),(.72,.9,.97),(.9,1,.25)]:
        if a <= t <= b: e = v
    return 82 - (e*58 + math.sin(t*38)*5 + math.sin(t*91)*2.5)
LINES = ['הבוקר עולה לאט על הגגות','ואני עוד מחפש את המילים','כל רמזור אדום הוא שיר קטן','שאני שר לעצמי בדרך הביתה','פותח חלון ונותן לרוח','לקחת איתה את כל מה שנשאר','אור ראשון, אור ראשון','תישאר איתי עד הפזמון','עוד שורה אחת ואני בבית']
for name in os.listdir(src):
    if not name.endswith('.dc.html'): continue
    s = open(os.path.join(src, name)).read()
    s = re.sub(r'<script src="./support.js"></script>', '', s)
    s = re.sub(r'<link[^>]*fonts.g[^>]*>', '', s)
    s = s.replace('<helmet>', FONT).replace('</helmet>', '').replace('<x-dc>', '').replace('</x-dc>', '')
    if 'sc-for' in s:
        i = 2
        frm = max(0, min(i-1, len(LINES)-7))
        tmpl = re.search(r'<sc-for list="\{\{lines\}\}"[^>]*>(.*?)</sc-for>', s, re.S)
        blocks = dict(re.findall(r'<sc-if value="\{\{item\.(\w+)\}\}"[^>]*>(.*?)</sc-if>', tmpl.group(1), re.S))
        out = ''
        for k, text in enumerate(LINES[frm:frm+7]):
            n = frm + k
            kind = 'past' if n < i else 'cur' if n == i else 'next'
            out += blocks[kind].replace('{{item.text}}', text).replace('{{item.op}}', str([1,.8,.62,.46,.34,.24][max(0,n-i-1)]))
        s = s[:tmpl.start()] + out + s[tmpl.end():]
        xs = eval(re.search(r'const xs = (\[[^\]]*\])', s).group(1)); ys = eval(re.search(r', ys = (\[[^\]]*\])', s).group(1))
        curve = re.search(r"curve: '([^']*)'", s).group(1); area = re.search(r"area: '([^']*)'", s).group(1)
        px = round((i+1)/len(LINES)*300+22); k = 0
        while k < len(xs)-2 and xs[k+1] < px: k += 1
        py = ys[k] + (ys[k+1]-ys[k])*(px-xs[k])/(xs[k+1]-xs[k]); sec = round(px/358*222)
        vals = {'curve': curve, 'area': area, 'px': str(px), 'py': f'{py:.1f}', 'tipX': str(px), 'tipY': str(max(0, round(py)-34)), 'elapsed': f'{sec//60}:{sec%60:02d}'}
        for k, v in vals.items(): s = s.replace('{{'+k+'}}', v)
    s = re.sub(r'<script type="text/x-dc".*?</script>', '', s, flags=re.S)
    open(os.path.join(dst, name.replace('.dc.html', '.html')), 'w').write(s)
    print('wrote', name)

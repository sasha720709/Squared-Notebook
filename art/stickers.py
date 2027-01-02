"""Draws the app's own stickers and writes each as a small PDF. The same drawing always gives the same bytes, so a
notebook keeps one file for a sticker however often it is used. Run: python3 stickers.py <folder>"""
import math, sys, os
K = 0.5522847498
INK = '2B2D38'
class P:
    """A path of absolute points, in a box of 128 with y downwards."""
    def __init__(s): s.c = []
    def M(s, x, y): s.c.append(('m', [(x, y)])); return s
    def L(s, *p):
        for q in zip(p[::2], p[1::2]): s.c.append(('l', [q]))
        return s
    def C(s, *p):
        for i in range(0, len(p), 6): s.c.append(('c', [(p[i], p[i+1]), (p[i+2], p[i+3]), (p[i+4], p[i+5])]))
        return s
    def Z(s): s.c.append(('h', [])); return s
    def turn(s, deg, cx=64, cy=64, k=1, dx=0, dy=0):
        a = math.radians(deg); n = P()
        n.c = [(o, [(cx+dx+k*((x-cx)*math.cos(a)-(y-cy)*math.sin(a)), cy+dy+k*((x-cx)*math.sin(a)+(y-cy)*math.cos(a))) for x, y in q]) for o, q in s.c]
        return n
    def __add__(s, o): n = P(); n.c = s.c + o.c; return n
def oval(x, y, a, b=None):
    b = b or a
    return P().M(x+a, y).C(x+a, y+K*b, x+K*a, y+b, x, y+b, x-K*a, y+b, x-a, y+K*b, x-a, y, x-a, y-K*b, x-K*a, y-b, x, y-b, x+K*a, y-b, x+a, y-K*b, x+a, y).Z()
def box(x, y, w, h, r):
    k = r*(1-K)
    return P().M(x+r, y).L(x+w-r, y).C(x+w-k, y, x+w, y+k, x+w, y+r).L(x+w, y+h-r).C(x+w, y+h-k, x+w-k, y+h, x+w-r, y+h).L(x+r, y+h).C(x+k, y+h, x, y+h-k, x, y+h-r).L(x, y+r).C(x, y+k, x+k, y, x+r, y).Z()
def soft(pts, r):
    """A polygon with round corners."""
    n = len(pts); p = P()
    for i in range(n):
        a, b, c = pts[i-1], pts[i], pts[(i+1) % n]
        def to(q):
            d = math.hypot(q[0]-b[0], q[1]-b[1]); t = min(r, d/2)/d
            return b[0]+(q[0]-b[0])*t, b[1]+(q[1]-b[1])*t
        s, e = to(a), to(c)
        (p.M if i == 0 else p.L)(*s)
        p.C(s[0]+(b[0]-s[0])*.6, s[1]+(b[1]-s[1])*.6, e[0]+(b[0]-e[0])*.6, e[1]+(b[1]-e[1])*.6, *e)
    return p.Z()
def line(*p): return P().M(p[0], p[1]).L(*p[2:])
def star(n, R, r, cx=64, cy=64, a0=-90): return [(cx+(R if i%2==0 else r)*math.cos(math.radians(a0+180*i/n)), cy+(R if i%2==0 else r)*math.sin(math.radians(a0+180*i/n))) for i in range(2*n)]
# A part: path, fill, line colour, line width. Those with outer=True make the white edge.
def f(p, fill, line=INK, w=4.5, outer=True): return (p, fill, line, w, outer)
def i(p, fill): return (p, fill, None, 0, False)
def s(p, col=INK, w=4.5): return (p, None, col, w, False)
def eyes(y, d=13, x=64, r=3.6): return i(oval(x-d, y, r, r*1.2)+oval(x+d, y, r, r*1.2), INK)
def cheeks(y, d=25, x=64): return i(oval(x-d, y, 6, 4)+oval(x+d, y, 6, 4), 'F78F8F')
def smile(x, y, w, h): return s(P().M(x-w, y).C(x-w*.6, y+h, x+w*.6, y+h, x+w, y))
A = {}
A['check'] = [f(oval(64, 64, 46), '55C27A'), s(line(43, 66, 58, 81, 87, 49), 'FFFFFF', 11)]
A['cross'] = [f(oval(64, 64, 46), 'F0635F'), s(line(48, 48, 80, 80)+line(80, 48, 48, 80), 'FFFFFF', 11)]
A['star'] = [f(soft(star(5, 52, 27, 64, 68), 11), 'FFD24A'), eyes(66, 11), cheeks(75, 21), smile(64, 73, 7, 7)]
A['heart'] = [f(P().M(64, 108).C(40, 90, 14, 70, 14, 46, 14, 28, 28, 18, 42, 18, 52, 18, 60, 24, 64, 33, 68, 24, 76, 18, 86, 18, 100, 18, 114, 28, 114, 46, 114, 70, 88, 90, 64, 108).Z(), 'F2708A'), s(P().M(29, 48).C(28, 38, 34, 32, 42, 32), 'FFFFFF', 6)]
A['important'] = [f(soft([(64, 10), (122, 112), (6, 112)], 20), 'FFC83D'), s(line(64, 48, 64, 74), INK, 10), i(oval(64, 92, 6.2), INK)]
A['question'] = [f(P().M(64, 16).C(94, 16, 114, 34, 114, 58, 114, 82, 94, 98, 64, 98, 58, 98, 52, 97.5, 47, 96, 40, 104, 30, 110, 20, 111, 25, 104, 27, 96, 26, 88, 18, 80, 14, 70, 14, 58, 14, 34, 34, 16, 64, 16).Z(), '7FB4F5'), s(P().M(51, 46).C(51, 31, 78, 31, 78, 47, 78, 58, 64, 57, 64, 69), 'FFFFFF', 9), i(oval(64, 83, 5.6), 'FFFFFF')]
A['idea'] = [f(P().M(48, 92).C(48, 78, 28, 72, 28, 47, 28, 26, 44, 12, 64, 12, 84, 12, 100, 26, 100, 47, 100, 72, 80, 78, 80, 92).Z(), 'FFE066'), f(box(47, 91, 34, 23, 9), 'B9C0CC'), s(line(49, 102, 79, 102)), s(P().M(64, 90).L(64, 66).C(54, 66, 50, 54, 58, 54, 63, 54, 64, 60, 64, 66, 64, 60, 65, 54, 70, 54, 78, 54, 74, 66, 64, 66), 'E08A1E', 4)]
A['pin'] = [f(line(64, 76, 64, 118), None, INK, 6), f(P().M(46, 14).L(82, 14).C(88, 14, 88, 24, 82, 25).L(78, 26, 81, 50).C(94, 55, 98, 66, 97, 76).L(31, 76).C(30, 66, 34, 55, 47, 50).L(50, 26, 46, 25).C(40, 24, 40, 14, 46, 14).Z(), 'EE5F5B'), s(line(58, 28, 56, 50), 'FFFFFF', 5)]
A['pin'] = [(p.turn(28), *r) for p, *r in A['pin']]
A['flag'] = [f(line(32, 16, 32, 116), None, INK, 7), f(P().M(34, 20).C(52, 10, 68, 30, 106, 18).L(94, 44, 106, 70).C(70, 82, 54, 60, 34, 72).Z(), '4FB7A8')]
A['arrow'] = [f(soft([(12, 48), (66, 48), (66, 24), (116, 64), (66, 104), (66, 80), (12, 80)], 9), '8E7CF0')]
A['trophy'] = [f(P().M(36, 28).C(8, 24, 12, 64, 44, 66), None, INK, 7), f(P().M(92, 28).C(120, 24, 116, 64, 84, 66), None, INK, 7), f(box(56, 76, 16, 24, 2), 'E8A91E'), f(box(38, 97, 52, 17, 6), '8A5A3B'), f(P().M(34, 16).L(94, 16).C(95, 52, 90, 82, 64, 84, 38, 82, 33, 52, 34, 16).Z(), 'FFCF45'), i(soft(star(5, 17, 8, 64, 46), 3), 'FFFFFF')]
A['fire'] = [f(P().M(68, 10).C(74, 34, 102, 44, 102, 76, 102, 100, 86, 116, 64, 116, 42, 116, 26, 100, 26, 78, 26, 62, 34, 52, 42, 44, 44, 54, 48, 58, 54, 58, 52, 40, 56, 22, 68, 10).Z(), 'FF8A3C'), i(P().M(66, 62).C(68, 76, 84, 80, 84, 94, 84, 105, 75, 112, 64, 112, 53, 112, 44, 105, 44, 94, 44, 86, 49, 82, 53, 78, 55, 83, 58, 84, 60, 84, 59, 76, 61, 68, 66, 62).Z(), 'FFD84D'), eyes(95, 8, 64, 2.9), smile(64, 101, 4, 4)]
A['smile'] = [f(oval(64, 64, 48), 'FFD958'), eyes(54, 16, 64, 5), cheeks(69, 32), P and f(P().M(44, 72).C(50, 72, 78, 72, 84, 72, 84, 102, 44, 102, 44, 72).Z(), 'B5333C', INK, 4, False)]
A['wow'] = [f(oval(64, 64, 48), 'FFD958'), i(soft(star(5, 18, 8.5, 45, 52), 3)+soft(star(5, 18, 8.5, 83, 52), 3), 'F0635F'), f(oval(64, 84, 10, 12), 'B5333C', INK, 4, False)]
A['tired'] = [f(oval(60, 70, 44), 'A9D3F5'), s(P().M(34, 66).C(38, 72, 46, 72, 50, 66).M(70, 66).C(74, 72, 82, 72, 86, 66)), cheeks(80, 28, 60), f(oval(60, 88, 6, 7), 'FFFFFF', INK, 4, False), f(line(92, 14, 112, 14, 92, 38, 112, 38), None, INK, 6), f(line(80, 6, 90, 6, 80, 18, 90, 18), None, INK, 4)]
A['cat'] = [f(P().M(24, 60).L(22, 20).C(22, 14, 28, 12, 32, 16).L(48, 32).C(58, 29, 70, 29, 80, 32).L(96, 16).C(100, 12, 106, 14, 106, 20).L(104, 60).C(112, 92, 92, 112, 64, 112, 36, 112, 16, 92, 24, 60).Z(), 'F5A962'), i(P().M(31, 40).L(30, 26, 42, 36).Z()+P().M(97, 40).L(98, 26, 86, 36).Z(), 'F9CFCF'), s(line(57, 34, 57, 45)+line(71, 34, 71, 45), 'D9813A', 5), eyes(66, 20, 64, 5), cheeks(80, 32), i(soft([(58, 75), (70, 75), (64, 82)], 2), 'D9535B'), s(P().M(64, 81).C(64, 91, 51, 91, 51, 84).M(64, 81).C(64, 91, 77, 91, 77, 84), INK, 4)]
A['coffee'] = [f(P().M(90, 54).C(116, 50, 116, 88, 86, 86), None, INK, 8), f(P().M(20, 44).L(94, 44).C(94, 76, 92, 108, 72, 110).L(42, 110).C(22, 108, 20, 76, 20, 44).Z(), 'FFFFFF'), i(P().M(23, 47).L(91, 47).L(91, 56).L(23, 56).Z(), '8A5A3B'), s(P().M(44, 32).C(38, 24, 50, 20, 44, 10).M(68, 32).C(62, 24, 74, 20, 68, 10), INK, 5), eyes(76, 11, 57, 3.4), cheeks(84, 21, 57), smile(57, 83, 6, 6)]
A['coffee'] = [(p, fl, ln, w, True if k == 3 else o) for k, (p, fl, ln, w, o) in enumerate(A['coffee'])]
A['book'] = [f(box(10, 28, 108, 78, 8), '4C7DDB'), f(P().M(64, 36).C(52, 24, 32, 22, 18, 26).L(18, 94).C(34, 90, 52, 92, 64, 102, 76, 92, 94, 90, 110, 94).L(110, 26).C(96, 22, 76, 24, 64, 36).Z(), 'FFFFFF'), s(line(64, 36, 64, 100)), s(P().M(28, 44).C(38, 42, 46, 44, 54, 49).M(28, 60).C(38, 58, 46, 60, 54, 65).M(100, 44).C(90, 42, 82, 44, 74, 49).M(100, 60).C(90, 58, 82, 60, 74, 65), 'B4BDCC', 4)]
A['clock'] = [f(line(38, 104, 30, 116)+line(90, 104, 98, 116), None, INK, 7), f(oval(32, 28, 15)+oval(96, 28, 15), 'EE5F5B'), f(oval(64, 68, 43), 'EE5F5B'), f(oval(64, 68, 32), 'FFFFFF', INK, 4, False), s(line(64, 48, 64, 68, 78, 76), INK, 5.5)]
A['rocket'] = [f(P().M(52, 94).C(50, 108, 58, 114, 64, 124, 70, 114, 78, 108, 76, 94).Z(), 'FFB52E'), f(P().M(42, 62).C(26, 70, 24, 86, 26, 100).L(46, 90).Z()+P().M(86, 62).C(102, 70, 104, 86, 102, 100).L(82, 90).Z(), 'F0635F'), f(P().M(64, 6).C(86, 22, 92, 50, 84, 94).L(44, 94).C(36, 50, 42, 22, 64, 6).Z(), 'F4F6FA'), i(P().M(64, 8.5).C(73, 15, 79, 24, 82, 34).L(46, 34).C(49, 24, 55, 15, 64, 8.5).Z(), 'F0635F'), s(line(45, 35, 83, 35), INK, 4), f(oval(64, 56, 11), '7FC4F5', INK, 4.5, False)]
A['rocket'] = [(p.turn(38, k=.94), *r) for p, *r in A['rocket']]
A['sun'] = [f(soft(star(10, 56, 40), 7), 'FFA938'), f(oval(64, 64, 32), 'FFDD55', INK, 4, False), eyes(60, 11), cheeks(70, 20), smile(64, 68, 7, 7)]
A['moon'] = [f(P().M(80, 14).C(50, 10, 20, 32, 20, 66, 20, 96, 44, 114, 70, 114, 88, 114, 102, 105, 110, 92, 84, 96, 64, 80, 64, 54, 64, 36, 70, 22, 80, 14).Z(), 'FFE27A'), s(P().M(34, 68).C(37, 73, 43, 73, 46, 68)), i(oval(36, 80, 5, 3.5), 'F78F8F'), smile(50, 82, 5, 5), f(soft(star(4, 14, 5.5, 98, 38), 2), 'FFFFFF', INK, 4), ]
A['cloud'] = [f(P().M(32, 98).C(14, 98, 8, 84, 10, 74, 12, 62, 22, 56, 32, 57, 32, 38, 46, 26, 62, 26, 78, 26, 89, 36, 92, 49, 108, 48, 119, 60, 119, 74, 119, 88, 109, 98, 94, 98).Z(), 'D5E8FB'), eyes(68, 13), cheeks(79, 24), smile(64, 77, 7, 7)]
petal = oval(64, 30, 17, 20)
A['flower'] = [f(sum((petal.turn(60*k) for k in range(6)), P()), 'F49AC1'), f(oval(64, 64, 19), 'FFD958', INK, 4.5, False), eyes(62, 7, 64, 2.8), smile(64, 68, 4.5, 4.5)]
ORDER = 'check cross important question idea star heart pin flag arrow trophy fire smile wow tired cat coffee book clock rocket sun moon cloud flower'.split()

def rgb(h): return ' '.join(f'{int(h[k:k+2], 16)/255:.3f}' for k in (0, 2, 4))
def ops(p): return '\n'.join(' '.join(f'{x:.2f} {y:.2f}' for x, y in q) + (' ' if q else '') + o for o, q in p.c)
EDGE, SIZE = 6.5, 144
def pdf(parts):
    out = [f'1 0 0 -1 {(SIZE-128)/2} {SIZE-(SIZE-128)/2} cm 1 J 1 j']
    # First a faint line, then the white edge, and the picture on it.
    for col, more in (('D2D5DC', 2*EDGE+2), ('FFFFFF', 2*EDGE)):
        for p, fill, ln, w, outer in parts:
            if outer: out.append(f'{rgb(col)} rg {rgb(col)} RG {w+more:.2f} w\n{ops(p)}\n{"B" if fill else "S"}')
    for p, fill, ln, w, _ in parts:
        head = (f'{rgb(fill)} rg ' if fill else '') + (f'{rgb(ln)} RG {w} w' if ln else '')
        out.append(f'{head}\n{ops(p)}\n{"B" if fill and ln else "f" if fill else "S"}')
    body = '\n'.join(out).encode()
    objs = [b'<< /Type /Catalog /Pages 2 0 R >>', b'<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
            f'<< /Type /Page /Parent 2 0 R /MediaBox [0 0 {SIZE} {SIZE}] /Resources << >> /Contents 4 0 R >>'.encode(),
            b'<< /Length %d >>\nstream\n' % len(body) + body + b'\nendstream']
    data, at = b'%PDF-1.4\n', []
    for n, o in enumerate(objs, 1): at.append(len(data)); data += b'%d 0 obj\n' % n + o + b'\nendobj\n'
    x = len(data)
    data += b'xref\n0 5\n0000000000 65535 f \n' + b''.join(b'%010d 00000 n \n' % a for a in at)
    return data + b'trailer\n<< /Size 5 /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n' % x
if __name__ == '__main__':
    os.makedirs(sys.argv[1], exist_ok=True)
    for name in ORDER: open(f'{sys.argv[1]}/sticker-{name}.pdf', 'wb').write(pdf(A[name]))

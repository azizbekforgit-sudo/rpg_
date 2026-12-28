"""Супермаркет на Ислама Каримова, 27А. Оси: +z проспектная сторона (юг), вход через срезанный угол (-x, +z). Метры."""
import os, sys, json, math, random
from goods import *
random.seed(7)
FL = .45                                                         # пол над землёй
RED, DRED, GLASSY, MUL = (206, 28, 48), (160, 18, 36), (74, 96, 124), (112, 122, 134)
CREAM, WHITE, GREY, DARK, SHELF = (226, 221, 208), (244, 244, 242), (160, 162, 164), (74, 76, 80), (104, 108, 122)
WOOD, LWOOD = (150, 98, 56), (206, 164, 108)
OUT = [(-15.55, -15.1), (15.55, -15.1), (15.55, 15.1), (-3.5, 15.1), (-3.5, 18.95), (-15.85, 18.95), (-19.3, 15.66), (-19.3, 2.66), (-15.55, 2.66)]
NAME = 'SAVATCHA'
solid = []                                                       # [cx, cy, cz, sx, sy, sz, yaw]
def wall(c, s, yaw=0): solid.append([round(v, 3) for v in (*c, *s)] + [yaw])

# ---------- картинки ----------
def sign(name, w, h, bg, text, ink=W, sub=None, kind=None, line=None):
    im = Image.new('RGB', (w * 2, h * 2), bg); d = ImageDraw.Draw(im); W2, H2 = w * 2, h * 2; x0 = 0
    if line: d.rectangle((0, H2 * .86, W2, H2), fill=line)
    if kind: pic(d, kind, H2 * .5, H2 * .45, H2 * .26); x0 = H2 * .9
    fit(d, (x0 + W2 * .04, H2 * (.12 if sub else .15), W2 * .96, H2 * (.56 if sub else .82)), text, ink)
    if sub: fit(d, (x0 + W2 * .04, H2 * .58, W2 * .96, H2 * .83), sub, ink)
    A.add(name, im.resize((w, h), Image.LANCZOS))
def emblem():
    im = Image.new('RGB', (320, 320), WHITE); d = ImageDraw.Draw(im); d.ellipse((4, 4, 316, 316), fill=(44, 124, 70)); d.ellipse((16, 16, 304, 304), outline=W, width=6)
    d.arc((92, 60, 228, 240), 180, 360, fill=W, width=14); d.polygon([(66, 150), (254, 150), (226, 250), (94, 250)], fill=(250, 214, 120))
    for r in range(4):
        for c in range(8): x = 70 + c * 23 + (r % 2) * 11; y = 158 + r * 23; d.rounded_rectangle((x, y, x + 16, y + 12), 4, fill=(196, 140, 60)) if x + 16 < 250 - r * 7 and x > 70 + r * 7 else None
    d.ellipse((108, 112, 160, 160), fill=(214, 60, 50)); d.ellipse((156, 108, 206, 158), fill=(246, 160, 50)); d.rectangle((62, 144, 258, 158), fill=(250, 226, 150)); A.add('emblem', im)
def art_store():
    emblem()
    sign('s_non', 300, 90, (150, 70, 40), 'Novvoyxona', (255, 236, 200)); sign('s_yangi', 300, 100, (250, 214, 190), "Yangi uzilgan\ntandir nonlar", (190, 60, 50))
    sign('s_veg', 330, 90, (52, 130, 66), 'Sabzavot va mevalar', kind='carrot'); sign('s_meat', 300, 90, (150, 26, 36), "Go'sht va qiyma"); sign('s_dairy', 330, 90, (46, 110, 190), 'Sut mahsulotlari', kind='cow')
    sign('s_exit', 200, 70, (30, 140, 70), 'CHIQISH'); sign('s_in', 200, 70, (206, 28, 48), 'KIRISH'); sign('s_frozen', 300, 90, (70, 150, 210), 'Muzlatilgan', kind='drop')
    for i, (t, k) in enumerate((('Don va makaron', 'wheat'), ('Choy va qahva', 'leaf'), ('Shirinliklar', 'choc'), ('Konserva va souslar', 'tomato'), ('Suv va ichimliklar', 'drop'), ('Uy uchun', 'bubbles'), ('Snek', 'chip'))): sign(f's_a{i}', 300, 84, (238, 240, 244), t, (50, 56, 70), kind=k, line=(206, 28, 48))
    for i in range(1, 6): sign(f's_k{i}', 150, 110, (206, 28, 48), f'{i}', sub='KASSA')
    sign('s_self', 200, 90, (52, 60, 80), "O'zingiz\nto'lang", (250, 214, 80))
    for i, (t, p) in enumerate((('GURUCH', '18 990'), ("GO'SHT", '89 990'), ('SUT', '11 990'), ('KONFET', '34 990'))): sign(f'poster{i}', 150, 200, [(250, 208, 60), (206, 28, 48), (120, 196, 230), (240, 130, 170)][i], t, (40, 30, 40) if i in (0, 2) else W, p)
    sign('hours', 130, 160, (240, 240, 240), '08:00\n01:00', (40, 40, 50), 'har kuni'); sign('push', 200, 60, (240, 214, 60), "Arzon narx!", (170, 20, 30))
    for i, p in enumerate(('4 200', '8 990', '11 990', '14 990', '17 990', '22 990', '28 990', '34 990')): sign(f'tag{i}', 72, 40, W, p, (30, 30, 34)); sign(f'yel{i}', 72, 40, (250, 220, 50), p, (180, 20, 30))
    sign('kafe', 260, 70, (40, 90, 170), 'KAFE'); sign('dorixona', 330, 60, (44, 130, 76), "DORIXONA  +  OPTIKA"); sign('uylar', 300, 260, (62, 74, 92), 'YANGI\nUYLAR', (240, 226, 180), 'sotuvda'); sign('oquv', 300, 260, (180, 120, 40), "O'QUV\nMARKAZI", W, '2-qavat'); sign('sport', 300, 260, (40, 110, 90), 'SPORT\nZAL', W, '3-qavat'); sign('savdo', 520, 70, RED, 'SAVDO MARKAZI')
    im = Image.new('RGB', (170, 130), (24, 30, 44)); d = ImageDraw.Draw(im); fit(d, (10, 8, 160, 38), NAME, (250, 214, 80)); [d.rectangle((14, 48 + i * 14, 14 + 60 + 12 * (i % 3), 54 + i * 14), fill=(150, 170, 200)) or d.rectangle((120, 48 + i * 14, 156, 54 + i * 14), fill=(120, 220, 150)) for i in range(4)]; d.rectangle((10, 106, 160, 124), fill=(40, 150, 80)); A.add('screen', im)
    im = Image.new('RGB', (180, 180), (206, 84, 40)); d = ImageDraw.Draw(im)                                     # узор плитки у тандыра
    for i in range(4):
        for j in range(4): x, y = i * 45, j * 45; d.rectangle((x, y, x + 45, y + 45), fill=(28, 60, 120), outline=(220, 226, 236)); d.polygon([(x + 22, y + 5), (x + 40, y + 22), (x + 22, y + 40), (x + 5, y + 22)], fill=(230, 236, 244)); d.ellipse((x + 15, y + 15, x + 30, y + 30), fill=(40, 130, 180))
    A.add('koshin', im)

# ---------- снаружи ----------
def shell():
    m = Mesh(); s = 'store'
    m.poly(s, OUT, 0, FL, (176, 170, 158), top=False)                             # цоколь
    m.poly('floor', OUT, FL - .01, FL, (214, 210, 202), sides=False)
    H = 9.45
    # глухие стены корпуса, пояс карниза
    def seg(a, b, y0, y1, color, th=.3, mat=s, hit=False, art=None):
        a, b = np.array(a, float), np.array(b, float); L = np.linalg.norm(b - a); c = (a + b) / 2; yaw = -math.degrees(math.atan2(b[1] - a[1], b[0] - a[0])); n = np.array([-(b - a)[1], (b - a)[0]]) / L
        c = c + n * th / 2                                                       # внутрь
        m.box(mat, (c[0], (y0 + y1) / 2, c[1]), (L, y1 - y0, th), color, yaw)
        if hit: wall((c[0], (y0 + y1) / 2, c[1]), (L, y1 - y0, th), yaw)
    A_ = [(OUT[8], OUT[0]), (OUT[0], OUT[1]), (OUT[1], OUT[2]), (OUT[2], OUT[3])]
    for a, b in A_:
        seg(a, b, FL, 9.2, CREAM, hit=True); seg(a, b, FL, 1.1, (150, 140, 126), .33 + .0); 
    for a, b in ((OUT[8], OUT[0]), (OUT[0], OUT[1]), (OUT[1], OUT[2])):             # пилястры
        a, b = np.array(a), np.array(b); n = int(np.linalg.norm(b - a) // 5)
        for i in range(n + 1): p = a + (b - a) * i / n; m.box(s, (p[0], 4.8, p[1]), (.5, 9.0, .5), (208, 200, 184))
        for i in range(n):
            p = a + (b - a) * (i + .5) / n; yaw = -math.degrees(math.atan2((b - a)[1], (b - a)[0])); m.box(s, (p[0], 6.6, p[1]), (2.6, 1.5, .14), WHITE, yaw); m.box('glass' if 0 else s, (p[0], 6.6, p[1]), (2.4, 1.3, .2), (52, 66, 84), yaw); m.box(s, (p[0], 6.6, p[1]), (.07, 1.3, .24), WHITE, yaw)
    m.poly(s, OUT, 9.2, 9.5, WHITE); b = [(-15.8, -15.35), (15.8, -15.35), (15.8, 15.35), (-15.8, 15.35)]; m.poly(s, b, 9.0, 9.25, WHITE); m.poly(s, [(x * .985, z * .985) for x, z in b], 9.5, 9.95, (206, 206, 202)); m.poly(s, [(x * .96, z * .96) for x, z in b], 9.6, 9.97, (120, 120, 122), sides=False)
    # стеклянный угол: тёмные панели выше первого этажа, прозрачное снизу
    G_ = [(OUT[3], OUT[4]), (OUT[4], OUT[5]), (OUT[5], OUT[6]), (OUT[6], OUT[7]), (OUT[7], OUT[8])]
    for k, (a, b) in enumerate(G_):
        a, b = np.array(a), np.array(b); L = np.linalg.norm(b - a); door = k == 2; yaw = -math.degrees(math.atan2((b - a)[1], (b - a)[0])); u = (b - a) / L
        seg(a, b, 3.6 if door else 3.4, 7.45, GLASSY, .16); seg(a, b, 7.4, 9.9, RED, .5); 
        o = np.array([(b - a)[1], -(b - a)[0]]) / L
        for i in range(int(L / .42) + 1): p = a + u * min(L, i * .42) + o * .012; m.box(s, (p[0], 8.65, p[1]), (.03, 2.4, .03), DRED, yaw)
        for y in (7.42, 9.9): p = (a + b) / 2 + o * .03; m.box(s, (p[0], y, p[1]), (L + .1, .12, .14), (236, 70, 84), yaw)
        n = max(1, round(L / 2.05))
        for i in range(n + 1): p = a + u * L * i / n + o * .02; m.box('metal', (p[0], (FL + 7.4) / 2, p[1]), (.07, 7.4 - FL, .1), MUL, yaw)
        for y in (3.45, 5.4): p = (a + b) / 2 + o * .02; m.box('metal', (p[0], y, p[1]), (L, .08, .1), MUL, yaw)
        if not door:
            p = (a + b) / 2; m.box('glass', (p[0], (FL + .5 + 3.4) / 2, p[1]), (L, 3.4 - FL - .5, .04), (70, 86, 104), yaw); seg(a, b, FL, FL + .5, (70, 74, 80), .16)
            c = p - o * .08; wall((c[0], 2.2, c[1]), (L, 3.6, .16), yaw)
        else: # проём 3 м посередине
            for sgn in (-1, 1): p = (a + b) / 2 + u * sgn * (L / 2 + 1.5) / 2; w = L / 2 - 1.5; m.box('glass', (p[0], 2.0, p[1]), (w, 3.1, .04), (70, 86, 104), yaw); wall((p[0], 2.0, p[1]), (w, 3.2, .16), yaw)
    # вход
    E = (np.array(OUT[5]) + np.array(OUT[6])) / 2; yaw = -45 + (45 - math.degrees(math.atan2(3.45, 3.29))); yaw = -(90 - math.degrees(math.atan2(3.45, 3.29))); o = np.array([-(OUT[5][1] - OUT[6][1]), (OUT[5][0] - OUT[6][0])]); o = o / np.linalg.norm(o)
    yaw = math.degrees(math.atan2(o[0], o[1])); R = rot(yaw); T = lambda x, y, z: np.array([E[0], 0, E[1]]) + R @ np.array([x, y, z], float)
    m.box(s, T(0, 3.55, .75), (5.0, .9, 1.6), RED, yaw); m.box(s, T(0, 3.12, .75), (4.9, .06, 1.5), (236, 236, 236), yaw); m.box('glow', T(0, 3.08, .75), (3.6, .03, .3), (255, 250, 236), yaw)
    text3d(m, 'glow', NAME, T(.35, 3.55, 1.56), yaw, .42, .05, W)
    q = [T(x, y, 1.565) for x, y in ((-2.35, 3.22), (-1.72, 3.22), (-1.72, 3.85), (-2.35, 3.85))]; m.quad('glow', *q, art='emblem')
    m.box(s, T(0, FL / 2, 1.5), (6.6, FL, 3.0), (186, 180, 168), yaw); wall(T(0, FL / 2, 1.5), (6.6, FL, 3.0), yaw)
    for i in range(3): m.box(s, T(0, FL - .15 * (i + 1) - .0 + .0, 3.0 + .32 * i + .16), (6.6, .15 * 2 if i < 2 else .15, .32), (198, 192, 180), yaw)
    solid.append([round(v, 3) for v in (*T(0, FL / 2 - .2, 3.35), 6.6, .3, 1.35)] + [yaw, 18.4])      # пологий скат поверх ступеней: последний угол = наклон
    for sx in (-3.2, 3.2):
        for y in (.55, 1.0): m.rod('metal', T(sx, FL + y, .1), T(sx, FL + y, 3.0), .025, (206, 210, 214)); m.rod('metal', T(sx, FL + y, 3.0), T(sx, y, 4.0), .025, (206, 210, 214))
        for z in (.1, 1.5, 3.0): m.rod('metal', T(sx, FL, z), T(sx, FL + 1.0, z), .025, (206, 210, 214))
        m.rod('metal', T(sx, 0, 4.0), T(sx, 1.0, 4.0), .025, (206, 210, 214)); wall(T(sx, FL + .5, 1.5), (.08, 1.0, 3.0), yaw)
    for sx in (-2.05, 2.05): m.quad(s, T(sx - .36, .75, .08), T(sx + .36, .75, .08), T(sx + .36, 1.7, .08), T(sx - .36, 1.7, .08), art='poster0' if sx < 0 else 'poster1')
    m.quad(s, T(-1.42, 1.6, .1), T(-1.16, 1.6, .1), T(-1.16, 1.95, .1), T(-1.42, 1.95, .1), art='hours')
    # буквы на крыше: по проспекту и по углу
    def roof(c, yw, w):
        R2 = rot(yw); Q = lambda x, y, z: np.array([c[0], 0, c[1]]) + R2 @ np.array([x, y, z], float)
        tw = text3d(m, 'glow', NAME, Q(.95, 11.0, 0), yw, 1.15, .22, RED, side=(120, 14, 28)); r = .95; cx = .95 - tw / 2 - 1.35
        P = [Q(cx, 11.05, .14)] + [Q(cx + r * 1.25 * math.sin(k * math.pi / 12), 11.05 + r * 1.25 * math.cos(k * math.pi / 12), .14) for k in range(24)]; u = A.uv('emblem'); cu, cv, du, dv = (u[0] + u[2]) / 2, (u[1] + u[3]) / 2, (u[2] - u[0]) / 2 * .98, (u[3] - u[1]) / 2 * .98
        m.tri('glow', P, [R2 @ (0, 0, 1)] * 25, [(cu, cv)] + [(cu + du * math.sin(k * math.pi / 12), cv - dv * math.cos(k * math.pi / 12)) for k in range(24)], W, [[0, (k + 1) % 24 + 1, k + 1] for k in range(24)])
        for x in np.linspace(cx, cx + tw + 1.6, 7): m.rod('metal', Q(x, 9.5, -.12), Q(x, 11.4, -.12), .035, GREY, 4)
        for y in (10.35, 11.5): m.rod('metal', Q(cx, y, -.1), Q(cx + tw + 1.9, y, -.1), .03, GREY, 4)
        m.rod('metal', Q(cx, 9.5, -.12), Q(cx, 12.0, -.12), .05, GREY, 4)
    roof((-9.6, 18.4), 0, 0); roof((-18.75, 9.2), -90, 0)
    m.quad(s, (-14.2, 8.2, 18.99), (-5.0, 8.2, 18.99), (-5.0, 9.4, 18.99), (-14.2, 9.4, 18.99), art='savdo'); m.quad(s, (-19.34, 8.2, 4.6), (-19.34, 8.2, 13.8), (-19.34, 9.4, 13.8), (-19.34, 9.4, 4.6), art='savdo')
    # соседи по зданию: щиты и кафе справа от стекла
    for i, n in enumerate(('uylar', 'oquv', 'sport')): x = .2 + i * 5.6; m.box(s, (x, 6.3, 15.16), (5.0, 4.4, .12), (60, 64, 70)); m.quad(s, (x - 2.4, 4.2, 15.23), (x + 2.4, 4.2, 15.23), (x + 2.4, 8.4, 15.23), (x - 2.4, 8.4, 15.23), art=n)
    m.box(s, (1.2, 1.7, 17.6), (7.6, 2.5, 4.8), (196, 206, 210)); m.box(s, (1.2, 3.2, 17.6), (8.0, .6, 5.2), (40, 90, 170)); m.box('glass', (1.2, 1.6, 20.02), (6.8, 2.0, .06), (90, 120, 140)); m.box(s, (1.2, .22, 17.6), (8.0, .44, 5.2), (176, 170, 158)); wall((1.2, 1.7, 17.6), (7.6, 3.4, 4.9)); m.quad(s, (0, 2.95, 20.22), (2.4, 2.95, 20.22), (2.4, 3.45, 20.22), (0, 3.45, 20.22), art='kafe'); [m.box('metal', (x, 1.6, 20.05), (.08, 2.1, .08), WHITE) for x in (-2.2, .1, 2.3, 4.6)]
    m.box(s, (10.4, 3.3, 15.25), (9.4, .7, .3), (44, 130, 76)); m.quad(s, (7.6, 3.0, 15.42), (13.2, 3.0, 15.42), (13.2, 3.6, 15.42), (7.6, 3.6, 15.42), art='dorixona'); m.box(s, (10.4, 1.75, 15.14), (9.0, 2.4, .1), (60, 78, 92)); [m.box('metal', (x, 1.75, 15.2), (.07, 2.4, .08), WHITE) for x in np.linspace(5.9, 14.9, 6)]
    # техника на крыше и сзади, служебная дверь
    for x, z in ((-6, -8), (-2, -8), (2, -8), (8, 4), (8, 8)): m.box(s, (x, 10.35, z), (1.5, .9, 1.1), (200, 202, 200)); m.lathe(s, (x, 10.8, z), [(.42, 0), (.42, .06), (.001, .06)], DARK, 10)
    for z in (-12, -9, -6): m.box(s, (15.85, 3.2, z), (.4, .75, .95), (226, 226, 222)); m.lathe(s, (15.0, 0, 0), [(.001, 0), (.001, .001)], DARK, 3)
    m.box(s, (9.5, 1.9, -15.2), (2.6, 2.9, .12), (150, 156, 160)); [m.box(s, (9.5, .7 + i * .26, -15.28), (2.5, .03, .04), (110, 116, 120)) for i in range(10)]; m.box(s, (9.5, .22, -16.2), (4.2, .44, 2.0), (170, 164, 152)); wall((9.5, .22, -16.2), (4.2, .44, 2.0))
    wall((0, 9.35, 1.5), (39, .4, 36)); return m, dict(at=[round(float(v), 3) for v in E], yaw=round(yaw, 2), T=T)

# ---------- мебель ----------
runs = []                                                       # полки: по одному товару на отрезок
def run(p, at, yaw, n, step, stand, deep=1, back=0, tier='mid', zone='', jitter=0, up=0, hi=0, lay=0): runs.append(dict(lay=lay, hi=hi or (2 if up else 1), p=p, at=[round(float(v), 3) for v in at], yaw=yaw, n=int(n), step=round(step, 3), deep=deep, back=round(back, 3), up=round(up, 3), stand=[round(float(v), 2) for v in stand], tier=tier, zone=zone, jitter=jitter))
def tier(y): y -= FL; return 'low' if y < .55 else 'mid' if y < 1.25 else 'high'
def tag(m, x, y, z, yaw, i, w=.075):
    R = rot(yaw); q = [np.array([x, y, z]) + R @ np.array(v, float) for v in ((-w / 2, -.02, 0), (w / 2, -.02, 0), (w / 2, .02, 0), (-w / 2, .02, 0))]; m.quad('store', *q, art=('yel' if random.random() < .22 else 'tag') + str(i % 8))
def bay(m, c, yaw, L, levels, depth, goods, zone, reach, color=SHELF, strip=(132, 136, 172)):
    """одна сторона стеллажа: c середина переда у пола, лицо по yaw; levels [(высота, до следующей)], goods: списки по уровням"""
    R = rot(yaw); T = lambda x, y, z: np.array([c[0], FL, c[1]]) + R @ np.array([x, y, z], float)
    for li, (y, gap) in enumerate(levels):
        d = depth if li == 0 else depth * .84; m.box('store', T(0, y - .015, -depth + d / 2), (L, .03, d), color, yaw); m.box('store', T(0, y - .012, -depth + d + .008), (L, .045, .016), strip, yaw)
        row = goods[li]; w = L / len(row)
        for gi, p in enumerate(row):
            g = G[p]; pw, ph, pd = g[4]; x0 = -L / 2 + w * gi; step = max(pw * 1.07, pw + .006); n = max(1, int((w - .02) / step)); s0 = x0 + (w - (n - 1) * step) / 2; dn = 2 if pd * 2.1 < d and pd < .12 else 1
            hi = max(1, min(3, int((gap - .03) / ph))) if g[3] in ('box', 'can', 'eggs', 'cup') else 1; up = ph if hi > 1 else 0; dn = 1 if hi > 1 and pd > .06 else dn
            at = T(s0, y, -depth + d - pd / 2 - .02); run(p, at, yaw, n, step, T(x0 + w / 2, 0, reach)[[0, 2]], dn, pd * 1.08, tier(at[1]), zone, up=up, hi=hi)
            q = T(x0 + w / 2, y - .012, -depth + d + .02); tag(m, *q, yaw, list(G).index(p), min(.085, w * .5))
def gondola(m, x, z0, z1, left, right, zl, zr, head):
    """двусторонний стеллаж вдоль z; left/right: по секциям списки уровней"""
    L = z1 - z0; cz = (z0 + z1) / 2; H = 1.85; D = .45; m.box('store', (x, FL + .07, cz), (D * 2, .14, L), DARK); m.box('store', (x, FL + H / 2, cz), (.05, H, L), (196, 198, 202)); wall((x, FL + H / 2, cz), (D * 2, H, L + .5))
    lv = [(.16, .38), (.54, .32), (.86, .32), (1.18, .32), (1.50, .34)]
    for side, secs, zone in ((-1, left, zl), (1, right, zr)):
        w = L / len(secs)
        for i, g in enumerate(secs): bay(m, (x + side * D, z0 + w * (i + .5)), 90 * side, w - .03, lv, D - .02, g, zone, .62)
        for i in range(len(secs) + 1): m.box('store', (x + side * D / 2, FL + H / 2, z0 + w * i), (D, H, .025), (92, 96, 110)) if i in (0, len(secs)) else m.box('metal', (x + side * .06, FL + H / 2, z0 + w * i), (.04, H, .04), GREY)
    for zz, yaw in ((z0, 180), (z1, 0)):                            # торец с красной рамкой
        s = 1 if yaw == 0 else -1; m.box('store', (x, FL + 1.0, zz + s * .02), (.92, 2.0, .04), RED); m.box('store', (x, FL + 2.02, zz + s * .06), (.92, .3, .12), RED); R = rot(yaw)
        q = [np.array([x, FL + 2.02, zz + s * .125]) + R @ np.array(v) for v in ((-.42, -.13, 0), (.42, -.13, 0), (.42, .13, 0), (-.42, .13, 0))]; m.quad('store', *q, art='push')
        for i, p in enumerate(head[0 if yaw else 1]):
            y = .2 + i * .42; m.box('store', (x, FL + y - .015, zz + s * .16), (.84, .03, .26), (240, 214, 60)); g = G[p]; st = g[4][0] * 1.08; n = int(.8 / st); at = np.array([x, FL + y, zz + s * .19]) + R @ np.array([-(n - 1) * st / 2, 0, 0]); run(p, at, yaw, n, st, (x, zz + s * .85), 1, 0, tier(at[1]), 'aksiya')
def hang(m, art, x, y, z, w, h, yaw=0, both=True, wire=True):
    R = rot(yaw); p = np.array([x, y, z])
    for s in ((1, -1) if both else (1,)): q = [p + R @ np.array(v, float) for v in ((-w / 2 * s, -h / 2, .012 * s), (w / 2 * s, -h / 2, .012 * s), (w / 2 * s, h / 2, .012 * s), (-w / 2 * s, h / 2, .012 * s))]; m.quad('store', *q, art=art)
    for dx in (-w * .42, w * .42): a = p + R @ np.array([dx, h / 2, 0]); m.rod('metal', a, a + (0, 4.55 - a[1], 0), .006, DARK, 4) if wire and a[1] < 4.5 else None

def inside():
    m = Mesh(); s = 'store'; I = []; CE = 4.6; g = Polygon(OUT)
    for x in np.arange(-19.3, 15.6, 2.4): # пол клетками, чтобы лампы ложились ровно
        for z in np.arange(-15.1, 19, 2.4):
            q = g.intersection(shapely.geometry.box(x, z, x + 2.4, z + 2.4))
            if not q.is_empty and q.area > .01: m.poly('floor', list(q.exterior.coords)[:-1], FL, FL + .004, (214, 210, 202), sides=False)
    # потолок: тёмный бетон и балки, рейки над входом и овощами; второй этаж закрыт
    m.poly(s, [(x * .985, z * .985) for x, z in OUT], CE + FL, CE + FL + .05, (150, 150, 152), top=False, bottom=True, sides=False)
    for z in np.arange(-12, 15, 4.5): m.box(s, (0, CE + FL - .2, z), (30.6, .4, .35), (138, 138, 140))
    for x in (-9.1, 0, 8.4): m.box(s, (x, CE + FL - .16, 0), (.35, .32, 29.6), (132, 132, 134))
    for z in np.arange(-9.8, 18.4, .26):
        x0 = -15.2 if z < 2.9 else -19.0 + max(0, z - 15.5) * 1.05; x1 = -8.2 if z < 13 else -3.7
        if z > 14.8 and x1 < -3.6: pass
        m.box(s, ((x0 + x1) / 2, FL + 3.72, z), (x1 - x0, .1, .06), (182, 172, 160))
    # внутренняя сторона стен: белая плитка до 3 м, выше песочный
    inn = [(-15.2, -14.75), (15.2, -14.75), (15.2, 14.75), (-3.5, 14.75)]
    def lay(a, b, color, y0, y1, nrm): m.box(s, ((a[0] + b[0]) / 2 + nrm[0] * .02, (y0 + y1) / 2, (a[1] + b[1]) / 2 + nrm[1] * .02), (abs(b[0] - a[0]) + .04, y1 - y0, abs(b[1] - a[1]) + .04), color)
    for a, b, n in ((inn[0], inn[1], (0, 1)), (inn[1], inn[2], (-1, 0)), (inn[2], inn[3], (0, -1)), ((-15.2, 2.7), inn[0], (1, 0))):
        lay(a, b, (236, 235, 230), FL, FL + 2.6, n); lay(a, b, (222, 190, 138), FL + 2.6, FL + CE, n)
    cols = [(-9.2, -10.3), (-9.2, 5.6), (9.4, -8.9), (7.9, 7.9), (-15.35, 8.8), (-9.6, 14.9)]
    for x, z in cols:
        m.box(s, (x, FL + CE / 2, z), (.55, CE, .55), (232, 231, 227)); wall((x, FL + 1.5, z), (.55, 3, .55))
        for y in (.6, 1.2, 1.8, 2.4): m.box(s, (x, FL + y, z), (.556, .012, .556), (196, 195, 190))
    # свет: линии ламп
    lamps = [(x, z) for x in (-13.4, -6.0, -.4, 5.2, 10.8, 13.8) for z in (-12.2, -8, -4, 0, 4, 8, 12)] + [(-17.2, 6), (-17.2, 11), (-12, 16.6), (-6.5, 16.6)]
    for x, z in lamps: y = FL + (3.62 if x < -8 and z > -10 else 3.9); m.box(s, (x, y + .04, z), (.16, .06, 1.9), DARK); m.box('glow', (x, y, z), (.12, .03, 1.8), (255, 252, 240))
    # овощи: холодильная горка у западной стены и столы
    veg = [['kokat', 'karam', 'baqlajon', 'uzum', 'uzum_o'], ['bodring', 'qalampir', 'pomidor', 'olma_y', 'kivi'], ['sabzi', 'kartoshka', 'piyoz', 'anor', 'limon'], ['kokat', 'karam', 'qalampir', 'mandarin', 'olma']]
    z0, z1 = -9.2, 2.3; L = z1 - z0; x = -15.1
    m.box(s, (x + .1, FL + 1.1, (z0 + z1) / 2), (.1, 2.2, L), (176, 186, 204)); m.box(s, (x + .45, FL + .14, (z0 + z1) / 2), (.95, .28, L), DARK); m.box(s, (x + .4, FL + 2.18, (z0 + z1) / 2), (.85, .12, L), (44, 124, 70)); m.box('glow', (x + .72, FL + 2.1, (z0 + z1) / 2), (.06, .03, L - .2), (250, 250, 255)); wall((x + .45, FL + 1.1, (z0 + z1) / 2), (.95, 2.2, L))
    for zz in (z0, z1): m.box(s, (x + .42, FL + 1.1, zz), (.9, 2.25, .05), (46, 50, 62))
    for li, (y, d) in enumerate(((.34, .92), (.80, .74), (1.24, .62), (1.66, .5))):
        w = L / 5; m.box(s, (x + d / 2 + .1, FL + y - .02, (z0 + z1) / 2), (d, .04, L), (150, 160, 178)); m.box(s, (x + d + .1, FL + y + .0, (z0 + z1) / 2), (.02, .09, L), (150, 146, 200))
        for i, p in enumerate(veg[li]):
            g = G[p]; pw = g[4][0]; n = int((w - .1) / (pw * 1.04)); rows = max(1, min(4, int((d - .1) / (g[4][2] * 1.03)))); st = pw * 1.04; at = (x + d + .06 - g[4][2] / 2, FL + y, z0 + w * i + w / 2 + (n - 1) * st / 2); run(p, at, 90, n, st, (x + 1.55, z0 + w * (i + .5)), rows, g[4][2] * 1.02, tier(at[1]), 'veg', .012, up=g[4][1] * .55 if g[3] == 'fruit' and pw < .1 else 0)
            tag(m, x + d + .115, FL + y, z0 + w * (i + .5), 90, i + li, .14)
    def island(cx, cz, w, l, quads):
        m.box(s, (cx, FL + .33, cz), (w, .66, l), WOOD); [m.box(s, (cx + sx * (w / 2 + .006), FL + .1 + i * .14, cz), (.012, .1, l), dim(WOOD, .8)) for sx in (-1, 1) for i in range(4)]; m.box(s, (cx, FL + .68, cz), (w + .06, .05, l + .06), dim(WOOD, 1.2)); wall((cx, FL + .5, cz), (w, 1.0, l)); nz = len(quads) // 2
        for i, p in enumerate(quads):
            sx = -1 if i < nz else 1; k = i % nz; ln = l / nz; zc = cz - l / 2 + ln * (k + .5); g = G[p]; pw, ph, pd = g[4]; m.box(s, (cx + sx * w / 4, FL + .80, zc), (w / 2 - .02, .03, ln - .04), (34, 36, 40)); m.box(s, (cx + sx * (w / 2 - .01), FL + .78, zc), (.03, .16, ln - .03), (34, 36, 40)); m.box(s, (cx + .0, FL + .82, zc), (.03, .2, ln - .03), (34, 36, 40))
            st = pw * 1.04; n = int((ln - .08) / st); rows = max(1, int((w / 2 - .1) / (pd * 1.02))); at = (cx + sx * (w / 2 - .05 - pd / 2), FL + .82, zc + sx * (n - 1) * st / 2); run(p, at, 90 * sx, n, st, (cx + sx * (w / 2 + .6), zc), min(rows, 5), pd * 1.02, 'mid', 'fruit', .01, up=ph * .55 if pw < .1 else 0)
            hang(m, 'yel%d' % (i % 8), cx + sx * .1, FL + 1.25, zc, .3, .17, 90, wire=False); m.rod('metal', (cx + sx * .1, FL + .8, zc), (cx + sx * .1, FL + 1.17, zc), .008, GREY, 4)
    island(-11.9, -4.6, 1.7, 3.8, ['olma', 'olma_y', 'mandarin', 'anor', 'banan', 'limon']); island(-11.9, 1.6, 1.7, 3.6, ['mandarin', 'kivi', 'olma', 'pomidor', 'kartoshka', 'piyoz'])
    # телега с дынями и ящик арбузов, как на фото
    cx, cz = -9.75, -1.4
    for p, zc in (('qovun', cz - .75), ('tarvuz', cz + .75)):
        m.box(s, (cx, FL + .22, zc), (.95, .05, 1.35), LWOOD); [m.box(s, (cx + sx * .47, FL + .45, zc + dz), (.03, .5, .06), LWOOD) for sx in (-1, 1) for dz in np.linspace(-.62, .62, 7)]; [m.box(s, (cx + dx, FL + .45, zc + sz * .66), (.06, .5, .03), LWOOD) for sz in (-1, 1) for dx in np.linspace(-.42, .42, 5)]; [m.lathe(s, (cx + a * .38, FL, zc + b * .55), [(.05, 0), (.05, .16), (.001, .16)], DARK, 7) for a in (-1, 1) for b in (-1, 1)]; wall((cx, FL + .4, zc), (.98, .8, 1.36))
        g = G[p]; st = .3; run(p, (cx + .24, FL + .26, zc + .48), 90, 4, .32, (cx + 1.02, zc), 2, .42, 'low', 'fruit', .02, up=.18); hang(m, 'yel6' if p == 'qovun' else 'yel4', cx, FL + 1.3, zc, .4, .22, 90, wire=False); m.rod('metal', (cx, FL + .3, zc), (cx, FL + 1.2, zc), .008, GREY, 4)
    # новвойхона: тандыры, прилавок
    m.box(s, (-12.3, FL + 2.75, -10.55), (5.9, 1.5, .12), (204, 150, 88)); hang(m, 's_non', -12.9, FL + 2.75, -10.45, 2.9, .85, 0, False); m.lathe(s, (0, 0, 0), [(.001, 0), (.001, .001)], RED, 3)
    n_ = shape('non'); nm = Mesh(); nm.add(n_, (0, 0, 0), 0, 3.6)
    for g_ in nm.p.values():
        for i in range(len(g_[0])): P = g_[0][i]; g_[0][i] = np.column_stack([P[:, 0], -P[:, 2], P[:, 1]]); N = g_[1][i]; g_[1][i] = np.column_stack([N[:, 0], -N[:, 2], N[:, 1]])
    m.add(nm, (-10.4, FL + 2.75, -10.5))
    [m.quad(s, (-15.18 + i * .972, FL + j, -14.7), (-14.208 + i * .972, FL + j, -14.7), (-14.208 + i * .972, FL + j + 1, -14.7), (-15.18 + i * .972, FL + j + 1, -14.7), art='koshin') for i in range(6) for j in range(3)]; m.box(s, (-9.3, FL + 1.8, -12.7), (.12, 3.6, 4.1), (222, 190, 138)); wall((-9.3, FL + 1.8, -12.7), (.12, 3.6, 4.1))
    for x in (-13.9, -11.5): # тандыр: глиняный купол в кирпичной тумбе, внутри жар
        m.box(s, (x, FL + .5, -13.7), (1.9, 1.0, 1.7), (172, 96, 62)); [m.box(s, (x, FL + .12 + i * .16, -12.845), (1.92, .012, .02), (206, 170, 140)) for i in range(6)]; m.ball(s, (x, FL + 1.02, -13.8), .85, (190, 150, 110), 14, 8, .95); m.lathe('glow', (0, 0, 0), [(.001, 0), (.001, .001)], RED, 3)
        R = [(x + .34 * math.sin(a), FL + 1.32 + .3 * math.cos(a), -12.93 - .1 * (math.cos(a) + 1)) for a in np.linspace(0, 2 * math.pi, 13)[:-1]]; m.tri(s, [(x, FL + 1.32, -12.99)] + R, [(0, 0, 1)] * 13, [m.white()] * 13, (40, 20, 14), [[0, (k + 1) % 12 + 1, k + 1] for k in range(12)]); m.tri('glow', [(x, FL + 1.24, -12.95)] + [(p[0] * .6 + x * .4, (p[1] - FL - 1.32) * .55 + FL + 1.24, p[2] + .045) for p in R], [(0, 0, 1)] * 13, [m.white()] * 13, (255, 120, 40), [[0, (k + 1) % 12 + 1, k + 1] for k in range(12)]); wall((x, FL + 1, -13.7), (1.9, 2, 1.8))
    m.box(s, (-11.7, FL + .45, -10.6), (4.6, .9, .7), WOOD); m.box(s, (-11.7, FL + .92, -10.5), (4.7, .05, .95), LWOOD); m.box(s, (-11.7, FL + 1.35, -10.85), (4.6, .04, .4), LWOOD); [m.box(s, (x, FL + 1.12, -10.85), (.04, .45, .4), WOOD) for x in (-13.98, -11.7, -9.42)]; wall((-11.7, FL + .75, -10.6), (4.7, 1.5, .95))
    for i, p in enumerate(('non', 'non', 'patir', 'somsa')): g = G[p]; w = 4.5 / 4; st = g[4][0] * 1.06; n = int((w - .06) / st); at = (-13.95 + w * (i + .5) - (n - 1) * st / 2, FL + .95, -10.2); run(p, at, 0, n, st, (-13.95 + w * (i + .5), -9.45), 1, 0, 'mid', 'bread', .008, up=g[4][1] * .9); tag(m, -13.95 + w * (i + .5), FL + .91, -10.02, 0, i, .16)
    run('buxanka', (-13.7, FL + 1.38, -10.8), 0, 17, .25, (-11.7, -9.45), 1, 0, 'high', 'bread'); hang(m, 's_yangi', -11.9, FL + 3.25, -7.3, 2.0, .66)
    # мясо
    x0, x1 = -8.3, 1.4; c = (x0 + x1) / 2; L = x1 - x0; m.box(s, (c, FL + 1.5, -14.68), (L + .4, 3.0, .04), (58, 62, 68)); [m.box(s, (x0 + i * .62, FL + 1.5, -14.655), (.012, 3.0, .01), (86, 88, 92)) for i in range(17)]; [m.box(s, (c, FL + .4 + i * .5, -14.655), (L + .3, .012, .01), (86, 88, 92)) for i in range(6)]
    m.box(s, (c, FL + .4, -11.6), (L, .8, 1.1), (214, 216, 218)); m.box('metal', (c, FL + .5, -11.04), (L, .05, .04), GREY); m.box(s, (c, FL + .82, -11.45), (L - .06, .03, .85), (238, 238, 240), pitch=0); m.quad('glass', (x0, FL + .84, -10.98), (x1, FL + .84, -10.98), (x1, FL + 1.32, -11.2), (x0, FL + 1.32, -11.2), (190, 220, 224)); m.box(s, (c, FL + 1.33, -11.5), (L, .035, .62), (206, 224, 226)); [m.box('metal', (x, FL + 1.08, -11.35), (.04, .5, .04), GREY) for x in np.linspace(x0, x1, 6)]; m.box('glow', (c, FL + 1.3, -11.3), (L - .2, .02, .05), (255, 226, 222)); wall((c, FL + .7, -11.6), (L, 1.4, 1.2))
    for i, p in enumerate(('gosht', 'qiyma', 'gosht', 'tovuq', 'kolbasa', 'tovuq', 'qiyma', 'kolbasa')): g = G[p]; w = L / 8; st = g[4][0] * 1.1; n = int((w - .04) / st); run(p, (x0 + w * (i + .5) - (n - 1) * st / 2, FL + .84, -11.2), 0, n, st, (x0 + w * (i + .5), -10.4), 3, g[4][2] * 1.12, 'mid', 'meat'); tag(m, x0 + w * (i + .5), FL + .86, -10.965, 0, i + 3, .2)
    run('ketchup', (x0 + .5, FL + 1.35, -11.45), 0, 14, .1, (x0 + 1.2, -10.4), 1, 0, 'high', 'meat'); run('ketchup', (x1 - 2.2, FL + 1.35, -11.45), 0, 14, .1, (x1 - 1.4, -10.4), 1, 0, 'high', 'meat')
    m.box(s, (-1.0, FL + 1.44, -11.55), (.34, .16, .34), (60, 62, 66)); m.box('metal', (-1.0, FL + 1.53, -11.55), (.32, .02, .32), (220, 222, 224)); m.box(s, (-3.5, FL + .45, -14.2), (3.0, .9, .7), (200, 202, 204)); m.box(s, (-3.9, FL + .94, -14.2), (.9, .07, .5), LWOOD); wall((-3.5, FL + .5, -14.2), (3, 1, .7)); hang(m, 's_meat', c, FL + 2.75, -10.9, 3.0, .85); m.box(s, (1.75, FL + 1.8, -13.0), (.12, 3.6, 3.6), (222, 190, 138)); wall((1.75, FL + 1.8, -13.0), (.12, 3.6, 3.6))
    # молочная стена
    def multideck(c, yaw, L, secs, zone, tint):
        R = rot(yaw); T = lambda x, y, z: np.array([c[0], FL, c[1]]) + R @ np.array([x, y, z], float); m.box(s, T(0, .13, -.4), (L, .26, .85), DARK, yaw); m.box(s, T(0, 1.05, -.8), (L, 2.1, .08), (232, 236, 240), yaw); m.box(s, T(0, 2.1, -.45), (L, .24, .8), tint, yaw); m.box('glow', T(0, 1.965, -.16), (L - .2, .03, .06), (246, 250, 255), yaw); [m.box(s, T(x, 1.05, -.42), (.05, 2.1, .84), (208, 212, 216), yaw) for x in (-L / 2, L / 2)]; q = T(0, 1.05, -.4); wall(q, (L, 2.2, .9), yaw); w = L / len(secs)
        for i, g in enumerate(secs): q = T(-L / 2 + w * (i + .5), 0, 0); bay(m, (q[0], q[2]), yaw, w - .02, [(.30, .36), (.68, .32), (1.02, .30), (1.36, .30), (1.68, .24)], .72, g, zone, .68, (214, 218, 224), (226, 230, 236))
    D1 = [['suv5'], ['sut', 'sut'], ['qatiq', 'sut'], ['yogurt', 'yogurt'], ['qaymoq', 'yogurt']]; D2 = [['sut', 'qatiq'], ['qatiq', 'qatiq'], ['pishloq'], ['saryog', 'pishloq'], ['yogurt', 'qaymoq']]; D3 = [['kola', 'limonad'], ['sharbat', 'sharbat2'], ['suv', 'suv'], ['suv', 'yogurt'], ['qaymoq', 'yogurt']]; D4 = [['tuxum'], ['tuxum'], ['kolbasa'], ['pishloq', 'saryog'], ['saryog', 'saryog']]
    multideck((8.5, -13.95), 0, 13.0, [D1, D2, D1, D4, D2, D1, D3], 'dairy', (46, 110, 190)); hang(m, 's_dairy', 8.6, FL + 2.9, -13.2, 3.2, .87)
    # восточная стена: напитки и для дома
    H1 = [['poroshok'], ['poroshok'], ['idish', 'shampun'], ['shampun', 'idish'], ['sovun', 'sovun']]; H2 = [['qogoz'], ['qogoz'], ['qogoz'], ['shampun', 'sovun'], ['idish', 'idish']]; B1 = [['suv5'], ['kola', 'limonad'], ['suv', 'suv'], ['sharbat', 'sharbat2'], ['sharbat2', 'sharbat']]
    lv = [(.14, .40), (.56, .34), (.92, .32), (1.26, .32), (1.60, .32)]
    for i, g in enumerate((B1, B1, B1, B1, H1, H2, H1, H2, H1)): z = -11.6 + 1.95 * i + .98; bay(m, (14.65, z), -90, 1.92, lv, .5, g, 'drinks' if i < 4 else 'home', .62)
    m.box(s, (14.92, FL + 1.0, -2.82), (.42, .1, 17.6), DARK); m.box(s, (15.13, FL + 1.0, -2.82), (.05, 2.0, 17.6), (200, 202, 206)); wall((14.9, FL + 1, -2.82), (.55, 2, 17.7)); hang(m, 's_a4', 13.6, FL + 2.75, -8, 2.4, .67, 90); hang(m, 's_a5', 13.6, FL + 2.75, 1.5, 2.4, .67, 90)
    # стеллажи
    K = {'grain': [['guruch', 'shakar'], ['un', 'un'], ['makaron', 'guruch'], ['grechka', 'mosh'], ['yog', 'yog']], 'grain2': [['shakar', 'un'], ['shakar', 'guruch'], ['mosh', 'grechka'], ['makaron', 'makaron'], ['grechka', 'yog']],
         'tea': [['kofe', 'kofe'], ['choy_k', 'choy_q'], ['choy_q', 'choy_k'], ['choy_k', 'kofe'], ['choy_q', 'choy_k']], 'tea2': [['shakar'], ['choy_k', 'choy_k'], ['kofe', 'choy_q'], ['choy_q', 'choy_q'], ['kofe', 'kofe']],
         'sweet': [['konfet', 'konfet'], ['pechenye', 'pechenye'], ['shokolad', 'shokolad2'], ['shokolad2', 'shokolad'], ['pechenye', 'shokolad']], 'sweet2': [['konfet'], ['konfet', 'pechenye'], ['shokolad', 'shokolad'], ['shokolad2', 'shokolad2'], ['pechenye']],
         'can': [['tuzlama', 'tuzlama'], ['tomat', 'noxat'], ['noxat', 'tomat'], ['baliq', 'tomat'], ['ketchup', 'ketchup']], 'can2': [['yog', 'yog'], ['ketchup', 'tuzlama'], ['tomat', 'tomat'], ['noxat', 'baliq'], ['baliq', 'baliq']],
         'snack': [['chips', 'chips2'], ['chips2', 'chips'], ['pista', 'pista'], ['chips', 'pista'], ['chips2', 'chips2']], 'snack2': [['chips', 'chips'], ['pista', 'chips'], ['chips2', 'pista'], ['pista', 'pista'], ['chips', 'chips2']],
         'drink': [['suv5'], ['kola', 'limonad'], ['limonad', 'kola'], ['sharbat', 'sharbat'], ['sharbat2', 'suv']], 'home': [['poroshok'], ['qogoz'], ['idish', 'shampun'], ['shampun', 'shampun'], ['sovun', 'sovun']]}
    pat = lambda a, b: [K[a if i % 2 == 0 else b] for i in range(6)]
    xs = [-7.4, -4.6, -1.8, 1.0, 3.8, 6.6]; sides = [(('grain', 'grain2', 'Don'), ('tea', 'tea2', 'Choy')), (('tea2', 'tea', 'Choy'), ('sweet', 'sweet2', 'Shirinlik')), (('sweet2', 'sweet', 'Shirinlik'), ('can', 'can2', 'Konserva')), (('can2', 'can', 'Konserva'), ('snack', 'snack2', 'Snek')), (('snack2', 'snack', 'Snek'), ('drink', 'drink', 'Suv')), (('drink', 'drink', 'Suv'), ('home', 'home', 'Uy'))]
    heads = [(['choy_k', 'choy_q', 'kofe', 'choy_k'], ['guruch', 'guruch', 'makaron', 'un']), (['shokolad', 'shokolad2', 'pechenye', 'shokolad'], ['konfet', 'konfet', 'konfet', 'pechenye']), (['tomat', 'noxat', 'tuzlama', 'ketchup'], ['chips', 'chips2', 'chips', 'pista']), (['chips2', 'chips', 'chips2', 'pista'], ['kola', 'limonad', 'kola', 'suv']), (['kola', 'limonad', 'sharbat', 'suv'], ['sharbat', 'sharbat2', 'sharbat', 'suv']), (['poroshok', 'qogoz', 'idish', 'shampun'], ['suv5', 'suv', 'suv', 'limonad'])]
    for x, (l, r), hd in zip(xs, sides, heads): gondola(m, x, -7.6, 3.8, pat(*l[:2]), pat(*r[:2]), l[2], r[2], hd)
    for i, a in enumerate(('s_a0', 's_a1', 's_a2', 's_a3', 's_a6', 's_a4')): hang(m, a, xs[i] + 1.4, FL + 2.75, 2.6 if i % 2 else -5.4, 1.9, .53)
    for i in range(4): hang(m, f'poster{i}', xs[i] + 1.4, FL + 2.7, -1.5, .75, 1.0)
    # морозильные лари: два ряда спина к спине
    cx, z0, z1 = 10.75, -7.4, 3.6; L = z1 - z0; cz = (z0 + z1) / 2; m.box(s, (cx, FL + .3, cz), (2.0, .58, L), (222, 226, 230)); [m.box(s, (cx + q * .985, FL + .71, cz), (.03, .26, L), (222, 226, 230)) for q in (-1, 1)]; [m.box(s, (cx, FL + .72, q), (2.0, .28, .04), (222, 226, 230)) for q in (z0 + .02, z1 - .02)]; m.box(s, (cx, FL + .1, cz), (2.04, .2, L + .04), DARK); m.box(s, (cx, FL + .95, cz), (.14, .3, L), (206, 212, 218)); m.box('store', (cx, FL + 1.12, cz), (.3, .03, L), RED); wall((cx, FL + .55, cz), (2.0, 1.1, L + .1))
    for sx in (-1, 1):
        m.box(s, (cx + sx * .52, FL + .595, cz), (.90, .01, L - .1), (240, 246, 250)); m.quad('glass', *([(cx + sx * .98, FL + .87, cz + sx * L / 2), (cx + sx * .98, FL + .87, cz - sx * L / 2), (cx + sx * .07, FL + 1.0, cz - sx * L / 2), (cx + sx * .07, FL + 1.0, cz + sx * L / 2)]), (200, 226, 240)); m.box('metal', (cx + sx * .99, FL + .86, cz), (.05, .05, L), (180, 184, 188))
        for i in range(6): zc = z0 + L / 6 * (i + .5); m.box('metal', (cx + sx * .52, FL + .945, zc + L / 12), (.9, .03, .04), (180, 184, 188)); m.box(s, (cx + sx * .8, FL + .92, zc), (.05, .035, .3), DARK); p = ['chuchvara', 'muzqaymoq', 'sabzavot'][i % 3]; g = G[p]; st = g[4][0] * 1.08; n = int((L / 6 - .12) / st); cup = g[3] == 'cup'; bk = (g[4][2] if cup else g[4][1]) * 1.06; rows = int(.80 / bk); run(p, (cx + sx * (.98 - .08 - (g[4][2] / 2 if cup else 0)), FL + .62 + (0 if cup else g[4][2] / 2), zc + sx * (n - 1) * st / 2), 90 * sx, n, st, (cx + sx * 1.62, zc), min(rows, 8), bk, 'mid', 'frozen', hi=2, up=g[4][1] if cup else g[4][2] * .8, lay=0 if cup else 1); tag(m, cx + sx * 1.018, FL + .86, zc, 90 * sx, i, .16)
    hang(m, 's_frozen', cx, FL + 2.8, -2, 2.6, .78, 0); hang(m, 's_veg', -13.0, FL + 3.0, -1.2, 2.9, .79)
    return m

# ---------- кассы ----------
LANES = [-6.6, -3.9, -1.2, 1.5, 4.2]
def lane(i):
    """начало: пол, середина ленты x = 0, покупатель идёт вдоль x = -0.78 к +z, кассир у x = +0.62"""
    m = Mesh(); s = 'store'; m.box(s, (0, .40, -1.0), (.62, .8, 2.6), (104, 108, 116)); m.box(s, (-.315, .45, -1.0), (.02, .3, 2.6), RED); m.box('metal', (0, .83, -1.0), (.66, .06, 2.62), (190, 194, 198)); m.box(s, (0, .40, 1.45), (.62, .8, 1.5), (104, 108, 116)); m.box(s, (0, .78, 1.45), (.56, .04, 1.44), (200, 204, 208)); [m.box(s, (x, .85, 1.45), (.03, .16, 1.5), RED) for x in (-.3, .3)]; m.box(s, (0, .85, 2.19), (.62, .16, .03), RED); m.box(s, (-.315, .45, 1.45), (.02, .3, 1.5), RED)
    m.box(s, (0, .40, .5), (.62, .8, .42), (104, 108, 116)); m.box('metal', (0, .845, .5), (.6, .05, .42), (206, 210, 214)); m.box('glass', (0, .873, .5), (.3, .012, .26), (120, 30, 40)); m.box('glow', (0, .868, .5), (.2, .006, .015), (255, 40, 40))
    m.box(s, (.08, .855, -1.0), (.44, .012, 2.5), (30, 30, 33)) if 0 else None
    m.box(s, (.62, .37, .55), (.62, .74, .9), (76, 78, 84)) if 0 else None
    m.box('metal', (.36, 1.1, .86), (.04, .6, .04), DARK); m.box(s, (.42, 1.36, .84), (.05, .27, .36), (30, 32, 36)); q = [(.447, 1.24, 1.0), (.447, 1.24, .68), (.447, 1.48, .68), (.447, 1.48, 1.0)]; m.quad('glow', *q, art='screen'); q = [(.393, 1.26, .70), (.393, 1.26, .98), (.393, 1.46, .98), (.393, 1.46, .70)]; m.quad('glow', *q, art='screen')
    m.box('metal', (-.22, .98, .92), (.03, .24, .03), DARK); m.box(s, (-.24, 1.12, .92), (.06, .15, .09), (34, 36, 40), pitch=0); m.box('glow', (-.273, 1.15, .92), (.004, .05, .06), (120, 200, 255)); m.box(s, (.24, .93, .95), (.14, .12, .14), (226, 228, 230)); m.box(s, (.24, 1.0, .95), (.08, .06, .01), W)
    m.box('metal', (.0, 1.55, -2.2), (.05, 1.5, .05), DARK); q = [(-.3, 2.05, -2.17), (.3, 2.05, -2.17), (.3, 2.49, -2.17), (-.3, 2.49, -2.17)]; m.quad('glow', *q, art=f's_k{i + 1}'); q = [(.3, 2.05, -2.23), (-.3, 2.05, -2.23), (-.3, 2.49, -2.23), (.3, 2.49, -2.23)]; m.quad('glow', *q, art=f's_k{i + 1}'); m.box(s, (0, 2.27, -2.2), (.64, .48, .05), RED)
    m.box(s, (.80, .36, -.95), (.36, 1.3 * .55, .9), (60, 62, 68)) if 0 else None
    m.lathe(s, (.72, 0, .5), [(.2, 0), (.2, .03), (.03, .05), (.03, .44), (.19, .46), (.2, .5), (.001, .52)], (40, 42, 48), 10)
    # стойка с мелочью у ленты со стороны покупателя соседней кассы
    m.box(s, (1.28, .62, -1.2), (.34, 1.24, 1.3), (206, 208, 212)); [m.box(s, (1.28, .3 + k * .32, -1.2), (.5, .02, 1.3), (226, 228, 232)) for k in range(4)]; return m
def belt(): m = Mesh(); m.box('store', (0, .866, -.98), (.46, .012, 2.52), (28, 28, 31)); [m.box('store', (0, .873, -2.2 + k * .14), (.46, .002, .012), (52, 52, 56)) for k in range(18)]; return m
def divider(): m = Mesh(); m.box('store', (0, .02, 0), (.4, .04, .035), (250, 208, 50)); return m
def cart():
    """начало: пол, середина; ручка у +z (толкают к -z)"""
    m = Mesh(); c = (196, 200, 206); M = 'metal'; b0, b1 = .42, .98                     # дно и верх корзины
    lo = [(-.19, b0, -.44), (.19, b0, -.44), (.24, b0 + .04, .34), (-.24, b0 + .04, .34)]; hi = [(-.23, b1 - .08, -.52), (.23, b1 - .08, -.52), (.285, b1, .40), (-.285, b1, .40)]
    for r in (lo, hi):
        for a, b in zip(r, r[1:] + r[:1]): m.rod(M, a, b, .009, c, 5)
    L = lambda a, b, t: tuple(np.array(a) * (1 - t) + np.array(b) * t)
    for k in range(4):
        a, b, a1, b1_ = lo[k], lo[(k + 1) % 4], hi[k], hi[(k + 1) % 4]; n = 6 if k % 2 == 0 else 11
        for i in range(n + 1): m.rod(M, L(a, b, i / n), L(a1, b1_, i / n), .0035, c, 3)
        for t in (.25, .5, .75): m.rod(M, L(a, a1, t), L(b, b1_, t), .0035, c, 3)
    for i in range(1, 9): m.rod(M, L(lo[0], lo[1], i / 9), L(lo[3], lo[2], i / 9), .0035, c, 3)
    for i in range(1, 6): m.rod(M, L(lo[0], lo[3], i / 6), L(lo[1], lo[2], i / 6), .0035, c, 3)
    for a, b in zip(hi, hi[1:] + hi[:1]): m.rod('store', tuple(np.array(a) + (0, .004, 0)), tuple(np.array(b) + (0, .004, 0)), .013, RED, 5)
    for x in (-1, 1):
        m.rod(M, (x * .27, .99, .40), (x * .27, 1.03, .50), .012, c, 6); m.rod(M, (x * .25, b0, .30), (x * .26, .13, .44), .014, c, 6); m.rod(M, (x * .26, .13, .44), (x * .2, .13, -.42), .013, c, 6); m.rod(M, (x * .2, .13, -.42), (x * .19, b0, -.30), .013, c, 6)
        for z, w in ((.42, .255), (-.40, .2)): m.lathe('store', (0, 0, 0), [(.001, 0), (.001, .001)], DARK, 3); q = Mesh(); q.lathe('store', (0, 0, 0), [(.001, -.014), (.055, -.014), (.055, .014), (.001, .014)], (34, 34, 38), 10); P = q.p['store'][0][0:]; [q.p['store'][0].__setitem__(i, np.column_stack([p[:, 1], p[:, 0], p[:, 2]]) * (1, 1, -1)) for i, p in enumerate(q.p['store'][0])]; [q.p['store'][1].__setitem__(i, np.column_stack([p[:, 1], p[:, 0], p[:, 2]]) * (1, 1, -1)) for i, p in enumerate(q.p['store'][1])]; m.add(q, (x * w, .056, z)); m.box(M, (x * w, .1, z), (.03, .06, .05), GREY)
    m.rod('store', (-.29, 1.03, .50), (.29, 1.03, .50), .019, RED, 8); q = Mesh(); q.add(m, (0, 0, 0), 0, 1.12); return q
def basket():
    m = Mesh(); a, b, h = .20, .14, .22
    for (x, z, w, d) in ((0, b, 2 * a, .012), (0, -b, 2 * a, .012), (a, 0, .012, 2 * b), (-a, 0, .012, 2 * b)):
        m.box('store', (x, .03, z), (w, .06, d), RED); m.box('store', (x, h - .02, z), (w + .02, .04, d + .012), dim(RED, 1.15)); n = 8 if w > d else 6
        for i in range(n + 1): t = i / n - .5; m.box('store', (x + (t * w if w > d else 0), h / 2, z + (t * d if d > w else 0)), (.012, h, .012), RED)
    m.box('store', (0, .008, 0), (2 * a, .016, 2 * b), DRED); [m.rod('store', p, q, .009, DARK, 6) for p, q in (((-a, h, 0), (-a * .8, h + .17, 0)), ((-a * .8, h + .17, 0), (a * .8, h + .17, 0)), ((a * .8, h + .17, 0), (a, h, 0)))]; return m
def bag():
    m = Mesh(); m.box('store', (0, .17, 0), (.28, .34, .15), (244, 240, 230), shade=dict(l=.86, r=.86)); m.quad('store', (-.09, .08, .077), (.09, .08, .077), (.09, .26, .077), (-.09, .26, .077), art='emblem')
    for z in (-.05, .05): [m.rod('store', p, q, .006, RED, 5) for p, q in (((-.07, .34, z), (-.06, .46, z)), ((-.06, .46, z), (.06, .46, z)), ((.06, .46, z), (.07, .34, z)))]
    return m
def selfpay():
    m = Mesh(); s = 'store'; m.box(s, (0, .42, 0), (.5, .84, .45), (232, 234, 238)); m.box(s, (0, .86, 0), (.54, .04, .5), (60, 64, 70)); m.box(s, (0, 1.24, -.14), (.42, .5, .07), (40, 42, 48)); m.quad('glow', (-.18, 1.03, -.1), (.18, 1.03, -.1), (.18, 1.45, -.1), (-.18, 1.45, -.1), art='screen'); m.box('metal', (.58, .42, 0), (.5, .04, .45), GREY); m.box(s, (.58, .2, 0), (.46, .4, .4), (206, 208, 212)); m.box(s, (.17, .93, .12), (.1, .1, .12), (30, 32, 36)); return m
def gate():
    m = Mesh(); m.rod('metal', (0, .02, 0), (0, 1.0, 0), .035, (206, 210, 214), 10); [m.rod('metal', p, q, .014, (206, 210, 214), 6) for p, q in (((0, .9, 0), (.92, .9, 0)), ((.92, .9, 0), (.92, .35, 0)), ((.92, .35, 0), (0, .35, 0)))]; m.box('store', (.46, .63, 0), (.4, .26, .012), RED); return m
def front(m):
    """зона у касс и входа: ограды, лотки, банкомат, доска"""
    s = 'store'; rail = lambda a, b: [m.rod('metal', (a[0], FL + y, a[1]), (b[0], FL + y, b[1]), .02, (206, 210, 214), 6) for y in (.45, .95)] + [m.rod('metal', (*(np.array(a) * (1 - t) + np.array(b) * t).tolist()[:1], FL, (np.array(a) * (1 - t) + np.array(b) * t).tolist()[1]), ((np.array(a) * (1 - t) + np.array(b) * t).tolist()[0], FL + 1, (np.array(a) * (1 - t) + np.array(b) * t).tolist()[1]), .022, (206, 210, 214), 6) for t in np.linspace(0, 1, max(2, int(np.hypot(a[0] - b[0], a[1] - b[1]) / 1.4) + 1))] + [wall(((a[0] + b[0]) / 2, FL + .5, (a[1] + b[1]) / 2), (max(abs(a[0] - b[0]), .06), 1, max(abs(a[1] - b[1]), .06)))]
    rail((-15.0, 7.4), (-13.4, 7.4)); rail((-11.4, 7.4), (-9.3, 7.4)); rail((-9.2, 6.0), (-9.2, 12.2)); rail((5.6, 9.0), (5.6, 11.8)); rail((11.6, 9.2), (15.1, 9.2)); rail((11.6, 9.2), (11.6, 11.6))
    m.box(s, (6.6, FL + .55, 14.35), (1.0, 1.1, .7), (60, 70, 90)); 
    m.box(s, (13.4, FL + .55, 10.4), (2.6, 1.1, .6), WOOD); m.box(s, (13.4, FL + 1.12, 10.4), (2.7, .05, .75), (236, 236, 238)); wall((13.4, FL + .6, 10.4), (2.7, 1.2, .75))     # стойка «инфо»
    for i in range(4): x = -2.6 + i * .95; m.box(s, (x, FL + 1.0, 14.5), (.9, 2.0, .45), (226, 228, 232)); [m.box(s, (x - .2 + .4 * a, FL + .28 + .46 * b, 14.26), (.38, .43, .02), RED if (a + b + i) % 3 == 0 else (90, 98, 112)) for a in (0, 1) for b in range(4)]
    wall((-1.2, FL + 1, 14.5), (3.8, 2, .5)); m.box(s, (3.0, FL + .85, 14.45), (.8, 1.7, .6), (40, 120, 80)); m.quad('glow', (3.25, FL + 1.05, 14.14), (2.75, FL + 1.05, 14.14), (2.75, FL + 1.4, 14.14), (3.25, FL + 1.4, 14.14), art='screen'); wall((3.0, FL + .85, 14.45), (.8, 1.7, .6))
    wall((6.6, FL + .55, 14.35), (1, 1.1, .7)); hang(m, 's_exit', -9.0, FL + 2.7, 13.4, 1.4, .49, 90); hang(m, 's_in', -12.4, FL + 2.7, 7.4, 1.4, .49); hang(m, 's_self', 9.0, FL + 2.7, 8.8, 1.6, .72)
    for i in range(3): m.quad(s, (9.6 + i * 1.7, FL + 1.0, 14.7), (8.6 + i * 1.7, FL + 1.0, 14.7), (8.6 + i * 1.7, FL + 2.35, 14.7), (9.6 + i * 1.7, FL + 2.35, 14.7), art=f'poster{i + 1}')

if __name__ == '__main__':
    O = sys.argv[1]; os.makedirs(O, exist_ok=True); art(); art_store(); im = A.pack(); im.save(f'{O}/atlas.png', optimize=False); print('атлас', round(A.used, 2))
    f = Image.new('RGB', (256, 256), (250, 249, 246)); d = ImageDraw.Draw(f); r = random.Random(2)
    for i in range(2):
        for j in range(2): v = r.randint(-4, 4); d.rectangle((i * 128 + 1, j * 128 + 1, i * 128 + 126, j * 128 + 126), fill=(246 + v // 2, 245 + v // 2, 241 + v // 2))
    for i in range(1500): x, y = r.randint(0, 255), r.randint(0, 255); p = f.getpixel((x, y)); q = r.randint(-9, 5); f.putpixel((x, y), tuple(max(0, min(255, c + q)) for c in p))
    [d.line(l, fill=(196, 193, 186), width=2) for l in ((0, 0, 255, 0), (0, 0, 0, 255), (128, 0, 128, 255), (0, 128, 255, 128))]; f.save(f'{O}/floor.png')
    out, ent = shell(); ins = inside(); front(ins); wall((-1.9, FL - .3, 2.0), (34.6, .6, 34))
    T = ent.pop('T'); doors = Mesh(); door = Mesh(); door.box('glass', (0, 1.3, 0), (1.44, 2.5, .03), (110, 140, 160)); [door.box('metal', c, z, (206, 210, 214)) for c, z in (((-.72, 1.3, 0), (.06, 2.56, .06)), ((.72, 1.3, 0), (.06, 2.56, .06)), ((0, .05, 0), (1.5, .1, .06)), ((0, 2.56, 0), (1.5, .08, .06)))]; door.box('store', (0, 1.15, .02), (1.3, .1, .012), RED)
    glb(f'{O}/outside.glb', dict(outside=out)); 
    cells = {} # зал кусками 9 x 9 м: видна только нужная часть, и на кусок светят только ближние лампы
    for mat, g_ in ins.p.items():
        P, N_, U, C, I = (np.concatenate(x) for x in g_[:5]); mid = P[I].mean(1); key = np.column_stack([np.clip((mid[:, 0] + 19.5) // 9, 0, 3), np.clip((mid[:, 2] + 15) // 9, 0, 3)]).astype(int)
        for k in np.unique(key, axis=0): t = I[(key == k).all(1)]; u, inv = np.unique(t.reshape(-1), return_inverse=True); cells.setdefault('hall_%d_%d' % tuple(k), Mesh()).tri(mat, P[u], N_[u], U[u], C[u], inv.reshape(-1, 3))
    glb(f'{O}/inside.glb', cells)
    parts = dict(cart=cart(), basket=basket(), bag=bag(), door=door, gate=gate(), belt=belt(), divider=divider(), selfpay=selfpay(), **{f'lane{i + 1}': lane(i) for i in range(5)}); glb(f'{O}/parts.glb', parts)
    gm = {k: shape(k) for k in G}; glb(f'{O}/goods.glb', gm)
    lm = {}
    for k, g in G.items(): # вид издали: коробка с той же наклейкой
        q = Mesh(); w, h, d = g[4]; a_ = 'p_' + k; rnd = g[3] in ('fruit', 'grape', 'melon', 'watermelon', 'banana', 'greens', 'pepper'); q.box('store', (0, h / 2, 0), (w * (.86 if rnd else .96), h * (.9 if rnd else .97), d * .9), dict(tarvuz=(74, 126, 60)).get(k, g[5]), art={'f': a_} if a_ in A.at else None, skip='bd', shade=dict(l=.8, r=.8, t=1.08)); lm[k] = q
    glb(f'{O}/goods_low.glb', lm)
    lanes = [dict(id=i + 1, at=[x, 10.0], belt=[[x, FL + .875, 7.85], [x, FL + .875, 10.15]], scan=[x, FL + .88, 10.5], tray=[[x, FL + .81, 10.95], [x, FL + .81, 12.0]], cashier=dict(at=[round(x + .72, 2), 10.5], look=-90, seat=FL + .52), unload=[round(x - .74, 2), 8.6], pay=[round(x - .74, 2), 10.75], pack=[round(x - .74, 2), 11.6], leave=[round(x - .74, 2), 13.0], queue=[[round(x - .74, 2), z] for z in (7.3, 6.2, 5.2)]) for i, x in enumerate(LANES)]
    for l in LANES:
        for c, z in (((l, FL + .5, 10.0 - 1.0), (.66, 1.0, 2.62)), ((l, FL + .5, 11.2), (.66, 1.0, 2.0)), ((l + 1.28, FL + .62, 8.8), (.5, 1.24, 1.3))): wall(c, z)
    sp = [[7.0, 9.4], [8.7, 9.4], [7.0, 11.3], [8.7, 11.3]]; [wall((x + .25, FL + .6, z), (1.1, 1.2, .5)) for x, z in sp]
    small = [('shokolad', .33), ('pista', .65), ('pechenye', .97)]
    for l in LANES:
        for p, y in small: g = G[p]; st = g[4][0] * 1.1; n = int(1.2 / st); [run(p, (l + 1.28 + sx * .16, FL + y, 8.8 + sx * (n - 1) * st / 2), 90 * sx, n, st, (l + 1.28 + sx * .62, 8.8), 1, 0, tier(FL + y), 'kassa') for sx in ((1,) if l < 4 else (1,))]
    units = sum(r['n'] * r['deep'] * r['hi'] for r in runs); print('товаров', units, 'отрезков', len(runs))
    aisles = [xs + 1.4 for xs in (-7.4, -4.6, -1.8, 1.0, 3.8)]
    N = {}; E = []
    def node(k, x, z): N[k] = [round(x, 2), round(z, 2)]
    def link(*k): E.extend([[a, b] for a, b in zip(k, k[1:])])
    ex, ez = ent['at'][0], ent['at'][1]; o = T(0, 0, 1) - T(0, 0, 0)
    node('street', ex + o[0] * 6.2, ez + o[2] * 6.2); node('porch', ex + o[0] * 1.8, ez + o[2] * 1.8); node('door', ex, ez); node('hall', ex - o[0] * 2.0, ez - o[2] * 2.0); node('carts', -16.3, 10.6); node('gate_a', -12.4, 9.0); node('gate_b', -12.4, 6.0); link('street', 'porch', 'door', 'hall', 'carts', 'gate_a'); link('hall', 'gate_a'); link('gate_a', 'gate_b')
    node('v0', -13.6, 4.9); node('v1', -13.4, .5 - 1.9); node('v2', -13.4, -8.1); node('p0', -10.2, 4.7); node('n0', -10.4, -8.0); link('gate_b', 'v0', 'v1', 'v2', 'n0'); link('gate_b', 'p0')
    node('m0', -8.5, -1.4); node('m1', -8.45, 4.75); node('m2', -8.45, -8.9 + .55); link('p0', 'm1', 'm0', 'm2', 'n0'); node('b0', -11.7, -9.35); link('n0', 'b0', 'v2')
    prevn = 'nn'; node('nn', -8.0, -9.7); link('n0', 'nn'); link('b0', 'nn'); prevs = 'm1'; allx = aisles + [8.4, 13.0]
    for i, x in enumerate(allx):
        zN = -9.7; node(f'a{i}n', x if i != 5 else 8.0, zN); node(f'a{i}s', x if i != 5 else 7.9, 4.75); node(f'a{i}', x if i != 5 else 8.35, -1.9); link(prevn, f'a{i}n'); link(prevs, f'a{i}s'); link(f'a{i}n', f'a{i}', f'a{i}s'); prevn, prevs = f'a{i}n', f'a{i}s'
    node('d0', 8.6, -12.4); node('d1', 13.0, -12.4); node('d2', 3.6, -12.4); link('a5n', 'd0'); link('a6n', 'd1', 'd0', 'd2'); link('a4n', 'd2')
    for l in lanes: k = l['id']; [node(f'k{k}{n}', *l[n]) for n in ('unload', 'pay', 'pack', 'leave')]; node(f'k{k}q', l['queue'][1][0], 5.9); link(f'k{k}q', f'k{k}unload', f'k{k}pay', f'k{k}pack', f'k{k}leave')
    link('m1', 'k1q', 'a0s'); link('a0s', 'k2q', 'a1s'); link('a1s', 'k3q', 'a2s'); link('a2s', 'k4q', 'a3s'); link('a3s', 'k5q', 'a4s'); link('k5leave', 'k4leave', 'k3leave', 'k2leave', 'k1leave'); node('x0', -11.0, 13.6); link('k1leave', 'x0', 'hall')
    node('sp_in', 9.9, 7.6); node('sp_out', 9.9, 13.0); link('a5s', 'sp_in', 'sp_out', 'k5leave'); link('a6s', 'sp_in')
    ang = lambda v: [round(float(x), 3) for x in v]
    shop = dict(place=dict(id='korzinka', x=-68.1, y=0.0, z=-458.1, yaw=-24.5, name=NAME, note='метры игры; yaw в градусах; точки ниже в осях магазина: мир = поворот(yaw) * точка + место'), floor=FL, ceiling=round(FL + 4.6, 2), entrance=dict(at=ent['at'], yaw=ent['yaw'], doors=[dict(at=ang(T(-.74, FL, -.1)), slide=ang(np.array(T(-2.15, 0, 0)) - T(-.74, 0, 0))), dict(at=ang(T(.74, FL, -.1)), slide=ang(np.array(T(2.15, 0, 0)) - T(.74, 0, 0)))]),
        gate=[dict(at=[-13.35, FL, 7.4], yaw=0, open=75), dict(at=[-11.45, FL, 7.4], yaw=180, open=-75)], carts=[dict(at=[-18.2 + .75 * r, FL, round(4.3 + .34 * i, 2)], yaw=180) for r in range(2) for i in range(12)], cart_take=[-16.6, 9.2], baskets=dict(at=[-14.2, FL, 9.0], stack=8, take=[-14.2, 9.8]), cart_return=[-16.4, 13.0],
        lanes=lanes, selfpay=[dict(at=[x, FL, z], stand=[x, round(z + .72, 2)]) for x, z in sp], nodes=N, links=E,
        staff=[dict(role='cashier', lane=1), dict(role='cashier', lane=2), dict(role='cashier', lane=4), dict(role='baker', at=[-11.8, -11.85], look=0, turn=[-12.7, -12.4]), dict(role='butcher', at=[-3.4, -12.75], look=0), dict(role='stocker', route=['a1n', 'a1s', 'a3s', 'a3n']), dict(role='guard', at=[-14.4, 12.6], look=-45), dict(role='info', at=[13.4, 11.2], look=180)],
        lights=[[x, FL + 3.4, z] for x, z in ((-12, -5), (-12, 3), (-13, 11), (-6, -9), (-3, 0), (3, 0), (8.5, -9), (11.5, -1), (-2.5, 9.5), (8.5, 10.5))], goods={k: dict(uz=g[0], ru=g[1], price=g[2], size=list(g[4]), part=g[10] or {'non': 'bread'}.get(k, ''), heal=g[11], dept=g[10]) for k, g in G.items()}, runs=runs, solid=solid)
    for g in shop['goods'].values(): g.pop('part')
    for d_ in shop['goods'].values(): d_['weight'] = d_['dept'] in ('fruit', 'veg', 'meat')
    # проверка: путь людей и места у полок свободны
    from shapely.geometry import LineString, Point
    def foot(b): c, sn = math.cos(math.radians(b[6])), math.sin(math.radians(b[6])); return Polygon([(b[0] + x * c + z * sn, b[2] - x * sn + z * c) for x, z in ((-b[3] / 2, -b[5] / 2), (b[3] / 2, -b[5] / 2), (b[3] / 2, b[5] / 2), (-b[3] / 2, b[5] / 2))])
    S_ = [(foot(b), b) for b in solid if b[1] + b[4] / 2 > FL + .15 and b[1] - b[4] / 2 < FL + 1.7]; bad = []
    for a_, b_ in E:
        g1 = LineString([N[a_], N[b_]]); d_ = min((g1.distance(q), b[:3]) for q, b in S_)
        if d_[0] < .33: bad.append((a_, b_, round(d_[0], 2), d_[1]))
    for r_ in runs:
        d_ = min((Point(r_['stand']).distance(q), b[:3]) for q, b in S_)
        near = min((LineString([r_['stand'], N[k]]).length, k) for k in N if all(LineString([r_['stand'], N[k]]).distance(q) > .1 for q, _ in S_)) if d_[0] > .1 else (99, '')
        r_['node'] = near[1]
        if d_[0] < .28 or near[0] > 8: bad.append(('полка', r_['p'], r_['stand'], round(d_[0], 2), near))
    for l in lanes:
        for k in ('unload', 'pay', 'pack', 'leave'): d_ = min(Point(l[k]).distance(q) for q, _ in S_); d_ < .3 and bad.append((l['id'], k, round(d_, 2)))
    print('тесно:', bad)
    json.dump(shop, open(f'{O}/shop.json', 'w'), ensure_ascii=False, separators=(',', ':'), default=float)
    sys.stdout.flush(); print({k: v.tris() for k, v in dict(outside=out, inside=ins, **parts).items()}, 'товары, треугольников всего', sum(r['n'] * r['deep'] * gm[r['p']].tris() for r in runs)); print({f_: os.path.getsize(f'{O}/{f_}') // 1024 for f_ in sorted(os.listdir(O))})

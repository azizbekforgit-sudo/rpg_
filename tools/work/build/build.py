#!/usr/bin/env python3
"""Модели стройки: python tools/work/build/build.py. Пишет assets/work/build: outside, inside, parts, far (.glb), atlas.png, brick.png, place.json.
Оси площадки: метры, участок 44x44, ворота слева (-x), дом сзади (-z), двор спереди (+z). Земля GR, пол первого этажа FL.
parts.glb: куски дома, из них ступени складывает place.json/stages. Стены стоят в place.json/solids по имени куска."""
import json, math, pathlib, sys
sys.dont_write_bytecode = True
ROOT = pathlib.Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / 'tools/korzinka/build'))
from kit import Mesh, A, glb, rot
import numpy as np
from PIL import Image, ImageDraw, ImageFont

OUT = ROOT / 'assets/work/build'
FONT = 'C:/Windows/Fonts/arialbd.ttf'
GR, FL, FH, SL = .10, .45, 3.0, .2                    # земля, пол первого этажа, высота этажа, толщина плиты
HX, HZ = 4.0, -12.0                                   # середина дома на участке
W2, D2 = 15.0, 7.0                                    # половины дома
DOOR = 7.5                                            # подъезды: x = ±DOOR
S = 'store'
CONC, DCONC, STEEL, RUST = (178, 176, 170), (140, 138, 134), (120, 126, 134), (150, 84, 52)
SANDC, EARTH, WOOD, YEL, ORANGE = (214, 184, 128), (122, 92, 64), (190, 146, 92), (240, 186, 40), (232, 112, 36)
BRICK, WHITE, DARK, BLUE = (176, 88, 62), (240, 240, 236), (58, 60, 66), (52, 104, 168)
solids, parts, far = {}, {}, {}


def f(n, s): return ImageFont.truetype(FONT, s)
def solid(part, c, size, yaw=0, pitch=0):
    solids.setdefault(part, []).append([round(float(v), 3) for v in (*c, *size)] + [yaw] + ([pitch] if pitch else []))
def box(m, part, c, size, color, yaw=0, mat=S, hit=True, pitch=0, **k):
    m.box(mat, c, size, color, yaw, pitch=pitch, **k)
    if hit: solid(part, c, size, yaw, pitch)
def H(x, y, z): return (HX + x, y, HZ + z)            # оси дома -> оси участка
def wall(m, c, size, color=(255, 255, 255), skip=''):
    """коробка стены: материал paint, кирпич по метрам"""
    x, y, z = c; a, b, d = (v / 2 for v in size); k = 1.0
    P = {'f': [(-a, -b, d), (a, -b, d), (a, b, d), (-a, b, d)], 'b': [(a, -b, -d), (-a, -b, -d), (-a, b, -d), (a, b, -d)],
         'r': [(a, -b, d), (a, -b, -d), (a, b, -d), (a, b, d)], 'l': [(-a, -b, -d), (-a, -b, d), (-a, b, d), (-a, b, -d)],
         't': [(-a, b, d), (a, b, d), (a, b, -d), (-a, b, -d)], 'd': [(-a, -b, -d), (a, -b, -d), (a, -b, d), (-a, -b, d)]}
    for n, q in P.items():
        if n in skip: continue
        q = [(x + p[0], y + p[1], z + p[2]) for p in q]
        uv = [((p[2] if n in 'lr' else p[0]) * k, -(p[2] if n in 'td' else p[1]) * k) for p in q]
        m.quad('paint', *q, color, uv=uv)


# ---------- картинки ----------
def pictures():
    im = Image.new('RGB', (640, 480), (236, 238, 240)); d = ImageDraw.Draw(im)
    d.rectangle((0, 0, 640, 110), fill=(240, 176, 30)); d.text((320, 56), 'QURILISH', font=f(0, 82), fill=(30, 30, 34), anchor='mm')
    d.rectangle((0, 110, 640, 380), fill=(150, 200, 236)); d.rectangle((0, 340, 640, 380), fill=(110, 160, 84))
    d.polygon([(70, 175), (120, 135), (520, 135), (570, 175)], fill=(140, 60, 48)); d.rectangle((80, 175, 560, 345), fill=(240, 214, 160))
    for r in range(5):
        for c in range(10): x, y = 94 + c * 46, 182 + r * 32; d.rectangle((x, y, x + 24, y + 20), fill=(60, 90, 130), outline=(255, 255, 255), width=2)
    for x in (184, 420): d.rectangle((x, 312, x + 26, 345), fill=(90, 60, 40))
    d.text((320, 408), "5 qavatli uy · 40 xonadon", font=f(0, 34), fill=(30, 40, 60), anchor='mm'); d.text((320, 450), "Bosh kiyimsiz kirish taqiqlanadi", font=f(0, 28), fill=(190, 30, 30), anchor='mm')
    A.add('banner', im)
    im = Image.new('RGB', (320, 64), (250, 250, 250)); d = ImageDraw.Draw(im); d.rectangle((0, 0, 319, 63), outline=(200, 60, 40), width=5); d.text((160, 32), 'PRORAB', font=f(0, 42), fill=(200, 60, 40), anchor='mm'); A.add('prorab', im)
    im = Image.new('RGB', (256, 180), (224, 232, 240)); d = ImageDraw.Draw(im)
    for i in range(0, 256, 16): d.line((i, 0, i, 180), fill=(190, 206, 224))
    for i in range(0, 180, 16): d.line((0, i, 256, i), fill=(190, 206, 224))
    d.rectangle((40, 40, 216, 130), outline=(30, 70, 140), width=4); [d.line((40 + i * 35, 40, 40 + i * 35, 130), fill=(30, 70, 140), width=2) for i in range(6)]; d.text((128, 156), '5 QAVAT', font=f(0, 22), fill=(30, 70, 140), anchor='mm'); A.add('plan', im)
    im = Image.new('RGB', (128, 128), (250, 206, 40)); d = ImageDraw.Draw(im); d.polygon([(64, 14), (118, 112), (10, 112)], fill=(30, 30, 30)); d.polygon([(64, 34), (102, 104), (26, 104)], fill=(250, 206, 40)); d.text((64, 82), '!', font=f(0, 58), fill=(30, 30, 30), anchor='mm'); A.add('warn', im)
    im = Image.new('RGB', (128, 128), (40, 90, 160)); ImageDraw.Draw(im).text((64, 64), '12', font=f(0, 84), fill=(255, 255, 255), anchor='mm'); A.add('number', im)
    im = Image.new('RGB', (320, 128), (30, 120, 70)); d = ImageDraw.Draw(im); d.text((160, 44), 'XUSH KELIBSIZ', font=f(0, 38), fill=(255, 255, 255), anchor='mm'); d.text((160, 94), 'yangi uyga!', font=f(0, 34), fill=(250, 220, 90), anchor='mm'); A.add('welcome', im)
    A.pack().save(OUT / 'atlas.png')
    # кирпич: 1 м на картинку, повторяется
    n = 256; im = Image.new('RGB', (n, n), (206, 198, 186)); d = ImageDraw.Draw(im); rng = np.random.default_rng(5); h = n // 8
    for r in range(8):
        for c in range(-1, 5):
            x = c * n // 4 + (n // 8 if r % 2 else 0); q = int(rng.integers(-16, 16)) if 0 <= c < 3 else 0
            d.rectangle((x + 2, r * h + 2, x + n // 4 - 3, r * h + h - 3), fill=(236 + q // 2, 214 + q, 206 + q))
    im.save(OUT / 'brick.png')


# ---------- дом ----------
def slab(m, part, y, color=CONC, hole=True):
    """плита с дырами лестниц, верх на y"""
    b = [(-W2, W2, -D2, 1.2), (-W2, W2, 5.4, D2), (-W2, -9, 1.2, 5.4), (-6, 6, 1.2, 5.4), (9, W2, 1.2, 5.4)] if hole else [(-W2, W2, -D2, D2)]
    for x0, x1, z0, z1 in b: box(m, part, H((x0 + x1) / 2, y - SL / 2, (z0 + z1) / 2), (x1 - x0, SL, z1 - z0), color)

def flight(m, part, x, y, up):
    """марш 3 м вглубь, подъём 1,5 м. up = -1: поднимается к -z"""
    n = 10
    for i in range(n):
        k = (i + .5) / n; z = 5.4 - 3 * k if up < 0 else 2.4 + 3 * k
        m.box(S, H(x, y + 1.5 * (i + 1) / n - .13, z), (1.3, .26, .32), CONC, skip='d')
    a = math.degrees(math.atan2(1.5, 3)); L = math.hypot(1.5, 3); c = (y + .75 - .1 / math.cos(math.radians(a)))
    solid(part, H(x, c, 3.9), (1.3, .2, L), 0, round(a if up < 0 else -a, 3))

def frame(n):
    p = f'frame{n}'; m = parts[p] = Mesh(); y0 = FL + FH * (n - 1); y1 = y0 + FH
    for x in (-14.75, -9.2, -3, 3, 9.2, 14.75):
        for z in (-6.75, -1.5, 6.75): box(m, p, H(x, (y0 + y1 - SL) / 2, z), (.4, FH - SL, .4), DCONC, skip='td')
    slab(m, p, y1, CONC, n < 5)
    for z in (-6.75, 6.75): m.box(S, H(0, y1 - SL - .15, z), (29.2, .3, .3), DCONC, skip='t')
    if n < 5:
        for e in (-DOOR, DOOR):
            flight(m, p, e - .72, y0, -1); flight(m, p, e + .72, y0 + 1.5, 1)
            box(m, p, H(e, y0 + 1.5 - .1, 1.8), (3, .2, 1.2), CONC)

def edge(n):
    """перила на верхней плите, пока нет стен"""
    p = f'edge{n}'; m = parts[p] = Mesh(); y = FL + FH * n
    for z, L, yaw, x in ((6.9, 29.8, 0, 0), (-6.9, 29.8, 0, 0), (0, 13.8, 90, 14.9), (0, 13.8, 90, -14.9)):
        for h in (.55, 1.05): m.box(S, H(x, y + h, z), (L, .07, .05), YEL if h > 1 else WOOD, yaw)
        k = int(L // 3)
        for i in range(k + 1): t = -L / 2 + L * i / k; m.box(S, H(x if yaw else t, y + .55, t if yaw else z), (.07, 1.1, .07), WOOD)
        solid(p, H(x, y + .6, z), (L, 1.2, .1), yaw)
    for e in (-DOOR, DOOR):                              # вокруг дыры лестницы
        for x, z, L, yaw in ((e, 1.15, 3, 0), (e - 1.55, 3.3, 4.2, 90), (e + 1.55, 3.3, 4.2, 90)):
            if n < 5: m.box(S, H(x, y + 1.0, z), (L, .07, .05), YEL, yaw); solid(p, H(x, y + .6, z), (L, 1.2, .08), yaw)

def scaffold(n):
    m = parts[f'scaf{n}'] = Mesh(); y0 = GR + (0 if n == 1 else FL - GR + FH * (n - 1)); y1 = FL + FH * n
    xs = np.linspace(-14.6, 14.6, 11)
    for x in xs:
        for z in (7.35, 8.35): m.box('metal', H(x, (y0 + y1) / 2, z), (.06, y1 - y0, .06), (70, 130, 190), skip='td')
        m.box('metal', H(x, y1 - .45, 7.85), (.05, .05, 1.0), (70, 130, 190))
    m.box(S, H(0, y1 - .4, 7.85), (29.4, .05, .95), WOOD)
    m.box('metal', H(0, y1 + .5, 8.35), (29.4, .05, .05), YEL); m.box('metal', H(0, y1 + .05, 8.35), (29.4, .05, .05), YEL)
    for i in range(0, 10, 3):
        a, b = xs[i], xs[i + 1]; m.rod('metal', H(a, y0, 8.38), H(b, y1, 8.38), .025, (70, 130, 190), 4)

def facade():
    """стены с окнами: paint красится игрой. Рамы и стёкла отдельно"""
    m = parts['walls'] = Mesh(); w = parts['windows'] = Mesh(); lit = parts['lit'] = Mesh(); rng = np.random.default_rng(3); p = 'walls'
    mods = [-13.5 + 3 * i for i in range(10)]
    for n in range(5):
        y = FL + FH * n; sill, top = .85, 2.35
        for side in (1, -1):
            z = side * (D2 - .02); gone = [e for e in (-DOOR, DOOR)] if side > 0 and n == 0 else []
            cuts = sorted([-W2] + [v for e in gone for v in (e - .75, e + .75)] + [W2]); runs = list(zip(cuts[::2], cuts[1::2]))
            for a, b in runs: wall(m, H((a + b) / 2, y + sill / 2, z), (b - a, sill, .28))
            wall(m, H(0, y + (top + FH) / 2, z), (30, FH - top, .28))
            piers = [-W2, *[v for c in mods for v in (c - .75, c + .75)], W2]
            for a, b in zip(piers[::2], piers[1::2]): wall(m, H((a + b) / 2, y + (sill + top) / 2, z), (b - a, top - sill, .28), skip='td')
            for a, b in runs: solid(p, H((a + b) / 2, y + FH / 2, z), (b - a, FH, .28))
            for e in gone: solid(p, H(e, y + (top + FH) / 2, z), (1.5, FH - top, .28))
            for c in mods:
                if c in gone: continue
                yy = y + (sill + top) / 2; g = lit if rng.random() < .55 else w
                g.box('night' if g is lit else S, H(c, yy, z), (1.5, 1.5, .08), (58, 78, 104) if g is w else (255, 255, 255), skip='tdlr')
                for dx in (-.72, 0, .72): w.box(S, H(c + dx, yy, z + side * .05), (.07, 1.5, .1), WHITE, skip='td')
                for dy in (-.72, .72): w.box(S, H(c, yy + dy, z + side * .05), (1.5, .07, .1), WHITE)
                w.box(S, H(c, y + sill - .02, z + side * .2), (1.7, .06, .24), (206, 206, 204))
        for side in (1, -1):                              # торцы: два окна
            x = side * (W2 - .02)
            wall(m, H(x, y + sill / 2, 0), (.28, sill, 13.7)); wall(m, H(x, y + (top + FH) / 2, 0), (.28, FH - top, 13.7))
            for a, b in ((-6.85, -4.25), (-2.75, 2.75), (4.25, 6.85)): wall(m, H(x, y + (sill + top) / 2, (a + b) / 2), (.28, top - sill, b - a), skip='td')
            solid(p, H(x, y + FH / 2, 0), (.28, FH, 13.7))
            for c in (-3.5, 3.5):
                yy = y + 1.6; g = lit if rng.random() < .55 else w
                g.box('night' if g is lit else S, H(x, yy, c), (.08, 1.5, 1.5), (58, 78, 104) if g is w else (255, 255, 255), skip='tdfb')
                w.box(S, H(x + side * .05, yy, c), (.1, 1.5, .07), WHITE); w.box(S, H(x + side * .2, y + sill - .02, c), (.24, .06, 1.7), (206, 206, 204))
                for dy in (-.72, .72): w.box(S, H(x + side * .05, yy + dy, c), (.1, .07, 1.5), WHITE)
        for e in (-DOOR, DOOR):                           # стены лестничной клетки
            for x in (e - 1.55, e + 1.55): box(m, p, H(x, y + (FH - SL) / 2, 3.3), (.1, FH - SL, 4.2), (206, 200, 188))
            box(m, p, H(e, y + (FH - SL) / 2, 1.15), (3.2, FH - SL, .1), (206, 200, 188))

def roof():
    p = 'roof'; m = parts[p] = Mesh(); y = FL + FH * 5; o, h = .6, 2.4; X, Z = W2 + o, D2 + o; C = (134, 58, 46)
    box(m, p, H(0, y + .1, 0), (2 * X, .2, 2 * Z), (222, 220, 214))
    a, b, c, d = H(-X, y + .2, Z), H(X, y + .2, Z), H(X, y + .2, -Z), H(-X, y + .2, -Z); r0, r1 = H(-X + Z, y + h, 0), H(X - Z, y + h, 0)
    m.quad(S, a, b, r1, r0, C); m.quad(S, c, d, r0, r1, C)
    for u, v, t in ((b, c, r1), (d, a, r0)):
        n = np.cross(np.subtract(v, u), np.subtract(t, u)); n = n / np.linalg.norm(n); m.tri(S, [u, v, t], [n] * 3, [m.white()] * 3, tuple(q * .9 for q in C), [[0, 1, 2]])
    for i in range(1, 15): x = -X + Z + (2 * X - 2 * Z) * i / 15; m.rod(S, H(x, y + .24, Z), H(x, y + h + .02, 0), .03, (112, 46, 38), 4)
    for x in (-6, 0, 6): m.box(S, H(x, y + 1.9, -2.4), (.9, 1.7, .7), (190, 120, 96)); m.box(S, H(x, y + 2.8, -2.4), (1.1, .1, .9), DARK)

def finish():
    """ступень 9: балконы, двери, козырьки, трубы, кондиционеры, квартиры закрыты"""
    p = 'finish'; m = parts[p] = Mesh(); R = np.random.default_rng(9)
    for x in (-15.02, 15.02): m.box(S, H(x, FL / 2 + .25, 0), (.1, .9, 14.2), (96, 92, 92))
    for a, b in ((-15, -8.4), (-6.6, 6.6), (8.4, 15)): m.box(S, H((a + b) / 2, .5, 7.16), (b - a, .8, .08), (96, 92, 92))
    m.box(S, H(0, .5, -7.16), (30, .8, .08), (96, 92, 92))
    for n in range(1, 5):
        y = FL + FH * n
        for side in (1, -1):
            for x in (-13.5, -4.5, 4.5, 13.5):
                z = side * 7.75; m.box(S, H(x, y + .02, z), (2.6, .14, 1.2), (210, 208, 202))
                m.box(S, H(x, y + .55, z + side * .57), (2.6, .95, .06), (222, 226, 230)); m.box(S, H(x, y + 1.05, z + side * .57), (2.66, .07, .1), (120, 60, 48))
                for s in (-1.27, 1.27): m.box(S, H(x + s, y + .55, z), (.06, .95, 1.1), (222, 226, 230))
        for x in (-10.5, 1.5, 10.5):
            if R.random() < .6: m.box(S, H(x + 1.15, y + .3, 7.35), (.75, .55, .3), (232, 232, 230)); m.box(S, H(x + 1.15, y + .3, 7.52), (.4, .4, .02), DARK)
    for x in (-14.9, -1.5, 14.9): m.box('metal', H(x, 7.9, 7.22), (.12, 15, .12), (150, 152, 154)); m.box('metal', H(x, 7.9, -7.22), (.12, 15, .12), (150, 152, 154))
    for e in (-DOOR, DOOR):
        m.box(S, H(e, FL + 2.75, 8.2), (3.4, .16, 2.4), (134, 58, 46)); [m.box('metal', H(e + s, 1.5, 9.2), (.1, 2.9, .1), (210, 212, 214)) for s in (-1.5, 1.5)]
        for s in (-1.5, 1.5): solid(p, H(e + s, 1.5, 9.2), (.12, 2.9, .12))
        m.box('night', H(e, FL + 2.6, 7.6), (.5, .12, .3), (255, 236, 190))
        for s in (-.82, .82): m.box(S, H(e + s, FL + 1.2, 7.2), (.16, 2.5, .12), (110, 74, 48))
        m.box(S, H(e - .98, FL + 1.05, 7.55), (.05, 2.1, .85), (134, 92, 58)); solid(p, H(e - .98, FL + 1.05, 7.55), (.06, 2.1, .85))   # дверь открыта
        m.quad(S, H(e + 1.05, 2.1, 7.17), H(e + 1.5, 2.1, 7.17), H(e + 1.5, 2.55, 7.17), H(e + 1.05, 2.55, 7.17), art='number')
        for n in range(5):                                # двери квартир на площадке
            y = FL + FH * n
            for s in (-1, 1): box(m, p, H(e + s * 1.55, y + 1.4, 6.1), (.1, 2.8, 1.5), (206, 200, 188)); m.box(S, H(e + s * 1.48, y + 1.02, 6.0), (.06, 2.04, .92), [(118, 72, 44), (70, 84, 96), (134, 92, 58)][n % 3]); m.box('metal', H(e + s * 1.43, y + 1.0, 6.34), (.05, .05, .14), (220, 200, 120))

def early():
    m = parts['pegs'] = Mesh()
    pts = [(x, z) for x in (-15, -7.5, 0, 7.5, 15) for z in (-7, 7)] + [(-15, 0), (15, 0)]
    for x, z in pts: m.box(S, H(x, .5, z), (.08, .9, .08), WOOD); m.box(S, H(x, .93, z), (.1, .1, .1), ORANGE)
    for z in (-7, 7): m.box(S, H(0, .8, z), (30, .03, .03), WHITE)
    for x in (-15, 15): m.box(S, H(x, .8, 0), (.03, .03, 14), WHITE)
    m.box(S, H(0, 1.3, 7.6), (.1, 2.4, .1), WOOD); m.quad(S, H(-1.0, 1.4, 7.68), H(1.0, 1.4, 7.68), H(1.0, 2.7, 7.68), H(-1.0, 2.7, 7.68), art='plan'); m.box(S, H(0, 2.05, 7.63), (2.1, 1.4, .06), WHITE)
    p = 'pit'; m = parts[p] = Mesh(); R = np.random.default_rng(2)
    m.box(S, H(0, GR + .02, 0), (30, .04, 14), (92, 68, 48), skip='d')
    for x, z, L, yaw in ((0, -8.1, 33, 0), (-16.1, 0, 15, 90), (16.1, 0, 15, 90), (-11.2, 8.0, 9.5, 0), (1, 8.0, 9, 0), (12.6, 8.0, 7.5, 0)):
        n = int(L / 1.5)
        for i in range(n):
            t = -L / 2 + (i + .5) * L / n; h = .8 + R.random() * .5; c = H(x if yaw else x + t, h / 2, t if yaw else z)
            m.box(S, c, (1.9, h, 1.7), tuple(np.array(EARTH) * (.85 + R.random() * .3)), R.random() * 40 - 20)
        solid(p, H(x, .45, z), (L, 1.0, 1.5), yaw)
    for x in (-12, -4, 4, 12): m.box(S, H(x, .5, -3), (.12, .8, .12), WOOD); m.box(S, H(x, .5, 3), (.12, .8, .12), WOOD)
    p = 'base'; m = parts[p] = Mesh(); box(m, p, H(0, FL / 2, 0), (30, FL, 14), DCONC, skip='d')
    for e in (-DOOR, DOOR):
        a = math.degrees(math.atan2(FL - GR, 1.8)); m.box(S, H(e, (FL + GR) / 2 - .06, 7.9), (2.4, .12, 1.9), CONC, pitch=a); solid(p, H(e, (FL + GR) / 2 - .08, 7.9), (2.4, .16, 1.9), 0, round(a, 2))
    m = parts['starters'] = Mesh()
    for x in (-14.75, -9.2, -3, 3, 9.2, 14.75):
        for z in (-6.75, -1.5, 6.75):
            for a, b in ((-.12, -.12), (.12, -.12), (.12, .12), (-.12, .12)): m.box('metal', H(x + a, FL + .45, z + b), (.035, .9, .035), RUST, skip='d')

def crane():
    p = 'crane'; m = parts[p] = Mesh(); X, Z, T = 15.5, 1.4, 25.0; y = GR
    m.box(S, (X, .4, Z), (2.4, .7, 2.4), CONC); solid(p, (X, .5, Z), (2.4, .9, 2.4)); solid(p, (X, T / 2, Z), (1.3, T, 1.3))
    for a, b in ((-.6, -.6), (.6, -.6), (.6, .6), (-.6, .6)): m.box('metal', (X + a, T / 2, Z + b), (.14, T, .14), YEL, skip='td')
    for i in range(12):
        y0 = 1 + i * 2; s = 1 if i % 2 else -1
        m.rod('metal', (X - .6 * s, y0, Z + .6), (X + .6 * s, y0 + 2, Z + .6), .035, YEL, 4); m.rod('metal', (X - .6 * s, y0, Z - .6), (X + .6 * s, y0 + 2, Z - .6), .035, YEL, 4)
        m.rod('metal', (X + .6, y0, Z - .6 * s), (X + .6, y0 + 2, Z + .6 * s), .035, YEL, 4); m.rod('metal', (X - .6, y0, Z - .6 * s), (X - .6, y0 + 2, Z + .6 * s), .035, YEL, 4)
    j = parts['jib'] = Mesh()                             # крутится вокруг своей оси: начало в центре мачты на высоте T
    j.box('metal', (0, .2, 0), (1.5, .4, 1.5), DARK); j.box('metal', (.95, 1.0, .9), (1.1, 1.5, 1.2), (226, 230, 234)); j.box(S, (.95, 1.2, 1.52), (.9, .8, .04), (70, 96, 124))
    for z in (-.5, .5): j.box('metal', (-9, .5, z), (22, .12, .12), YEL)
    j.box('metal', (-9, 1.5, 0), (21, .12, .12), YEL)
    for i in range(14): x = 1 - i * 1.5; j.rod('metal', (x, .5, -.5), (x - .75, 1.5, 0), .03, YEL, 4); j.rod('metal', (x - .75, 1.5, 0), (x - 1.5, .5, .5), .03, YEL, 4)
    j.box('metal', (5, .5, 0), (6, .2, 1), YEL); j.box(S, (7, .1, 0), (1.8, 1.4, 1.2), DCONC); j.box('metal', (0, 2.6, 0), (.2, 4.6, .2), YEL)
    j.rod('metal', (0, 4.8, 0), (-15, 1.5, 0), .03, DARK, 4); j.rod('metal', (0, 4.8, 0), (7, .8, 0), .03, DARK, 4)
    j.box('metal', (-13, .3, 0), (.8, .3, .9), DARK); j.rod('metal', (-13, .3, 0), (-13, -5, 0), .025, DARK, 4); j.box('metal', (-13, -5.2, 0), (.3, .4, .3), YEL)
    j.box('night', (-20, .8, 0), (.2, .2, .2), (255, 80, 60)); return [X, T, Z]

def yard():
    p = 'yard1'; m = parts[p] = Mesh()                    # детская площадка x 10..20, z 14..21
    m.box(S, (15, GR + .03, 17.5), (11, .06, 7.5), (196, 120, 84)); m.box(S, (12, GR + .07, 16), (4, .04, 3.4), (70, 140, 90))
    for a, b in ((11, 15), (13, 15), (13, 17), (11, 17)): box(m, p, (a, 1.6, b), (.14, 3.0, .14), (220, 70, 60))
    m.box(S, (12, 1.6, 16), (2.2, .1, 2.2), YEL); solid(p, (12, 1.6, 16), (2.2, .1, 2.2)); m.box(S, (12, 3.2, 16), (2.6, .1, 2.6), BLUE)
    m.box(S, (14.5, .95, 16), (3.4, .08, .8), (60, 150, 210), pitch=0, yaw=0) if 0 else m.quad(S, (13.1, 1.65, 16.4), (15.6, .3, 16.4), (15.6, .3, 15.6), (13.1, 1.65, 15.6), (60, 150, 210)); m.quad(S, (13.1, 1.6, 15.6), (15.6, .25, 15.6), (15.6, .25, 16.4), (13.1, 1.6, 16.4), (50, 120, 180))
    for i in range(5): m.box(S, (12, .35 + i * .3, 17.2 + (4 - i) * .12), (.9, .06, .14), (220, 70, 60))
    for x in (15.6, 19.2): m.rod(S, (x, 0, 18.6), (x, 2.4, 19.3), .06, (60, 110, 180)); m.rod(S, (x, 0, 20.0), (x, 2.4, 19.3), .06, (60, 110, 180)); solid(p, (x, 1.2, 19.3), (.15, 2.4, 1.2))
    m.rod(S, (15.6, 2.4, 19.3), (19.2, 2.4, 19.3), .05, (60, 110, 180))
    for x in (16.6, 18.2):
        for s in (-.25, .25): m.box('metal', (x + s, 1.45, 19.3), (.03, 1.9, .03), DARK)
        m.box(S, (x, .5, 19.3), (.6, .05, .28), (220, 70, 60))
    for a, b, c, d in ((17.6, 15.4, 1.8, .14), (17.6, 17.2, 1.8, .14), (16.7, 16.3, .14, 1.8), (18.5, 16.3, .14, 1.8)): box(m, p, (a, .3, b), (c, .35, d), WOOD)
    m.box(S, (17.6, .2, 16.3), (1.7, .2, 1.7), SANDC)
    p = 'yard2'; m = parts[p] = Mesh()                    # скамейки и деревца
    for x in (-13.5, 19.5, 6.8, 1.0):
        z = -2.2 if x in (-13.5, 19.5) else 20.2
        for s in (-.7, .7): m.box(S, (x + s, .35, z), (.1, .5, .4), DARK)
        for d in (-.13, .02, .17): m.box(S, (x, .6, z + d), (1.8, .06, .12), WOOD)
        solid(p, (x, .45, z), (1.8, .5, .45))
    for i, (x, z) in enumerate(((-20, -3), (-12.8, -8), (-12.8, -14), (-12.8, -19), (20.6, 4), (20.6, 8), (20.6, 12), (4, 20.5), (9.2, 20.5))):
        m.rod(S, (x, 0, z), (x, 1.7, z), .06, (110, 78, 52)); m.box(S, (x, .14, z), (1.1, .12, 1.1), (98, 72, 50)); solid(p, (x, 1, z), (.2, 2, .2))
        for q in range(3): m.box(S, (x + (q - 1) * .25, 1.9 + q * .35, z + (q % 2) * .2), (1.3 - q * .25, .7, 1.2 - q * .2), ((78, 132, 62), (96, 150, 70), (66, 118, 58))[(q + i) % 3], q * 31 + i * 17)
    for x in (-7.0, 14.5): m.box(S, (x, .2, -1.2), (2.6, .25, .8), (98, 72, 50)); [m.ball(S, (x - 1 + i * .5, .5, -1.2), .16, ((230, 60, 80), (250, 200, 60), (240, 240, 240))[i % 3], 6, 4) for i in range(5)]
    p = 'yard3'; m = parts[p] = Mesh()                    # стоянка слева от дома, ворот больше нет
    m.box(S, (-17.2, GR + .02, -13), (9.2, .05, 16), (84, 86, 90))
    for i in range(6): m.box(S, (-17.2, GR + .055, -20.5 + i * 3), (5.2, .02, .12), WHITE)
    m.box(S, (-4, GR + .02, 6), (36, .05, 7), (92, 94, 98))
    for x in (-18, -10, -2, 6): m.box(S, (x, GR + .055, 6), (3, .02, .14), WHITE)
    for x in (-11.8, 8.8): m.box('metal', (x, 2.6, 10.4), (.12, 5, .12), DARK); m.box('night', (x, 5.1, 10.1), (.35, .14, .8), (255, 236, 190)); solid(p, (x, 2.6, 10.4), (.14, 5, .14))
    m.box(S, (-20.8, 2.0, 11.4), (.1, 1.2, 3.0), (30, 120, 70)); m.quad(S, (-20.87, 1.4, 9.9), (-20.87, 1.4, 12.9), (-20.87, 2.6, 12.9), (-20.87, 2.6, 9.9), art='welcome')
    for z in (10.2, 12.6): m.box('metal', (-20.8, .7, z), (.1, 1.4, .1), DARK)


# ---------- лагерь прораба ----------
def pallet(m, x, z, y=GR):
    for d in (-.4, 0, .4): m.box(S, (x + d, y + .05, z), (.1, .1, 1.0), WOOD)
    for i in range(5): m.box(S, (x, y + .12, z - .42 + i * .21), (1.2, .03, .14), WOOD)

def bricks(m, x, z, y, nx=4, ny=5, nz=4):
    R = np.random.default_rng(int(abs(x * 7 + z * 3)) + 1)
    for j in range(ny): m.box(S, (x, y + .06 + j * .12, z), (1.08, .115, .92), tuple(np.array(BRICK) * (.9 + R.random() * .22)))
    for i in range(1, 5): m.box(S, (x - .54 + i * .216, y + ny * .06, z), (.012, ny * .12, .93), (120, 58, 42), skip='td')

def camp():
    p = 'camp'; m = Mesh()
    m.box(S, (0, GR / 2 - .1, 0), (44, GR + .2, 44), (186, 166, 132), skip='d'); solid(p, (0, GR / 2 - .1, 0), (44, GR + .2, 44))
    for x in range(-21, 16, 3): m.box(S, (x, GR + .006, 6 + (x % 2) * .4), (2.8, .012, 5.6), ((172, 150, 118), (178, 158, 124))[x % 2], (x * 13) % 7 - 3)      # колея
    # вагончик 7 x 2,6: дверь к двору
    X, Z, y0, h = -14, 17.5, .5, 2.4; C = (64, 128, 172)
    box(m, p, (X, y0 - .06, Z), (7, .12, 2.6), (120, 110, 100)); box(m, p, (X, y0 + h + .06, Z), (7.3, .12, 2.9), (226, 228, 230))
    for x in (-3, 0, 3): m.box(S, (X + x, .26, Z), (.5, .4, 2.0), DCONC)
    box(m, p, (X, y0 + h / 2, Z + 1.26), (7, h, .08), C); [box(m, p, (X + s * 3.46, y0 + h / 2, Z), (.08, h, 2.6), C) for s in (-1, 1)]
    for a, b in ((-3.5, -2.0), (-1.0, 3.5)): box(m, p, (X + (a + b) / 2, y0 + h / 2, Z - 1.26), (b - a, h, .08), C)
    box(m, p, (X - 1.5, y0 + 2.2, Z - 1.26), (1.0, .4, .08), C)
    for i in range(14): m.box(S, (X - 3.3 + i * .5, y0 + h / 2, Z + 1.31), (.05, h, .03), (50, 108, 150))
    m.box(S, (X + 1.4, y0 + 1.5, Z - 1.31), (1.5, .9, .04), (58, 78, 104)); [m.box(S, (X + 1.4 + q, y0 + 1.5, Z - 1.33), (.07, 1.0, .06), WHITE) for q in (-.75, 0, .75)]; [m.box(S, (X + 1.4, y0 + 1.5 + q, Z - 1.33), (1.6, .07, .06), WHITE) for q in (-.46, .46)]
    m.quad(S, (X + .4, y0 + 2.1, Z - 1.33), (X - .9, y0 + 2.1, Z - 1.33), (X - .9, y0 + 2.36, Z - 1.33), (X + .4, y0 + 2.36, Z - 1.33), art='prorab')
    m.box('night', (X - 1.5, y0 + 2.32, Z - 1.42), (.3, .12, .2), (255, 236, 190))
    m.box(S, (X - 1.5, y0 - .25, Z - 1.7), (1.3, .22, .8), WOOD); a = math.degrees(math.atan2(.4, 1.0)); solid(p, (X - 1.5, .24, Z - 1.85), (1.3, .1, 1.15), 0, round(-a, 1))
    m.box(S, (X - 1.5, GR + .1, Z - 2.2), (1.3, .2, .4), WOOD); m.box(S, (X - 3.62, y0 + 1.5, Z + .2), (.3, .55, .8), (230, 230, 228))
    # навес со столом
    X2, Z2 = -8.0, 17.4
    for a, b in ((-1.7, -1.5), (1.7, -1.5), (1.7, 1.5), (-1.7, 1.5)): box(m, p, (X2 + a, 1.35, Z2 + b), (.1, 2.5, .1), WOOD)
    m.box(S, (X2, 2.66, Z2), (3.9, .08, 3.5), (86, 150, 96), pitch=-4); box(m, p, (X2, .85, Z2), (1.9, .07, .9), WOOD)
    for a in (-.8, .8): m.box(S, (X2 + a, .47, Z2), (.08, .7, .7), WOOD); 
    for b in (-.95, .95): m.box(S, (X2, .52, Z2 + b), (1.9, .06, .3), WOOD); [m.box(S, (X2 + a, .3, Z2 + b), (.08, .4, .25), WOOD) for a in (-.7, .7)]
    m.lathe(S, (X2 + .4, .885, Z2), [(.06, 0), (.1, .06), (.09, .15), (.03, .18)], (240, 240, 244), 8); [m.lathe(S, (X2 + a, .885, Z2 + b), [(.03, 0), (.055, .05)], BLUE, 6) for a, b in ((-.2, .2), (.1, -.2))]; m.quad(S, (X2 - .8, .89, Z2 + .3), (X2 - .3, .89, Z2 + .3), (X2 - .3, .89, Z2 - .1), (X2 - .8, .89, Z2 - .1), art='plan')
    # песок, цемент, бочка, поддоны кирпича
    for i, (r, h2) in enumerate(((2.0, .45), (1.55, .8), (1.1, 1.1), (.6, 1.35))): m.lathe(S, (6, GR, 17.8), [(r, 0), (r * .75, h2), (.001, h2 + .1)], tuple(np.array(SANDC) * (1 - i * .02)), 10)
    solid(p, (6, .5, 17.8), (2.8, 1.0, 2.8))
    pallet(m, -2.4, 17.6); [m.box(S, (-2.4 + (i % 2 - .5) * .56, GR + .22 + i // 4 * .17, 17.6 + (i // 2 % 2 - .5) * .46), (.54, .16, .42), ((206, 202, 192), (196, 190, 180))[i % 2]) for i in range(16)]; solid(p, (-2.4, .5, 17.6), (1.2, .9, 1.0))
    m.lathe(S, (-.4, GR, 13.4), [(.32, 0), (.32, .9), (.29, .9), (.29, .8), (.001, .8)], (52, 110, 170), 12); solid(p, (-.4, .55, 13.4), (.6, .9, .6))
    for x, z in ((3.0, .2), (-12.6, .4), (-12.6, 2.0)): pallet(m, x, z); bricks(m, x, z, GR + .13); solid(p, (x, .45, z), (1.2, .8, 1.0))
    # бетономешалка: рама (барабан в parts: mixer_drum)
    X, Z = 1.6, 15.2
    for a in (-.5, .5): m.rod('metal', (X + a, GR, Z - .5), (X + a, 1.0, Z), .05, ORANGE); m.rod('metal', (X + a, GR, Z + .5), (X + a, 1.0, Z), .05, ORANGE)
    m.box('metal', (X + .75, .85, Z), (.35, .5, .5), ORANGE); [m.lathe(S, (X - .62, .32, Z + b), [(.001, -.05), (.24, -.05), (.24, .05), (.001, .05)], DARK, 10) for b in (0,)]; solid(p, (X, .8, Z), (1.4, 1.4, 1.1))
    # щит у ворот, снаружи
    for z in (-2.9, .9): m.box('metal', (-21.6, 1.7, z), (.12, 3.4, .12), DARK)
    m.box(S, (-22.05, 2.1, -1.0), (.08, 3.1, 4.1), WHITE); m.quad(S, (-22.1, .6, -3.0), (-22.1, .6, 1.0), (-22.1, 3.6, 1.0), (-22.1, 3.6, -3.0), art='banner'); solid(p, (-22.0, 1.7, -1.0), (.2, 3.4, 4.1))
    m.box(S, (-21.9, 1.6, 11.0), (.05, .9, .9), YEL); m.quad(S, (-21.94, 1.2, 10.6), (-21.94, 1.2, 11.4), (-21.94, 2.0, 11.4), (-21.94, 2.0, 10.6), art='warn')
    # зона разгрузки 6 x 4
    for x, z, a, b in ((-2, 4, 6, .14), (-2, 8, 6, .14), (-5, 6, .14, 4), (1, 6, .14, 4)): m.box(S, (x, GR + .02, z), (a, .03, b), YEL)
    out = {'camp': m}
    # забор-сетка
    p = 'fence'; m = Mesh()
    def side(a, b):
        a, b = np.array(a, float), np.array(b, float); L = np.linalg.norm(b - a); n = max(1, round(L / 3)); yaw = -math.degrees(math.atan2(b[1] - a[1], b[0] - a[0])); c = (a + b) / 2
        for i in range(n + 1): q = a + (b - a) * i / n; m.box('metal', (q[0], 1.0, q[1]), (.08, 2.0, .08), (92, 98, 104), skip='d')
        for y in (.3, 1.1, 1.95): m.box('metal', (c[0], y, c[1]), (L, .04, .04), (130, 136, 142), yaw)
        k = int(L / .3)
        for i in range(1, k): q = a + (b - a) * i / k; m.box('metal', (q[0], 1.1, q[1]), (.018, 1.65, .018), (150, 156, 162), yaw, skip='td')
        solid(p, (c[0], 1.1, c[1]), (L, 2.2, .1), round(yaw, 2))
    E = 21.8
    side((-E, -E), (E, -E)); side((E, -E), (E, E)); side((E, E), (-E, E)); side((-E, E), (-E, 10.2)); side((-E, 1.8), (-E, -E))
    for z, yaw in ((10.2, 0), (1.8, 0)):                  # створки открыты внутрь
        for y in (.35, 1.1, 1.9): m.box('metal', (-E + 1.9, y, z), (3.8, .06, .06), ORANGE)
        for i in range(10): m.box('metal', (-E + .2 + i * .4, 1.1, z), (.04, 1.6, .04), ORANGE)
        solid(p, (-E + 1.9, 1.1, z), (3.8, 2.0, .1))
    out['fence'] = m
    # штабель плит: пока нет детской площадки
    p = 'slabs'; m = Mesh()
    for i in range(5):
        m.box(S, (15, GR + .22 + i * .34, 17.5), (6, .22, 1.5), CONC, (i % 3 - 1) * .8); [m.box(S, (15 + a, GR + .06 + i * .34, 17.5), (.12, .1, 1.4), WOOD) for a in (-2.2, 2.2)]
        for a in range(5): m.box(S, (15 - 2.4 + a * 1.2, GR + .22 + i * .34, 18.262), (.16, .16, .01), DARK)
    solid(p, (15, 1.0, 17.5), (6.1, 1.8, 1.6))
    for i in range(6): m.rod(S, (11, GR + .12 + (i // 3) * .2, 20 + (i % 3) * .22), (19, GR + .12 + (i // 3) * .2, 20 + (i % 3) * .22), .09, RUST, 6)
    solid(p, (15, .3, 20.2), (8, .4, .8)); out['slabs'] = m
    # только на главной: место грузовика и запас груза
    p = 'main'; m = Mesh()
    for z in (4.2, 7.8): m.box(S, (9, GR + .02, z), (9.4, .03, .12), WHITE)
    m.box(S, (13.7, GR + .02, 6), (.12, .03, 3.6), WHITE)
    for x in (-15.5, -17.2): pallet(m, x, 12.6); bricks(m, x, 12.6, GR + .13); solid(p, (x, .45, 12.6), (1.2, .8, 1.0))
    out['main'] = m
    r = Mesh(); X, Z = -14, 17.5                          # внутри вагончика
    for z in (-1.2, 1.2): r.box(S, (X + (.95 if z < 0 else 0), y0 + 1.2, Z + z), (4.8 if z < 0 else 6.8, 2.36, .02), (226, 214, 190))
    for x in (-3.4, 3.4): r.box(S, (X + x, y0 + 1.2, Z), (.02, 2.36, 2.4), (226, 214, 190))
    r.box(S, (X, y0 + .01, Z), (6.8, .02, 2.4), (150, 104, 70)); r.box('night', (X, y0 + 2.36, Z), (1.2, .04, .3), (255, 240, 210))
    box(r, 'camp', (X + 2.0, y0 + .75, Z + .5), (1.5, .06, .7), WOOD); r.box(S, (X + 2.0, y0 + .36, Z + .5), (1.3, .7, .5), (170, 126, 80)); r.quad(S, (X + 1.0, y0 + 1.2, Z + 1.17), (X + 2.6, y0 + 1.2, Z + 1.17), (X + 2.6, y0 + 2.1, Z + 1.17), (X + 1.0, y0 + 2.1, Z + 1.17), art='plan') if 0 else r.quad(S, (X + 2.6, y0 + 1.2, Z + 1.17), (X + 1.0, y0 + 1.2, Z + 1.17), (X + 1.0, y0 + 2.1, Z + 1.17), (X + 2.6, y0 + 2.1, Z + 1.17), art='plan')
    box(r, 'camp', (X - 2.6, y0 + .3, Z + .7), (1.5, .5, .9), (74, 98, 140)); r.box(S, (X - 3.1, y0 + .62, Z + .7), (.4, .14, .7), WHITE)
    for i in range(4): r.box(S, (X - .4 + i * .28, y0 + 1.7, Z + 1.1), (.2, .16, .2), (ORANGE, WHITE, YEL, ORANGE)[i])
    r.box(S, (X, y0 + 1.6, Z + 1.08), (1.3, .04, .26), WOOD); glb(OUT / 'inside.glb', {'room': r}); return out


# ---------- вещи ----------
def items():
    m = parts['brick'] = Mesh(); m.box(S, (0, .1, 0), (.49, .19, .24), BRICK)
    m = parts['stack'] = Mesh(); [m.box(S, ((i % 2 - .5) * .26, (i // 2) * .125 + .06, 0), (.24, .115, .3), tuple(np.array(BRICK) * (.92 + i * .03))) for i in range(6)]
    m = parts['cement'] = Mesh(); m.box(S, (0, .1, 0), (.62, .2, .4), (206, 202, 192)); m.box(S, (0, .1, 0), (.3, .205, .405), (70, 110, 160))
    m = parts['tile'] = Mesh(); m.box(S, (0, .14, 0), (.46, .28, .36), (196, 156, 104)); m.box(S, (0, .14, 0), (.47, .06, .37), (230, 230, 226))
    m = parts['pipes'] = Mesh(); [m.rod('metal', (-.75, .08 + (i // 3) * .1, -.1 + (i % 3) * .1), (.75, .08 + (i // 3) * .1, -.1 + (i % 3) * .1), .045, (90, 150, 200), 6) for i in range(5)]; [m.box(S, (x, .1, 0), (.05, .24, .34), YEL) for x in (-.4, .4)]
    m = parts['pallet'] = Mesh(); pallet(m, 0, 0, 0)
    m = parts['trowel'] = Mesh(); m.box('metal', (0, 0, -.22), (.11, .015, .2), (200, 204, 208)); m.box(S, (0, .03, -.02), (.035, .035, .16), WOOD)
    m = parts['shovel'] = Mesh(); m.box(S, (0, 0, .2), (.04, .04, 1.2), WOOD); m.box('metal', (0, 0, -.55), (.26, .03, .34), STEEL); m.box(S, (0, 0, .82), (.2, .04, .05), WOOD)
    m = parts['shovel_sand'] = Mesh(); m.box(S, (0, .07, -.55), (.24, .12, .3), SANDC)
    m = parts['bucket'] = Mesh(); m.lathe(S, (0, 0, 0), [(.12, 0), (.17, .3), (.15, .3), (.14, .24), (.001, .24)], (70, 74, 80), 10)
    m = parts['roller'] = Mesh(); m.box(S, (0, 0, .25), (.035, .035, .9), WOOD); m.rod('metal', (-.14, 0, -.28), (.14, 0, -.28), .07, WHITE, 8); m.box('metal', (.17, 0, -.24), (.02, .02, .12), DARK)
    m = parts['barrow'] = Mesh(); m.box('metal', (0, .5, -.35), (.7, .08, .9), (60, 130, 90)); [m.box('metal', (s * .37, .66, -.35), (.06, .34, .95), (60, 130, 90)) for s in (-1, 1)]; [m.box('metal', (0, .66, z), (.7, .34, .06), (60, 130, 90)) for z in (-.8, .1)]
    [m.rod('metal', (s * .28, .42, -.7), (s * .28, .72, .85), .025, DARK, 5) for s in (-1, 1)]; [m.box('metal', (s * .26, .22, .1), (.05, .42, .05), DARK) for s in (-1, 1)]; m.lathe(S, (0, .2, -.75), [(.001, -.01), (.2, -.01), (.2, .01), (.001, .01)], DARK, 10) if 0 else m.rod(S, (-.05, .2, -.8), (.05, .2, -.8), .2, DARK, 12); m.rod(S, (-.06, .2, -.8), (.06, .2, -.8), .1, STEEL, 8)
    m = parts['mortar'] = Mesh(); m.box(S, (0, 0, 0), (.66, .06, .84), (150, 148, 144))
    m = parts['mixer_drum'] = Mesh(); m.lathe('metal', (0, 0, 0), [(.001, -.5), (.32, -.45), (.52, -.1), (.52, .15), (.3, .55), (.26, .55), (.4, .15), (.001, 0)], ORANGE, 12); [m.box('metal', (math.sin(a) * .53, .02, math.cos(a) * .53), (.06, .3, .06), DARK, math.degrees(a)) for a in (0, 2.1, 4.2)]
    m = parts['plank'] = Mesh(); m.box(S, (0, .03, 0), (1.0, .06, 3.1), WOOD); m.box(S, (0, .062, 0), (.02, .004, 3.1), (140, 104, 64)); [m.box(S, (0, .03, z), (1.1, .07, .12), (160, 118, 72)) for z in (-1.3, 1.3)]
    m = parts['form'] = Mesh(); [m.box(S, (0, .3, s * .95), (2.0, .6, .06), WOOD) for s in (-1, 1)]; [m.box(S, (s * .97, .3, 0), (.06, .6, 1.9), WOOD) for s in (-1, 1)]; [m.box('metal', (x, .35, z), (.03, .7, .03), RUST) for x in (-.5, 0, .5) for z in (-.5, 0, .5)]
    m = parts['form_fill'] = Mesh(); m.box(S, (0, 0, 0), (1.88, .16, 1.84), (150, 148, 144))
    m = parts['glowline'] = Mesh(); m.box('glow', (0, 0, 0), (3.0, .05, .3), (255, 214, 70))
    for n, c in (('helmet', ORANGE), ('helmet_white', WHITE)):   # каска: начало на макушке, метры
        m = parts[n] = Mesh(); m.lathe(S, (0, -.12, 0), [(.215, 0), (.21, .08), (.16, .16), (.08, .2), (.001, .21)], c, 12); m.box(S, (0, -.12, -.2), (.3, .03, .16), c); m.box(S, (0, .05, 0), (.05, .06, .34), c)
    # грузы: начало на полу кузова, длина 5,4 (z), ширина 2,1; куски по одному, чтобы падали
    m = parts['load_brick'] = Mesh(); pallet(m, 0, 0, 0); bricks(m, 0, 0, .13)
    m = parts['load_sand'] = Mesh(); m.lathe(S, (0, 0, 0), [(.62, 0), (.5, .3), (.25, .5), (.001, .55)], SANDC, 9)
    m = parts['load_rebar'] = Mesh(); [m.rod('metal', (-.12 + (i % 4) * .08, .06 + i // 4 * .08, -2.4), (-.12 + (i % 4) * .08, .06 + i // 4 * .08, 2.4), .032, RUST, 5) for i in range(12)]; [m.box(S, (0, .12, z), (.42, .26, .05), DARK) for z in (-1.4, 1.4)]
    m = parts['load_slab'] = Mesh(); m.box(S, (0, .16, 0), (1.9, .22, 2.4), CONC); [m.box(S, (0, .03, z), (1.8, .06, .1), WOOD) for z in (-.8, .8)]; [m.box(S, (-.7 + i * .35, .16, 1.203), (.14, .14, .01), DARK) for i in range(5)]
    m = parts['load_window'] = Mesh(); m.box(S, (0, .8, 0), (1.5, 1.5, .08), WHITE); m.box(S, (0, .8, 0), (1.32, 1.32, .1), (110, 150, 180)); m.box(S, (0, .8, 0), (.07, 1.4, .12), WHITE); m.box(S, (0, .03, 0), (1.6, .06, .5), WOOD)
    m = parts['load_trash'] = Mesh(); R = np.random.default_rng(4); [m.box(S, ((R.random() - .5) * .8, .12 + R.random() * .3, (R.random() - .5) * .8), (.2 + R.random() * .5, .12 + R.random() * .2, .2 + R.random() * .4), [BRICK, CONC, WOOD, DCONC][i % 4], R.random() * 90) for i in range(9)]
    m = parts['load_scaf'] = Mesh(); [m.rod('metal', (-.3 + (i % 4) * .2, .06 + i // 4 * .12, -1.3), (-.3 + (i % 4) * .2, .06 + i // 4 * .12, 1.3), .045, (70, 130, 190), 6) for i in range(8)]; m.box(S, (0, .32, 0), (.8, .05, 2.4), WOOD)
    # погрузчик: корпус и вилы отдельно, перёд в -z
    m = parts['forklift'] = Mesh(); m.box(S, (0, .62, .35), (1.2, .7, 1.7), YEL); m.box(S, (0, .75, 1.15), (1.15, .9, .5), DARK); m.box(S, (0, 1.1, .25), (.6, .12, .55), DARK); m.box(S, (0, 1.4, .52), (.6, .55, .1), DARK)
    [m.box('metal', (a, 1.6, b), (.07, 1.3, .07), DARK) for a in (-.52, .52) for b in (-.4, .95)]; m.box(S, (0, 2.27, .28), (1.2, .07, 1.5), YEL); [m.box('metal', (a, 1.25, -.62), (.1, 2.3, .12), DARK) for a in (-.35, .35)]
    [m.rod(S, (s * .5, .32, z), (s * .68, .32, z), .32, DARK, 12) for s in (-1, 1) for z in (-.3, 1.0)]; m.rod('metal', (0, 1.0, -.25), (0, 1.3, -.1), .025, DARK, 5); m.box('night', (0, 2.36, .28), (.16, .12, .16), (255, 170, 40))
    m = parts['fork'] = Mesh(); m.box('metal', (0, .35, -.72), (.9, .6, .06), STEEL); [m.box('metal', (a, .05, -1.3), (.12, .05, 1.15), STEEL) for a in (-.28, .28)]

def fars():
    """вид издали: до 300 треугольников на ступень"""
    for s in range(3, 10):
        m = far[f'far{s}'] = Mesh(); n = min(5, s - 2) if s < 6 else 5
        m.box(S, H(0, FL / 2, 0), (30, FL, 14), DCONC, skip='d')
        if s < 7:
            for k in range(1, n + 1):
                y = FL + FH * k; m.box(S, H(0, y - .1, 0), (30, .25, 14), CONC); [m.box(S, H(x, y - 1.6, z), (.4, 2.8, .4), DCONC, skip='tdlr') for x in (-14.7, 0, 14.7) for z in (-6.7, 6.7)]
        else:
            wall(m, H(0, FL + 7.5, 0), (30, 15, 14), skip='td')
            for k in range(5):
                y = FL + FH * k + 1.6; [m.quad('night', *[H(u, y + v, z) for u, v in ((-14.2 * q, -.75), (14.2 * q, -.75), (14.2 * q, .75), (-14.2 * q, .75))], (255, 255, 255)) for z, q in ((7.03, 1), (-7.03, -1))]
                for c in range(0, 11, 2): m.box(S, H(-15 + 3 * c, y, 7.02), (1.4, 1.5, .05), (226, 214, 196), skip='tdlrb')
            if s > 7:
                y = FL + 15; a, b, c, d = H(-15.6, y + .2, 7.6), H(15.6, y + .2, 7.6), H(15.6, y + .2, -7.6), H(-15.6, y + .2, -7.6); r0, r1 = H(-8, y + 2.4, 0), H(8, y + 2.4, 0)
                m.quad(S, a, b, r1, r0, (134, 58, 46)); m.quad(S, c, d, r0, r1, (134, 58, 46)); m.quad(S, b, c, r1, r1, (120, 52, 40)); m.quad(S, d, a, r0, r0, (120, 52, 40))
            else: m.box(S, H(0, FL + 15, 0), (30.2, .2, 14.2), CONC)
        assert m.tris() <= 300, (s, m.tris())


def main():
    OUT.mkdir(parents=True, exist_ok=True); pictures()
    early(); [frame(n) for n in range(1, 6)]; [edge(n) for n in range(1, 6)]; [scaffold(n) for n in range(1, 6)]
    facade(); roof(); finish(); hinge = crane(); yard(); items(); fars(); out = camp()
    fr = lambda n: [f'frame{i}' for i in range(1, n + 1)]; ed = lambda n: [f'edge{i}' for i in range(1, n + 1)]; sc = lambda n: [f'scaf{i}' for i in range(1, n + 1)]
    full = ['base', *fr(5), 'walls', 'windows', 'lit']
    stages = [['pegs'], ['pit'], ['base', 'starters']] + [['base', *fr(n), *ed(n), *sc(n), 'crane', 'jib'] for n in (1, 2, 3, 5)] + [full + sc(5), full + ['roof'] + sc(5), full + ['roof', 'finish']]
    stages += [stages[9] + ['yard1'], stages[9] + ['yard1', 'yard2'], stages[9] + ['yard1', 'yard2', 'yard3']]
    glb(OUT / 'outside.glb', out); glb(OUT / 'parts.glb', parts); glb(OUT / 'far.glb', far)
    sites = [{'x': 206, 'z': 1104, 'yaw': 10}, {'x': 1459, 'z': -904, 'yaw': 0}, {'x': 1569, 'z': 442, 'yaw': -90}]
    place = {**sites[0], 'about': 'sites: три площадки, метры карты. Остальное в осях площадки: x вправо от ворот, z от дома. Пишет tools/work/build/build.py',
        'sites': sites, 'ground': [[-22, -22, 22, -22, 22, 22, -22, 22], [-36, 2, -22, 2, -22, 10, -36, 10]],  # второй кусок: выезд из ворот без деревьев и знаков
        'points': {'boss': [-15.5, GR, 13.9], 'gate': [-21, GR, 6], 'road': [-26, .1, 6], 'zone': [-2, GR, 6], 'zone_half': [3, 2], 'truck': [9, GR, 6, 90], 'forklift': [-8, GR, 12.4, 0], 'stock': [-15.5, GR, 12.6],
            'brick_pallet': [3.0, GR, .2], 'carry_to': [-9.5, GR, 1.0], 'sand': [4.6, GR, 16.4], 'sand_stand': [3.9, GR, 15.7], 'carry_stand': [-9.5, GR, 2.4], 'cement': [-1.4, GR, 16.6], 'water': [-.4, GR, 14.1], 'mixer': [1.6, 1.25, 15.2], 'mixer_use': [1.6, GR, 13.9], 'form': [20.2, GR, 1.0],
            'planks': [[3.4, 12.5], [20, 12.5], [20, 3.0]], 'jib': hinge, 'walls': [[x, GR, -2.6] for x in (-6.5, -.5, 2.5, 5.5, 8.5, 14.5)], 'paint': [[HX + x, FL, HZ + 7.16] for x in (-13.5, -10.5, -4.5, -1.5, 1.5, 4.5, 10.5, 13.5)],
            'crew': [[-8.5, GR, 15.0], [-6.5, GR, 15.0], [-.5, GR, 10.2], [4.5, GR, 11.0], [-12.0, GR, 10.5]], 'doors': [[HX - DOOR, GR, -2.6], [HX + DOOR, GR, -2.6]]},
        'stages': stages, 'solids': solids, 'solid': solids['camp'] + solids['fence']}
    json.dump(place, open(OUT / 'place.json', 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    json.dump({'parts': [], 'signs': []}, open(OUT / 'hide.json', 'w'))
    for i, st in enumerate(stages): print(i, 'треугольников', sum(parts[p].tris() for p in st), 'коробок', sum(len(solids.get(p, [])) for p in st))
    print({k: v.tris() for k, v in out.items()}, {k: v.tris() for k, v in far.items()})

if __name__ == '__main__': main()

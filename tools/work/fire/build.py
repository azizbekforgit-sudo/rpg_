#!/usr/bin/env python3
"""Пожарная часть: python tools/work/fire/build.py   пишет assets/work/fire/*.glb, place.json, hide.json
Оси здания: +z к улице (на юг), +x вправо вдоль фасада, если смотреть из здания наружу, это слева. Метры, земля y = 0.
Гараж x -9..21, z -13..1; пристройка x -21..-9; башня для рукавов сзади слева; учебная башня спереди слева."""
import json, math, pathlib, sys
ROOT = pathlib.Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / 'tools/korzinka/build'))
from kit import *
A.pack()  # белое пятно атласа: всё красим цветом вершин
OUT = ROOT / 'assets/work/fire'
FONT = 'C:/Windows/Fonts/arialbd.ttf'
PLACE = dict(x=-476.0, z=1200.0, yaw=20.0)
FL = .10
WALL, WALL2, PLINTH, RED, DRED = (232, 224, 208), (216, 206, 188), (120, 70, 62), (196, 34, 30), (142, 24, 24)
WHITE, GREY, DARK, STEEL, YEL = (242, 242, 238), (150, 150, 150), (54, 56, 62), (128, 134, 142), (240, 196, 40)
ASPH, CONC, GLASS, WOOD = (78, 78, 82), (150, 148, 142), (70, 100, 128), (150, 104, 62)
GATES = [-5.25, 2.25, 9.75, 17.25]
GH = 4.5
solid = []


def hit(c, s, yaw=0, pitch=0):
    solid.append([round(float(v), 3) for v in (*c, *s)] + [yaw] + ([pitch] if pitch else []))


def bx(m, x0, x1, y0, y1, z0, z1, color, mat='wall', solidly=False, skip=''):
    c, s = ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), (x1 - x0, y1 - y0, z1 - z0)
    m.box(mat, c, s, color, skip=skip)
    if solidly: hit(c, s)


def window(m, side, a, y, w=1.6, h=1.6, at=0.0, lit=False):
    """окно на стене. side: '+z' '-z' '+x' '-x'; a середина вдоль стены, at плоскость стены"""
    o = 1 if side[0] == '+' else -1
    def b(u0, u1, y0, y1, d0, d1, color, mat='wall'):
        lo, hi = sorted((at + o * d0, at + o * d1))
        if side[1] == 'z': bx(m, a + u0, a + u1, y0, y1, lo, hi, color, mat)
        else: bx(m, lo, hi, y0, y1, a + u0, a + u1, color, mat)
    b(-w / 2, w / 2, y, y + h, 0, .02, (250, 226, 160) if lit else GLASS, 'glass2')
    for u in (-w / 2, w / 2 - .08): b(u, u + .08, y, y + h, 0, .07, WHITE)
    b(-.04, .04, y, y + h, 0, .06, WHITE)
    for q in (y, y + h - .08, y + h * .68): b(-w / 2, w / 2, q, q + .08, 0, .07, WHITE)
    b(-w / 2 - .12, w / 2 + .12, y - .1, y, 0, .2, STEEL)      # подоконник
    b(-w / 2 - .1, w / 2 + .1, y + h, y + h + .14, 0, .1, WALL2)


def pipe(m, x, z, h):
    m.rod('metal', (x, .3, z), (x, h, z), .06, STEEL, 8); m.rod('metal', (x, .3, z), (x, .15, z + .25), .06, STEEL, 8)
    for y in (1.2, h * .5, h - .6): m.box('metal', (x, y, z), (.18, .05, .16), DARK)
    m.box('metal', (x, h + .06, z), (.3, .22, .24), STEEL)


def cond(m, x, y, z, side=1):
    m.box('wall', (x, y, z + side * .2), (.85, .58, .34), WHITE); m.lathe('metal', (x, y, z), [(.01, 0)] * 2, DARK, 4)
    for r in (.21, .15, .09): m.box('metal', (x - .12, y, z + side * .38), (r * 2, r * 2, .012), DARK if r != .15 else STEEL)
    m.box('metal', (x, y - .33, z + side * .18), (.8, .05, .36), DARK)


def wall_lamp(m, x, y, z):
    m.box('metal', (x, y, z + .06), (.16, .3, .12), DARK); m.box('glow', (x, y - .04, z + .16), (.2, .2, .12), (255, 236, 190))


def outside():
    m = Mesh()
    # двор, выезд, разметка
    bx(m, -22, 22, -.2, FL, -17, 17, ASPH); hit((0, FL - .25, 0), (44, .5, 34))
    bx(m, -9, 21, FL - .05, FL + .012, 1, 14.5, CONC, skip='d')
    for x in range(-6, 21, 3): bx(m, x - .02, x + .02, FL, FL + .016, 1, 14.5, (120, 118, 114), skip='d')
    bx(m, -10, 22, -.2, FL, 17, 20.5, ASPH); hit((6, FL - .25, 18.75), (32, .5, 3.5))
    m.box('wall', (6, -.05, 21.3), (32, .2, 1.7), ASPH, pitch=4); hit((6, -.05, 21.3), (32, .2, 1.7), 0, 4)
    for g in GATES:                                             # жёлтые рамки перед воротами
        for x in (g - 2.3, g + 2.3): bx(m, x - .07, x + .07, FL, FL + .02, 1.3, 12.6, YEL, skip='d')
        bx(m, g - 2.3, g + 2.3, FL, FL + .02, 12.46, 12.6, YEL, skip='d')
        for k in range(5): m.box('wall', (g - 1.8 + k * .9, FL + .01, 13.5), (.16, .02, 1.5), YEL, yaw=35, skip='d')
    for x in (-9.4, 21.4): bx(m, x - .1, x + .1, FL, FL + .16, 14.5, 17, GREY)
    # гараж
    bx(m, -9.3, 21.3, FL, .9, -13.3, -13, PLINTH, skip='d')
    T = .3
    def front(x0, x1): bx(m, x0, x1, FL, 7, 1 - T, 1, WALL, solidly=True); bx(m, x0 - .04, x1 + .04, FL, .9, .9, 1.06, PLINTH, skip='d')
    edges = [-9] + [v for g in GATES for v in (g - 2, g + 2)] + [21]
    for i in range(0, 10, 2): front(edges[i], edges[i + 1])
    bx(m, -9, 21, FL + GH, 7, 1 - T, 1, WALL, solidly=True)
    bx(m, -9, 21, FL, 7, -13, -13 + T, WALL, solidly=True)
    for x0, x1 in ((-9, -9 + T), (21 - T, 21)): bx(m, x0, x1, FL, 7, -13 + T, 1 - T, WALL, solidly=True)
    bx(m, -9.2, 21.2, 7, 7.18, -13.2, 1.2, STEEL); hit((6, 7.1, -6), (30.4, .22, 14.4))
    for z0, z1 in ((-13.2, -12.95), (.95, 1.2)): bx(m, -9.2, 21.2, 7.18, 7.75, z0, z1, RED)
    for x0, x1 in ((-9.2, -8.95), (20.95, 21.2)): bx(m, x0, x1, 7.18, 7.75, -12.95, .95, RED)
    bx(m, -9.06, 21.06, 4.95, 5.12, 1, 1.08, RED)              # пояс под вывеской
    for g in GATES:                                             # обрамление, козырёк, номер
        for x in (g - 2.12, g + 2): bx(m, x, x + .12, FL, FL + GH, 1, 1.12, DRED)
        bx(m, g - 2.12, g + 2.12, FL + GH, FL + GH + .14, 1, 1.12, DRED)
        for s in (-1, 1): bx(m, *sorted((g + s * 2.0, g + s * 2.35)), FL, .75, 1.12, 1.42, YEL); hit((g + s * 2.2, .4, 1.27), (.35, .7, .3))
        n = str(GATES.index(g) + 1); m.box('wall', (g, 6.62, 1.05), (.62, .56, .1), RED); text3d(m, 'wall', n, (g, 6.62, 1.1), 0, .34, .03, WHITE, FONT)
    text3d(m, 'wall', "YONG'IN XAVFSIZLIGI  ·  101", (6, 5.68, 1.0), 0, .72, .14, RED, FONT, side=DRED)
    for x in (-1.5, 6, 13.5): wall_lamp(m, x, 3.6, 1.06)
    for x in (-8.6, 20.6): pipe(m, x, 1.12, 7)
    for i in range(6): window(m, '-z', -6 + i * 4.8, 4.2, 2.2, 1.4, -13)
    for z in (-10.4, -6, -1.6): window(m, '+x', z, 4.2, 2.2, 1.4, 21)
    for x in (3, 13): bx(m, x - .5, x + .5, 7.18, 8.1, -6.5, -5.5, STEEL); bx(m, x - .6, x + .6, 8.1, 8.2, -6.6, -5.4, DARK)
    # пристройка: два этажа
    bx(m, -21, -9, FL, 7.3, -13, 1, WALL2, solidly=True); bx(m, -21.06, -9, FL, .9, -13.06, 1.06, PLINTH, skip='d')
    bx(m, -21.15, -8.95, 7.3, 7.46, -13.15, 1.15, STEEL)
    for a in ((-21.15, -8.95, -13.15, -12.95), (-21.15, -8.95, .95, 1.15), (-21.15, -20.95, -12.95, .95), (-9.15, -8.95, -12.95, .95)): bx(m, a[0], a[1], 7.46, 8.0, a[2], a[3], RED)
    bx(m, -21.05, -9, 3.72, 3.95, 1, 1.06, RED); bx(m, -21.06, -21, 3.72, 3.95, -13, 1, RED)
    for x in (-19, -11): window(m, '+z', x, 1.35, 1.7, 1.6, 1, lit=x == -11)
    for x in (-19, -16.3, -13.7, -11): window(m, '+z', x, 4.75, 1.5, 1.6, 1)
    for z in (-10.5, -7.5, -4.5, -1.5): window(m, '-x', z, 1.35, 1.6, 1.6, -21); window(m, '-x', z, 4.75, 1.6, 1.6, -21)
    for x in (-15.6, -12): window(m, '-z', x, 1.35, 1.6, 1.6, -13); window(m, '-z', x, 4.75, 1.6, 1.6, -13)
    bx(m, -16, -14, FL, 2.6, 1, 1.05, DRED); bx(m, -15.9, -15.03, .3, 2.5, 1.05, 1.1, (92, 58, 44)); bx(m, -14.97, -14.1, .3, 2.5, 1.05, 1.1, (92, 58, 44))
    for x in (-15.46, -14.54): bx(m, x - .22, x + .22, 1.5, 2.2, 1.1, 1.12, GLASS, 'glass2')
    for x in (-15.12, -14.88): m.rod('metal', (x, 1.1, 1.17), (x, 1.45, 1.17), .02, STEEL)
    for k, (y, z) in enumerate(((.3, 2.5), (.2, 2.9))): bx(m, -16.6 - k * .3, -13.4 + k * .3, FL, y, 1, z, GREY, solidly=True)
    bx(m, -16.7, -13.3, 2.85, 3.02, 1, 2.8, RED)
    for x in (-16.5, -13.5): m.rod('metal', (x, .3, 2.6), (x, 2.86, 2.6), .05, STEEL, 8)
    text3d(m, 'wall', "NAVBATCHI QISM", (-15, 3.3, 1.0), 0, .24, .06, DRED, FONT)
    wall_lamp(m, -16.4, 2.3, 1); wall_lamp(m, -13.6, 2.3, 1)
    cond(m, -17.6, 4.6, 1.02); cond(m, -12.3, 4.6, 1.02); cond(m, -17.4, 4.6, -13.02, -1)
    for x in (-20.7, -9.5): pipe(m, x, 1.14, 7.3)
    # башня для сушки рукавов, 15 м
    bx(m, -21, -17, FL, 13.2, -17, -13, WALL, solidly=True); bx(m, -21.06, -16.94, FL, .9, -17.06, -13, PLINTH, skip='d')
    for y in (6.9, 10.4): bx(m, -21.05, -16.95, y, y + .3, -17.05, -12.95, RED)
    for y in (8, 11.3):
        for side, a, at in (('+z', -19, -13), ('-x', -15, -21), ('-z', -19, -17), ('+x', -15, -17)): window(m, side, a, y, .7, 1.5, at)
    bx(m, -21.2, -16.8, 13.2, 13.4, -17.2, -12.8, STEEL)
    for x in (-20.9, -17.1):
        for z in (-16.9, -13.1): bx(m, x - .1, x + .1, 13.4, 14.8, z - .1, z + .1, DRED)
    bx(m, -21.1, -16.9, 13.4, 13.9, -17.1, -17.0, RED); bx(m, -21.1, -16.9, 13.4, 13.9, -13, -12.9, RED); bx(m, -21.1, -21, 13.4, 13.9, -17, -13, RED); bx(m, -17, -16.9, 13.4, 13.9, -17, -13, RED)
    m.lathe('wall', (-19, 14.8, -15), [(3.1, 0), (.05, 1.1)], DRED, 4)
    for x in (-19.8, -19.2, -18.6): m.rod('wall', (x, 14.7, -14.2), (x, 13.5, -14.0), .05, (222, 206, 160))
    m.rod('metal', (-19, 15.8, -15), (-19, 18, -15), .035, STEEL); m.ball('glow', (-19, 18.05, -15), .11, (255, 60, 40), 6, 4)
    training(m)
    # забор: столбы, цоколь, прутья. Спереди открыто
    def fence(a, b):
        a, b = np.array(a, float), np.array(b, float); d = b - a; L = np.linalg.norm(d); yaw = -math.degrees(math.atan2(d[1], d[0])); c = (a + b) / 2; n = max(1, round(L / 3.4))
        m.box('wall', (c[0], .25, c[1]), (L, .4, .22), WALL2, yaw); hit((c[0], 1, c[1]), (L, 2, .24), yaw)
        for y in (.7, 1.75): m.box('metal', (c[0], y, c[1]), (L, .05, .05), DRED, yaw)
        for i in range(n + 1): p = a + d * i / n; m.box('wall', (p[0], 1.05, p[1]), (.34, 2, .34), WALL); m.box('wall', (p[0], 2.09, p[1]), (.44, .1, .44), RED)
        for i in range(int(L / .28)): p = a + d * (i + .5) * .28 / L; m.box('metal', (p[0], 1.15, p[1]), (.03, 1.5, .03), DARK, yaw, skip='td')
    fence((-21.8, 16.8), (-21.8, -16.8)); fence((-16.6, -16.8), (21.8, -16.8)); fence((21.8, -16.8), (21.8, 16.8)); fence((-21.8, 16.8), (-12, 16.8))
    # щит с вёдрами и баграми
    x, z = -19, 1.12
    # гидрант
    hx, hz = -11.5, 7.5
    m.lathe('wall', (hx, FL, hz), [(.24, 0), (.24, .08), (.15, .1), (.15, .62), (.2, .64), (.2, .72), (.13, .84), (.02, .9)], RED, 10); m.rod('metal', (hx - .28, .62, hz), (hx + .28, .62, hz), .075, YEL, 8); m.rod('metal', (hx, .5, hz), (hx, .5, hz + .26), .09, YEL, 8); hit((hx, .55, hz), (.5, .9, .5))
    bx(m, hx - .7, hx + .7, FL, FL + .015, hz - .7, hz + .7, YEL, skip='d')
    # щит стоит на столбах у учебной башни
    sx, sz = -13.4, 15.6
    for q in (-1.15, 1.15): bx(m, sx + q - .05, sx + q + .05, FL, 2.4, sz - .05, sz + .05, WOOD)
    bx(m, sx - 1.2, sx + 1.2, .8, 2.3, sz - .11, sz - .05, RED, solidly=True); bx(m, sx - 1.3, sx + 1.3, 2.3, 2.42, sz - .3, sz + .1, DRED)
    for q in (-.85, -.45): m.lathe('wall', (sx + q, 1.0, sz - .3), [(.1, 0), (.16, .32)], (226, 60, 44), 10); m.lathe('wall', (sx + q, 1.3, sz - .3), [(.15, 0), (.01, .01)], DARK, 10)
    for q, l in ((.1, 1.3), (.35, 1.2)): m.rod('wall', (sx + q, .95, sz - .16), (sx + q, .95 + l, sz - .16), .025, WOOD); m.box('metal', (sx + q + .08, 2.1, sz - .16), (.2, .06, .05), DARK)
    bx(m, sx + .55, sx + 1.12, 1.05, 2.1, sz - .15, sz - .11, WHITE)   # доска рекорда: число пишет site.gd
    # лавка, клумба, урна
    bx(m, -20.6, -18.2, .5, .58, 5.0, 5.45, WOOD, solidly=True)
    for q in (-20.3, -18.5): bx(m, q - .05, q + .05, FL, .5, 5.05, 5.4, DARK)
    bx(m, -12.6, -9.6, FL, .4, 2.3, 3.2, WALL2, solidly=True); bx(m, -12.5, -9.7, .4, .44, 2.4, 3.1, (92, 66, 44))
    for i in range(9): m.ball('wall', (-12.3 + i * .3, .58, 2.6 + .3 * (i % 2)), .13, [(214, 60, 70), (246, 200, 70), (240, 240, 236)][i % 3], 5, 3); m.ball('wall', (-12.3 + i * .3, .46, 2.75), .15, (66, 118, 56), 5, 3)
    return m


TX, TZ, TW = -18.5, 11.5, 5.0                                    # учебная башня: середина и ширина


def training(m):
    x0, x1, z0, z1 = TX - TW / 2, TX + TW / 2, TZ - TW / 2, TZ + TW / 2
    C, t = (196, 170, 132), .25
    for f in range(3):
        y = FL + f * 3.0
        if f: bx(m, x0, x1, y - .2, y, z0, z1, CONC, solidly=True)
        for side in range(4):                                    # 0 +x, 1 -x, 2 +z, 3 -z. Проём 1,6; на земле с +x дверь
            low = 0 if f == 0 and side == 0 else .8
            for u0, u1, v0, v1 in ((-TW / 2, -.8, 0, 2.8), (.8, TW / 2, 0, 2.8), (-.8, .8, 0, low), (-.8, .8, 2.3, 2.8)):
                if v1 - v0 < .01: continue
                if side < 2: X = (x1 - t, x1) if side == 0 else (x0, x0 + t); bx(m, *X, y + v0, y + v1, TZ + u0, TZ + u1, C, solidly=True)
                else: Z = (z1 - t, z1) if side == 2 else (z0, z0 + t); bx(m, TX + u0, TX + u1, y + v0, y + v1, *Z, C, solidly=True)
            if low:                                              # закопчённая рама
                o = .02
                if side < 2: X = (x1, x1 + .06) if side == 0 else (x0 - .06, x0); [bx(m, *X, y + a, y + b, TZ - .95, TZ + .95, (70, 60, 54)) for a, b in ((.68, .8), (2.3, 2.42))]
                else: Z = (z1, z1 + .06) if side == 2 else (z0 - .06, z0); [bx(m, TX - .95, TX + .95, y + a, y + b, *Z, (70, 60, 54)) for a, b in ((.68, .8), (2.3, 2.42))]
        bx(m, x0 - .05, x1 + .05, y + 2.8, y + 3.0, z0 - .05, z1 + .05, RED if f % 2 == 0 else WHITE, solidly=f == 2)
    for a in ((x0, x1, z0, z0 + .15), (x0, x1, z1 - .15, z1), (x0, x0 + .15, z0, z1), (x1 - .15, x1, z0, z1)): bx(m, a[0], a[1], 9.1, 9.7, a[2], a[3], C, solidly=True)


def inside():
    m = Mesh()
    bx(m, -8.7, 20.7, FL - .05, FL + .012, -12.7, .7, (136, 140, 144), 'floor2', skip='d')
    for g in GATES:
        for x in (g - 2.2, g + 2.2): bx(m, x - .05, x + .05, FL, FL + .02, -11.2, .6, YEL, skip='d')
    for x0, x1, z0, z1 in ((-8.7, 20.7, -12.7, -12.68), (-8.7, -8.68, -12.7, .7), (20.68, 20.7, -12.7, .7)): bx(m, x0, x1, FL, 1.5, z0, z1, (92, 126, 116))
    bx(m, -8.7, 20.7, 6.86, 6.98, -12.7, .7, (226, 226, 222)); 
    for x in range(-6, 21, 5): bx(m, x - .12, x + .12, 6.5, 6.86, -12.7, .7, STEEL, 'metal')
    for x in (-3.5, 3.5, 10.5, 17.5):
        for z in (-9.5, -3): bx(m, x - .7, x + .7, 6.4, 6.48, z - .12, z + .12, (255, 250, 232), 'glow')
    # шкафчики с касками
    for i in range(12):
        x = 1.0 + i * .75
        bx(m, x, x + .7, FL, 1.95, -12.65, -12.1, (160, 44, 38) if i % 2 else (176, 52, 44)); bx(m, x + .06, x + .64, .3, 1.75, -12.1, -12.08, (60, 40, 40))
        m.box('wall', (x + .35, 1.05, -12.05), (.44, .95, .1), (58, 62, 74)); m.box('wall', (x + .35, .95, -11.995), (.46, .07, .02), (222, 226, 90))
        m.ball('wall', (x + .35, 2.08, -12.38), .17, (226, 40, 34) if i % 3 else WHITE, 8, 5); m.box('wall', (x + .35, 2.03, -12.36), (.44, .03, .5), (190, 30, 26))
    hit((5.35, 1, -12.38), (9.2, 1.9, .6))
    # антресоль, шест, лестница
    bx(m, -8.7, -6.2, 3.4, 3.6, -12.7, -5, CONC, solidly=True)
    for z in (-12.6, -10.6, -8.6): bx(m, -6.3, -6.24, 3.6, 4.6, z, z + .05, STEEL, 'metal')
    bx(m, -6.3, -6.24, 4.55, 4.62, -12.7, -8.55, STEEL, 'metal'); hit((-6.27, 4.1, -10.6), (.08, 1, 4.1))
    for z in (-12.3, -5.3): bx(m, -6.4, -6.2, FL, 3.4, z - .1, z + .1, DRED, solidly=True)
    m.rod('metal', (-5.7, FL, -7), (-5.7, 6.5, -7), .05, (220, 190, 90), 10); m.lathe('wall', (-5.7, FL, -7), [(.6, 0), (.6, .12), (.01, .13)], (40, 60, 90), 12)
    n = 14
    for i in range(n): bx(m, -8.65, -7.45, FL + i * 3.5 / n, FL + (i + 1) * 3.5 / n, -.2 - (i + 1) * 4.8 / n, -.2 - i * 4.8 / n, GREY if i % 2 else CONC)
    a = math.degrees(math.atan2(3.5, 4.8)); L = math.hypot(3.5, 4.8); hit((-8.05, FL + 1.75 - .1 / math.cos(math.radians(a)), -2.6), (1.2, .2, L), 0, round(a, 2))
    m.rod('metal', (-7.45, 1.05, -.2), (-7.45, 4.55, -5), .03, STEEL)
    for x, z in ((-8.2, -11.8), (-7.2, -11.8)): bx(m, x - .4, x + .4, 3.6, 4.05, z - .85, z + .85, (84, 96, 130)); bx(m, x - .35, x + .35, 4.05, 4.15, z - .8, z - .4, WHITE)
    # верстак, рукава, огнетушители, шины
    bx(m, 12, 15, .9, 1.0, -12.65, -11.9, WOOD); [bx(m, x, x + .1, FL, .9, -12.5, -12, DARK) for x in (12.05, 14.85)]; hit((13.5, .55, -12.28), (3, .9, .75))
    for i in range(5): m.lathe('wall', (12.4 + i * .55, 1.0, -12.25), [(.24, 0), (.24, .1), (.06, .11)], (214, 196, 150) if i % 2 else (196, 60, 48), 10)
    for i in range(4): m.lathe('wall', (16.2 + i * .4, FL, -12.3), [(.1, 0), (.1, .5), (.03, .6)], RED, 8)
    for i in range(4): m.lathe('wall', (19.8, FL + i * .3, -11.7), [(.35, 0), (.55, .05), (.55, .25), (.35, .3)], (34, 34, 38), 14)
    hit((19.8, .7, -11.7), (1.1, 1.2, 1.1))
    # карта и расписание
    bx(m, -4.6, -1.6, 1.6, 3.4, -12.7, -12.62, WHITE); bx(m, -4.5, -1.7, 1.7, 3.3, -12.62, -12.61, (206, 220, 190))
    for i in range(6): bx(m, -4.4 + i * .45, -4.32 + i * .45, 1.75, 3.25, -12.61, -12.6, (240, 214, 120)); bx(m, -4.45, -1.75, 1.85 + i * .25, 1.89 + i * .25, -12.61, -12.6, (250, 240, 220))
    bx(m, -3.1, -2.95, 2.4, 2.55, -12.6, -12.58, RED)
    # стена колокола
    bx(m, -1.75, -1.25, 2.95, 3.05, .3, .7, DRED); 
    return m


def panel(win):
    """одна полоса ворот 4 x 0,75 м, середина в нуле. Полосы по рельсам двигает site.gd"""
    m = Mesh(); bx(m, -2, 2, -.36, .36, -.04, .04, (214, 44, 38) if win else RED); bx(m, -2, 2, .355, .375, -.025, .025, DRED)
    for x in (-1.6, -.55, .5, 1.55): bx(m, x - .02, x + .02, -.28, .28, .04, .055, DRED)
    if win:
        for x in (-1.08, 0, 1.08): bx(m, x - .42, x + .42, -.24, .24, .04, .07, WHITE); bx(m, x - .36, x + .36, -.18, .18, .05, .08, GLASS, 'glass2')
    return m


def bell():
    m = Mesh(); m.lathe('metal', (0, -.42, 0), [(.26, 0), (.23, .05), (.17, .2), (.14, .32), (.05, .4), (.02, .42)], (214, 170, 70), 14); m.rod('metal', (0, -.45, 0), (0, -.1, 0), .025, DARK); m.ball('metal', (0, -.46, 0), .05, DARK, 6, 4); m.rod('wall', (.1, -.4, 0), (.1, -1.1, 0), .015, (230, 220, 200)); return m


def hat():
    """каска. Ноль на макушке, перёд -z, в метрах: диаметр головы 0,34"""
    m = Mesh(); m.lathe('wall', (0, -.15, 0), [(.2, 0), (.205, .05), (.18, .13), (.11, .19), (.01, .215)], (214, 34, 28), 14)
    m.lathe('wall', (0, -.16, .02), [(.2, .02), (.265, 0), (.2, .025)], (170, 24, 20), 14); m.box('wall', (0, -.04, 0), (.045, .2, .36), (240, 196, 40)); m.box('wall', (0, -.07, -.2), (.1, .1, .02), (240, 196, 40)); m.box('glass2', (0, -.18, -.21), (.3, .09, .015), (150, 190, 210)); return m


def doll():
    m = Mesh(); C = (214, 178, 120); m.box('wall', (0, 0, 0), (.36, .3, .5), C); m.box('wall', (0, 0, -.38), (.24, .24, .24), (232, 200, 150))
    for s in (-1, 1): m.box('wall', (s * .25, 0, .02), (.12, .14, .46), (90, 110, 150)); m.box('wall', (s * .1, 0, .5), (.14, .16, .5), (60, 66, 84))
    m.box('wall', (0, .16, 0), (.3, .01, .1), RED); return m


def hose():
    m = Mesh(); [m.lathe('wall', (0, i * .06, 0), [(.08, 0), (.3 - .02 * i, 0), (.3 - .02 * i, .05), (.08, .05)], (222, 206, 160), 14) for i in range(2)]; m.rod('metal', (.28, .06, 0), (.5, .06, .1), .04, STEEL, 8); return m


def sounds():
    """колокол, мотор ворот, хлопки, шипение: из синусов и шума"""
    import wave
    R = 22050; rng = np.random.default_rng(5)
    def save(name, y):
        y = np.clip(y, -1, 1)
        with wave.open(str(OUT / name), 'wb') as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(R); w.writeframes((y * 26000).astype('<i2').tobytes())
    t = np.arange(int(R * 3.2)) / R; y = np.zeros_like(t)
    for k in range(6):
        u = t - k * .42; on = u > 0; y += np.where(on, sum(a * np.sin(2 * np.pi * f * u) * np.exp(-np.maximum(u, 0) * d) for f, a, d in ((880, .3, 3), (1764, .2, 4.5), (2390, .14, 6), (3300, .08, 9))), 0)
    save('bell.wav', y * .8)
    t = np.arange(int(R * 1.6)) / R; n = rng.normal(0, 1, len(t)); n = np.convolve(n, np.ones(9) / 9, 'same')
    save('gate.wav', (np.sin(2 * np.pi * 74 * t) * .3 + n * .3 * (np.sin(2 * np.pi * 11 * t) > .3)) * np.minimum(1, np.minimum(t, 1.6 - t) * 12))
    t = np.arange(int(R * 3)) / R; y = np.zeros_like(t)
    for _ in range(110):
        a = int(rng.uniform(0, 2.8) * R); L = int(R * .03); v = rng.normal(0, 1, L) * np.exp(-np.arange(L) / (R * .006)); y[a:a + L] += v[:len(y) - a] * rng.uniform(.1, .3)
    save('clap.wav', y * np.minimum(1, (3 - t) * 1.5))
    t = np.arange(int(R * 1.1)) / R; n = np.diff(rng.normal(0, 1, len(t) + 1)); save('hiss.wav', n * .25 * np.exp(-t * 3.5))


def far():
    m = Mesh()
    for a in ((-9, 21, 0, 7.7, -13, 1, WALL), (-21, -9, 0, 7.9, -13, 1, WALL2), (-21, -17, 0, 13.4, -17, -13, WALL), (-21, -16, 0, 9.6, 9, 14, (196, 170, 132))): bx(m, *a, skip='d')
    bx(m, -22, 22, .02, FL, -17, 17, ASPH, skip='d')
    bx(m, -9.2, 21.2, 7.2, 7.75, .9, 1.2, RED, skip='bd'); m.lathe('wall', (-19, 13.4, -15), [(3.1, 0), (.05, 2)], DRED, 4)
    for g in GATES: m.quad('wall', (g - 2, FL, 1.03), (g + 2, FL, 1.03), (g + 2, 4.6, 1.03), (g - 2, 4.6, 1.03), RED)
    for x in (-19, -16.3, -13.7, -11): m.quad('wall', (x - .75, 4.75, 1.03), (x + .75, 4.75, 1.03), (x + .75, 6.35, 1.03), (x - .75, 6.35, 1.03), GLASS)
    return m


if __name__ == '__main__':
    OUT.mkdir(parents=True, exist_ok=True)
    sounds(); o, i = outside(), inside(); f = far()
    glb(OUT / 'outside.glb', dict(outside=o)); glb(OUT / 'inside.glb', dict(inside=i)); glb(OUT / 'far.glb', dict(far=f))
    glb(OUT / 'parts.glb', dict(panel=panel(False), panel_win=panel(True), bell=bell(), hat_fire=hat(), doll=doll(), hose=hose()))
    pts = dict(gates=[[g, FL, .6] for g in GATES], gate_high=GH, boss=[-1.5, FL, 2.7], bell=[-1.5, 2.95, .5], record=[-13.4 + .83, 1.58, 15.6 - .155], pole=[-5.7, -7],
               drill=dict(start=[-13.5, FL, 9.5], hose=[-14.2, FL, 13.2], foot=[-11.6, FL, 11.5], top=[-17.2, FL + 6.0, 11.5], doll=[-19.6, FL + 6.0, 11.5], finish=[-12.6, FL, 8.8]),
               lamps=[[-15, 2.6, 2.4], [-1.5, 3.6, 1.8], [6, 3.6, 1.8], [13.5, 3.6, 1.8]], decor=[[9.75, FL, -6.2, 180], [17.25, FL, -6.2, 180]], exit=[4, FL, 19])
    json.dump(dict(**PLACE, ground=[[-22, -17, 22, -17, 22, 21, -10, 21, -10, 17, -22, 17]], solid=solid, points=pts), open(OUT / 'place.json', 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
    json.dump(dict(parts=[], signs=[]), open(OUT / 'hide.json', 'w'))
    print('треугольников: снаружи', o.tris(), 'внутри', i.tris(), 'издали', f.tris(), 'стен', len(solid))

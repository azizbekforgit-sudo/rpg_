#!/usr/bin/env python3
"""Участок: модели и place.json в assets/work/police.   python tools/work/police/build.py
Оси здания: +z к улице А. Навои, +x на север, метры. Середина между двумя корпусами. Нужны пакеты trimesh, fonttools, mapbox_earcut."""
import json, math, pathlib, random, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = pathlib.Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tools/korzinka/build"))
import kit
from kit import A, Mesh, glb, rot, text3d

OUT = ROOT / "assets/work/police"
FONT = "C:/Windows/Fonts/arialbd.ttf"
X, Z, YAW = -514.0, 969.6, 111.179      # место на карте
FL, TOP = .9, 10.5                      # пол первого этажа, верх стен
WALL, BLUE, DBLUE, WHITE = (238, 233, 220), (44, 88, 150), (30, 56, 104), (246, 246, 243)
GREY, DARK, STEEL, STONE = (168, 172, 176), (52, 56, 62), (196, 202, 208), (188, 184, 176)
ASPH, GREEN = (92, 94, 98), (104, 142, 74)
WX0, WX1, WZ = 2.5, 33.5, 6.5           # корпус: |x| от и до, половина глубины
RX0, RX1, RZ = -27.3, -8.7, -3.3        # дежурная часть внутри корпуса A
DOOR, CEIL = -18.0, 4.1
GATE = (5.2, 12.4)                      # ворота для машин
FX, FZ = 34.3, 24.5                     # забор
random.seed(5)
solid = []


def hit(c, s, yaw=0, pitch=None):
    solid.append([round(float(v), 3) for v in (*c, *s)] + [yaw] + ([] if pitch is None else [round(pitch, 2)]))


# ---------- картинки ----------
def text(d, box, s, ink, spacing=4):
    n = 200
    while n > 8:
        f = ImageFont.truetype(FONT, n)
        b = d.multiline_textbbox((0, 0), s, font=f, align="center", spacing=spacing)
        if b[2] - b[0] <= box[2] - box[0] and b[3] - b[1] <= box[3] - box[1]:
            break
        n -= 2
    d.multiline_text(((box[0] + box[2] - b[0] - b[2]) / 2, (box[1] + box[3] - b[1] - b[3]) / 2), s, font=f, fill=ink, align="center", spacing=spacing)


def star(d, x, y, r, ink):
    d.polygon([(x + math.sin(k * math.pi / 5) * r * (1 if k % 2 == 0 else .42), y - math.cos(k * math.pi / 5) * r * (1 if k % 2 == 0 else .42)) for k in range(10)], fill=ink)


def sign(name, w, h, bg, s, ink=(255, 255, 255), mark=False):
    im = Image.new("RGB", (w * 2, h * 2), bg)
    d = ImageDraw.Draw(im)
    x0 = 0
    if mark:
        star(d, h, h, h * .7, (246, 206, 80))
        x0 = h * 1.8
    text(d, (x0 + w * .06, h * .22, w * 1.94, h * 1.78), s, ink)
    A.add(name, im.resize((w, h), Image.LANCZOS))


def pictures():
    sign("kpp", 200, 60, DBLUE, "NAZORAT PUNKTI")
    sign("stop", 90, 90, (200, 30, 40), "STOP")
    sign("navbatchi", 460, 70, DBLUE, "NAVBATCHILIK QISMI", mark=True)
    sign("hours", 150, 190, (240, 240, 238), "24 SOAT\n\n102", DBLUE)
    sign("exit", 160, 60, (30, 140, 70), "CHIQISH")
    # стенд «Разыскиваются»: силуэты, без настоящих лиц
    im = Image.new("RGB", (640, 380), (236, 232, 220))
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, 640, 70), fill=(176, 34, 40))
    text(d, (30, 8, 610, 60), "QIDIRUVDA", (255, 255, 255))
    for i in range(8):
        x, y = 22 + i % 4 * 152, 84 + i // 4 * 146
        d.rectangle((x, y, x + 138, y + 134), fill=(252, 252, 250), outline=(120, 120, 120), width=2)
        c = random.choice([(150, 160, 172), (170, 160, 150), (146, 156, 150)])
        d.rectangle((x + 24, y + 8, x + 114, y + 98), fill=c)
        d.ellipse((x + 48, y + 18, x + 90, y + 66), fill=(74, 78, 86))
        d.pieslice((x + 34, y + 62, x + 104, y + 134), 180, 360, fill=(74, 78, 86))
        d.rectangle((x + 24, y + 98, x + 114, y + 102), fill=(252, 252, 250))
        for k in range(2):
            d.rectangle((x + 24, y + 106 + k * 11, x + 114 - k * 26, y + 111 + k * 11), fill=(130, 130, 130))
    A.add("wanted", im)
    # карта города из настоящих дорог
    g = json.loads((ROOT / "assets/data/road_graph.json").read_text(encoding="utf-8"))
    n = [(q[0] * .28, q[1] * .28) for q in g["nodes"]]
    off = 1 if max(max(q[0], q[1]) for q in g["links"]) >= len(n) else 0
    im = Image.new("RGB", (560, 400), (222, 230, 214))
    d = ImageDraw.Draw(im)
    big = ("primary", "secondary", "trunk")
    for main in (False, True):
        for q in g["links"]:
            if (str(q[-1]).startswith(big)) != main:
                continue
            a, b = n[q[0] - off], n[q[1] - off]
            p = [(280 + v[0] / 6.4, 200 + v[1] / 6.4) for v in (a, b)]
            d.line(p, fill=(232, 160, 60) if main else (255, 255, 255), width=4 if main else 1)
    star(d, 280 + X / 6.4, 200 + Z / 6.4, 13, (200, 30, 40))
    d.rectangle((0, 0, 559, 399), outline=(90, 70, 50), width=6)
    A.add("map", im)
    im = Image.new("RGB", (220, 130), (246, 246, 246))
    d = ImageDraw.Draw(im)
    for i, c in enumerate(((60, 150, 210), (246, 246, 246), (70, 160, 80))):
        d.rectangle((0, i * 44, 220, i * 44 + 42), fill=c)
    A.add("flag", im)
    im = Image.new("RGB", (160, 110), (20, 34, 52))
    d = ImageDraw.Draw(im)
    for i in range(6):
        d.rectangle((10, 12 + i * 16, 40 + i * 17 % 90, 19 + i * 16), fill=(90, 200, 150) if i % 2 else (120, 170, 230))
    A.add("screen", im)
    return A.pack()


# ---------- снаружи ----------
class Side:
    """плоскость фасада: u вдоль, y вверх, d наружу"""
    def __init__(s, m, at, yaw):
        s.m, s.at, s.R, s.yaw = m, np.array([at[0], 0, at[1]], float), rot(yaw), yaw

    def p(s, u, y, d):
        return s.at + s.R @ np.array([u, y, d], float)

    def box(s, mat, u, y, d, w, h, t, color, **k):
        s.m.box(mat, s.p(u, y, d), (w, h, t), color, s.yaw, **k)

    def window(s, u, y, w, h, lit, bars=False, open_=False):
        """рама, стекло, импост, подоконник"""
        if not open_:
            s.box("winlit" if lit else "window", u, y, .01, w, h, .06, (60, 78, 98), skip="blrtd")
        for du in (-w / 2, w / 2):
            s.box("store", u + du, y, .05, .09, h + .09, .14, WHITE, skip="bd")
        for dy in (-h / 2, h / 2):
            s.box("store", u, y + dy, .05, w, .09, .14, WHITE, skip="blr")
        s.box("store", u + w * .16, y, .05, .06, h, .08, WHITE, skip="btd")
        s.box("store", u - w * .17, y + h * .22, .05, w * .66, .05, .08, WHITE, skip="blr")
        s.box("store", u, y - h / 2 - .09, .13, w + .3, .07, .3, (206, 206, 202), skip="b")
        if bars:
            for i in range(6):
                s.m.rod("metal", s.p(u - w / 2 + w * (i + .5) / 6, y - h / 2, .2), s.p(u - w / 2 + w * (i + .5) / 6, y + h / 2, .2), .013, WHITE, 3)
            for dy in (-h * .3, h * .3):
                s.m.rod("metal", s.p(u - w / 2, y + dy, .2), s.p(u + w / 2, y + dy, .2), .013, WHITE, 3)


def facade(m, at, yaw, width, bays, room=False, bars=True):
    """стена одного корпуса: низ, пояса, окна. room: тут настоящие проёмы дежурной части"""
    f = Side(m, at, yaw)
    step = width / bays
    rows = (FL + 1.75, 5.75, 8.75)
    f.box("store", 0, 5.25, -.15, width, TOP, .3, WALL, skip="blrtd") if not room else None
    if room:
        f.box("store", 0, (CEIL + TOP) / 2, -.15, width, TOP - CEIL, .3, WALL, skip="blrt")
        open_ = [(DOOR - at[0], 2.4, FL, FL + 2.6)]
        for i in range(bays):
            u = -width / 2 + step * (i + .5)
            if RX0 < at[0] + u < RX1 and abs(at[0] + u - DOOR) > 2.6:
                open_.append((u, 1.5, rows[0] - .85, rows[0] + .85))
        x = -width / 2
        for u, w, y0, y1 in sorted(open_) + [(width / 2, 0, 0, 0)]:
            a, b = x, u - w / 2
            if b > a:
                f.box("store", (a + b) / 2, CEIL / 2, -.15, b - a, CEIL, .3, WALL, skip="td")
            if w:
                f.box("store", u, (y1 + CEIL) / 2, -.15, w, CEIL - y1, .3, WALL, skip="lrt")
                if y0 > FL:
                    f.box("store", u, y0 / 2, -.15, w, y0, .3, WALL, skip="lrd")
                    f.box("glass", u, rows[0], -.1, w, 1.7, .04, (150, 180, 200))
                else:
                    f.box("store", u, y0 / 2, -.15, w, y0, .3, STONE, skip="lrd")
            x = u + w / 2
    f.box("store", 0, .42, .05, width + .1, .84, .16, DBLUE, skip="bd") if not room else None
    if room:
        for a, b in ((-width / 2, DOOR - at[0] - 4), (DOOR - at[0] + 4, width / 2)):
            f.box("store", (a + b) / 2, .42, .05, b - a, .84, .16, DBLUE, skip="bd")
    f.box("store", 0, 4.18, .05, width + .1, .16, .12, WHITE, skip="b")
    f.box("store", 0, TOP - .45, .06, width + .14, .7, .16, BLUE, skip="bt")
    f.box("store", 0, TOP - .86, .05, width + .1, .1, .12, WHITE, skip="b")
    for i in range(bays):
        u = -width / 2 + step * (i + .5)
        for k, y in enumerate(rows):
            x = at[0] + u
            if room and k == 0 and abs(x - DOOR) < 2.6:
                continue
            live = room and k == 0 and RX0 < x < RX1
            f.window(u, y, 1.5, 1.7, random.random() < .3, bars and k == 0, live)
            if k and random.random() < .33:                  # кондиционер под окном
                f.box("store", u + .55, y - 1.32, .28, .84, .56, .36, (228, 228, 224), skip="b")
                f.box("store", u + .42, y - 1.32, .465, .46, .46, .02, (120, 124, 128), skip="bdlrt")
    for i in range(bays + 1):                                # лопатки между окнами
        f.box("store", -width / 2 + step * i, (4.26 + TOP - .9) / 2, .04, .34, TOP - .9 - 4.26, .1, (228, 220, 202), skip="btd")
    for u in (-width / 2 + .18, width / 2 - .18):            # водостоки
        m.rod("metal", f.p(u, .25, .22), f.p(u, TOP, .22), .055, WHITE, 6)
        f.box("metal", u, TOP - .02, .24, .26, .22, .24, WHITE)
    return f


def lamp_wall(m, x, y, z, s=1):
    m.box("store", (x, y, z + .06 * s), (.12, .3, .12), DARK)
    m.box("lamp", (x, y - .02, z + .2 * s), (.2, .34, .18), (255, 236, 190))


def building():
    m = Mesh()
    W = WX1 - WX0
    for s in (-1, 1):
        cx = s * (WX0 + WX1) / 2
        facade(m, (cx, WZ), 0, W, 10, room=s < 0)
        facade(m, (cx, -WZ), 180, W, 10)
        facade(m, (s * WX1, 0), 90 * s, WZ * 2, 4)
        # торец к переходу глухой: окна рядом со стеклом выглядят криво
        f = Side(m, (s * WX0, 0), -90 * s)
        f.box("store", 0, 5.25, -.15, WZ * 2, TOP, .3, WALL, skip="blrtd")
        f.box("store", 0, .42, .05, WZ * 2, .84, .16, DBLUE, skip="bd")
        f.box("store", 0, TOP - .45, .06, WZ * 2 + .14, .7, .16, BLUE, skip="bt")
        # крыша, парапет, техника
        m.box("store", (cx, TOP + .02, 0), (W, .1, WZ * 2), (142, 144, 146), skip="d")
        for z in (-WZ, WZ):
            m.box("store", (cx, TOP + .25, z), (W + .5, .5, .4), WHITE)
        for x in (s * WX0, s * WX1):
            m.box("store", (x, TOP + .25, 0), (.4, .5, WZ * 2), WHITE)
        for i in range(3):
            x = cx - 9 + i * 8.6
            m.box("store", (x, TOP + .55, -2.4), (1.5, .95, 1.0), (208, 210, 208), skip="d")
            m.lathe("store", (x, TOP + 1.03, -2.4), [(.4, 0), (.4, .06), (.001, .06)], DARK, 10)
        m.box("store", (cx + s * 11, TOP + 1.1, 2.2), (3, 2.1, 2.6), WALL, skip="d")
        m.box("store", (cx + s * 11, TOP + 2.2, 2.2), (3.4, .16, 3.0), (120, 122, 126))
    # переход между корпусами: второй этаж, снизу проезд пешком
    m.box("store", (0, 4.2, 0), (WX0 * 2, .35, 4.4), (214, 208, 194))
    m.box("store", (0, 7.45, 0), (WX0 * 2, .4, 4.6), BLUE)
    for s in (-1, 1):
        m.box("window", (0, 5.85, s * 2.1), (WX0 * 2, 2.9, .06), (76, 100, 124), skip="lrtd")
        for x in (-1.66, 0, 1.66):
            m.box("metal", (x, 5.85, s * 2.15), (.09, 2.9, .1), WHITE)
        m.box("metal", (0, 5.1, s * 2.15), (WX0 * 2, .07, .1), WHITE)
        for x in (-2.2, 2.2):
            m.box("store", (x, 2.05, s * 1.9), (.4, 4.1, .4), WHITE)
            hit((x, 2.05, s * 1.9), (.4, 4.1, .4))
    m.box("lamp", (0, 4.0, 0), (.9, .05, .3), (255, 240, 205))
    hit((0, 5.85, 0), (WX0 * 2, 3.6, 4.5))
    porch(m)
    # стены корпусов
    zc = (RZ - WZ) / 2
    hit((-18, (CEIL + TOP) / 2 + .1, 0), (W, TOP - CEIL + .2, WZ * 2))
    hit(((-WX1 + RX0) / 2, CEIL / 2, 0), (RX0 + WX1, CEIL, WZ * 2))
    hit(((RX1 - WX0) / 2, CEIL / 2, 0), (-WX0 - RX1, CEIL, WZ * 2))
    hit((-18, CEIL / 2, zc), (RX1 - RX0, CEIL, RZ + WZ))
    hit((-18, FL / 2, 1.6), (RX1 - RX0, FL, WZ - RZ))
    for a, b in ((RX0, DOOR - 1.2), (DOOR + 1.2, RX1)):
        hit(((a + b) / 2, (FL + CEIL) / 2, WZ - .15), (b - a, CEIL - FL, .3))
    hit((DOOR, (FL + 2.6 + CEIL) / 2, WZ - .15), (2.4, CEIL - FL - 2.6, .3))
    hit((18, TOP / 2 + .2, 0), (W, TOP + .4, WZ * 2))
    return m


def porch(m):
    x0, x1, z1 = DOOR - 4, DOOR + 4, WZ + 3.0
    m.box("store", (DOOR, FL / 2, (WZ + z1) / 2), (8, FL, 3.0), STONE, skip="bd")
    hit((DOOR, FL / 2, (WZ + z1) / 2), (8, FL, 3.0))
    for i in range(6):                                       # шесть ступеней
        y = FL - .15 * i
        m.box("store", (DOOR, y / 2 - .0, z1 + .32 * i + .16), (8, y - .001 * i, .34), (204, 200, 192) if i % 2 else (196, 192, 184), skip="bd")
    run, pitch = 1.92, math.degrees(math.atan2(FL, 1.92))
    n = np.array([0, math.cos(math.radians(pitch)), math.sin(math.radians(pitch))])
    c = np.array([DOOR, FL / 2, z1 + run / 2]) - n * .15
    hit(c, (8, .3, math.hypot(FL, run)), 0, pitch)
    for x in (x0 + .35, DOOR - 1.75, DOOR + 1.75, x1 - .35): # колонны
        z = z1 - .45
        m.lathe("store", (x, FL, z), [(.34, 0), (.34, .18), (.24, .26), (.22, 3.1), (.33, 3.22), (.33, 3.36)], WHITE, 14)
        hit((x, FL + 1.7, z), (.46, 3.4, .46))
    m.box("store", (DOOR, FL + 3.72, (WZ + z1) / 2 + .15), (8.9, .74, 3.5), BLUE, skip="b")
    m.box("store", (DOOR, FL + 4.13, (WZ + z1) / 2 + .15), (9.2, .1, 3.8), WHITE, skip="b")
    m.box("store", (DOOR, FL + 3.32, (WZ + z1) / 2 + .15), (8.8, .06, 3.4), WHITE)
    m.box("lamp", (DOOR, FL + 3.27, WZ + 1.6), (3.2, .05, .3), (255, 244, 214))
    text3d(m, "glowtext", "ICHKI ISHLAR BOSHQARMASI", (DOOR, FL + 3.72, z1 + .42), 0, .36, .05, (255, 255, 255), FONT)
    for x in (DOOR - 1.32, DOOR + 1.32):                     # портал двери
        m.box("store", (x, FL + 1.34, WZ + .06), (.24, 2.68, .3), DBLUE)
    m.box("store", (DOOR, FL + 2.72, WZ + .06), (2.9, .24, .3), DBLUE)
    for s in (-1, 1):
        lamp_wall(m, DOOR + s * 1.95, FL + 2.2, WZ)
        for z in (WZ + .1, z1, z1 + 1.9):                    # перила
            y = FL if z <= z1 else .02
            m.rod("metal", (DOOR + s * 3.94, y, z), (DOOR + s * 3.94, y + .95, z), .028, STEEL)
        for h in (.5, .95):
            m.rod("metal", (DOOR + s * 3.94, FL + h, WZ + .1), (DOOR + s * 3.94, FL + h, z1), .025, STEEL)
            m.rod("metal", (DOOR + s * 3.94, FL + h, z1), (DOOR + s * 3.94, h + .02, z1 + 1.9), .025, STEEL)
        hit((DOOR + s * 3.94, FL + .5, WZ + 1.5), (.08, 1, 3.0))
    m.quad("store", (DOOR + 1.6, FL + 1.1, WZ + .02), (DOOR + 2.3, FL + 1.1, WZ + .02), (DOOR + 2.3, FL + 1.95, WZ + .02), (DOOR + 1.6, FL + 1.95, WZ + .02), art="hours")


def yard():
    m = Mesh()
    h = .1
    m.box("store", (0, h / 2, (WZ + FZ) / 2 + .1), (FX * 2, h, FZ - WZ + .4), ASPH, skip="d")
    m.box("store", (0, h / 2, 0), (WX0 * 2, h, WZ * 2), ASPH, skip="d")
    hit((0, 0, (WZ + FZ) / 2 + .1), (FX * 2, h * 2, FZ - WZ + .4))
    gm = sum(GATE) / 2
    # выезд до дороги поверх тротуара
    w = GATE[1] - GATE[0] - .4
    prof = [(FZ, h), (26.0, .3), (32.9, .36), (34.2, .19)]
    for (z0, y0), (z1, y1) in zip(prof, prof[1:]):
        m.quad("store", (gm - w / 2, y1, z1), (gm + w / 2, y1, z1), (gm + w / 2, y0, z0), (gm - w / 2, y0, z0), ASPH)
        for s in (-1, 1):
            q = [(gm + s * w / 2, 0, z1), (gm + s * w / 2, 0, z0), (gm + s * w / 2, y0, z0), (gm + s * w / 2, y1, z1)]
            m.quad("store", *(q if s > 0 else [q[1], q[0], q[3], q[2]]), (150, 150, 148))
        p = math.degrees(math.atan2(y0 - y1, z1 - z0))
        hit((gm, (y0 + y1) / 2 - .1, (z0 + z1) / 2), (w, .2, math.hypot(z1 - z0, y1 - y0)), 0, p)
    # разметка стоянки на шесть машин
    for i in range(7):
        m.box("store", (14.5 + 3 * i, h + .006, 10.4), (.12, .012, 5.2), WHITE, skip="d")
    for i in range(6):
        m.box("store", (16 + 3 * i, h + .06, 7.75), (1.9, .12, .18), (236, 200, 60), skip="d")
    for z in (15.5, 18.5, 21.5):                             # стрелка выезда
        m.box("store", (gm, h + .006, z), (.14, .012, 1.6), WHITE, skip="d")
    # газон с бордюром и живой изгородью, дорожка к калитке между ними
    for x0, x1 in ((-33, -21.2), (-14.8, -2.6)):
        z0, z1 = 14.2, 23.4
        m.box("store", ((x0 + x1) / 2, h + .06, (z0 + z1) / 2), (x1 - x0, .12, z1 - z0), (200, 198, 190), skip="d")
        m.box("store", ((x0 + x1) / 2, h + .075, (z0 + z1) / 2), (x1 - x0 - .3, .12, z1 - z0 - .3), GREEN, skip="d")
        m.box("store", ((x0 + x1) / 2, h + .42, z1 - .6), (x1 - x0 - 1.2, .6, .6), (70, 110, 56), skip="d")
        hit(((x0 + x1) / 2, h + .4, z1 - .6), (x1 - x0 - 1.2, .8, .6))
        for i in range(5):
            x = x0 + (x1 - x0) * (i + .5) / 5
            m.ball("store", (x, h + .34, z0 + 1.1), .4, [(96, 134, 66), (196, 70, 80), (222, 180, 70)][i % 3], 7, 4)
    for x in (-20.4, -15.6):                                 # скамейки у дорожки
        m.box("store", (x, h + .46, 18), (.46, .07, 2.0), (150, 100, 60))
        for z in (17.2, 18.8):
            m.box("store", (x, h + .22, z), (.4, .44, .1), DARK)
        hit((x, h + .25, 18), (.46, .5, 2.0))
    # флагштоки
    for x in (DOOR - 6.6, DOOR + 6.6):
        z = 12.6
        m.box("store", (x, h + .2, z), (1.1, .4, 1.1), STONE, skip="d")
        m.rod("metal", (x, h, z), (x, 9.4, z), .06, STEEL, 8)
        m.ball("metal", (x, 9.45, z), .12, (230, 196, 90), 8, 5)
        hit((x, 1.6, z), (.3, 3.2, .3))
        for a, b in (((0, 0), (1.1, .06)), ((1.1, .06), (2.2, -.05))):   # флаг с одной складкой
            u = A.uv("flag")
            t0, t1 = a[0] / 2.2, b[0] / 2.2
            uv = [(u[0] + (u[2] - u[0]) * t, v) for t, v in ((t0, u[3]), (t1, u[3]), (t1, u[1]), (t0, u[1]))]
            q = [(x + .06 + a[0], 7.95, z + a[1]), (x + .06 + b[0], 7.95, z + b[1]), (x + .06 + b[0], 9.25, z + b[1]), (x + .06 + a[0], 9.25, z + a[1])]
            m.quad("store", *q, uv=uv)
            m.quad("store", q[1], q[0], q[3], q[2], uv=[uv[1], uv[0], uv[3], uv[2]])
    # стенд «Qidiruvda»
    x, z = -28.5, 11.6
    for dx in (-1.75, 1.75):
        m.box("store", (x + dx, h + 1.15, z), (.1, 2.3, .1), DARK)
    m.box("store", (x, h + 1.35, z), (3.5, 1.9, .08), (90, 94, 100))
    m.quad("store", (x - 1.62, h + .45, z + .05), (x + 1.62, h + .45, z + .05), (x + 1.62, h + 2.25, z + .05), (x - 1.62, h + 2.25, z + .05), art="wanted")
    m.box("store", (x, h + 2.42, z + .1), (3.9, .08, .7), BLUE)
    hit((x, 1.2, z), (3.6, 2.4, .2))
    # мачта связи
    x, z, H = 32.3, 21.5, 17.0
    for i in range(4):
        a, b = [(-1, -1), (1, -1), (1, 1), (-1, 1)][i], [(1, -1), (1, 1), (-1, 1), (-1, -1)][i]
        m.rod("metal", (x + a[0] * .7, h, z + a[1] * .7), (x + a[0] * .16, H, z + a[1] * .16), .05, (214, 70, 60), 4)
        for k in range(8):
            r0, r1 = .7 - .54 * k / 8, .7 - .54 * (k + 1) / 8
            y0, y1 = H * k / 8, H * (k + 1) / 8
            c = (240, 240, 238) if k % 2 else (214, 70, 60)
            m.rod("metal", (x + a[0] * r0, max(y0, h), z + a[1] * r0), (x + b[0] * r1, y1, z + b[1] * r1), .024, c, 3)
            m.rod("metal", (x + a[0] * r1, y1, z + a[1] * r1), (x + b[0] * r1, y1, z + b[1] * r1), .024, c, 3)
    m.rod("metal", (x, H, z), (x, H + 2.6, z), .04, WHITE, 5)
    m.box("lamp", (x, H + .1, z), (.2, .2, .2), (255, 70, 50))
    for y in (13.2, 15.2):
        m.lathe("store", (x + .5, y, z), [(.001, 0), (.42, .05), (.42, .2), (.001, .2)], WHITE, 12)
    hit((x, 1.6, z), (1.7, 3.2, 1.7))
    # фонари двора
    for x, z in ((-1.6, 13), (13.4, 14.6), (31, 14.6), (-32.6, 13)):
        m.rod("metal", (x, h, z), (x, 4.6, z), .06, DARK, 6)
        m.box("lamp", (x, 4.6, z), (.36, .3, .36), (255, 236, 196))
        m.box("store", (x, 4.8, z), (.5, .08, .5), DARK)
        hit((x, 1.5, z), (.2, 3, .2))
    fence(m)
    booth(m)
    return m


def fence(m):
    gate_walk = (DOOR - 1.4, DOOR + 1.4)
    lines = [((-FX, FZ), (gate_walk[0], FZ)), ((gate_walk[1], FZ), (.2, FZ)), ((GATE[1], FZ), (FX, FZ)),
             ((-FX, FZ), (-FX, 3)), ((FX, 3), (FX, FZ)), ((-FX, 3), (-WX1, 3)), ((WX1, 3), (FX, 3))]
    for a, b in lines:
        a, b = np.array(a, float), np.array(b, float)
        L = np.linalg.norm(b - a)
        u, yaw = (b - a) / L, -math.degrees(math.atan2(b[1] - a[1], b[0] - a[0]))
        c = (a + b) / 2
        m.box("store", (c[0], .25, c[1]), (L, .5, .3), STONE, yaw, skip="d")
        for y in (.72, 1.95):
            m.box("metal", (c[0], y, c[1]), (L, .05, .05), DBLUE, yaw)
        n = int(L / .2)
        for i in range(1, n):
            p = a + u * L * i / n
            m.box("metal", (p[0], 1.35, p[1]), (.026, 1.7, .026), DBLUE, yaw, skip="td")
        k = max(1, round(L / 3.4))
        for i in range(k + 1):
            p = a + u * L * i / k
            m.box("store", (p[0], 1.15, p[1]), (.34, 2.3, .34), WALL, yaw, skip="d")
            m.box("store", (p[0], 2.34, p[1]), (.44, .1, .44), BLUE, yaw)
        hit((c[0], 1.15, c[1]), (L + .3, 2.3, .3), round(yaw, 2))


def booth(m):
    """КПП слева от ворот; шлагбаум отдельной деталью в parts.glb"""
    x, z, w, d = 2.6, FZ - .6, 2.6, 2.4
    m.box("store", (x, .2, z), (w + .3, .4, d + .3), STONE, skip="d")
    m.box("store", (x, .95, z), (w, 1.1, d), BLUE, skip="td")
    m.box("store", (x, 2.65, z), (w, .3, d), WALL)
    m.box("window", (x, 2.0, z), (w - .1, 1.05, d - .1), (84, 108, 130), skip="td")
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.box("store", (x + sx * (w / 2 - .06), 2.0, z + sz * (d / 2 - .06)), (.14, 1.1, .14), WHITE)
    m.box("store", (x, 2.9, z), (w + .7, .2, d + .7), DBLUE)
    m.quad("store", (x - 1, 2.52, z + d / 2 + .012), (x + 1, 2.52, z + d / 2 + .012), (x + 1, 2.79, z + d / 2 + .012), (x - 1, 2.79, z + d / 2 + .012), art="kpp")
    lamp_wall(m, x + .9, 2.62, z + d / 2)
    hit((x, 1.5, z), (w, 3, d))
    m.box("store", (GATE[0] - .55, .75, FZ), (.42, 1.3, .42), (232, 190, 50))      # тумба шлагбаума
    m.box("store", (GATE[1] - .15, .55, FZ), (.16, .95, .16), (232, 190, 50))
    hit((GATE[0] - .55, .75, FZ), (.42, 1.3, .42))


# ---------- внутри ----------
def inside():
    m = Mesh()
    cx, cz, w, d = (RX0 + RX1) / 2, (RZ + WZ - .3) / 2, RX1 - RX0, WZ - .3 - RZ
    z1 = WZ - .3
    for i in range(6):                                        # пол клетками под лампы
        for k in range(3):
            m.box("floor", (RX0 + w * (i + .5) / 6, FL + .003, RZ + d * (k + .5) / 3), (w / 6, .006, d / 3), (214, 212, 204), skip="dlrfb")
    m.box("store", (cx, CEIL - .02, cz), (w, .04, d), (236, 236, 232), skip="tlrfb")
    def wall(c, s, skip):
        lo = 1.25
        m.box("store", (c[0], FL + lo / 2, c[2]), (s[0], lo, s[2]), (110, 142, 178), skip=skip + "td")
        m.box("store", (c[0], FL + lo + .03, c[2]), (s[0] + .02, .06, s[2] + .02), WHITE, skip="")
        m.box("store", (c[0], (FL + lo + CEIL) / 2, c[2]), (s[0], CEIL - FL - lo, s[2]), (232, 230, 220), skip=skip + "td")
    wall((cx, 0, RZ + .02), (w, 0, .04), "b")
    wall((RX0 + .02, 0, cz), (.04, 0, d), "l")
    wall((RX1 - .02, 0, cz), (.04, 0, d), "r")
    for x in (-24, -20.9, -17.8, -14.7, -11.6):
        for z in (-1.2, 3.4):
            m.box("glow", (x, CEIL - .06, z), (1.3, .05, .3), (255, 252, 242))
    # стойка со стеклом, в середине окно
    a, b, z = -21.8, -14.2, -.3
    m.box("store", (cx, FL + .52, z), (b - a, 1.04, .5), (150, 108, 72))
    m.box("store", (cx, FL + 1.06, z + .05), (b - a + .16, .06, .74), (86, 62, 44))
    m.box("store", (cx, FL + .3, z + .27), (b - a - .2, .1, .03), BLUE)
    hit((cx, FL + .55, z), (b - a, 1.1, .6))
    for u, v in ((a, DOOR - .75), (DOOR + .75, b)):
        m.box("glass", ((u + v) / 2, FL + 1.65, z), (v - u, 1.1, .03), (190, 220, 230))
        for x in (u, v):
            m.box("metal", (x, FL + 1.65, z), (.06, 1.14, .08), STEEL)
        m.box("metal", ((u + v) / 2, FL + 2.22, z), (v - u + .06, .06, .08), STEEL)
    m.box("store", (cx, FL + 2.72, z), (b - a, .6, .1), DBLUE)
    m.quad("store", (cx - 1.9, FL + 2.45, z + .06), (cx + 1.9, FL + 2.45, z + .06), (cx + 1.9, FL + 3.0, z + .06), (cx - 1.9, FL + 3.0, z + .06), art="navbatchi")
    for x in (a + .1, b - .1):
        m.rod("metal", (x, FL + 3.0, z), (x, CEIL, z), .02, STEEL, 5)
    for x in (-20.6, -16.0):                                  # мониторы и телефон
        m.box("store", (x, FL + 1.32, z - .12), (.6, .4, .05), DARK)
        m.quad("store", (x + .27, FL + 1.15, z - .15), (x - .27, FL + 1.15, z - .15), (x - .27, FL + 1.49, z - .15), (x + .27, FL + 1.49, z - .15), art="screen")
        m.box("store", (x, FL + 1.12, z - .12), (.08, .1, .08), DARK)
    m.box("store", (-18.6, FL + 1.13, z - .05), (.24, .07, .2), (190, 40, 44))
    m.box("store", (-18.6, FL + 1.19, z - .05), (.07, .06, .24), (170, 30, 34))
    # карта города на задней стене, шкафы, дверь вглубь
    m.quad("store", (-19.6, FL + 1.35, RZ + .06), (-16.4, FL + 1.35, RZ + .06), (-16.4, FL + 2.9, RZ + .06), (-19.6, FL + 2.9, RZ + .06), art="map")
    for x in (-21.6, -20.7):
        m.box("store", (x, FL + 1.0, RZ + .28), (.86, 2.0, .48), GREY)
        m.box("metal", (x + .3, FL + 1.05, RZ + .53), (.03, .2, .02), DARK)
    hit((-21.15, FL + 1.0, RZ + .28), (1.8, 2.0, .48))
    m.box("store", (-24.6, FL + 1.05, RZ + .07), (1.0, 2.1, .06), (120, 82, 54))
    m.box("store", (-24.6, FL + 1.05, RZ + .05), (1.2, 2.24, .05), WHITE)
    m.box("metal", (-24.25, FL + 1.0, RZ + .13), (.12, .04, .05), STEEL)
    # скамья для посетителей и стенд
    m.box("store", (RX0 + .38, FL + .46, 3.0), (.5, .07, 3.0), (150, 100, 60))
    m.box("store", (RX0 + .15, FL + .8, 3.0), (.06, .5, 3.0), (150, 100, 60))
    for zz in (1.8, 4.2):
        m.box("store", (RX0 + .38, FL + .22, zz), (.44, .44, .08), DARK)
    hit((RX0 + .38, FL + .3, 3.0), (.5, .6, 3.0))
    m.quad("store", (RX0 + .06, FL + 1.35, 4.2), (RX0 + .06, FL + 1.35, 1.6), (RX0 + .06, FL + 2.9, 1.6), (RX0 + .06, FL + 2.9, 4.2), art="wanted")
    m.lathe("store", (-9.4, FL, 5.5), [(.22, 0), (.28, .5), (.001, .46)], (180, 110, 70), 10)   # цветок
    m.ball("store", (-9.4, FL + .95, 5.5), .42, (84, 128, 62), 8, 5, 1.3)
    hit((-9.4, FL + .5, 5.5), (.5, 1, .5))
    # камера за решёткой
    x0, z0 = -12.7, 1.5
    for i in range(int((RX1 - x0) / .16)):
        m.rod("metal", (x0 + .08 + i * .16, FL, z0), (x0 + .08 + i * .16, FL + 2.7, z0), .018, (70, 78, 90), 5)
    for i in range(int((z0 - RZ) / .16)):
        m.rod("metal", (x0, FL, RZ + .08 + i * .16), (x0, FL + 2.7, RZ + .08 + i * .16), .018, (70, 78, 90), 5)
    for y in (.05, 1.1, 2.7):
        m.box("metal", ((x0 + RX1) / 2, FL + y, z0), (RX1 - x0, .06, .06), (60, 68, 80))
        m.box("metal", (x0, FL + y, (z0 + RZ) / 2), (.06, .06, z0 - RZ), (60, 68, 80))
    m.box("metal", (-11.6, FL + 1.1, z0 + .04), (.16, .24, .06), DARK)
    m.box("store", (RX1 - .36, FL + .44, -1), (.6, .08, 3.4), (130, 134, 140))
    for zz in (-2.4, .4):
        m.box("store", (RX1 - .36, FL + .2, zz), (.5, .4, .08), DARK)
    hit(((x0 + RX1) / 2, FL + 1.4, z0), (RX1 - x0, 2.8, .1))
    hit((x0, FL + 1.4, (z0 + RZ) / 2), (.1, 2.8, z0 - RZ))
    m.quad("store", (DOOR + .5, FL + 2.72, z1 - .012), (DOOR - .5, FL + 2.72, z1 - .012), (DOOR - .5, FL + 3.06, z1 - .012), (DOOR + .5, FL + 3.06, z1 - .012), art="exit")
    return m


# ---------- отдельные вещи ----------
def parts():
    out = {}
    m = out["barrier"] = Mesh()                               # ось подъёма в нуле, стрела в +x
    L = GATE[1] - GATE[0] + .3
    for i in range(8):
        m.box("store", (.1 + L * (i + .5) / 8, 0, 0), (L / 8, .11, .07), (214, 40, 44) if i % 2 else WHITE)
    m.box("store", (-.4, 0, 0), (.6, .26, .2), DARK)
    m = out["door"] = Mesh()                                  # створка, петля в нуле, в +x
    m.box("glass", (.6, 1.3, 0), (1.04, 2.4, .03), (150, 190, 214))
    for c, s in (((.06, 1.3, 0), (.1, 2.58, .06)), ((1.13, 1.3, 0), (.1, 2.58, .06)), ((.6, .1, 0), (1.18, .2, .06)), ((.6, 2.53, 0), (1.18, .12, .06)), ((.6, 1.05, 0), (1.1, .08, .06))):
        m.box("store", c, s, DBLUE)
    m.box("metal", (1.0, 1.15, .07), (.04, .5, .04), STEEL)
    m.box("metal", (1.0, 1.15, -.07), (.04, .5, .04), STEEL)
    # фуражка: ноль на макушке головы, козырёк в -z (лицо)
    m = out["cap_police"] = Mesh()
    m.lathe("store", (0, 0, 0), [(.168, -.075), (.172, -.01)], (150, 34, 40), 16)
    m.lathe("store", (0, 0, 0), [(.172, -.01), (.225, .06), (.21, .085), (.001, .1)], (43, 63, 107), 16)
    P = [(math.sin(a) * r, y, -math.cos(a) * r) for a in np.linspace(-1.05, 1.05, 9) for r, y in ((.165, -.055), (.262, -.095))]
    I = [t for i in range(8) for t in ([2 * i, 2 * i + 1, 2 * i + 3], [2 * i, 2 * i + 3, 2 * i + 2])]
    m.tri("store", P, [(0, 1, 0)] * 18, [m.white()] * 18, (26, 28, 34), I)
    m.tri("store", P, [(0, -1, 0)] * 18, [m.white()] * 18, (26, 28, 34), [t[::-1] for t in I])
    s = [(math.sin(k * math.pi / 5) * .036 * (1 if k % 2 == 0 else .42), .03 + math.cos(k * math.pi / 5) * .036 * (1 if k % 2 == 0 else .42), -.212 - .0) for k in range(10)]
    m.tri("metal", [(0, .03, -.222)] + s, [(0, 0, -1)] * 11, [m.white()] * 11, (240, 200, 80), [[0, k + 1, (k + 1) % 10 + 1] for k in range(10)] + [[0, (k + 1) % 10 + 1, k + 1] for k in range(10)])
    m = out["baton"] = Mesh()                                 # жезл: рукоять в нуле, вверх
    m.lathe("store", (0, 0, 0), [(.001, -.07), (.017, -.07), (.017, .07)], DARK, 8)
    for i in range(5):
        m.lathe("store", (0, .07 + i * .075, 0), [(.021, 0), (.021, .075)] + ([(.001, .075)] if i == 4 else []), DARK if i % 2 else WHITE, 8)
    m = out["cuffs"] = Mesh()                                 # наручники: два кольца поперёк x
    for x in (-.055, .055):
        q = [(x + .042 * math.cos(k * math.pi / 5), .042 * math.sin(k * math.pi / 5), 0) for k in range(10)]
        for a, b in zip(q, q[1:] + q[:1]):
            m.rod("metal", a, b, .009, STEEL, 5)
    m.rod("metal", (-.015, 0, 0), (.015, 0, 0), .007, STEEL, 5)
    m = out["wallet"] = Mesh()
    m.box("store", (0, 0, 0), (.15, .1, .035), (120, 66, 40))
    m.box("store", (0, 0, .019), (.03, .035, .008), (226, 190, 90))
    m = out["radar"] = Mesh()                                 # радар на треноге, 1,35 м, объектив в -z
    for a in range(3):
        m.rod("metal", (.42 * math.sin(a * 2.094), 0, .42 * math.cos(a * 2.094)), (0, 1.1, 0), .018, DARK, 5)
    m.box("store", (0, 1.24, 0), (.24, .22, .34), WHITE)
    m.box("store", (0, 1.24, -.175), (.16, .14, .02), DARK)
    m = out["star"] = Mesh()
    m.poly("glowtext", [(math.sin(k * math.pi / 5) * .5 * (1 if k % 2 == 0 else .42), math.cos(k * math.pi / 5) * .5 * (1 if k % 2 == 0 else .42)) for k in range(10)], 0, .1, (246, 206, 80))
    return out


def far():
    m = Mesh()
    for s in (-1, 1):
        cx, W = s * (WX0 + WX1) / 2, WX1 - WX0
        m.box("store", (cx, TOP / 2 + .2, 0), (W, TOP + .4, WZ * 2), WALL, skip="d")
        m.box("store", (cx, TOP - .45, 0), (W + .2, .7, WZ * 2 + .2), BLUE, skip="td")
        m.box("store", (cx, .42, 0), (W + .1, .84, WZ * 2 + .1), DBLUE, skip="td")
        for y in (2.65, 5.75, 8.75):
            for z in (-1, 1):
                for i in range(5):
                    m.box("window", (cx - W / 2 + W * (i + .5) / 5, y, z * (WZ + .03)), (4.3, 1.5, .04), (84, 100, 118), skip="blrtd" if z > 0 else "flrtd")
    m.box("store", (0, 5.85, 0), (WX0 * 2, 3.6, 4.4), (110, 130, 150), skip="lr")
    m.box("store", (DOOR, FL + 3.72, WZ + 1.6), (8.9, .8, 3.5), BLUE, skip="b")
    m.box("store", (DOOR, FL / 2, WZ + 2.4), (8, FL, 4.8), STONE, skip="bd")
    return m


# ---------- что спрятать ----------
def hidden():
    P = np.load(ROOT / "tools/port/streets_lib/cache/P.npy")
    a = math.radians(YAW)
    ax, az = np.array([math.cos(a), -math.sin(a)]), np.array([math.sin(a), math.cos(a)])
    d = P[:, [3, 11]] - np.array([X, Z])
    lx, lz, y = d @ ax, d @ az, P[:, 7]
    s = np.array([np.linalg.norm(P[:, c], axis=1) for c in ([0, 4, 8], [1, 5, 9], [2, 6, 10])]).T
    wide = np.maximum(s[:, 0], s[:, 2])
    old = (abs(lx - .3) < 34.4) & (lz > -11.6) & (lz < 8) & (y + s[:, 1] / 2 > .15) & (wide < 34)
    # деревья, лавки, заборы внутри двора (земля остаётся: она ниже асфальта)
    yard_ = (abs(lx) < FX + .8) & (lz > -7) & (lz < FZ + .5) & (y + s.min(1) / 2 > .25) & (wide < 34)
    way = (lx > GATE[0] - .4) & (lx < GATE[1] + .4) & (lz >= FZ) & (lz < 33) & (y > .45) & (wide < 12)
    rows = np.flatnonzero(old | yard_ | way)
    return [[round(float(v), 3) for v in P[i, [3, 7, 11]]] for i in rows]


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    pictures().save(OUT / "atlas.png")
    f = Image.new("RGB", (256, 256), (246, 244, 238))
    d = ImageDraw.Draw(f)
    for i in range(1600):
        x, y = random.randint(0, 255), random.randint(0, 255)
        q = random.randint(-14, 6)
        f.putpixel((x, y), (246 + min(q, 6), 244 + min(q, 6), 238 + min(q, 6)))
    for q in ((0, 0, 255, 0), (0, 0, 0, 255), (128, 0, 128, 255), (0, 128, 255, 128)):
        d.line(q, fill=(190, 186, 178), width=2)
    f.save(OUT / "floor.png")
    b, y, i, p, fr = building(), yard(), inside(), parts(), far()
    glb(str(OUT / "outside.glb"), dict(building=b, yard=y))
    glb(str(OUT / "inside.glb"), dict(inside=i))
    glb(str(OUT / "parts.glb"), p)
    glb(str(OUT / "far.glb"), dict(far=fr))
    print("треугольники: дом", b.tris(), "двор", y.tris(), "внутри", i.tris(), "вид издали", fr.tris(), {k: v.tris() for k, v in p.items()})
    points = dict(
        boss=[DOOR, FL, -1.25], desk=[DOOR, FL, .75], inner=[-24.6, FL, RZ + .7], hall=[DOOR, FL, 3.2],
        door=[DOOR, FL, WZ - .15], porch=[DOOR, FL, WZ + 1.8], steps=[DOOR, .1, 12.2], path=[DOOR, .1, 18], street=[DOOR, .3, 27.5],
        drop=[-10.5, .1, 11.8], park=[-5, .1, 17.5], yard=[1.5, .1, 14], gate=[sum(GATE) / 2, .1, 20], out=[sum(GATE) / 2, .3, 29], stand=[-28.5, .1, 13.6],
        barrier=[GATE[0] - .55, 1.3, FZ])
    place = dict(note="Участок. Место: x, z, yaw (градусы, метры карты). Остальное в осях здания: +z к улице", x=X, y=0.0, z=Z, yaw=YAW, floor=FL,
                 ground=[[-FX - .3, -7, FX + .3, -7, FX + .3, FZ + .3, -FX - .3, FZ + .3], [GATE[0] - .3, FZ, GATE[1] + .3, FZ, GATE[1] + .3, 33, GATE[0] - .3, 33]],
                 room=[RX0, RZ, RX1, WZ - .3], points=points,
                 cars=[[16 + 3 * k, .12, 10.6, 180] for k in range(6)], lights=[[-23, FL + 2.1, 2.5], [-18, FL + 2.1, 3.0], [-12, FL + 2.1, 4.0], [-18, FL + 2.1, -2]],
                 night=[[DOOR, FL + 2.9, WZ + 1.6], [sum(GATE) / 2, 4, FZ - 2], [22, 4.4, 14], [-28, 4, 14]], solid=solid)
    (OUT / "place.json").write_text(json.dumps(place, ensure_ascii=False, indent=1).replace(",\n   ", ",").replace("[\n   ", "["), encoding="utf-8")
    h = hidden()
    (OUT / "hide.json").write_text(json.dumps(dict(note="центры деталей старых коробок и деревьев во дворе, метры карты; карта не меняется, детали только не показываются", parts=h, signs=[])), encoding="utf-8")
    print("стен", len(solid), "спрятать", len(h))


if __name__ == "__main__":
    main()

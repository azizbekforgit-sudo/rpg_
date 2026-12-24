#!/usr/bin/env python3
"""Карта покрытий города для травы, рельефа и деталей. Читает готовые assets/map/*.nvm, саму карту не меняет.
  python tools/port/cover.py
Пишет assets/map/cover.nvc и cover.json (клетка 0,5 м: что лежит сверху, высота, как далеко край) и shore.png + shore.json (расстояние до берега).
Запускать после export_map.py и после правок places.json, rooms и film_street.json."""
import json, math, pathlib, struct, sys, zlib
from concurrent.futures import ThreadPoolExecutor
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

ROOT = pathlib.Path(__file__).resolve().parents[2]; MAP = ROOT / 'assets/map'; DATA = ROOT / 'assets/data'
STUD = 1 / 3.571; CHUNK = 64.0; CELL = 0.5; SIDE = int(CHUNK / CELL); PAD = 16
HARD, GRASS, SOIL, ASPHALT, WATER = range(5)      # покрытия; HARD это плитка, бордюр, дом, всё занятое
LAKES = ((63, 139, 190), (60, 119, 128))          # как City.LAKES
REACH = 12.0                                      # м, как reach в lake.gdshader


def lin(c): c = np.asarray(c, float) / 255; return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def srgb(c): c = np.clip(c, 0, 1); return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)


def load():
    """все видимые детали: A (n, 18) = 12 чисел базиса и места, цвет, форма, класс"""
    idx = json.load(open(MAP / 'index.json', encoding='utf-8')); rows = []
    for n in idx['chunks']:
        b = (MAP / f'{n}.nvm').read_bytes(); g = struct.unpack('<I', b[4:8])[0]; o = 12
        org = (0, 0) if n == 'big' else tuple(int(v) * CHUNK for v in n.split('_'))
        for _ in range(g):
            sh, c, _l, k = struct.unpack('<4I', b[o:o + 16]); a = np.frombuffer(b, '<f4', k * 16, o + 16).reshape(k, 16).astype(float); o += 16 + k * 64
            a[:, 3] += org[0]; a[:, 11] += org[1]; rows.append(np.column_stack([a, np.full(k, sh), np.full(k, c)]))
    return np.concatenate(rows), idx['classes'], [n for n in idx['chunks'] if n != 'big']


def rooms():
    """новые здания из places.json и дома улицы ролика: те же 18 чисел, класс -1 (всегда HARD)"""
    out = []
    places = json.load(open(DATA / 'places.json', encoding='utf-8')); places = places if isinstance(places, list) else places['places']
    for q in places:
        f = DATA / f"rooms/{q['kind']}.json"
        if not f.exists(): continue
        d = json.load(open(f, encoding='utf-8')); a = math.radians(q['yaw']); Y = np.array([[math.cos(a), 0, math.sin(a)], [0, 1, 0], [-math.sin(a), 0, math.cos(a)]])
        at = np.array([q['x'], q.get('y', 0), q['z']]) * STUD
        for g in d['GROUPS']:
            for p in g['parts']:
                R = np.eye(3)
                if len(p) > 8:
                    x, y, z = np.radians(p[8:11]); cx, sx, cy, sy, cz, sz = math.cos(x), math.sin(x), math.cos(y), math.sin(y), math.cos(z), math.sin(z)
                    R = np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]]) @ np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]]) @ np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]])
                B = Y @ R * (np.array(p[:3], float) * STUD); c = Y @ (np.array(p[3:6], float) * STUD) + at
                out.append([B[0, 0], B[0, 1], B[0, 2], c[0], B[1, 0], B[1, 1], B[1, 2], c[1], B[2, 0], B[2, 1], B[2, 2], c[2], 0, 0, 0, 1, 0, -1])
    for h in json.load(open(DATA / 'film_street.json', encoding='utf-8'))['houses']:
        c, s, w, deep = math.cos(h[2]), math.sin(h[2]), h[3] + 1.5, h[4] + 1.5
        out.append([c * w, 0, s * deep, h[0], 0, 10, 0, 5, -s * w, 0, c * deep, h[1], 0, 0, 0, 1, 0, -1])
    return np.array(out, float)


def outline(A):
    """след каждой детали на земле: выпуклая оболочка коробки сверху по двум самым широким осям (n, 4, 2)"""
    U = np.stack([A[:, [0, 8]], A[:, [1, 9]], A[:, [2, 10]]], 1) / 2; pairs = ((0, 1), (1, 2), (2, 0))
    area = np.stack([np.abs(U[:, i, 0] * U[:, j, 1] - U[:, i, 1] * U[:, j, 0]) for i, j in pairs], 1); k = area.argmax(1); r = np.arange(len(A))
    u = U[r, np.array([p[0] for p in pairs])[k]]; v = U[r, np.array([p[1] for p in pairs])[k]]; c = A[:, [3, 11]]
    return np.stack([c - u - v, c + u - v, c + u + v, c - u + v], 1), area[r, k] * 4


def main():
    A, classes, names = load(); A = np.concatenate([A, rooms()]); poly, area = outline(A); cls = A[:, 17].astype(int)
    half = np.abs(A[:, 4:7]).sum(1) / 2; low, top = A[:, 7] - half, A[:, 7] + half; size = np.sqrt(np.stack([(A[:, [i, i + 4, i + 8]] ** 2).sum(1) for i in range(3)], 1))
    ci = {n: i for i, n in enumerate(classes)}
    sort = np.full(len(A), HARD); sort[cls == ci['grass']] = GRASS; sort[cls == ci['ground']] = SOIL; sort[cls == ci['asphalt']] = ASPHALT
    sort[(cls == ci['stone']) & (size.max(1) > 200) & (area > 40000)] = SOIL                 # подложка города: плиты 280 на 280 м
    wet = (half < 0.1) & np.isin(cls, [ci['glass'], ci['plastic']]) & np.any([np.abs(A[:, 12:15] - lin(c)).sum(1) < 0.06 for c in LAKES], 0); sort[wet] = WATER
    floor = (top < 1.6) & (area > 0.02)                                                     # то, на чём стоят
    block = (top >= 1.6) & (area > 0.02) & ((low < 2.2) | (area > 6))                       # стены, столбы, крыши
    # краски мягких покрытий, до 8
    soft = np.isin(sort, (GRASS, SOIL)) & floor; key = (srgb(A[soft, 12:15]) * 255 / 6).round().astype(int); u, inv = np.unique(key, axis=0, return_inverse=True); inv = inv.ravel()
    weight = np.bincount(inv, area[soft]); best = np.argsort(-weight)[:8]; palette = u[best] * 6
    paint = np.zeros(len(A), int); paint[soft] = np.abs(key[:, None] - u[best][None]).sum(2).argmin(1)
    lo, hi = poly.min(1), poly.max(1); order = np.argsort(top, kind='stable'); order = order[floor[order] | block[order]]
    index, blob, group = {}, bytearray(), {}
    for n in names:
        x, z = map(int, n.split('_')); group.setdefault((x // 8, z // 8), []).append((x, z, n))
    count = np.zeros(5, int)
    def tile(job):                                                                          # плитка 512 м
        (gx, gz), members = job; made = []
        ox, oz = gx * 8 * CHUNK - PAD * CELL, gz * 8 * CHUNK - PAD * CELL; px = 8 * SIDE + 2 * PAD; far = px * CELL
        mine = order[(hi[order, 0] > ox) & (lo[order, 0] < ox + far) & (hi[order, 1] > oz) & (lo[order, 1] < oz + far)]
        K, H, P, B = Image.new('L', (px, px), HARD), Image.new('F', (px, px), -9.0), Image.new('L', (px, px)), Image.new('L', (px, px))
        dk, dh, dp, db = map(ImageDraw.Draw, (K, H, P, B))
        q = (poly[mine] - (ox, oz)) / CELL - 0.5
        for i, pts in zip(mine.tolist(), q.tolist()):
            pts = [tuple(p) for p in pts]
            if floor[i]: dk.polygon(pts, fill=int(sort[i])); dh.polygon(pts, fill=float(top[i])); dp.polygon(pts, fill=int(paint[i]))
            else: db.polygon(pts, fill=1)
        K, H, P, B = (np.array(v) for v in (K, H, P, B)); taken = (B > 0) | (K == HARD) & (H > 1.0); K = np.where(taken, HARD, K)
        ok = np.isin(K, (GRASS, SOIL)); flat = ndimage.maximum_filter(H, 3) - ndimage.minimum_filter(H, 3) < 0.06
        d_soft = ndimage.distance_transform_edt(ok & flat); d_road = ndimage.distance_transform_edt(K == ASPHALT)
        edge = np.where(K == ASPHALT, d_road, d_soft); edge = np.where(taken, 1, np.clip(np.round(edge), 0, 31)).astype(np.uint8)   # клеток до края; у HARD 1 = стена или крыша
        first = K.astype(np.uint8) | (edge << 3); second = np.clip(np.round((H + 0.1) / 1.7 * 255), 0, 255).astype(np.uint8); third = P.astype(np.uint8)
        for x, z, n in members:
            i, k = PAD + (z - gz * 8) * SIDE, PAD + (x - gx * 8) * SIDE; cut = np.s_[i:i + SIDE, k:k + SIDE]
            raw = first[cut].tobytes() + second[cut].tobytes() + third[cut].tobytes(); made.append((n, zlib.compress(raw, 6), np.bincount(K[cut].ravel(), minlength=5)))
        return made
    with ThreadPoolExecutor(4) as pool:                                                     # 4 плитки сразу: около 100 МБ
        for made in pool.map(tile, group.items()):
            for n, pack, c in made: index[n] = [len(blob), len(pack)]; blob += pack; count += c
    (MAP / 'cover.nvc').write_bytes(bytes(blob))
    json.dump({'side': SIDE, 'cell': CELL, 'palette': palette.tolist(), 'chunks': index}, open(MAP / 'cover.json', 'w', encoding='utf-8'), separators=(',', ':'))
    print('Покрытия, м²:', dict(zip(('HARD', 'GRASS', 'SOIL', 'ASPHALT', 'WATER'), (count * CELL ** 2).astype(int).tolist())), 'МБ', round(len(blob) / 1e6, 2), 'краски', palette.tolist())
    shore(A, poly, wet, floor, top)


def shore(A, poly, wet, floor, top):
    """по водоёмам: 0 берег, 255 = REACH м и дальше. Все водоёмы в одной картинке"""
    ids = np.flatnonzero(wet); lo, hi = poly.min(1), poly.max(1); left = ids[np.argsort(lo[ids, 0])].tolist(); bodies = []
    while left:                                                                             # вода, что касается друг друга, это один водоём
        box = [*lo[left[0]], *hi[left[0]]]; mine = [left.pop(0)]; grown = True
        while grown:
            grown = False
            for i in left[:]:
                if lo[i, 0] < box[2] + 1 and hi[i, 0] > box[0] - 1 and lo[i, 1] < box[3] + 1 and hi[i, 1] > box[1] - 1:
                    box = [min(box[0], lo[i, 0]), min(box[1], lo[i, 1]), max(box[2], hi[i, 0]), max(box[3], hi[i, 1])]; mine.append(i); left.remove(i); grown = True
        bodies.append((box, mine))
    tiles = []
    for box, mine in bodies:
        w, h = box[2] - box[0] + 4, box[3] - box[1] + 4; m = min(1.0, max(0.1, max(w, h) / 512)); m = max(m, max(w, h) / 1000)
        nx, nz = math.ceil(w / m), math.ceil(h / m); o = np.array([box[0] - 2, box[1] - 2]); im = Image.new('L', (nx, nz)); d = ImageDraw.Draw(im)
        for i in mine: d.polygon([tuple(p) for p in ((poly[i] - o) / m - 0.5).tolist()], fill=1)
        y = top[mine].max(); over = np.flatnonzero(floor & ~wet & (top > y + 0.005) & (hi[:, 0] > box[0]) & (lo[:, 0] < box[2]) & (hi[:, 1] > box[1]) & (lo[:, 1] < box[3]) & (poly_area(poly) > 1.0))
        for i in over: d.polygon([tuple(p) for p in ((poly[i] - o) / m - 0.5).tolist()], fill=0)
        a = ndimage.distance_transform_edt(np.pad(np.array(im), 1))[1:-1, 1:-1] * m
        tiles.append((nz, nx, m, o, np.clip(a / REACH * 255, 0, 255).astype(np.uint8), box))
    tiles.sort(key=lambda t: -t[0]); size = 1024
    while True:
        sheet = np.zeros((size, size), np.uint8); x = y = row = 0; out = []; fits = True
        for nz, nx, m, o, a, box in tiles:
            if x + nx + 2 > size: x = 0; y += row + 2; row = 0
            if nx + 2 > size or y + nz + 2 > size: fits = False; break
            sheet[y:y + nz, x:x + nx] = a; s = 1 / (m * size)
            out.append([round(float(v), 2) for v in (box[0] - 0.5, box[1] - 0.5, box[2] + 0.5, box[3] + 0.5)] + [s, x / size - o[0] * s, y / size - o[1] * s]); x += nx + 2; row = max(row, nz)
        if fits: break
        size *= 2
    Image.fromarray(sheet).save(MAP / 'shore.png', optimize=True); json.dump(out, open(MAP / 'shore.json', 'w', encoding='utf-8'))
    print('Водоёмов', len(out), 'картинка', size, 'самые большие', [[round(t[1] * t[2]), round(t[0] * t[2]), t[2]] for t in tiles[:4]])


def poly_area(p):
    a, b = p[:, 1] - p[:, 0], p[:, 3] - p[:, 0]; return np.abs(a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0])


if __name__ == '__main__':
    for s in (sys.stdout, sys.stderr): s.reconfigure(encoding='utf-8', errors='replace')
    main()

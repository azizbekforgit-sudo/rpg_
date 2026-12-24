#!/usr/bin/env python3
"""Мелочь города генератором: кондиционеры, тарелки, балконы, водосток, антенны, люки, решётки, заплатки, провода, вывески магазинов.
  python tools/port/details.py        (после cover.py)
Пишет assets/map/details.nvd + details.json. Карту не меняет: всё это только вид, рисует scripts/world/details.gd.
Строка: вид, x, y, z, поворот, a, b, c (8 float32), метры и радианы."""
import collections, json, math, pathlib, sys, zlib
import numpy as np
sys.path.insert(0, str(pathlib.Path(__file__).parent))
import cover

AC, DISH, PIPE, ANTENNA, VENT, MANHOLE, GRATE, PATCH, BALCONY, WIRE = range(10)     # порядок как в details.gd
NAMES = ('кондиционеры', 'тарелки', 'трубы', 'антенны', 'вытяжки', 'люки', 'решётки', 'заплатки', 'балконы', 'провода')
AC_MOST, DISHES, BALCONIES, PIPES, ROOF = 0.22, 0.04, 0.3, 0.55, 0.16               # доли: крыши считаются от стен
MANHOLE_M2, PATCH_M2, GRATE_STEP = 700.0, 420.0, 22.0                                # один люк или заплатка на столько м², решётка через столько м
WIRES, SHOPS = 0.6, 0.07                                                             # доля пролётов между фонарями, доля окон первого этажа
WORDS = ['МАГАЗИН', 'DORIXONA', 'NON', 'АПТЕКА', 'SARTAROSH', 'ПРОДУКТЫ', 'OSHXONA', 'ЦВЕТЫ', 'KITOBLAR', 'РЕМОНТ ОБУВИ', 'MEVA-SABZAVOT', 'ОПТИКА', 'CHOYXONA', 'ТКАНИ', 'TELEFON']
PAINT = [([0.75, 0.13, 0.1], [1, 1, 1]), ([0.1, 0.35, 0.65], [1, 1, 1]), ([0.08, 0.45, 0.28], [1, 0.95, 0.75]), ([0.95, 0.72, 0.15], [0.2, 0.1, 0.05]), ([0.93, 0.91, 0.86], [0.55, 0.1, 0.1])]


def chance(*v):
    """одинаковое случайное число 0..1 для одинаковых входов"""
    return zlib.crc32(repr(v).encode()) / 4294967296


class Boxes:
    """коробки карты по клеткам 8 м: что лежит в точке"""
    S = 8.0

    def __init__(self, A):
        self.B = np.stack([A[:, [i, i + 4, i + 8]] for i in range(3)], 1); self.size = np.sqrt((self.B ** 2).sum(2)); self.unit = self.B / np.maximum(self.size, 1e-6)[:, :, None]
        self.at = A[:, [3, 7, 11]]; self.half = np.abs(self.B).sum(1) / 2; self.cells = collections.defaultdict(list)
        lo = np.floor((self.at - self.half)[:, [0, 2]] / self.S).astype(int); hi = np.floor((self.at + self.half)[:, [0, 2]] / self.S).astype(int)
        for i, (a, b) in enumerate(zip(lo.tolist(), hi.tolist())):
            if (b[0] - a[0] + 1) * (b[1] - a[1] + 1) > 400: continue                    # земля и большие плиты не нужны
            for x in range(a[0], b[0] + 1):
                for z in range(a[1], b[1] + 1): self.cells[x, z].append(i)
        self.cells = {k: np.array(v) for k, v in self.cells.items()}

    def near(self, x, z): return self.cells.get((math.floor(x / self.S), math.floor(z / self.S)), np.zeros(0, int))

    def inside(self, p):
        k = self.near(p[0], p[2])
        if not len(k): return k
        d = np.einsum('nij,nj->ni', self.unit[k], p - self.at[k]); return k[np.all(np.abs(d) < self.size[k] / 2 + 0.01, 1)]

    def top(self, x, z):
        """самая высокая крыша над точкой"""
        k = self.near(x, z); k = k[np.all(np.abs(self.at[k][:, [0, 2]] - (x, z)) < self.half[k][:, [0, 2]], 1)]
        best = None
        for i in k[np.argsort(-(self.at[k, 1] + self.half[k, 1]))][:6]:
            y = self.at[i, 1] + self.half[i, 1]
            if len(self.inside(np.array([x, y - 0.03, z]))): best = y; break
        return best


def yaw_of(n):
    """поворот вокруг Y, при котором -Z детали смотрит по n (наружу)"""
    return math.atan2(-n[0], -n[2])


def houses(A, ci, cl, out, signs, page):
    B = np.stack([A[:, [i, i + 4, i + 8]] for i in range(3)], 1); S = np.sqrt((B ** 2).sum(2)); h = np.abs(A[:, 4:7]).sum(1)
    win = ((cl == ci['glass']) & (A[:, 15] > .99) | (cl == ci['neon']) & (A[:, 14] < .5) & (A[:, 12] > .9)) & (h > .9) & (h < 2.2) & (A[:, 16] == 0) & (S.argmin(1) == 2)
    big = Boxes(A[(S.max(1) > 0.8) & ~win & (A[:, 15] > 0.9)]); walls = {}; taken = collections.defaultdict(list)
    for i in np.flatnonzero(win).tolist():
        c = A[i, [3, 7, 11]]; n = B[i, 2] / S[i, 2]
        if abs(n[1]) > 0.1: continue
        back, front = big.inside(c - n * 0.25), big.inside(c + n * 0.25)
        if len(back) == len(front): continue                                          # не понять, где улица
        if len(front): n = -n; back = front
        if len(big.inside(c + n * 0.7)): continue                                     # перед окном уже что-то стоит
        wall = int(back[0]); wide = S[i, 0] if abs(B[i, 1, 1]) > abs(B[i, 0, 1]) else S[i, 1]; r = np.array([-n[2], 0, n[0]]); yaw = yaw_of(n)
        w = walls.setdefault(wall, [n, r, yaw, big.at[wall], big.half[wall]]); home = (round(w[3][0] / 24), round(w[3][2] / 24)); tall = w[3][1] + w[4][1]
        column = round(float(c @ r) * 2); key = (home, column)
        if c[1] > 4.0 and tall > 8.5 and chance('balcony', home) < 0.6 and chance('column', key) < BALCONIES and not len(big.inside(c + n * 1.0 - (0, 0.9, 0))):
            out.append((BALCONY, *(c + n * 0.03 - (0, h[i] / 2 + 0.25, 0)), yaw, wide + 0.7, chance('kind', home), chance('paint', key))); continue
        if c[1] > 2.6 and chance('ac', i) < AC_MOST * chance('taste', home): out.append((AC, *(c + n * 0.03 - (0, h[i] / 2 + 0.42, 0)), yaw, 1.0, 0, chance('t', i)))
        elif c[1] > 4.0 and chance('dish', i) < DISHES: out.append((DISH, *(c + n * 0.03 + r * (wide / 2 + 0.35)), yaw, 0.8 + 0.5 * chance('d', i), 0, chance('t', i)))
        if c[1] < 2.6 and chance('shop', i) < SHOPS:
            k = page.near_road(c + n * 3, n)
            cell = (round(c[0] / 12), round(c[2] / 12))
            if k and not any(math.dist(q, c) < 12 for dx in (-1, 0, 1) for dz in (-1, 0, 1) for q in taken[cell[0] + dx, cell[1] + dz]):
                taken[cell].append(c); bg, ink = PAINT[int(chance('bg', i) * len(PAINT))]; at = c + n * 0.16 + (0, h[i] / 2 + 0.42, 0)
                signs.append({'text': WORDS[int(chance('word', i) * len(WORDS))], 'pos': at.round(3).tolist(), 'normal': n.round(4).tolist(), 'up': [0, 1, 0], 'w': 2.5, 'h': 0.6, 'color': ink, 'bg': bg, 'lit': True})
    for wall, (n, r, yaw, c, half) in walls.items():
        wide = float(np.abs(big.B[wall] @ r).sum()); low, top = c[1] - half[1], c[1] + half[1]
        for side in (-1, 1):
            p = c + r * side * (wide / 2 - 0.22) + n * 0.24
            if top - low > 2.5 and chance('pipe', round(p[0]), round(p[2])) < PIPES and not len(big.inside(np.array([p[0], c[1], p[2]]) + n * 0.12)): out.append((PIPE, p[0], low, p[2], yaw, top - low, 0, chance('p', wall)))
        if top > 6 and chance('roof', wall) < ROOF:
            p = c - n * 1.8 + r * (chance('along', wall) - 0.5) * wide * 0.6; y = [big.top(p[0] + a, p[2] + b) for a, b in ((0, 0), (0.6, 0), (-0.6, 0), (0, 0.6), (0, -0.6))]
            if None not in y and max(y) - min(y) < 0.05: out.append((VENT if chance('what', wall) < 0.5 else ANTENNA, p[0], y[0], p[2], yaw, 0.8 + 0.5 * chance('s', wall), 0, chance('t', wall)))
    print('Окон', int(win.sum()), 'стен с окнами', len(walls))


class Cover:
    def __init__(self):
        d = json.load(open(cover.MAP / 'cover.json', encoding='utf-8')); self.index = d['chunks']; self.side = d['side']; self.cell = d['cell']; self.blob = (cover.MAP / 'cover.nvc').read_bytes(); self.pages = {}

    def page(self, x, z):
        if (x, z) not in self.pages:
            a = self.index.get(f'{x}_{z}'); self.pages[x, z] = None if a is None else np.frombuffer(zlib.decompress(self.blob[a[0]:a[0] + a[1]]), np.uint8).reshape(3, self.side, self.side)
        return self.pages[x, z]

    def at(self, x, z):
        """(что лежит, клеток до края, высота) в точке мира"""
        i, k = math.floor(x / self.cell), math.floor(z / self.cell); p = self.page(i // self.side, k // self.side)
        if p is None: return 0, 0, 0.0
        i %= self.side; k %= self.side; return int(p[0, k, i]) & 7, int(p[0, k, i]) >> 3, p[1, k, i] / 255 * 1.7 - 0.1

    def near_road(self, p, n):
        return any(self.at(p[0] + n[0] * t, p[2] + n[2] * t)[0] == cover.ASPHALT for t in range(0, 22, 2))


def roads(page, out):
    rng = np.random.default_rng(2027)
    for name in page.index:
        x, z = map(int, name.split('_')); p = page.page(x, z); what, edge, high = p[0] & 7, (p[0] >> 3).astype(int), p[1] / 255 * 1.7 - 0.1; road = what == cover.ASPHALT; area = road.sum() * page.cell ** 2
        if area < 60: continue
        gz, gx = np.gradient(edge.astype(float)); spot = lambda i, k: (x * 64 + (k + 0.5) * page.cell, z * 64 + (i + 0.5) * page.cell)
        for kind, need, share in ((MANHOLE, 3, MANHOLE_M2), (PATCH, 4, PATCH_M2)):
            ii, kk = np.nonzero(road & (edge >= need))
            if not len(ii): continue
            for j in rng.choice(len(ii), min(len(ii), rng.poisson(area / share)), replace=False):
                i, k = ii[j], kk[j]; wx, wz = spot(i, k); turn = math.atan2(gx[i, k], gz[i, k]) if abs(gx[i, k]) + abs(gz[i, k]) > 0.3 else 0.0; room = edge[i, k] * page.cell * 1.3
                a, b = (1.0, 1.0) if kind == MANHOLE else (min(room, rng.uniform(1.0, 3.2)), min(room, rng.uniform(0.8, 2.2)))
                out.append((kind, wx, high[i, k], wz, turn, a, b, rng.random()))
        ii, kk = np.nonzero(road & (edge == 2)); put = []
        for j in rng.permutation(len(ii)):                                              # решётки у бордюра
            i, k = ii[j], kk[j]; g = np.array([gx[i, k], gz[i, k]]); wx, wz = spot(i, k)
            if np.linalg.norm(g) < 0.5 or any(math.hypot(wx - a, wz - b) < GRATE_STEP for a, b in put): continue
            g /= np.linalg.norm(g); side = page.at(wx - g[0] * 1.4, wz - g[1] * 1.4)
            if side[0] in (cover.HARD, cover.GRASS) and 0.06 < side[2] - high[i, k] < 0.5: put.append((wx, wz)); out.append((GRATE, wx - g[0] * 0.35, high[i, k], wz - g[1] * 0.35, math.atan2(g[0], g[1]), 1, 1, 0))


def wires(out):
    """провода между соседними фонарями одного вида вдоль улицы"""
    from scipy.spatial import cKDTree
    HIGH = {0: 7.9, 2: 4.2, 3: 10.6}; rows = [l for c in json.load(open(cover.MAP / 'green.json', encoding='utf-8'))['chunks'].values() for l in c['l'] if int(l[1]) in HIGH]
    P = np.array([[l[2], l[4]] for l in rows]); used = set()
    for a, b in sorted(cKDTree(P).query_pairs(42.0), key=lambda q: math.dist(P[q[0]], P[q[1]])):
        la, lb = rows[a], rows[b]; d = P[b] - P[a]; far = float(np.linalg.norm(d))
        turn = (float(la[5]) - float(lb[5]) + math.pi / 2) % math.pi - math.pi / 2
        if far < 14 or la[1] != lb[1] or abs(turn) > 0.2: continue
        ends = [(a, tuple((d / far).round(0))), (b, tuple((-d / far).round(0)))]          # у столба по одному проводу в каждую сторону
        if any(e in used for e in ends): continue
        used.update(ends)
        if chance('wire', round(P[a][0] / 150), round(P[a][1] / 150)) < WIRES:            # целыми улицами
            y = HIGH[int(la[1])]; out.append((WIRE, P[a][0], la[3] + y, P[a][1], math.atan2(-d[1], d[0]), far, 0.02 * far, (lb[3] - la[3])))


def main():
    A, classes, _ = cover.load(); ci = {n: i for i, n in enumerate(classes)}; page = Cover(); out, signs = [], []
    houses(A, ci, A[:, 17].astype(int), out, signs, page); roads(page, out); wires(out)
    R = np.array(out, '<f4'); R = R[np.random.default_rng(1).permutation(len(R))]; key = np.floor(R[:, [1, 3]] / cover.CHUNK).astype(int); index, blob = {}, bytearray()
    for k in np.unique(key, axis=0): q = R[(key == k).all(1)]; index['%d_%d' % tuple(k)] = [len(blob), len(q)]; blob += q.tobytes()
    (cover.MAP / 'details.nvd').write_bytes(bytes(blob)); json.dump({'chunks': index, 'signs': signs}, open(cover.MAP / 'details.json', 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    print({n: int((R[:, 0] == i).sum()) for i, n in enumerate(NAMES)}, 'вывесок', len(signs), 'МБ', round(len(blob) / 1e6, 2))


if __name__ == '__main__':
    for s in (sys.stdout, sys.stderr): s.reconfigure(encoding='utf-8', errors='replace')
    main()

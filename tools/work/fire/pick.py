#!/usr/bin/env python3
"""Кандидаты точек для задач пожарных (печатает). Сначала spots.gd. Данные те же, что у find_lot.py.
Сетка 0,5 м: до ближайшего препятствия и до середины дороги; дальше всё читается из неё."""
import json, math, pathlib, sys
import numpy as np
from scipy.ndimage import distance_transform_edt as edt
ROOT = pathlib.Path(__file__).resolve().parents[3]; sys.path.insert(0, str(ROOT / 'tools/work'))
import find_lot as F
x, y, z, sx, sy, sz, g, N, off = F.load()
P = np.load(ROOT / 'tools/port/streets_lib/cache/P.npy')
H = json.load(open(ROOT / 'docs/plan16/houses.json', encoding='utf-8'))
T = [r for c in json.load(open(ROOT / 'assets/map/green.json'))['chunks'].values() for r in c['t']]; TT = np.array([[r[1], r[3]] for r in T])
A = np.array([N[l[0] - off] for l in g['links']]); B = np.array([N[l[1] - off] for l in g['links']])
C = .5; SITES = [(-476, 1200), (-514, 970), (271, 1069)]
def road(px, pz):
    p = np.array([px, pz]); d = B - A; t = np.clip(((p - A) * d).sum(1) / np.maximum((d * d).sum(1), 1e-6), 0, 1); q = A + d * t[:, None]; r = np.hypot(*(q - p).T); i = int(r.argmin()); return float(r[i]), q[i], math.degrees(math.atan2(-d[i][0], -d[i][1]))
class Grid:
    def __init__(s, x0, x1, z0, z1):
        s.x0, s.z0 = x0, z0; w, h = int((x1 - x0) / C), int((z1 - z0) / C); occ = np.zeros((h, w), bool); s.w, s.h = w, h
        def put(px, pz):
            c, r = ((px - x0) / C).astype(int), ((pz - z0) / C).astype(int); k = (c >= 0) & (r >= 0) & (c < w) & (r < h); occ[r[k], c[k]] = True
        i = np.flatnonzero(((y + sy / 2) > .7) & ((y - sy / 2) < 4) & (sy > .4) & (x > x0) & (x < x1) & (z > z0) & (z < z1))
        for a in np.linspace(-.5, .5, 7):
            for b in np.linspace(-.5, .5, 7): put(x[i] + P[i, 0] * a + P[i, 2] * b, z[i] + P[i, 8] * a + P[i, 10] * b)
        for h_ in H:
            L, W = h_['length'], h_['width'] + 2; u, v = np.meshgrid(np.arange(-L / 2, L / 2, .4), np.arange(-W / 2, W / 2, .4)); c, n = math.cos(h_['yaw']), math.sin(h_['yaw']); put((h_['x'] + u * c + v * n).ravel(), (h_['z'] - u * n + v * c).ravel())
        s.bare = edt(~occ) * C; put(TT[:, 0], TT[:, 1]); s.all = edt(~occ) * C
        way = np.ones((h, w), bool)
        for a, b in zip(A, B):
            n = max(2, int(np.hypot(*(b - a)) / .4)); t = np.linspace(0, 1, n)[:, None]; q = a + (b - a) * t; c, r = ((q[:, 0] - x0) / C).astype(int), ((q[:, 1] - z0) / C).astype(int); k = (c >= 0) & (r >= 0) & (c < w) & (r < h); way[r[k], c[k]] = False
        s.way = edt(way) * C
        for a, b in SITES:
            X, Z = np.meshgrid(x0 + np.arange(w) * C, z0 + np.arange(h) * C); s.all[np.hypot(X - a, Z - b) < 45] = 0
    def at(s, m, px, pz):
        c, r = int((px - s.x0) / C), int((pz - s.z0) / C); return float(m[r, c]) if 0 <= c < s.w and 0 <= r < s.h else 0.
    def lots(s, cx, cz, R, half, n=5, near=6, far=15, apart=40):
        r, c = np.nonzero((s.all > half) & (s.way > half + near) & (s.way < half + far)); X, Z = s.x0 + c * C, s.z0 + r * C; d = np.hypot(X - cx, Z - cz); o = []
        for i in np.argsort(d):
            if d[i] > R or len(o) >= n: break
            if all(math.hypot(X[i] - q[0], Z[i] - q[1]) > apart for q in o): o.append((X[i], Z[i]))
        for q in o: rd = road(*q); print('  ', q, 'дорога', round(rd[0], 1), rd[1].round(1).tolist(), 'вдоль', round(rd[2]))
if __name__ == '__main__':
    S = json.load(open(ROOT / '.agents/work/spots.json')); G = Grid(-1300, 500, 600, 1900); out = []
    print('БАЛКОНЫ')
    for h in S['p5']:
        for p in h['at']:
            o = h['out']; c = (p[0] + o[0] * 8, p[2] + o[2] * 8)
            if G.at(G.all, *c) > 2.4 and G.at(G.all, p[0] + o[0] * 4.5, p[2] + o[2] * 4.5) > 1.6 and G.at(G.way, *c) < 45: out.append((round(math.hypot(p[0] + 476, p[2] - 1200)), h['id'], h['floors'], p, o, [round(v, 1) for v in c], round(G.at(G.way, *c))))
    seen = set()
    for r in sorted(out, key=lambda r: r[0]):
        if r[1] not in seen and len(seen) < 12: seen.add(r[1]); print('  ', r)
    print('ДЕРЕВЬЯ'); out = []
    for r in T:
        d = G.at(G.way, r[1], r[3])
        if r[6] in (1, 2) or not 5 < d < 14 or (np.hypot(*(TT - [r[1], r[3]]).T) < 7).sum() > 1: continue
        rd = road(r[1], r[3]); k = [r[1] + (rd[1][0] - r[1]) / rd[0] * 3, r[3] + (rd[1][1] - r[3]) / rd[0] * 3]
        if G.at(G.all, *k) > .8: out.append((round(math.hypot(r[1] + 476, r[3] - 1200)), r, rd[1].round(1).tolist(), round(d, 1)))
    for r in sorted(out, key=lambda r: r[0])[:200:14]: print('  ', r)
    for name, a in dict(garage=(-430, 1080, 500, 4.5), booth=(-600, 1350, 600, 4), bins=(-330, 1100, 500, 3.5), parked=(-200, 1200, 500, 5), grass=(-700, 1300, 700, 12, 5, 6, 15, 150)).items(): print(name); G.lots(*a)
    print('stall'); Grid(200, 900, -600, 0).lots(500, -300, 260, 3.5)

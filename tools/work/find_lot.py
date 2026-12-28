#!/usr/bin/env python3
"""Свободное место под здание рядом с точкой. Ничего не меняет, только печатает.
  python tools/work/find_lot.py X Z [радиус=300] [ширина=40] [глубина=30]     метры карты, x на восток, z на юг
Печатает до 5 мест: [до точки м, x, z, до дороги м]. Место свободно, если в прямоугольнике нет деталей карты выше 0,7 м
и до полосы дороги дальше 4 м. Деревья и заборы это тоже детали. Данные: tools/port/streets_lib/cache (P.npy), assets/data/road_graph.json.
Проверить готовое место: python tools/work/find_lot.py X Z 1 ширина глубина  (ответ пустой: место занято)."""
import json, pathlib, sys
import numpy as np

ROOT = pathlib.Path(__file__).resolve().parents[2]
S = 0.28


def load():
    P = np.load(ROOT / "tools/port/streets_lib/cache/P.npy")
    x, y, z = P[:, 3], P[:, 7], P[:, 11]
    sx, sy, sz = (np.linalg.norm(P[:, c], axis=1) for c in ([0, 4, 8], [1, 5, 9], [2, 6, 10]))
    g = json.loads((ROOT / "assets/data/road_graph.json").read_text(encoding="utf-8"))
    N = np.array([n[:2] for n in g["nodes"]]) * S
    off = 1 if max(max(l[0], l[1]) for l in g["links"]) >= len(N) else 0
    return x, y, z, sx, sy, sz, g, N, off


def lots(cx, cz, R=300, w=40, d=30, cell=2):
    x, y, z, sx, sy, sz, g, N, off = load()
    E = R + max(w, d)
    n = int(2 * E / cell)
    occ = np.zeros((n, n), bool)

    def mark(px, pz, r):
        a, b = int((px - r - cx + E) / cell), int((px + r - cx + E) / cell)
        c, e = int((pz - r - cz + E) / cell), int((pz + r - cz + E) / cell)
        if b < 0 or e < 0 or a >= n or c >= n:
            return
        occ[max(c, 0):e + 1, max(a, 0):b + 1] = True

    for i in np.flatnonzero((abs(x - cx) < E) & (abs(z - cz) < E) & ((y + sy / 2) > 0.7) & (sy > 0.4)):
        mark(x[i], z[i], max(sx[i], sz[i]) / 2)
    for l in g["links"]:
        p, q = N[l[0] - off], N[l[1] - off]
        if abs(p[0] - cx) > E or abs(p[1] - cz) > E:
            continue
        for t in np.linspace(0, 1, max(2, int(np.hypot(*(q - p)) / 2))):
            s = p + (q - p) * t
            mark(s[0], s[1], l[4] * S / 2 + 4)
    W, D = int(w / cell), int(d / cell)
    I = np.pad(np.cumsum(np.cumsum(occ, 0), 1), ((1, 0), (1, 0)))
    out = []
    for r in range(n - D):
        for c in range(n - W):
            if I[r + D, c + W] - I[r, c + W] - I[r + D, c] + I[r, c] == 0:
                px, pz = c * cell - E + cx + w / 2, r * cell - E + cz + d / 2
                road = float(np.hypot(N[:, 0] - px, N[:, 1] - pz).min())
                if np.hypot(px - cx, pz - cz) <= R:
                    out.append([int(np.hypot(px - cx, pz - cz)), int(px), int(pz), int(road)])
    out.sort()
    res = []
    for o in out:
        if all(np.hypot(o[1] - p[1], o[2] - p[2]) > max(w, d) * 1.5 for p in res):
            res.append(o)
    return res[:5]


if __name__ == "__main__":
    a = [float(v) for v in sys.argv[1:]]
    if len(a) < 2:
        raise SystemExit(__doc__)
    for lot in lots(*a):
        print(lot)

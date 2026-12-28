#!/usr/bin/env python3
"""Подбор точек для police.json, ничего не меняет.
  python tools/work/police/places.py free X Z [радиус=6]   что выше 0,7 м стоит рядом и свободные точки вокруг, м
  python tools/work/police/places.py radar                 прямые широкие дороги: [from, to, пост у правого края]"""
import json, math, pathlib, sys
import numpy as np

ROOT = pathlib.Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tools/work"))
import find_lot

S = 0.28
_all = None


def solids():
    global _all
    if _all is None:
        x, y, z, sx, sy, sz, *_ = find_lot.load()
        P = np.load(ROOT / "tools/port/streets_lib/cache/P.npy")
        ok = ((y + sy / 2) > 0.7) & ((y - sy / 2) < 1.9) & (sy > 0.3)
        _all = (x[ok], z[ok], P[ok], sx[ok], sz[ok], sy[ok])
    return _all


def room(px, pz):
    """м до ближайшей детали выше 0,7 м"""
    x, z, P, sx, sz, sy = solids()
    near = np.flatnonzero((abs(x - px) < 60) & (abs(z - pz) < 60) & (np.maximum(sx, sz) < 110))
    best = 99.0
    for i in near:
        m = P[i]
        ax = np.array([m[0], m[8]]) / sx[i]
        az = np.array([m[2], m[10]]) / sz[i]
        if abs(m[4] / sx[i]) > 0.3 or abs(m[6] / sz[i]) > 0.3:  # лежит боком: круг
            best = min(best, math.hypot(x[i] - px, z[i] - pz) - min(sx[i], sz[i], sy[i]) / 2)
            continue
        d = np.array([px - x[i], pz - z[i]])
        a, b = max(0, abs(d @ ax) - sx[i] / 2), max(0, abs(d @ az) - sz[i] / 2)
        best = min(best, math.hypot(a, b))
    return round(float(best), 1)


def free(px, pz, r=6.0):
    out = []
    for dx in np.arange(-r, r + .1, 2):
        for dz in np.arange(-r, r + .1, 2):
            k = room(px + dx, pz + dz)
            if k > 1.2:
                out.append((k, round(px + dx, 1), round(pz + dz, 1)))
    return sorted(out, key=lambda o: math.hypot(o[1] - px, o[2] - pz))


def radar():
    g = json.loads((ROOT / "assets/data/road_graph.json").read_text(encoding="utf-8"))
    N, L = g["nodes"], g["links"]
    out = {}
    for i, l in enumerate(L):
        if l[6] >= 1 and l[2] and l[3]:
            for a, b in ((l[0], l[1]), (l[1], l[0])):
                out.setdefault(a, []).append((b, i))
    pos = lambda n: np.array(N[n - 1][:2]) * S
    found = []
    for a in out:
        for b, i in out[a]:
            u = (pos(b) - pos(a)); n = np.hypot(*u)
            if n < 1: continue
            u /= n
            way, cur, last, used = float(n), b, a, [i]
            while way < 460:
                nxt = [(float((pos(c) - pos(cur)) @ u / max(.1, np.hypot(*(pos(c) - pos(cur))))), c, j) for c, j in out.get(cur, []) if c != last]
                if not nxt or max(nxt)[0] < .985: break
                _, c, j = max(nxt); way += float(np.hypot(*(pos(c) - pos(cur)))); last, cur = cur, c; used.append(j)
            if way >= 400:
                found.append((a, cur, used, way))
    res = []
    for a, b, used, way in sorted(found, key=lambda f: np.hypot(*(pos(f[0]) - np.array([-514, 970])))):
        mid = (pos(a) + pos(b)) / 2
        if any(np.hypot(*(mid - r[3])) < 250 for r in res): continue
        m = None; run = 0
        for j in used:
            p, q = pos(L[j][0]), pos(L[j][1]); run += float(np.hypot(*(q - p)))
            if run > way * .55: m = L[j]; c = (p + q) / 2; break
        u = (pos(b) - pos(a)); u /= np.hypot(*u)
        right = np.array([-u[1], u[0]])
        half = ((m[2] + m[3]) * m[4] + m[5]) * .5 * S
        for more in (1.6, 2.2, 3.0, 4.0):
            post = c + right * (half + more)
            if room(*post) > .8: break
        res.append((pos(a).round(1).tolist(), pos(b).round(1).tolist(), post.round(1).tolist(), mid, round(way), round(half, 1), room(*post)))
        if len(res) >= 14: break
    for r in res: print(r[0], r[1], "пост", r[2], "длина", r[4], "полширины", r[5], "свободно", r[6])


if __name__ == "__main__":
    a = sys.argv[1:]
    if a[:1] == ["radar"]: radar()
    elif a[:1] == ["free"]:
        v = [float(k) for k in a[1:]]; print("в точке", room(*v[:2])); print(free(*v)[:14])
    else: raise SystemExit(__doc__)

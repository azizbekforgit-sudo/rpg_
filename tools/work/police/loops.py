#!/usr/bin/env python3
"""Круги для погони: 2-3 км по широким дорогам, без тупиков, дворов и крутых разворотов.
Пишет точки [x, z] в метрах; игра соединяет их сама (scripts/life/convoy.gd plan). Запуск: python tools/work/police/loops.py"""
import heapq, json, math, pathlib, random
R = pathlib.Path(__file__).resolve().parents[3]
S = .28
g = json.loads((R / "assets/data/road_graph.json").read_text("utf8"))
walled = {int(w[0]) for w in json.loads((R / "assets/data/road_blocks.json").read_text("utf8")).get("walls", [])}
P = [None] + [(n[0] * S, n[1] * S) for n in g["nodes"]]
L = [None] + g["links"]
near = {}
for i in range(1, len(L)):
    for n in L[i][:2]:
        near.setdefault(n, []).append(i)


def way(e):
    a, b = L[e[0]][:2]
    return (a, b) if e[1] > 0 else (b, a)


def unit(e):
    a, b = way(e)
    d = (P[b][0] - P[a][0], P[b][1] - P[a][1])
    n = math.hypot(*d) or 1
    return d[0] / n, d[1] / n


def size(i):
    a, b = L[i][:2]
    return math.dist(P[a], P[b])


def exits(e):
    node = way(e)[1]
    u = unit(e)
    for i in near[node]:
        if i == e[0] or i in walled or L[i][6] < 1:
            continue
        for d in (1, -1):
            f = (i, d)
            if way(f)[0] == node and L[i][2 if d > 0 else 3] > 0:
                v = unit(f)
                if u[0] * v[0] + u[1] * v[1] > -0.25:
                    yield f


def path(a, b, ban):
    heap, cost, back = [(0, a)], {a: 0}, {}
    while heap:
        c, e = heapq.heappop(heap)
        if e == b:
            out = [e]
            while e in back:
                e = back[e]
                out.append(e)
            return out[::-1]
        if c > cost[e]:
            continue
        for f in exits(e):
            n = c + size(f[0]) + (600 if f[0] in ban else 0)
            if n < cost.get(f, 1e9):
                cost[f], back[f] = n, e
                heapq.heappush(heap, (n, f))


def loop(rnd, home):
    big = [(i, d) for i in range(1, len(L)) if L[i][6] >= 1 and i not in walled for d in (1, -1)
           if L[i][2 if d > 0 else 3] > 0 and size(i) > 20 and math.dist(P[L[i][0]], home) < 800]
    if len(big) < 10:
        return
    pts = [rnd.choice(big) for _ in range(3)]
    out = []
    for k in range(3):
        leg = path(pts[k], pts[(k + 1) % 3], {e[0] for e in out})
        if not leg:
            return
        out += leg[:-1]
    ids = [e[0] for e in out]
    total = sum(size(i) for i in ids)
    if len(set(ids)) == len(ids) and 2000 <= total <= 3600:
        return out, total


if __name__ == "__main__":
    rnd = random.Random(5)
    got = []
    homes = [(-514, 970), (12, 124), (537, -321), (1000, 800), (398, 1500), (-400, -200), (300, 600), (-900, 300)]
    for home in homes:
        for _ in range(400):
            r = loop(rnd, home)
            if r is None:
                continue
            mine = {e[0] for e in r[0]}
            if any(len(mine & o) > .35 * len(mine) for _, _, o in got):
                continue
            got.append((r[0], r[1], mine))
            break
    for out, total, _ in got:
        marks, run = [], 0
        for e in out:
            run += size(e[0])
            if run > 180 or not marks:
                run = 0
                a, b = way(e)
                marks.append([round((P[a][0] + P[b][0]) / 2, 1), round((P[a][1] + P[b][1]) / 2, 1)])
        print(round(total), len(marks), json.dumps(marks))

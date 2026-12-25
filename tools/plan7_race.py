"""Кольцо гонки: 1,2-1,5 км по проспектам. python tools/plan7_race.py          показать кольцо и что на нём стоит
python tools/plan7_race.py --write  записать в assets/data/missions/race.json и место race_start в story_places.json"""
import heapq, json, math, struct, sys
import numpy as np
sys.stdout.reconfigure(encoding='utf-8')
S = 1 / 3.571 # метров в stud
LO, HI = 1200, 1500 # м, длина круга
LAPS, GATES = 2, 320 # кругов; ворота через столько studs
SIDE = 5.0 # studs от середины: полоса соперников
HW = {'primary', 'secondary', 'tertiary', 'primary_link', 'secondary_link', 'tertiary_link', 'trunk', 'trunk_link'}
RACE, PLACES = 'assets/data/missions/race.json', 'assets/data/story_places.json'
g = json.load(open('assets/data/road_graph.json')); N = [None] + [np.array(n[:2]) * S for n in g['nodes']]
places = json.load(open(PLACES, encoding='utf-8'))
home = np.array([places['osh_wedding']['x'], places['osh_wedding']['z']]) * S # отсюда игрок едет на гонку
OUT = {}
for i, l in enumerate(g['links']):
    if l[9] not in HW or int(l[8]) & 16: continue
    a, b = int(l[0]), int(l[1]); L = float(np.linalg.norm(N[b] - N[a]))
    if l[2]: OUT.setdefault(a, []).append((b, L, i))
    if l[3]: OUT.setdefault(b, []).append((a, L, i))
def ang(a, b, c):
    u, v = N[b] - N[a], N[c] - N[b]
    return abs((math.atan2(v[1], v[0]) - math.atan2(u[1], u[0]) + math.pi) % (2 * math.pi) - math.pi)
def half(l): return ((l[2] + l[3]) * l[4] + l[5]) / 2 * S
def rings():
    """кольца вокруг кварталов: узкие «туда и обратно по одному проспекту» не считаются"""
    found = {}
    for a in OUT:
        if np.linalg.norm(N[a] - home) > 2500: continue
        for b, L, i in OUT[a]:
            q = [(L, b, a, i, (a, b), (i,))]; seen = set()
            while q:
                d, v, u, k, path, ids = heapq.heappop(q)
                if d > HI or (v, k) in seen: continue
                seen.add((v, k))
                if v == a:
                    if d >= LO and ang(u, a, b) < 2.2: found[frozenset(ids)] = (d, path[:-1], ids)
                    break
                for w, M, k2 in OUT.get(v, []):
                    if k2 != k and ang(u, v, w) < 2.2 and (w == a or w not in path): heapq.heappush(q, (d + M, w, v, k2, path + (w,), ids + (k2,)))
    for d, p, ids in found.values():
        P = np.array([N[i] for i in p]); Q = np.roll(P, -1, 0)
        area = abs(np.sum(P[:, 0] * Q[:, 1] - Q[:, 0] * P[:, 1])) / 2
        if area > 30000 and min(half(g['links'][i]) for i in ids) > 3: yield float(np.linalg.norm(P - home, axis=1).min()), d, p, ids
def smooth(P):
    """равные шаги 9 м и скруглённые углы"""
    P = np.vstack([P, P[:1]]); d = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]; n = int(d[-1])
    s = np.linspace(0, d[-1], n, endpoint=False); Q = np.stack([np.interp(s, d, P[:, k]) for k in (0, 1)], 1)
    k = 15; ker = np.hanning(k + 2)[1:-1]; ker /= ker.sum(); pad = np.vstack([Q[-k:], Q, Q[:k]])
    return np.stack([np.convolve(pad[:, j], ker, 'same')[k:-k] for j in (0, 1)], 1)[::9]
away, length, nodes, ids = min(rings(), key=lambda r: r[0]); n = len(nodes)
def one_way(k): return not (g['links'][ids[k]][2] and g['links'][ids[k]][3])
best = (0, 0) # самый длинный прямой кусок с односторонним движением: там старт, соперники рядом и не по встречной
for i in range(n):
    L, k = 0.0, 0
    while k < n and one_way((i + k) % n):
        a, b, c = (nodes[(i + k + j) % n] for j in range(3)); L += float(np.linalg.norm(N[b] - N[a])); k += 1
        if ang(a, b, c) > .35: break
    best = max(best, (L, i))
L, i = best; order = nodes[i:] + nodes[:i]; P = []
for a, b in zip(order, order[1:] + order[:1]): # углы срезаны на 6 м
    d = np.linalg.norm(N[b] - N[a]); u = (N[b] - N[a]) / max(d, .01); c = min(6.0, d * .3); P += [N[a] + u * c, N[b] - u * c]
loop = smooth(np.array(P)); s = int(min(L * .4, 90) / 9); loop = np.roll(loop, -s, 0); u = loop[1] - loop[-1]; u /= np.linalg.norm(u)
R = np.roll(loop, -1, 0) - np.roll(loop, 1, 0); R /= np.linalg.norm(R, axis=1)[:, None]; right = np.stack([-R[:, 1], R[:, 0]], 1)

# что стоит на пути: всё между 0,75 и 2,3 м над дорогой в 1,2 м от полос соперников
info = json.load(open('assets/map/index.json')); cs = info['chunk']; ALL = np.vstack([loop + right * SIDE * S * k for k in (-1, 0, 1)]); hits = {}
fine = []
for A in np.split(ALL, 3):
    B = np.roll(A, -1, 0); fine += [A + (B - A) * t for t in (0, .25, .5, .75)]
ALL = np.vstack(fine)
for m_ in info['chunks']:
    x, z = map(int, m_.split('_')) if m_ != 'big' else (0, 0); ox, oz = (x * cs, z * cs) if m_ != 'big' else (0, 0)
    mine = ALL if m_ == 'big' else ALL[(np.abs(ALL[:, 0] - (x + .5) * cs) < cs / 2 + 20) & (np.abs(ALL[:, 1] - (z + .5) * cs) < cs / 2 + 20)]
    if not len(mine): continue
    b = open(f'assets/map/{m_}.nvm', 'rb').read(); _, cnt, solid = struct.unpack_from('<III', b); q = 12
    for _ in range(cnt):
        k = struct.unpack_from('<IIII', b, q)[3]; q += 16
        a = np.frombuffer(b, '<f4', k * 16, q).reshape(k, 16)[:, :12].reshape(k, 3, 4).astype(float); q += k * 64
        ext = np.abs(a[:, 1, :3]).sum(1) / 2; c = a[:, :, 3] + np.array([ox, 0, oz]); m = (c[:, 1] + ext > .75) & (c[:, 1] - ext < 2.3)
        for M, ce in zip(a[m], c[m]):
            near_ = mine[np.linalg.norm(mine - ce[[0, 2]], axis=1) < np.linalg.norm(M[[0, 2], :3]) / 2 + 2]
            if not len(near_): continue
            rel = np.stack([near_[:, 0] - ce[0], np.full(len(near_), 1.0 - ce[1]), near_[:, 1] - ce[2]], 1) @ np.linalg.pinv(M[:, :3]).T
            size = np.linalg.norm(M[:, :3], axis=0); gap = np.linalg.norm(np.maximum(np.abs(rel) * size - size / 2, 0), axis=1)
            if gap.min() < 1.2: w = near_[int(gap.argmin())]; hits[tuple(np.round(ce[[0, 2]], 1))] = (np.round(w).tolist(), np.round(size, 1).tolist())
real = float(np.linalg.norm(loop - np.roll(loop, -1, 0), axis=1).sum())
seg = loop - np.roll(loop, 1, 0); a = np.arctan2(seg[:, 1], seg[:, 0]); bend = np.abs((np.roll(a, -1) - a + np.pi) % (2 * np.pi) - np.pi)
print('круг', round(real), 'м, точек', len(loop), 'старт', loop[0].round(), 'прямая', round(L), 'м, от старта плова', round(float(np.linalg.norm(loop[0] - home))), 'м, самый резкий излом', round(float(bend.max()), 2), 'повороты в', [loop[k].round().tolist() for k in np.where(bend > .25)[0]])
print('препятствий на линии', len(hits), list(hits.values())[:20])
if '--write' in sys.argv:
    D = json.load(open(RACE, encoding='utf-8')); r = next(s for s in D['stages'] if s['id'] == 'race')
    r.update(loop=[[round(float(v) / S, 1) for v in p] for p in loop], laps=LAPS, gates_every=GATES)
    r.pop('widths', None)
    r['how'] = r['how'].replace('3 круга', f'{LAPS} круга'); r['how_uz'] = r['how_uz'].replace('3 aylana', f'{LAPS} aylana')
    json.dump(D, open(RACE, 'w', encoding='utf-8', newline='\n'), ensure_ascii=False, indent=1)
    places['race_start'] = {'x': r['loop'][0][0], 'y': .66, 'z': r['loop'][0][1], 'yaw': round(math.atan2(-u[0], -u[1]), 4), 'half': 12.5}
    json.dump(places, open(PLACES, 'w', encoding='utf-8', newline='\n'), ensure_ascii=False, indent=1)

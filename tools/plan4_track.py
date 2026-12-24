"""Маршрут красной машины в погоне: замкнутый, по широким проспектам. python tools/plan4_track.py
Точки снимает с графа дорог (середина своей половины, срезает углы дугой), проверяет карту на препятствия и пишет в chapter_one.json."""
import heapq, json, math, struct, sys
import numpy as np
sys.stdout.reconfigure(encoding='utf-8')
S = 1 / 3.571
F = 'assets/data/chapter_one.json'
WAY = [(250, 485), (480, 1080), (600, 1350), (1080, 1630), (1210, 1520), (950, 900), (500, -250), (0, -1500), (-620, -1330), (35, -75), (250, 485)] # м, перекрёстки
WIDE = {'primary', 'secondary', 'primary_link', 'secondary_link'}
g = json.load(open('assets/data/road_graph.json')); N = np.array([n[:2] for n in g['nodes']]) * S
OUT = {}
for i, l in enumerate(g['links']):
    if l[9] not in WIDE or int(l[8]) & 16: continue
    a, b = int(l[0]) - 1, int(l[1]) - 1
    if l[2]: OUT.setdefault(a, []).append((b, i, l[2]))
    if l[3]: OUT.setdefault(b, []).append((a, i, l[3]))
def near(p, k=14): return sorted(OUT, key=lambda n: np.linalg.norm(N[n] - p))[:k]
def path(a, goals, came):
    q = [(0.0, a, came, (a,))]; seen = set()
    while q:
        d, v, u, p = heapq.heappop(q)
        if (v, u) in seen: continue
        seen.add((v, u))
        if v in goals and len(p) > 1: return d, p
        for w, i, _ in OUT.get(v, []):
            if u is not None:
                x, y = N[v] - N[u], N[w] - N[v]; t = abs((math.atan2(y[1], y[0]) - math.atan2(x[1], x[0]) + math.pi) % (2 * math.pi) - math.pi)
                if t > 2.4: continue # без разворотов
            heapq.heappush(q, (d + float(np.linalg.norm(N[w] - N[v])), w, v, p + (w,)))
def width(a, b):
    return next(((g['links'][i], n) for w, i, n in OUT[a] if w == b))
def lane(a, b):
    """середина своей половины дороги, м вправо от оси"""
    l, n = width(a, b); w = l[4] * S
    return (l[5] * S / 2 + n * w / 2) if l[2] and l[3] else 0.0
def ring():
    best = None
    for s in near(np.array(WAY[0])):
        full, came, ok = (s,), None, True
        for p in WAY[1:-1]:
            r = path(full[-1], set(near(np.array(p), 6)), full[-2] if len(full) > 1 else None)
            if r is None: ok = False; break
            full += r[1][1:]
        r = path(full[-1], {s}, full[-2]) if ok else None
        if r: 
            full += r[1][1:]; L = sum(np.linalg.norm(N[b] - N[a]) for a, b in zip(full, full[1:]))
            if len(set(full[:-1])) == len(full) - 1 and (best is None or L < best[0]): best = (L, full)
    return best
def smooth(P, closed, step=9.0):
    """равные шаги и скруглённые углы"""
    P = np.array(P); 
    if closed: P = np.vstack([P, P[:1]])
    d = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]; n = int(d[-1] / 1.0)
    s = np.linspace(0, d[-1], n, endpoint=not closed); Q = np.stack([np.interp(s, d, P[:, k]) for k in (0, 1)], 1)
    k = 15; ker = np.hanning(k + 2)[1:-1]; ker /= ker.sum()
    pad = np.vstack([Q[-k:], Q, Q[:k]]) if closed else np.vstack([np.repeat(Q[:1], k, 0), Q, np.repeat(Q[-1:], k, 0)])
    R = np.stack([np.convolve(pad[:, j], ker, 'same')[k:-k] for j in (0, 1)], 1)
    return R[::int(step)]
def line(nodes):
    out = []
    for a, b in zip(nodes, nodes[1:]):
        L = np.linalg.norm(N[b] - N[a]); u = (N[b] - N[a]) / max(L, .01); r = np.array([-u[1], u[0]]); o = r * lane(a, b); c = min(6.0, L * .3)
        out += [N[a] + u * c + o, N[b] - u * c + o]
    return out
L, nodes = ring()
loop = smooth(line(nodes), True)
D = json.load(open(F, encoding='utf-8')); places = json.load(open('assets/data/story_places.json', encoding='utf-8'))
p = places['drop']; f = np.array([-math.sin(p['yaw']), -math.cos(p['yaw'])]); r = np.array([-f[1], f[0]]); o = np.array([p['x'], p['z']]) * S
lead = [o + r * 1.75 + f * t for t in range(0, 400, 8)]
j = [int(np.argmin(np.linalg.norm(loop - q, axis=1))) for q in lead]; dist = [float(np.linalg.norm(loop[k] - q)) for k, q in zip(j, lead)]
cut = next(i for i, d in enumerate(dist) if d < 16); enter = (j[cut] + 2) % len(loop) # въезд на проспект
lead = smooth(lead[:cut] + [loop[enter]], False); loop = np.roll(loop, -enter, 0)

# что стоит на пути: всё между 0,45 и 2,5 м над дорогой в 1,6 м от линии
info = json.load(open('assets/map/index.json')); cs = info['chunk']; ALL = np.vstack([lead, loop]); hits = {}
for n in info['chunks']:
    x, z = map(int, n.split('_')) if n != 'big' else (0, 0); ox, oz = (x * cs, z * cs) if n != 'big' else (0, 0)
    mine = ALL if n == 'big' else ALL[(np.abs(ALL[:, 0] - (x + .5) * cs) < cs / 2 + 20) & (np.abs(ALL[:, 1] - (z + .5) * cs) < cs / 2 + 20)]
    if not len(mine): continue
    b = open(f'assets/map/{n}.nvm', 'rb').read(); _, cnt, solid = struct.unpack_from('<III', b); q = 12
    for _ in range(cnt):
        k = struct.unpack_from('<IIII', b, q)[3]; q += 16
        a = np.frombuffer(b, '<f4', k * 16, q).reshape(k, 16)[:, :12].reshape(k, 3, 4).astype(float); q += k * 64
        ext = np.abs(a[:, 1, :3]).sum(1) / 2; c = a[:, :, 3] + np.array([ox, 0, oz]); m = (c[:, 1] + ext > .75) & (c[:, 1] - ext < 2.3)
        for M, ce in zip(a[m], c[m]):
            near_ = mine[np.linalg.norm(mine - ce[[0, 2]], axis=1) < np.linalg.norm(M[[0, 2], :3]) / 2 + 2]
            if not len(near_): continue
            inv = np.linalg.pinv(M[:, :3]); rel = np.stack([near_[:, 0] - ce[0], np.full(len(near_), 1.0 - ce[1]), near_[:, 1] - ce[2]], 1) @ inv.T
            size = np.linalg.norm(M[:, :3], axis=0); gap = np.linalg.norm(np.maximum(np.abs(rel) * size - size / 2, 0), axis=1)
            if gap.min() < 1.6: w = near_[int(gap.argmin())]; hits[(round(w[0] / 10), round(w[1] / 10))] = (np.round(w).tolist(), np.round(size, 1).tolist())
print('кольцо', round(L), 'м, точек', len(loop), 'подъезд', len(lead) * 9, 'м, въезд', loop[0].round(), 'самая узкая половина, м', round(min(width(a, b)[1] * width(a, b)[0][4] * S for a, b in zip(nodes, nodes[1:])), 1))
print('препятствий на линии', len(hits), list(hits.values())[:20])
if '--dry' not in sys.argv:
    st = next(s for s in D['stages'] if s['id'] == 'chase'); q = lambda P: [[round(float(v) / S, 1) for v in p] for p in P]
    st['track'] = {'lead': q(lead), 'loop': q(loop)}
    json.dump(D, open(F, 'w', encoding='utf-8', newline='\n'), ensure_ascii=False, indent=1)
np.save(sys.argv[-1], ALL) if sys.argv[-1].endswith('.npy') else None

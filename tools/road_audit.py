#!/usr/bin/env python3
"""Что стоит на дороге. Едет по каждой полосе города и ищет твёрдые детали карты и районов, в которые упрётся машина.
  python tools/road_audit.py        -> docs/plan10/ROADS.md и assets/data/road_blocks.json. Игру не запускает.
road_blocks.json: "posts" [[x, z]] м: узкие предметы (столб, дерево, фонарь), их можно спрятать; "walls" [[связь, x, z, ширина]]: дом или забор, прятать нельзя;
"foot" номера связей foot_graph.json (с 1), которые идут сквозь дом, забор или предмет; "walks" [[[x, z], ...]] м: где у большой дороги нет ни одного
узла foot_graph, свободный тротуар вдоль неё, точки по порядку.
Деталь мешает, если она выше 0,35 м и ниже 1,6 м над дорогой и заходит ближе 0,95 м к середине полосы."""
import collections, json, math, pathlib, struct, sys
import numpy as np
for s in (sys.stdout, sys.stderr): s.reconfigure(encoding='utf-8', errors='replace')
ROOT = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else pathlib.Path(__file__).resolve().parents[1]); S = 0.28
A = ROOT / 'assets'; ROAD = 0.17; HALF = 0.95; LOW, HIGH = 0.35, 1.6; THIN = 1.6

def boxes(d, name, off):
    raw = (d / f'{name}.nvm').read_bytes(); n, k = struct.unpack_from('<2I', raw, 4)
    a = np.frombuffer(raw, '<f4', offset=len(raw) - k * 64).reshape(-1, 16) if k else np.zeros((0, 16), 'f4')
    a = a.astype('f8').copy(); a[:, 3] += off[0]; a[:, 11] += off[1]
    return a

def hidden(hide):
    g = {'boxes': collections.defaultdict(list), 'keep': collections.defaultdict(list)}
    for k in g:
        for b in hide.get(k, []):
            x0, x1 = sorted((b[0], b[2])); z0, z1 = sorted((b[1], b[3]))
            for cx in range(int(x0 // 32), int(x1 // 32) + 1):
                for cz in range(int(z0 // 32), int(z1 // 32) + 1): g[k][cx, cz].append((x0, z0, x1, z1))
    def inside(G, x, z): return any(a <= x < c and b <= z < d for a, b, c, d in G.get((int(x // 32), int(z // 32)), ()))
    return lambda x, z: inside(g['boxes'], x, z) and not inside(g['keep'], x, z)

WHERE = {'map': 'карта', 'districts': 'новый район', 'prop': 'дерево, фонарь или предмет'}

def props(cells, hid):
    """деревья, фонари и мелкие предметы лежат не в кусках карты, а списками"""
    at = []
    f = A / 'map/green.json'
    if f.exists():
        for c in json.load(open(f, encoding='utf-8'))['chunks'].values():
            at += [(t[1], t[3]) for t in c.get('t', []) if int(t[6]) != 2] + [(t[2], t[4]) for t in c.get('l', [])]
    f = A / 'data/prop_index.json'
    if f.exists(): at += [(r[2] * S, r[3] * S) for r in json.load(open(f, encoding='utf-8')) if r[1] != 'tree' and not str(r[1]).startswith('lamp_')]
    r = 0.15; h = np.array([r, 1.0, r])
    for x, z in at:
        if not hid(x, z): cells[int(x // 16), int(z // 16)].append(('prop', x, 1.2, z, np.eye(3), h, h))

def touch(cells, x, z, r, y=ROAD):
    """твёрдая деталь ближе r м к точке на высоте тела"""
    for q in cells.get((int(x // 16), int(z // 16)), ()):
        if abs(x - q[1]) > q[6][0] + r or abs(z - q[3]) > q[6][2] + r: continue
        s = np.linalg.norm(q[4], axis=0); s[s == 0] = 1
        gap = np.maximum(np.abs(q[4].T @ np.array([x - q[1], y + 0.9 - q[2], z - q[3]]) / s) - q[5] * s, 0)
        if math.hypot(gap[0], gap[2]) < r and gap[1] < 0.5: return True
    return False

def feet(cells):
    d = json.load(open(A / 'data/foot_graph.json', encoding='utf-8')); n = [(v[0] * S, v[1] * S, v[2] * S) for v in d['nodes']]; bad = []
    for i, (a, b, fl) in enumerate(d['links']):
        (ax, ay, az), (bx, by, bz) = n[a - 1], n[b - 1]; ln = math.hypot(bx - ax, bz - az); k = max(1, int(ln / 0.7))
        if any(touch(cells, ax + (bx - ax) * t / k, az + (bz - az) * t / k, 0.2, ay + (by - ay) * t / k) for t in range(k + 1)): bad.append(i + 1)
    return bad, n, len(d['links'])

def walks(cells, N, L, nodes):
    """свободный тротуар у дорог, где людям негде появиться"""
    G = collections.defaultdict(list)
    for x, y, z in nodes: G[int(x // 32), int(z // 32)].append((x, z))
    near = lambda x, z: any(math.hypot(x - a, z - b) < 30 for cx in (-1, 0, 1) for cz in (-1, 0, 1) for a, b in G.get((int(x // 32) + cx, int(z // 32) + cz), ()))
    lanes = collections.defaultdict(list); out = []
    for l in L:
        ax, az, bx, bz = (v * S for v in (*N[l[0] - 1][:2], *N[l[1] - 1][:2])); ln = math.hypot(bx - ax, bz - az)
        if ln < 1: continue
        for k in range(int(ln // 8) + 2):
            t = min(1, k * 8 / ln); x, z = ax + (bx - ax) * t, az + (bz - az) * t; lanes[int(x // 32), int(z // 32)].append((x, z, l[4] * S * max(l[2], l[3]) + l[5] * S / 2))
    onroad = lambda x, z, own: any(math.hypot(x - a, z - b) < w for cx in (-1, 0, 1) for cz in (-1, 0, 1) for a, b, w in lanes.get((int(x // 32) + cx, int(z // 32) + cz), ()))
    for l in L:
        if l[6] < 1 or l[2] + l[3] < 2: continue
        ax, az, bx, bz = (v * S for v in (*N[l[0] - 1][:2], *N[l[1] - 1][:2])); ln = math.hypot(bx - ax, bz - az)
        if ln < 12: continue
        ux, uz = (bx - ax) / ln, (bz - az) / ln
        for side in (1, -1):
            if 0 in (l[2], l[3]): edge = (l[2] + l[3]) * l[4] * S / 2
            else: edge = l[5] * S / 2 + (l[2] if side > 0 else l[3]) * l[4] * S
            c = side * (edge + 2.2); run = []
            for k in range(int(ln // 3) + 1):
                x = ax + ux * k * 3 - uz * c; z = az + uz * k * 3 + ux * c
                if near(x, z) or touch(cells, x, z, 0.5) or onroad(x, z, l):
                    if len(run) > 3: out.append(run)
                    run = []
                else: run.append([round(x, 1), round(z, 1)])
            if len(run) > 3: out.append(run)
    return [r[::4] + ([r[-1]] if (len(r) - 1) % 4 else []) for r in out]

def main():
    g = json.load(open(A / 'data/road_graph.json', encoding='utf-8')); N, L = g['nodes'], g['links']
    hf = A / 'districts/hide.json'; hid = hidden(json.load(open(hf, encoding='utf-8')) if hf.exists() else {})
    cells = collections.defaultdict(list); seen = 0
    for kind in ('map', 'districts'):
        d = A / kind
        if not (d / 'index.json').exists(): continue
        for name in json.load(open(d / 'index.json', encoding='utf-8'))['chunks']:
            if not (d / f'{name}.nvm').exists(): continue
            seen += 1
            off = (0, 0) if name.endswith('big') else tuple(int(v) * 64.0 for v in name.split('_'))
            a = boxes(d, name, off)
            if not len(a): continue
            R = a[:, [0, 1, 2, 4, 5, 6, 8, 9, 10]].reshape(-1, 3, 3); h = np.abs(a[:, 12:15]) / 2
            ext = np.einsum('nij,nj->ni', np.abs(R), h); y = a[:, 7]
            ok = (y - ext[:, 1] < ROAD + HIGH) & (y + ext[:, 1] > ROAD + LOW)
            for i in np.nonzero(ok)[0]:
                x, z = a[i, 3], a[i, 11]
                if kind == 'map' and hid(x, z): continue
                b = (kind, x, y[i], z, R[i], h[i], ext[i])
                for cx in range(int((x - ext[i, 0]) // 16), int((x + ext[i, 0]) // 16) + 1):
                    for cz in range(int((z - ext[i, 2]) // 16), int((z + ext[i, 2]) // 16) + 1): cells[cx, cz].append(b)
    out = []; km = 0; posts = set(); walls = []
    props(cells, hid)
    for li, l in enumerate(L):
        ax, az, bx, bz = (v * S for v in (*N[l[0] - 1][:2], *N[l[1] - 1][:2])); ln = math.hypot(bx - ax, bz - az)
        if ln < 2: continue
        ux, uz = (bx - ax) / ln, (bz - az) / ln; w, med, f, b = l[4] * S, l[5] * S, l[2], l[3]
        lanes = [(k - .5 - (f + b) / 2) * w for k in range(1, f + b + 1)] if 0 in (f, b) else [med / 2 + (k - .5) * w for k in range(1, f + 1)] + [-(med / 2 + (k - .5) * w) for k in range(1, b + 1)]
        for c in lanes:
            hit = {}
            n = max(2, int(ln // 1.0))
            for k in range(n + 1):
                t = ln * k / n; x = ax + ux * t - uz * c; z = az + uz * t + ux * c; km += ln / n
                for q in cells.get((int(x // 16), int(z // 16)), ()):
                    if id(q) in hit: continue
                    # ближайшее расстояние в осях детали
                    p = q[4].T @ np.array([x - q[1], ROAD + 0.9 - q[2], z - q[3]]); s = np.linalg.norm(q[4], axis=0); s[s == 0] = 1
                    gap = np.maximum(np.abs(p / s) - q[5] * s, 0)
                    if math.hypot(gap[0], gap[2]) < HALF and gap[1] < 0.75: hit[id(q)] = (x, z, q)
            if hit:
                for v in hit.values():
                    q = v[2]
                    if max(q[6][0], q[6][2]) * 2 <= THIN: posts.add((round(q[1], 2), round(q[3], 2)))
                    else: walls.append([li + 1, round(q[1], 1), round(q[3], 1), round(max(q[6][0], q[6][2]) * 2, 1)])
                pts = sorted((round(v[0]), round(v[1])) for v in hit.values()); big = max((max(v[2][6][0], v[2][6][2]) * 2) for v in hit.values())
                out.append(dict(link=li + 1, lane=round(c, 1), road=l[6], lanes=f + b, x=pts[len(pts) // 2][0], z=pts[len(pts) // 2][1], n=len(hit), wide=round(big, 1), src=collections.Counter(v[2][0] for v in hit.values()).most_common(1)[0][0]))
    out.sort(key=lambda r: (-r['road'], -r['lanes'], -r['n']))
    names = {2: 'главная', 1: 'обычная', 0: 'жилая/двор'}
    docs = ROOT / 'docs/plan10'; docs.mkdir(parents=True, exist_ok=True)
    c = collections.Counter(names[r['road']] for r in out); links = {r['link'] for r in out}
    t = [f'# Что стоит на дорогах\n', f'Проверено {km / 1000:.0f} км полос, кусков карты {seen}. Дорог с помехой: {len(links)}. ' + ', '.join(f'{k}: {v} полос' for k, v in c.items()) + '\n', '| Дорога | Связь | Место, м | Деталей | Размер, м | Откуда |', '| --- | --- | --- | --- | --- | --- |']
    t += [f"| {names[r['road']]}, полос {r['lanes']} | {r['link']} | {r['x']}, {r['z']} | {r['n']} | {r['wide']} | {WHERE[r['src']]} |" for r in out]
    (docs / 'ROADS.md').write_text('\n'.join(t) + '\n', encoding='utf-8')
    walls = [list(w) for w in sorted({tuple(w) for w in walls})]
    foot, nodes, all_foot = feet(cells); side = walks(cells, N, L, nodes); far = sum(math.dist(a, b) for r in side for a, b in zip(r, r[1:]))
    t.insert(2, f'Тропинок людей сквозь стену: {len(foot)} из {all_foot}. Тротуаров у больших дорог, где людям негде появиться: {len(side)}, {far / 1000:.1f} км\n'); print(t[2])
    (docs / 'ROADS.md').write_text('\n'.join(t) + '\n', encoding='utf-8')
    json.dump({'posts': sorted(posts), 'walls': walls, 'foot': foot, 'walks': side}, open(A / 'data/road_blocks.json', 'w', encoding='utf-8'), ensure_ascii=False)
    print(t[1], f'Столбов и деревьев на полосах: {len(posts)}, домов и заборов: {len(walls)}')
    return out

if __name__ == '__main__': main()

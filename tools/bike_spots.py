#!/usr/bin/env python3
"""Места для великов, скутеров, самокатов и скейтов (план 11, задача 49). Игру не запускает.
  python tools/bike_spots.py   -> assets/data/bike_spots.json: [[вид, x, z, yaw]] м и радианы
Вид: bike, moped, kick, skate. Место на тротуаре (foot_graph), по возможности в 1 м от стены, не на дороге,
не на зебре, не ближе 25 м друг к другу. Твёрдое ищет road_audit.touch."""
import collections, json, math, pathlib, random
import numpy as np
import road_audit as R

A, S = R.A, R.S
APART = 25.0
WALL = 1.0      # м от стены
LOOK = 6.0      # м: дальше стену не ищем


def load(name):
    return json.load(open(A / name, encoding='utf-8'))


def solid():
    """те же твёрдые детали, что у road_audit.main, но всё, что стоит от пола до пояса"""
    hf = A / 'districts/hide.json'
    hid = R.hidden(load('districts/hide.json') if hf.exists() else {})
    cells = collections.defaultdict(list)
    for kind in ('map', 'districts'):
        d = A / kind
        for name in load(f'{kind}/index.json')['chunks']:
            if not (d / f'{name}.nvm').exists():
                continue
            off = (0, 0) if name.endswith('big') else tuple(int(v) * 64.0 for v in name.split('_'))
            a = R.boxes(d, name, off)
            if not len(a):
                continue
            rot = a[:, [0, 1, 2, 4, 5, 6, 8, 9, 10]].reshape(-1, 3, 3)
            h = np.abs(a[:, 12:15]) / 2
            ext = np.einsum('nij,nj->ni', np.abs(rot), h)
            y = a[:, 7]
            # плоское (пол, тротуар, разметка) не мешает
            for i in np.nonzero(y + ext[:, 1] > 0.5)[0]:
                x, z = a[i, 3], a[i, 11]
                if kind == 'map' and hid(x, z):
                    continue
                b = (kind, x, y[i], z, rot[i], h[i], ext[i])
                for cx in range(int((x - ext[i, 0]) // 16), int((x + ext[i, 0]) // 16) + 1):
                    for cz in range(int((z - ext[i, 2]) // 16), int((z + ext[i, 2]) // 16) + 1):
                        cells[cx, cz].append(b)
    R.props(cells, hid)
    return cells


def near_segments(segs):
    """segs: (ax, az, bx, bz, запас). -> функция: точка ближе запаса к какому-то отрезку"""
    grid = collections.defaultdict(list)
    for s in segs:
        ax, az, bx, bz, w = s
        for cx in range(int((min(ax, bx) - w) // 32), int((max(ax, bx) + w) // 32) + 1):
            for cz in range(int((min(az, bz) - w) // 32), int((max(az, bz) + w) // 32) + 1):
                grid[cx, cz].append(s)

    def hit(x, z):
        for ax, az, bx, bz, w in grid.get((int(x // 32), int(z // 32)), ()):
            dx, dz = bx - ax, bz - az
            t = max(0.0, min(1.0, ((x - ax) * dx + (z - az) * dz) / (dx * dx + dz * dz or 1.0)))
            if math.hypot(x - ax - dx * t, z - az - dz * t) < w:
                return True
        return False
    return hit


def roads():
    g = load('data/road_graph.json')
    out = []
    for l in g['links']:
        (ax, az), (bx, bz) = (tuple(v * S for v in g['nodes'][i - 1][:2]) for i in l[:2])
        f, b, w, med = l[2], l[3], l[4] * S, l[5] * S
        half = (f + b) * w / 2 if 0 in (f, b) else med / 2 + max(f, b) * w
        out.append((ax, az, bx, bz, half + 0.6))
    return out


def candidates(cells):
    """точки у тротуаров: (x, z, yaw, у стены)"""
    d = load('data/foot_graph.json')
    n = [(v[0] * S, v[1] * S, v[2] * S, v[3] * S) for v in d['nodes']]
    cross = []
    for a, b, fl in d['links']:
        if fl & 1:
            cross.append((n[a - 1][0], n[a - 1][2], n[b - 1][0], n[b - 1][2], 3.5))
    for z in load('data/signals.json')['zebras']:
        x, at = (z['x'], z['z']) if isinstance(z, dict) else (z[0], z[1])
        cross.append((x, at, x, at, 8.0))
    on_road, on_zebra = near_segments(roads()), near_segments(cross)
    out = []
    for a, b, fl in d['links']:
        if fl & 1:
            continue
        (ax, ay, az, aw), (bx, by, bz, _) = n[a - 1], n[b - 1]
        ln = math.hypot(bx - ax, bz - az)
        if ln < 2:
            continue
        ux, uz = (bx - ax) / ln, (bz - az) / ln
        yaw = math.atan2(-ux, -uz)
        for k in range(int(ln // 6) + 1):
            t = min(ln, k * 6 + 2)
            px, pz, py = ax + ux * t, az + uz * t, ay + (by - ay) * t / ln
            for side in (1, -1):
                nx, nz = -uz * side, ux * side
                wall = None
                for step in range(1, int(LOOK / 0.25) + 1):
                    q = step * 0.25
                    if R.touch(cells, px + nx * q, pz + nz * q, 0.15, py):
                        wall = q
                        break
                off = wall - WALL if wall else max(aw / 2 - 0.4, 0.8)
                if off < 0.5:
                    continue
                x, z = px + nx * off, pz + nz * off
                if on_road(x, z) or on_zebra(x, z) or R.touch(cells, x, z, 0.55, py):
                    continue
                out.append((x, z, yaw, wall is not None))
    return out


def anchors():
    places = load('data/places.json')
    new = load('data/new_places.json')
    kinds = lambda *ks: [(p['x'], p['z']) for p in places if p['kind'] in ks]
    named = lambda *ks: [(new[k]['x'], new[k]['z']) for k in ks]
    homes = [(p['x'] * S, p['z'] * S) for p in load('data/npc_poi.json') if p['kind'] in ('home', 'door') and p['zone'] == 'yard']
    homes = [h for h in homes if math.hypot(h[0] - 400, h[1] - 500) < 1500]
    random.Random(11).shuffle(homes)
    park = named('Весь парк у озера', 'Вход в парк') + kinds('new_park_xiyobon', 'new_park_sohil', 'new_park_majmua', 'new_park_attraksion', 'new_park_janubiy')
    square = kinds('NewYearSquare', 'new_markaz_maydon', 'SportSquare', 'new_bog_kirish_maydoni', 'new_navoiy_mehmonxonasi_maydoni')
    # (вид, сколько, вокруг чего)
    return [
        ('moped', 12, named('Центральный базар', 'Круглый мост у базара') + kinds('new_markaziy_bozor', 'new_markaziy_bozor_shimol')),
        ('moped', 6, kinds('Cafe', 'new_park_choyxona')),
        ('moped', 7, kinds('Tsum')),
        ('bike', 12, kinds('FoodShop', 'Laundry', 'Tsum', 'new_vosxod_savdo_markazi')),
        ('bike', 10, named('Горный университет')),
        ('skate', 10, named('Стадион') + kinds('SportPalace', 'new_sogdiyona_stadioni')),
        ('kick', 12, square),
        ('kick', 13, park),
        ('skate', 10, park),
        ('bike', 10, park),
        ('bike', 18, homes[:60]),
    ]


def main():
    cand = candidates(solid())
    print(f'годных точек у тротуаров: {len(cand)}, из них у стены: {sum(c[3] for c in cand)}')
    out, taken = [], []

    def free(x, z):
        return all(math.hypot(x - a, z - b) >= APART for a, b in taken)

    for kind, want, at in anchors():
        got = 0
        # по кругу: по одному месту у каждой опоры; сперва у стены, потом любые, радиус растёт
        for reach, wall in ((60, True), (60, False), (150, True), (150, False), (350, False), (900, False)):
            pools = [sorted((c for c in cand if (c[3] or not wall) and math.hypot(c[0] - x, c[1] - z) < reach),
                            key=lambda c: math.hypot(c[0] - x, c[1] - z)) for x, z in at]
            pools = [iter(p) for p in pools]
            added = True
            while got < want and added:
                added = False
                for p in pools:
                    c = next((c for c in p if free(c[0], c[1])), None)
                    if c and got < want:
                        taken.append((c[0], c[1]))
                        out.append([kind, round(float(c[0]), 2), round(float(c[1]), 2), round(float(c[2]), 3)])
                        got += 1
                        added = True
            if got >= want:
                break
        if got < want:
            print(f'{kind}: только {got} из {want}')
    json.dump(out, open(A / 'data/bike_spots.json', 'w', encoding='utf-8'), separators=(',', ':'))
    print(f'мест: {len(out)}', dict(collections.Counter(r[0] for r in out)))


if __name__ == '__main__':
    main()

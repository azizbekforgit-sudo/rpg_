#!/usr/bin/env python3
"""Проверка новых домов по числам, по всем домам из assets/blocks/places.json.
  python tools/port/blocks_check.py [другой places.json] [папка с копией assets]
Нужна чистая карта в tools/port/streets_lib/cache (её делает build_streets.py). Печатает BLOCKS_OK или список и код 1."""
import json, math, pathlib, pickle, re, sys, collections
for _s in (sys.stdout, sys.stderr): _s.reconfigure(encoding='utf-8', errors='replace')
import numpy as np, shapely
from shapely import Polygon
ROOT = pathlib.Path(__file__).resolve().parents[2]; CACHE = ROOT / 'tools/port/streets_lib/cache'
sys.path.insert(0, str(ROOT / 'tools/port/streets_lib'))
from raster import City
import load
from friend import houses as friend_parts

SEC = 17.4; STAIR_AT = 6.4; STAIR = 2.6      # секция P5: пролёты 3,2 3,2 | 2,6 лестница | 2,6 3,2 2,6
DOOR_X = -0.61                               # HouseKit.DOOR_OFF: дверь от середины клетки, в зеркальной секции в другую сторону
TOWER_W = 5.2; TOWER_D = 5.7             # башня вдоль и поперёк дома
TOWER_DOOR = 3.17; PORCH_X = 1.25        # дверь башни от торца корпуса (K4: проём с крыльца)
NEAR = 2.2                                   # деталь старого дома: середина в контуре дома + столько
STREET_Y = 0.303                             # верх тротуара улиц
OLD = re.compile(r'/(DetailedBuildings|Buildings|Landmarks)/(Bldg_\d+|s\d+_b\d+)(/|$)')   # дома старой карты


def places(path):
    cells = json.load(open(path, encoding='utf-8'))['cells']
    keys = 'id type x y z yaw length width floors sections yard r g b seed tower'.split()
    return [{'tower': 0, **dict(zip(keys, row))} for rows in cells.values() for row in rows]


def axes(h):
    """вдоль дома, наружу во двор"""
    u = np.array([math.cos(h['yaw']), -math.sin(h['yaw'])])
    out = h['yard'] * np.array([math.sin(h['yaw']), math.cos(h['yaw'])])
    return u, out


def rect(h, a0, a1, n0, n1):
    """прямоугольник в осях дома: a вдоль (по местной X модели), n наружу во двор"""
    _, f = axes(h); x = np.array([f[1], -f[0]]); c = np.array([h['x'], h['z']])
    return Polygon([c + x * a + f * n for a, n in ((a0, n0), (a1, n0), (a1, n1), (a0, n1))])


def doors(h):
    """середины дверей вдоль местной X"""
    if h['type'] in ('G7', 'K4', 'D8'):       # один вход в башне (GalleryKit.doors)
        s = -1 if h['tower'] < 0 else 1
        inside = abs(h['tower']) == 2
        end = (-s * TOWER_W / 2 if inside else 0) + s * (h['length'] - (TOWER_W if inside else 0)) / 2
        return [end + s * (PORCH_X if h['type'] == 'K4' else TOWER_DOOR)]
    if h['type'] == 'S':
        return [0.0]                          # SchoolKit.doors: вход посередине двора
    if h['type'] != 'P5':
        return []
    n = max(1, int(h['sections'])); s = h['length'] / n; k = (s - STAIR) / (SEC - STAIR)
    at = STAIR_AT * k + STAIR / 2 - s / 2
    return [-h['length'] / 2 + s * (i + .5) + (-1 if i % 2 else 1) * (at + DOOR_X) for i in range(n)]


def main():
    path = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / 'assets/blocks/places.json'
    if not path.exists():
        print(f'СТОП: нет {path}. Его пишет tools/port/blocks.py'); raise SystemExit(1)
    H = places(path)
    P0 = np.load(CACHE / 'P.npy').astype(float); own = np.load(CACHE / 'own.npy', allow_pickle=True)
    cl = json.load(open(CACHE / 'cl.json'))
    names = [str(o) for o in own]
    old = friend_parts(own, P0) | np.array([bool(OLD.search(o)) for o in names])
    clean = City(P0, cl)
    if len(sys.argv) > 2:
        load.A = pathlib.Path(sys.argv[2]) / 'assets'
    now, _ = load.visible()                   # что сейчас лежит в assets
    nc = City(now, cl)
    now_keys = {tuple(k) for k in np.round(now[:, [3, 7, 11]] * 20).astype(int).tolist()}
    # земля без самих домов и без всего, что уже снято: пол старой комнаты не земля перед новой дверью
    left_over = np.array([tuple(k) in now_keys for k in np.round(P0[:, [3, 7, 11]] * 20).astype(int).tolist()])
    ground = City(P0[~old & left_over], cl)
    street = pickle.load(open(CACHE / 'street.pkl', 'rb'))
    road = street['road']; shapely.prepare(road)
    walk = street['street']; shapely.prepare(walk)

    # препятствия: всё, что стоит выше колена и ниже головы
    solid = np.flatnonzero((nc.top > .6) & (nc.low < 2.0) & (now[:, 15] > .3) & (nc.area > .02) & (nc.area < 4000))
    solid_poly = shapely.polygons(nc.poly[solid]); tree = shapely.STRtree(solid_poly)

    bad = collections.defaultdict(list); shops = 0
    near_by = collections.defaultdict(list)      # соседнее здание стоит вплотную: дома не двигаем, это не ошибка
    solid_mid = now[solid][:, [3, 11]]
    mid = P0[:, [3, 11]]
    size = np.sqrt(np.stack([(P0[:, [k, k + 4, k + 8]] ** 2).sum(1) for k in range(3)], 1))
    small = np.maximum(size[:, 0], size[:, 2]) < 2.5
    all_houses = json.load(open(ROOT / 'docs/plan16/houses.json', encoding='utf-8'))
    replaced = {h['id'] for h in H}

    def outside(o, q):
        d = q - (o['x'], o['z'])
        return np.maximum(np.abs(d @ (math.cos(o['yaw']), -math.sin(o['yaw']))) - o['length'] / 2,
                          np.abs(d @ (math.sin(o['yaw']), math.cos(o['yaw']))) - o['width'] / 2)
    signs = []                                   # вывески: под школьными остаются щиты друга
    for d in ('map', 'districts'):
        extra = (load.A if len(sys.argv) > 2 else ROOT / 'assets') / d / 'extra.json'
        if extra.exists():
            signs += [s for c in json.load(open(extra, encoding='utf-8')).values() for s in c.get('signs', [])]

    def school_keeps(h, same):
        """как в blocks.py: переходы между корпусами одной школы и щиты под вывесками оставлены нарочно"""
        school = h['id'].split(':')[0]
        O = np.array([outside(o, mid[same]) for o in H if o['type'] == 'S' and o['id'].split(':')[0] == school])
        keep = (O.min(0) > .3) & ((O < 6).sum(0) >= 2)
        at = P0[same][:, [3, 7, 11]]; tall = clean.top[same] - clean.low[same]; long = size[same].max(1)
        for s in signs:
            n, up = np.array(s['normal'], float), np.array(s['up'], float); d = at - s['pos']
            keep |= ((np.abs(d @ np.cross(up, n)) <= s['w'] / 2 + .4) & (np.abs(d @ up) <= s['h'] / 2 + .4) & (d @ n >= -.8) & (d @ n <= .2)
                     & (tall <= s['h'] + 1.2) & (long >= .7 * s['w']) & (long <= 1.6 * s['w'] + 2))
        return {i for i, k in zip(same, keep) if k}

    def neighbour(h, hit):
        """все мешающие детали чужие: середина за контуром этого дома или в контуре другого"""
        q = solid_mid[hit]; foreign = outside(h, q) > .05
        for o in all_houses:
            if o['id'] != h['id'] and math.dist((o['x'], o['z']), (h['x'], h['z'])) < (o['length'] + h['length']) / 2 + 20:
                foreign |= outside(o, q) <= .3
        return bool(foreign.all())
    for h in H:
        hid = h['id']; c = np.array([h['x'], h['z']]); u, f = axes(h)
        d = mid - c; along = d @ u; side = d @ f
        near = old & (np.abs(along) < h['length'] / 2 + NEAR) & (np.abs(side) < h['width'] / 2 + NEAR) & (clean.top > .45)
        file = hid.split(':')[0]
        if ':' in hid:
            same = [i for i in np.flatnonzero(near) if names[i].split(':')[0] in (file, '?')]
        else:
            z, b = file.split('/')
            same = [i for i in np.flatnonzero(near) if names[i].startswith(z + '/') and f'/{b}/' in names[i] + '/']
        out = outside(h, mid[same]) if same else []
        keep = {i for i, m in zip(same, out) if m > .9 and clean.top[i] < 1.2 and small[i]}          # скамейки и урны во дворе
        for o in all_houses:                                                                         # чужой дом вплотную
            if o['id'] not in replaced and same and math.dist((o['x'], o['z']), (h['x'], h['z'])) < (math.hypot(o['length'], o['width']) + math.hypot(h['length'], h['width'])) / 2 + NEAR:
                keep |= {i for i, m, q in zip(same, out, outside(o, mid[same])) if m > 0 and q <= 0}
        if h['type'] == 'S' and same:
            keep |= school_keeps(h, same)
        left = 0
        for i in same:
            if i in keep:
                continue
            if tuple(np.round(P0[i, [3, 7, 11]] * 20).astype(int).tolist()) not in now_keys:
                continue
            if h['type'] != 'S' and clean.top[i] < 4.6 and side[i] < -h['width'] / 2 + .6:
                shops += 1                    # витрины и вывески со стороны дороги остаются
            else:
                left += 1
        if left:
            bad['старые детали внутри нового дома'].append(f'{hid}: {left}')

        # окна в стене: длинные стороны не должны быть закрыты чужими телами
        half = h['length'] / 2; w = h['width'] / 2
        for name, strip in (('двор', rect(h, -half + 1, half - 1, w + .05, w + .3)), ('дорога', rect(h, -half + 1, half - 1, -w - .3, -w - .05))):
            tall = 4.0 if name == 'двор' else 4.75    # со стороны дороги остаются магазины 1-го этажа (до 4,6 м)
            hit = [j for j in tree.query(strip, 'intersects') if nc.top[solid[j]] > tall]
            if hit:
                area = shapely.union_all(solid_poly[hit]).intersection(strip).area
                if area > .5:
                    (near_by if neighbour(h, hit) else bad)['окна внутри стен'].append(f'{hid}: сторона «{name}», закрыто {area:.1f} м² из {strip.area:.0f}')

        for n, x in enumerate(doors(h), 1):
            p = rect(h, x - .05, x + .05, w + .35, w + .45).centroid
            y = float(ground.at(np.array([p.x]), np.array([p.y]))[3][0])
            y = max(y, 0.0)
            if walk.contains(p) and not road.contains(p):
                y = max(y, STREET_Y)
            if h['y'] - y > .2 or y - h['y'] > .2:
                bad['дверь не на уровне земли'].append(f'{hid} подъезд {n}: дверь {h["y"]:.2f}, земля {y:.2f}')
            front = rect(h, x - .7, x + .7, w + .05, w + (2.4 if h['type'] == 'S' else 1.5))   # у школы крыльцо со спуском
            hit = [j for j in tree.query(front, 'intersects') if nc.top[solid[j]] > h['y'] + .35 and nc.low[solid[j]] < h['y'] + 2.0
                   and solid_poly[j].intersection(front).area > .02]
            if hit:
                (near_by if neighbour(h, hit) else bad)['перед дверью занято'].append(f'{hid} подъезд {n}: деталей {len(hit)}')

        a = rect(h, -half, half, -w, w).intersection(road).area
        if a > .5:
            bad['дом на дороге'].append(f'{hid}: {a:.1f} м²')

        if abs(h['tower']) == 1:              # башня снаружи торца
            s = h['tower']
            box = rect(h, s * (half + .1), s * (half + TOWER_W), w - TOWER_D, w)
            a = box.intersection(road).area
            if a > .5:
                bad['башня на дороге'].append(f'{hid}: {a:.1f} м²')
            hit = [j for j in tree.query(box, 'intersects') if nc.top[solid[j]] > h['y'] + .6 and solid_poly[j].intersection(box).area > .05]
            if hit:
                (near_by if neighbour(h, hit) else bad)['в башне занято'].append(f'{hid}: деталей {len(hit)}')

    print(f'домов проверено: {len(H)}; витрин и вывесок оставлено деталей: {shops}')
    if not H:
        print('СТОП: в places.json нет домов'); raise SystemExit(1)
    for k, v in near_by.items():
        print(f'сосед вплотную, не ошибка: {k}: {len(v)}')
        for line in v[:20]:
            print('  ' + line)
    if not bad:
        print('BLOCKS_OK'); return
    for k, v in bad.items():
        print(f'\n{k}: {len(v)}')
        for line in v[:20]:
            print('  ' + line)
    print(f'\nBLOCKS_BAD {sum(map(len, bad.values()))}')
    raise SystemExit(1)


main()

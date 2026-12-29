#!/usr/bin/env python3
"""Проверка новых домов по числам, по всем домам из assets/blocks/places.json.
  python tools/port/blocks_check.py [другой places.json] [папка с копией assets] [--own | --new]
  --own: только высокие дома Умара (тип U, own_houses.py), --new: только новые модели; без ключа всё
Нужна чистая карта в tools/port/streets_lib/cache (её делает build_streets.py). Печатает BLOCKS_OK или список и код 1."""
import json, math, pathlib, pickle, re, struct, sys, collections
for _s in (sys.stdout, sys.stderr): _s.reconfigure(encoding='utf-8', errors='replace')
import numpy as np, shapely
from shapely import Polygon
ROOT = pathlib.Path(__file__).resolve().parents[2]; CACHE = ROOT / 'tools/port/streets_lib/cache'
sys.path.insert(0, str(ROOT / 'tools/port/streets_lib'))
from raster import City, outline
import load
from friend import houses as friend_parts
from blocks import STEPS, ends, files, gallery_ways, joined, replaced as rebuilt

SEC = 17.4; STAIR_AT = 6.4; STAIR = 2.6      # секция P5: пролёты 3,2 3,2 | 2,6 лестница | 2,6 3,2 2,6
DOOR_X = -0.61                               # HouseKit.DOOR_OFF: дверь от середины клетки, в зеркальной секции в другую сторону
TOWER_W = 5.2; TOWER_D = 5.7             # башня вдоль и поперёк дома
NEAR = 2.2                                   # деталь старого дома: середина в контуре дома + столько
STREET_Y = 0.303                             # верх тротуара улиц
OLD = re.compile(r'/(DetailedBuildings|Buildings|Landmarks)/(Bldg_\d+|s\d+_b\d+)(/|$)')   # дома старой карты


def places(path):
    cells = json.load(open(path, encoding='utf-8'))['cells']
    keys = 'id type x y z yaw length width floors sections yard r g b seed tower front'.split()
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
    if h['type'] in ('G7', 'K4', 'D8'):       # входы в башнях и ступени на галерею (GalleryKit.doors)
        return [x for x, _ in gallery_ways(h)]
    if h['type'] == 'S':                      # SchoolKit.doors: вход посередине двора; front >= 500: его нет
        return [] if h.get('front', 0.0) >= 500 else [0.0]
    if h['type'] not in ('P5', 'N'):
        return []
    n = max(1, int(h['sections'])); s = h['length'] / n; k = (s - STAIR) / (SEC - STAIR)
    at = STAIR_AT * k + STAIR / 2 - s / 2
    return [-h['length'] / 2 + s * (i + .5) + (-1 if i % 2 else 1) * (at + DOOR_X) for i in range(n)]


def walls(folder):
    """невидимые стены кусков карты: прямоугольники сверху, низ и верх"""
    out = [np.zeros((0, 16))]; inside = load.hide()
    for d in ('map', 'districts'):
        for n in json.load(open(folder / d / 'index.json'))['chunks']:
            f = folder / d / f'{n}.nvm'
            if not f.exists():
                continue
            b = f.read_bytes(); g, ns = struct.unpack_from('<2I', b, 4); o = 12
            for _ in range(g):
                o += 16 + struct.unpack_from('<4I', b, o)[3] * 64
            a = np.frombuffer(b, '<f4', ns * 16, o).reshape(-1, 16).astype(float)
            if n != 'big':
                ox, oz = (int(v) * 64. for v in n.split('_')); a[:, 3] += ox; a[:, 11] += oz
            for k in range(3):               # у стен в базисе только поворот, размер лежит в 12..14
                a[:, [k, 4 + k, 8 + k]] *= np.abs(a[:, [12 + k]])
            if d == 'map' and len(a):        # как Hide.cut в игре: под новыми районами стены старой карты не строятся
                wide, high, deep = (np.abs(a[:, k:k + 3]).sum(1) for k in (0, 4, 8))
                gone = inside(a[:, 3], a[:, 11])
                if n == 'big':               # большая деталь прячется только целиком
                    for i in np.flatnonzero(gone):
                        gx, gz = np.meshgrid(np.linspace(-.49, .49, int(wide[i] // 4) + 2), np.linspace(-.49, .49, int(deep[i] // 4) + 2))
                        gone[i] = inside(a[i, 3] + wide[i] * gx.ravel(), a[i, 11] + deep[i] * gz.ravel()).all()
                a = a[~(gone & ~((high < .6) & (np.minimum(wide, deep) > 30) & (a[:, 7] < 1)))]
            out.append(a)
    a = np.concatenate(out)
    tall = np.abs(a[:, 4:7]).sum(1) / 2
    return shapely.polygons(outline(a)[0]), a[:, 7] - tall, a[:, 7] + tall


def body_box(h):
    """место нового дома вместе с наружной башней"""
    half, w = h['length'] / 2, h['width'] / 2
    body = rect(h, -half, half, -w, w)
    return shapely.union_all([body] + [rect(h, s * half, s * (half + TOWER_W), w - TOWER_D, w) for s in ends(h)])


def plan(a, form):
    """детали сверху; круглые в плане кругом"""
    p = shapely.polygons(outline(a)[0]); up = np.hypot(a[:, 5], a[:, 6]) < .02 * np.abs(a[:, 4])      # ось цилиндра это местная X
    for k in np.flatnonzero((form == 1) & up):
        p[k] = shapely.Point(a[k, 3], a[k, 11]).buffer(math.hypot(a[k, 1], a[k, 9]) / 2)
    return p


def report(bad, near_by):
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


def own_check(folder, H, bad, near_by):
    """дома Умара (U): подъезды и окна по готовым кускам карты и own.json"""
    from own_houses import World, LOW, H as FLOOR, SW, SD, FRONT, WINDOW, FAR, FINE
    from scipy.spatial import cKDTree
    U = {h['id']: h for h in H if h['type'] == 'U'}
    for h in H:
        if h['type'] in ('G7', 'N'):
            bad['дом Умара заменён моделью'].append(h['id'])
        elif h['type'] != 'U':
            for o in U.values():
                if math.dist((o['x'], o['z']), (h['x'], h['z'])) < 90 and rect(h, -h['length'] / 2 + .5, h['length'] / 2 - .5, -h['width'] / 2 + .5, h['width'] / 2 - .5).intersection(
                        rect(o, -o['length'] / 2 + .5, o['length'] / 2 - .5, -o['width'] / 2 + .5, o['width'] / 2 - .5)).area > 4:
                    a = rect(h, -h['length'] / 2, h['length'] / 2, -h['width'] / 2, h['width'] / 2).intersection(rect(o, -o['length'] / 2, o['length'] / 2, -o['width'] / 2, o['width'] / 2)).area
                    (bad if a > .3 * o['length'] * o['width'] else near_by)['модель стоит на доме Умара'].append(f'{o["id"]}: {h["type"]} {h["id"]}, общих {a:.0f} м²')      # дома стояли внахлёст и у Умара
    f = folder / 'blocks/own.json'
    if not f.exists():
        if U:
            bad['нет own.json, его пишет own_houses.py'].append(str(f))
        return
    own = [r for c in json.load(open(f, encoding='utf-8'))['cells'].values() for r in c]
    for i in set(U) ^ {r['id'] for r in own}:
        bad['дом есть только в одном файле (places.json, own.json)'].append(i)
    W = World(folder); live = np.flatnonzero(~W.dead); R, lod = W.R[live], W.lod[live]
    glass = W.c[live] == W.cl.index('glass'); solid = W.S[~W.sdead]; forms = (W.sh[live][lod != FAR], W.ssh[~W.sdead])
    street = pickle.load(open(CACHE / 'street.pkl', 'rb')); road = street['road']; shapely.prepare(road)
    sets = [(R[lod != FAR], 'деталь'), (solid, 'столкновение')]
    trees = []
    for a, _ in sets:
        w = np.maximum(np.abs(a[:, 0:3]).sum(1), np.abs(a[:, 8:11]).sum(1)); trees.append((cKDTree(a[:, [3, 11]]), np.flatnonzero(w > 9)))
    count = 0
    for r in own:
        half, w = r['length'] / 2, r['width'] / 2; near = []
        for (a, _), form, (t, long) in zip(sets, forms, trees):
            i = np.union1d(np.array(t.query_ball_point((r['x'], r['z']), math.hypot(half, w) + 11), int), long[np.hypot(a[long, 3] - r['x'], a[long, 11] - r['z']) < half + 110])
            a = a[i]; tall = np.abs(a[:, 4:7]).sum(1) / 2; poly = plan(a, form[i]); near.append((a, a[:, 7] - tall, a[:, 7] + tall, poly, shapely.STRtree(poly)))
        if not r['shafts']:
            bad['дом Умара без подъезда'].append(r['id'])
        for q in r['shafts']:
            count += 1; tag = f'{r["id"]} подъезд {q["no"]}'; g = {**r, 'yard': q['side']}; x = q['x'] * q['side']      # rect: местная X смотрит вдоль двора
            door = (q['x'] + q['side'] * (.61 if q['mirror'] else -.61)) * q['side']; y = r['y']; top = y + LOW + FLOOR * q['floors']
            if abs(q['x']) + SW / 2 > half + .01 or SD > r['width']:
                bad['шахта выходит из дома'].append(tag)
            a, low, high, poly, tree = near[0]
            spot = rect(g, door - .05, door + .05, w + 1.6, w + 1.7).centroid
            under = [high[j] for j in tree.query(spot, 'intersects') if high[j] < y + .35]
            if shapely.contains(street['street'], spot) and not road.contains(spot):
                under.append(STREET_Y)
            if not -.12 <= y - max(under, default=0) <= .2 + 1e-3:
                bad['дверь не на уровне земли'].append(f'{tag}: дверь {y:.2f}, земля {max(under, default=0):.2f}')
            if road.contains(spot):
                bad['дверь на дорогу'].append(tag)
            mid = rect(g, x - .05, x + .05, w - SD / 2 - .05, w - SD / 2 + .05).centroid
            roof = max([high[j] for j in tree.query(mid, 'intersects')], default=0)
            if roof < top:
                bad['лестница выше крыши'].append(f'{tag}: лестница {top:.1f}, крыша {roof:.1f}')
            e = .05                              # меньше толщины стенок самой лестницы
            boxes = (('в шахте', rect(g, x - SW / 2 + e, x + SW / 2 - e, w - SD + .07, w - FRONT - e), y + .02, top),
                     ('в проёме двери', rect(g, door - .53, door + .53, w - FRONT - .03, w + .25), y + .02, y + 2.08),
                     ('перед дверью', rect(g, door - .7, door + .7, w + .06, w + 1.5), y + .35, y + 2.))
            for name, box, y0, y1 in boxes:
                for (a, low, high, poly, tree), (_, kind) in zip(near, sets):
                    hit = [j for j in tree.query(box, 'intersects') if low[j] < y1 - .01 and high[j] > y0 + .01 and poly[j].intersection(box).area > .004]
                    if hit:
                        bad[f'{name}: {kind}'].append(f'{tag}: {len(hit)}, первая в {np.round(a[hit[0], [3, 7, 11]], 1).tolist()} высотой {high[hit[0]] - low[hit[0]]:.1f}')
    # окна: перед серединой стекла ничего нет
    k = np.flatnonzero(glass & (lod == WINDOW)); n = R[k][:, [2, 6, 10]]; n = n / np.linalg.norm(n, axis=1)[:, None]; c = R[k][:, [3, 7, 11]]
    body = np.flatnonzero(~np.isin(lod, (WINDOW, FAR, FINE)) & (R[:, 15] > .3)); body = body[cKDTree(c[:, [0, 2]]).query(R[body][:, [3, 11]], distance_upper_bound=70)[0] < 70]
    B = R[body]; tall = np.abs(B[:, 4:7]).sum(1) / 2; tree = shapely.STRtree(plan(B, W.sh[live][body]))
    line = shapely.linestrings(np.stack([c[:, [0, 2]] + n[:, [0, 2]] * .03, c[:, [0, 2]] + n[:, [0, 2]] * .3], 1))
    i, j = tree.query(line, 'intersects'); up = c[:, 1] + .2                       # балкон Умара это сплошная коробка: низ балконной двери за ней
    cover = (B[j, 7] - tall[j] < up[i] - .02) & (B[j, 7] + tall[j] > up[i] + .02)
    for m in np.unique(i[cover]):
        q = body[j[cover][i[cover] == m][0]]; bad['окно закрыто'].append(f'в {np.round(c[m], 1).tolist()}, деталь {np.round(np.linalg.norm(R[q][:11].reshape(-1)[[0, 4, 8, 1, 5, 9, 2, 6, 10]].reshape(3, 3), axis=1), 1).tolist()} в {np.round(R[q][[3, 7, 11]], 1).tolist()} вид {lod[q]}')
    if own and not len(k):
        bad['в домах Умара нет окон'].append('ни одного')
    print(f'домов Умара: {len(own)}, подъездов {count}, окон {len(k)}')


def main():
    only = [a for a in sys.argv if a.startswith('--')]; sys.argv = [a for a in sys.argv if not a.startswith('--')]
    path = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / 'assets/blocks/places.json'
    if not path.exists():
        print(f'СТОП: нет {path}. Его пишет tools/port/blocks.py'); raise SystemExit(1)
    H = places(path); bad = collections.defaultdict(list); near_by = collections.defaultdict(list)      # near_by: соседнее здание стоит вплотную, дома не двигаем, это не ошибка
    if '--new' not in only:
        folder = pathlib.Path(sys.argv[2]) / 'assets' if len(sys.argv) > 2 else ROOT / 'assets'
        load.A = folder; own_check(folder, H, bad, near_by)
        if '--own' in only:
            report(bad, near_by); return
    H = [h for h in H if h['type'] != 'U']                                                  # у них нет нашей модели: дальше только новые дома
    rows = {h['id']: h['ids'] for h in joined(rebuilt()) if len(h.get('ids', [])) > 1}      # ряд корпусов это один дом
    for h in H:
        if h['id'] in rows:
            h['ids'] = rows[h['id']]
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

    wall, wall_low, wall_top = walls(load.A); wall_tree = shapely.STRtree(wall)
    boxes = [body_box(h) for h in H]; box_tree = shapely.STRtree(boxes)

    now_names = {tuple(k): n for k, n in zip(np.round(P0[:, [3, 7, 11]] * 20).astype(int).tolist(), names)}
    shops = 0
    solid_mid = now[solid][:, [3, 11]]
    mid = P0[:, [3, 11]]
    size = np.sqrt(np.stack([(P0[:, [k, k + 4, k + 8]] ** 2).sum(1) for k in range(3)], 1))
    small = np.maximum(size[:, 0], size[:, 2]) < 2.5
    all_houses = json.load(open(ROOT / 'docs/plan16/houses.json', encoding='utf-8'))
    replaced = {h['id'] for h in H}
    inner = {i for h in H for i in h.get('ids', [])} - replaced; all_houses = [o for o in all_houses if o['id'] not in inner]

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
            same = [i for i in np.flatnonzero(near) if names[i].split(':')[0] in (*files(h), '?')]
        else:
            z, b = file.split('/')
            same = [i for i in np.flatnonzero(near) if names[i].startswith(z + '/') and f'/{b}/' in names[i] + '/']
        out = outside(h, mid[same]) if same else []
        keep = {i for i, m in zip(same, out) if m > .9 and clean.top[i] < 1.2 and small[i]}          # скамейки и урны во дворе
        for o in all_houses:                                                                         # чужой дом вплотную
            if o['id'] not in replaced and same and math.dist((o['x'], o['z']), (h['x'], h['z'])) < (math.hypot(o['length'], o['width']) + math.hypot(h['length'], h['width'])) / 2 + NEAR:
                keep |= {i for i, m, q in zip(same, out, outside(o, mid[same])) if m > 0 and q <= 0 or o['type'] in ('G7', 'N') and abs(q) < abs(m)}      # на стыке с домом Умара деталь того, к кому ближе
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

        ways = [(x, 0.) for x in doors(h)] if h['type'] not in ('G7', 'K4', 'D8') else [(x, STEPS if kind == 'steps' else 0.) for x, kind in gallery_ways(h)]
        for n, (x, out_) in enumerate(ways, 1):      # out_: ступени на галерею выступают во двор, проход считается от них
            p = rect(h, x - .05, x + .05, w + out_ + .35, w + out_ + .45).centroid
            y = float(ground.at(np.array([p.x]), np.array([p.y]))[3][0])
            y = max(y, 0.0)
            if walk.contains(p) and not road.contains(p):
                y = max(y, STREET_Y)
            if h['y'] - y > .2 or y - h['y'] > (.4 if out_ else .2):      # у ступеней земля может быть выше: нижняя ступень в неё уходит
                bad['дверь не на уровне земли'].append(f'{hid} подъезд {n}: дверь {h["y"]:.2f}, земля {y:.2f}')
            front = rect(h, x - .7, x + .7, w + .05, w + (2.4 if h['type'] == 'S' else 1.5))   # у школы крыльцо со спуском
            hit = [j for j in tree.query(front, 'intersects') if nc.top[solid[j]] > h['y'] + .35 and nc.low[solid[j]] < h['y'] + 2.0
                   and solid_poly[j].intersection(front).area > .02]
            if hit:
                (near_by if neighbour(h, hit) else bad)['перед дверью занято'].append(f'{hid} подъезд {n}: деталей {len(hit)}')
            # проход от двери: 3 м наружу по ширине 0,8 м пусты, чей бы ни был мешающий предмет
            way = rect(h, x - .4, x + .4, w + out_ + .05, w + out_ + 3.0); low, top = h['y'] + .35, h['y'] + 2.0
            a = [j for j in tree.query(way, 'intersects') if nc.top[solid[j]] > low and nc.low[solid[j]] < top and solid_poly[j].intersection(way).area > .005]
            b = [j for j in wall_tree.query(way, 'intersects') if wall_top[j] > low and wall_low[j] < top and wall[j].intersection(way).area > .005]
            c_ = [H[j]['id'] for j in box_tree.query(way, 'intersects') if H[j]['id'] != hid and boxes[j].intersection(way).area > .005]
            if a or b or c_:           # своё (крыльцо, мелочь самого дома) это ошибка, чужое здание не трогаем
                mine = any(now_names.get(tuple(k), '').split(':')[0] == hid.split(':')[0] and nc.top[solid[j]] <= h['y'] + 1.3
                           for j in a for k in [np.round(now[solid[j], [3, 7, 11]] * 20).astype(int).tolist()])
                (bad if mine else near_by)['проход от двери занят'].append(f'{hid} подъезд {n}: деталей {len(a)}, стен {len(b)}, новые дома {c_}')

        if 'front' in h and h['front'] < 1500:  # дверь школы под вывеской, на стороне -Z
            x = h['front'] - (1000 if h['front'] >= 500 else 0); way = rect(h, x - .4, x + .4, -w - 3.0, -w - .05); low, top = h['y'] + .35, h['y'] + 2.0
            a = [j for j in tree.query(way, 'intersects') if nc.top[solid[j]] > low and nc.low[solid[j]] < top and solid_poly[j].intersection(way).area > .005]
            b = [j for j in wall_tree.query(way, 'intersects') if wall_top[j] > low and wall_low[j] < top and wall[j].intersection(way).area > .005]
            if a or b:
                (near_by if not a or neighbour(h, a) else bad)['дверь под вывеской занята'].append(f'{hid}: деталей {len(a)}, стен {len(b)}')

        a = rect(h, -half, half, -w, w).intersection(road).area
        if a > .5:
            bad['дом на дороге'].append(f'{hid}: {a:.1f} м²')

        for s in ends(h):                     # башня снаружи торца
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
    report(bad, near_by)


if __name__ == '__main__':
    main()

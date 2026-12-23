"""Деревья старой карты (S1_GREEN): какие детали убрать и где поставить новые модели.
Зовёт export_map.py. Пишет assets/map/green.json: по кускам 64 м список t = [id, x, y, z, yaw, ствол, вид], метры.
вид: 0 обычное дерево, 1 ель, 2 куст. ствол в studs, как в prop_index."""
import json, pathlib, collections, math, re
import numpy as np

STUD = 1 / 3.571
LAST = {}  # фонари последней выгрузки: для relamp
CHUNK = 64.0
CELL = 24.0  # studs, клетка поиска


class Grid:
    def __init__(self, cell=CELL):
        self.c, self.g = cell, collections.defaultdict(list)

    def add(self, x, z, item):
        self.g[(int(x // self.c), int(z // self.c))].append((x, z, item))

    def near(self, x, z, r):
        k = int(r // self.c) + 1
        a, b = int(x // self.c), int(z // self.c)
        for i in range(a - k, a + k + 1):
            for j in range(b - k, b + k + 1):
                for px, pz, item in self.g.get((i, j), ()):
                    if math.hypot(px - x, pz - z) <= r:
                        yield px, pz, item


def classify(p, refs):
    """Для каждой детали: 0 не трогать, 1 деталь дерева в Details/Props, 2 модель дерева или куста (по папке).
    Для вида 2 ещё корень модели и её вид (0 дерево, 1 ель, 2 куст)."""
    memo = {}

    def where(r):  # (в Details/Props, корень модели дерева или -1)
        if r in memo:
            return memo[r]
        q = int(p.par[r])
        name = p.name(r)
        if q == -1:
            res = (False, -1)
        else:
            props, model = where(q)
            if name == 'Props' and p.name(q) == 'Details':
                props = True
            if model == -1 and re.match(r'(Tree_|Bush_|NavoiTree$|Lamp_)', name) and p.kind[r] not in ('Part', 'WedgePart'):
                model = r
            res = (props, model)
        memo[r] = res
        return res

    props = np.zeros(len(refs), bool)
    model = np.full(len(refs), -1, np.int64)
    for i, r in enumerate(refs.tolist()):
        props[i], model[i] = where(r)
    return props, model


def signatures(shape, mat, rgb, size):
    """Детали деревьев в общей папке Details/Props. shape: 0 блок, 1 цилиндр, 2 шар. size в studs."""
    rgb = rgb.astype(int)
    srt = np.sort(size, axis=1)

    def col(c):
        return np.abs(rgb - np.array(c)).max(1) <= 10

    leaf = (shape == 2) & (mat == 1280)
    trunk = (mat == 512) & col((88, 64, 48)) & (srt[:, 2] >= 5) & (srt[:, 1] <= 2.0)
    base = (mat == 816) & col((232, 232, 232)) & (srt[:, 2] <= 4)
    return leaf, trunk, base


def clean(trees, lamps, roads):
    """trees: [[id,x,y,z,yaw,ствол,вид]] в studs. Два ближе 2 м: один. У столба: сдвинуть вдоль улицы, не вышло: убрать.
    На проезжей части: убрать. Возвращает (список, счётчики)."""
    two = 2.0 / STUD
    road = Grid(96.0)
    for (ax, az), (bx, bz), half in roads:
        n = int(math.hypot(bx - ax, bz - az) // 48) + 1
        for i in range(n):
            s = (ax + (bx - ax) * i / n, az + (bz - az) * i / n)
            e = (ax + (bx - ax) * (i + 1) / n, az + (bz - az) * (i + 1) / n)
            road.add((s[0] + e[0]) / 2, (s[1] + e[1]) / 2, (s, e, half))

    def seg_dist(x, z, s, e):
        dx, dz = e[0] - s[0], e[1] - s[1]
        t = max(0.0, min(1.0, ((x - s[0]) * dx + (z - s[1]) * dz) / max(dx * dx + dz * dz, 1e-6)))
        return math.hypot(x - s[0] - dx * t, z - s[1] - dz * t)

    def on_road(x, z):
        return any(seg_dist(x, z, s, e) < half for _, _, (s, e, half) in road.near(x, z, 96))

    def along(x, z):  # направление ближней улицы
        best = None
        for _, _, (s, e, _h) in road.near(x, z, 160):
            d = seg_dist(x, z, s, e)
            if best is None or d < best[0]:
                best = (d, e[0] - s[0], e[1] - s[1])
        if best is None:
            return 1.0, 0.0
        length = math.hypot(best[1], best[2]) or 1.0
        return best[1] / length, best[2] / length

    post = Grid()
    for x, z in lamps:
        post.add(x, z, 0)
    kept, out, count = Grid(), [], collections.Counter()
    for t in trees:
        x, z = t[1], t[3]
        if any(True for _ in kept.near(x, z, two)):
            count['double'] += 1
            continue
        if any(True for _ in post.near(x, z, two)):
            ux, uz = along(x, z)
            for step in (2.5, -2.5, 3.0, -3.0):
                nx, nz = x + ux * step / STUD, z + uz * step / STUD
                if not any(True for _ in post.near(nx, nz, two)) and not any(True for _ in kept.near(nx, nz, two)) and not on_road(nx, nz):
                    x, z = nx, nz
                    count['moved'] += 1
                    break
            else:
                count['lamp'] += 1
                continue
        if on_road(x, z):
            count['road'] += 1
            continue
        kept.add(x, z, 0)
        out.append([t[0], x, t[2], z, t[4], t[5], t[6]])
    return out, count


# ===== фонари (задача 8) =====
DOUBLE, PALM, POST, TALL = range(4)
HEADS = {DOUBLE: [(1.25, 8.1), (-1.25, 8.1)], PALM: [(0.0, 10.15)], POST: [(0.0, 4.5)], TALL: [(0.0, 11.1)]}  # (вбок к дороге, высота), м
# свет по умолчанию, если у старого фонаря его не было
LIGHT = {DOUBLE: ('SpotLight', 1.6, 10.64), PALM: ('PointLight', 1.3, 12.6), POST: ('PointLight', 1.0, 8.4), TALL: ('PointLight', 1.4, 12.6)}


def lamp_signatures(shape, mat, rgb, size, pos):
    rgb = rgb.astype(int)
    srt = np.sort(size, axis=1)

    def col(c):
        return np.abs(rgb - np.array(c)).max(1) <= 10

    def eq(a, b):
        return np.abs(a - b) < 0.2

    dbl = (mat == 1088) & col((210, 210, 204)) & ((eq(srt[:, 2], 28.6) & eq(srt[:, 1], 0.8)) | (eq(srt[:, 2], 9.3) & eq(srt[:, 1], 0.4)))
    dbl |= (mat == 288) & (np.abs(size[:, 0] - 3.2) < 0.1) & (np.abs(size[:, 1] - 0.7) < 0.1)
    palm = (mat == 1088) & col((204, 204, 204)) & eq(srt[:, 2], 35.7)
    palm |= (mat == 1088) & col((212, 212, 212)) & (np.abs(size[:, 0] - 1.2) < 0.1) & (np.abs(size[:, 2] - 6.4) < 0.1)
    palm |= (mat == 288) & (np.abs(size[:, 0] - 0.8) < 0.1) & (np.abs(size[:, 2] - 4.3) < 0.1)
    palm |= (mat == 288) & (np.abs(size[:, 0] - 2.1) < 0.1) & (pos[:, 1] > 30)
    post = (mat == 1088) & col((52, 52, 52)) & eq(srt[:, 2], 14.3) & (np.abs(srt[:, 1] - 0.5) < 0.1)
    post |= (mat == 288) & (np.abs(size[:, 0] - 1.2) < 0.1) & (np.abs(size[:, 1] - 3.2) < 0.1)
    return dbl | palm | post


def lamps(index, roads, tall, ground):
    """index: prop_index, tall: [(x, y, z)] больших фонарей проспекта, ground: Grid низов деталей фонарей. studs."""
    kinds = {'lamp_double': DOUBLE, 'lamp_palm': PALM, 'lamp_post': POST}
    road = Grid(96.0)
    for (ax, az), (bx, bz), _half in roads:
        n = int(math.hypot(bx - ax, bz - az) // 32) + 1
        for i in range(n + 1):
            road.add(ax + (bx - ax) * i / n, az + (bz - az) * i / n, 0)
    big = Grid()
    for x, y, z in tall:
        big.add(x, z, y)
    found = []
    for q in index:
        if q[1] not in kinds:
            continue
        ident, name, x, z = q[0], q[1], q[2], q[3]
        kind = kinds[name]
        hit = next(iter(big.near(x, z, 5.0)), None)
        if hit:
            kind, y = TALL, hit[2]
        else:
            under = [m[2] for m in ground.near(x, z, 2.0)]
            if not under:
                continue
            y = min(under)
        found.append([ident, kind, x, y, z])
    six = 6.0 / STUD
    kept, out = Grid(96.0), []
    for ident, kind, x, y, z in sorted(found, key=lambda f: ((TALL, PALM, DOUBLE, POST).index(f[1]), f[0])):
        if any(True for _ in kept.near(x, z, six)):
            continue
        kept.add(x, z, 0)
        best = min(road.near(x, z, 160), key=lambda m: math.hypot(m[0] - x, m[1] - z), default=None)
        yaw = math.atan2(-(best[1] - z), best[0] - x) if best else 0.0
        out.append([ident, kind, x, y, z, yaw])
    return found, out


def relamp(extra):
    """Свет старых фонарей убрать, поставить в новые плафоны. Всё в метрах."""
    old, new = LAST['old'], LAST['new']
    templates = {}
    for chunk in extra.values():
        keep = []
        for light in chunk['lights']:
            x, y, z = light['pos']
            hit = next(iter(old.near(x, z, 2.5)), None) if y > 3 else None
            if hit is None:
                keep.append(light)
            else:
                templates.setdefault(hit[2], light['color'])
        chunk['lights'] = keep
    for ident, kind, x, y, z, yaw in new:
        x, y, z = x * STUD, y * STUD, z * STUD
        cls, energy, reach = LIGHT[kind]
        for side, high in HEADS[kind]:
            at = [round(x + side * math.cos(yaw), 3), round(y + high, 3), round(z - side * math.sin(yaw), 3)]
            key = '%d_%d' % (math.floor(x / CHUNK), math.floor(z / CHUNK))
            extra[key]['lights'].append({'kind': cls, 'pos': at, 'dir': [0, -1, 0] if cls == 'SpotLight' else None,
                                         'color': templates.get(kind, [1.0, 0.9, 0.7]), 'energy': energy, 'range': reach, 'lamp': kind})


def build(p, refs, shape, mat, rgb, size, R, pos, data_dir, out_dir):
    """Все массивы в studs, по деталям карты. Возвращает маску убранных деталей."""
    props, model = classify(p, refs)
    leaf, trunk, base = signatures(shape, mat, rgb, size)
    lamp = props & lamp_signatures(shape, mat, rgb, size, pos)
    removed = (props & (leaf | trunk | base)) | lamp | (model != -1)

    index = json.load(open(data_dir / 'prop_index.json', encoding='utf-8'))
    posts = [(q[2], q[3]) for q in index if q[1].startswith('lamp') or q[1] in ('traffic_light', 'bus_stop')]

    # высота земли под деталью: её низ с учётом поворота
    low = pos[:, 1] - (np.abs(R[:, 1, :]) * size).sum(1) / 2
    foot = Grid()
    for i in np.flatnonzero(props & (base | trunk)):
        foot.add(float(pos[i, 0]), float(pos[i, 2]), float(low[i]))
    models = collections.defaultdict(list)
    for i in np.flatnonzero(model != -1):
        models[int(model[i])].append(i)
    standing = Grid()
    tall = []
    for ref, ids in models.items():
        name = p.name(ref)
        kind = 1 if name.startswith('Tree_Pine') else 2 if name.startswith('Bush_') else 0
        ids = np.array(ids)
        y = float(low[ids].min())
        x, z = float(pos[ids, 0].mean()), float(pos[ids, 2].mean())
        if name.startswith('Lamp_'):
            tall.append((x, y, z))
            continue
        standing.add(x, z, (y, kind, ref))

    trees, used = [], set()
    for q in index:
        if q[1] != 'tree':
            continue
        ident, _, x, z, yaw, thick = q
        hit = min(standing.near(x, z, 6.0), key=lambda m: math.hypot(m[0] - x, m[1] - z), default=None)
        if hit:
            used.add(hit[2][2])
            y, kind = hit[2][0], hit[2][1]
        else:
            under = [m for m in foot.near(x, z, 2.0)]
            if not under:  # ни ствола, ни модели: дерева на карте нет
                continue
            y, kind = min(m[2] for m in under), 0
        trees.append([ident, x, y, z, yaw, thick, kind])
    for x, z, (y, kind, ref) in [m for cell in standing.g.values() for m in cell]:
        if ref not in used:  # модель без записи в prop_index (кусты)
            trees.append([100000 + len(trees), x, y, z, (x * 7 + z * 13) % 6.283, 1.0, kind])

    graph = json.load(open(data_dir / 'road_graph.json', encoding='utf-8'))
    nodes = graph['nodes']
    roads = [(tuple(nodes[l[0] - 1][:2]), tuple(nodes[l[1] - 1][:2]), (l[2] + l[3]) * l[4] / 2 + l[5] / 2) for l in graph['links']]
    kept, count = clean(trees, posts, roads)

    ground = Grid()
    for i in np.flatnonzero(lamp):
        ground.add(float(pos[i, 0]), float(pos[i, 2]), float(low[i]))
    found, standing_lamps = lamps(index, roads, tall, ground)
    old = Grid(8.0)
    for _ident, kind, x, _y, z in found:
        old.add(x * STUD, z * STUD, kind)
    LAST.update(old=old, new=standing_lamps)

    chunks = collections.defaultdict(lambda: {'t': [], 'l': []})
    for ident, x, y, z, yaw, thick, kind in kept:
        x, y, z = x * STUD, y * STUD, z * STUD
        key = '%d_%d' % (math.floor(x / CHUNK), math.floor(z / CHUNK))
        chunks[key]['t'].append([ident, round(x, 2), round(y, 2), round(z, 2), round(yaw, 2), thick, kind])
    for ident, kind, x, y, z, yaw in standing_lamps:
        x, y, z = x * STUD, y * STUD, z * STUD
        key = '%d_%d' % (math.floor(x / CHUNK), math.floor(z / CHUNK))
        chunks[key]['l'].append([ident, kind, round(x, 2), round(y, 2), round(z, 2), round(yaw, 3)])
    json.dump({'chunk': CHUNK, 'chunks': chunks, 'count': {'found': len(trees), 'kept': len(kept), **count}, 'lamps': {'found': len(found), 'kept': len(standing_lamps)}},
              open(out_dir / 'green.json', 'w', encoding='utf-8'), separators=(',', ':'))
    return removed

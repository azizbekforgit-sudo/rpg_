"""Новые места города (inbox/_info_*/placement.json): модели запекаются прямо в куски карты, поэтому грузятся вместе с ней.
Зовёт export_map.py. Место меняется только в SHIFT (метры карты) или в placement.json.
  python tools/port/city_new.py     почистить дорожки, точки и предметы под новыми местами, записать кнопки «Сесть» (без выгрузки карты)"""
import json, math, pathlib, sys, collections
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

STUD = 1 / 3.571
ROOT = pathlib.Path(__file__).resolve().parents[2]
LAT0, LON0 = 40.10332, 65.37386     # точка 0,0 карты
KX, KZ = 111320 * math.cos(math.radians(LAT0)), 110540
SHIFT = {'Детский театр': (2.6, 7.6)}    # место: (x, z) м, если надо сдвинуть всё место целиком
SKIP = set()                         # папки, которые не ставить
SKIP_GROUPS = {'markaz_bayram': {'Archa', 'Panjara'}}      # ёлка уже есть: p14 из places.json, стоит на этом же месте
KEEP = {'Core', 'Roof', 'Podium'}    # башня хокимията старой карты остаётся, двор и ограда новые (markaz_hovli)
BRIDGE = 'Круглый мост'              # держим над дорогой всё, что не лежит на ней
LIFE = ROOT / 'docs/plan6/life'      # правки команды 4: zone_*.json
MAT = {'p': 256, 'g': 1568, 'n': 288, 'w': 512, 'm': 1088, 'b': 800, 'f': 1312, 'c': 800}
SMALL_ROADS = {'footway', 'service', 'living_street', 'pedestrian', 'steps', 'path', 'cycleway', 'track', 'residential', 'unclassified'}
CELL = 0.5                           # м, клетка пятна
BLOCK, CYL, BALL, WEDGE = range(4)
CORNERS = np.array([[a, b, c] for a in (-.5, .5) for b in (-.5, .5) for c in (-.5, .5)])

GRID = np.array([[a, 0, c] for a in np.linspace(-.45, .45, 9) for c in np.linspace(-.45, .45, 9)] + [[0, b, 0] for b in (-.4, .4)])


def turn(x, y, z):
    a, b, c = np.radians([x, y, z])
    X = np.array([[1, 0, 0], [0, math.cos(a), -math.sin(a)], [0, math.sin(a), math.cos(a)]])
    Y = np.array([[math.cos(b), 0, math.sin(b)], [0, 1, 0], [-math.sin(b), 0, math.cos(b)]])
    Z = np.array([[math.cos(c), -math.sin(c), 0], [math.sin(c), math.cos(c), 0], [0, 0, 1]])
    return X @ Y @ Z


def life(key):
    """списки key из всех docs/plan6/life/zone_*.json подряд"""
    out = []
    for f in sorted(LIFE.glob('zone_*.json')): out += json.load(open(f, encoding='utf-8')).get(key) or []
    return out


def places():
    skip = SKIP | set(life('skip'))
    out = []
    for f in sorted((ROOT / 'inbox').glob('_info_*/placement.json')):
        if f.parent.name.startswith('_info_areas_'): continue      # новые районы ставит districts.py
        d = json.load(open(f, encoding='utf-8'))
        for p in d.get('places', [d]):
            if 'раньше' in p['place']: continue      # ЦУМ, «Фарход», спорт ставит landmarks.py
            dx, dz = SHIFT.get(p['place'], (0, 0))
            out.append({'name': p['place'], 'files': [n for n in p['files'] if n not in skip], 'yaw': p['rotation_y_deg'],
                        'x': (p['lon'] - LON0) * KX + dx, 'z': -(p['lat'] - LAT0) * KZ + dz})
    return out


def load(spots=None):
    """все детали мест в осях карты, метры. У места могут быть y (высота) и drop (номера деталей файла, которые не ставить)"""
    d = collections.defaultdict(list); extra = {'lights': [], 'signs': []}; spots = places() if spots is None else spots
    for n, p in enumerate(spots):
        Y = turn(0, p['yaw'], 0); o = np.array([p['x'], p.get('y', 0), p['z']])
        for name in p['files']:
            data = json.load(open(ROOT / f'inbox/buildings/{name}/{name}.json', encoding='utf-8')); col = data['COLORS']; num = -1; drop = p.get('drop', ())      # num: номер детали по порядку всех GROUPS
            for g in data['GROUPS']:
                if isinstance(g['set'], dict) and g['set'].get('Auto') or g['name'] in SKIP_GROUPS.get(name, ()): num += len(g['parts']); continue      # двери открыты
                for q in g['parts']:
                    num += 1
                    if num in drop: continue
                    code = q[7]
                    d['R'].append(Y @ turn(*q[8:11]) if len(q) > 8 else Y); d['pos'].append(Y @ np.array(q[3:6], float) * STUD + o)
                    d['size'].append(np.array(q[:3], float) * STUD); d['shape'].append('BCSW'.index(code[0])); d['rgb'].append(col[int(q[6]) - 1])
                    d['mat'].append(1280 if g['name'] in ('Grass', 'Green') and q[1] < 1 else MAT[code[1]]); d['tr'].append(.7 if code[1] == 'g' else 0.)
                    d['cc'].append(code[2:] != 'n'); d['place'].append(n); d['park'].append(name.startswith('park_daraxt'))
            for s in data['SIGNS']:
                a = math.radians(s[3]) + math.pi; nrm = Y @ np.array([math.sin(a), 0, math.cos(a)])
                extra['signs'].append({'text': s[6], 'pos': (Y @ np.array(s[:3], float) * STUD + o + nrm * .04).round(3).tolist(), 'normal': nrm.round(4).tolist(), 'up': [0, 1, 0],
                                       'w': round(s[4] * STUD, 3), 'h': round(s[5] * STUD, 3), 'color': [round(c / 255, 3) for c in col[int(s[7]) - 1]]})
            for s in data['LIGHTS']:
                extra['lights'].append({'kind': 'PointLight', 'pos': (Y @ np.array(s[:3], float) * STUD + o).round(3).tolist(), 'dir': None,
                                        'color': [round(c / 255, 3) for c in col[int(s[5]) - 1]], 'energy': s[4], 'range': round(min(60, s[3]) * STUD, 2)})
    kind = {'shape': int, 'mat': int, 'cc': bool, 'place': int, 'rgb': np.uint8, 'park': bool}
    return {k: np.array(v, kind.get(k, float)) for k, v in d.items()}, extra, spots


class Spot:
    """пятно на земле, клетки 0.5 м"""
    def __init__(self, box): self.x, self.z = box[0], box[1]; self.im = Image.new('1', (int((box[2] - box[0]) / CELL) + 1, int((box[3] - box[1]) / CELL) + 1)); self.d = ImageDraw.Draw(self.im); self.a = None

    def add(self, R, pos, size):
        for r, p, s in zip(R, pos, size):
            q = (CORNERS * s) @ r.T + p; q = q[:, [0, 2]]; c = q.mean(0); q = q[np.argsort(np.arctan2(q[:, 1] - c[1], q[:, 0] - c[0]))]
            q = q[hull(q)]; self.d.polygon([((x - self.x) / CELL, (z - self.z) / CELL) for x, z in q], fill=1)

    def done(self, close=0, grow=0, fill=False):
        a = np.array(self.im)
        if close: a = np.pad(a, close); a = ndimage.binary_closing(a, iterations=close)[close:-close, close:-close]
        if fill: a = ndimage.binary_fill_holes(a)
        if grow: a = ndimage.binary_dilation(a, iterations=grow)
        self.a = a; return self

    def __call__(self, x, z):
        i, k = ((np.asarray(z) - self.z) / CELL).astype(int), ((np.asarray(x) - self.x) / CELL).astype(int)
        ok = (i >= 0) & (k >= 0) & (i < self.a.shape[0]) & (k < self.a.shape[1])
        return ok & self.a[np.clip(i, 0, self.a.shape[0] - 1), np.clip(k, 0, self.a.shape[1] - 1)]


def hull(q):
    order = np.lexsort((q[:, 1], q[:, 0])).tolist()
    def half(rows):
        o = []
        for i in rows:
            while len(o) > 1 and (q[o[-1]][0] - q[o[-2]][0]) * (q[i][1] - q[o[-2]][1]) - (q[o[-1]][1] - q[o[-2]][1]) * (q[i][0] - q[o[-2]][0]) <= 1e-9: o.pop()
            o.append(i)
        return o[:-1]
    return half(order) + half(order[::-1])


def tops(R, pos, size): h = (np.abs(R[:, 1, :]) * size / 2).sum(1); return pos[:, 1] - h, pos[:, 1] + h


def prepare(p, refs, R, pos, size, tr):
    """старая карта (метры) -> что убрать, что поставить. Кладёт пятна в assets/map/spots.npz для чистки данных"""
    new, extra, spots = load(); low, top = tops(new['R'], new['pos'], new['size']); area = new['size'][:, 0] * new['size'][:, 2]
    pad = 20; box = (new['pos'][:, 0].min() - 500, new['pos'][:, 2].min() - 500, new['pos'][:, 0].max() + 500, new['pos'][:, 2].max() + 500)
    ground = Spot(box); m = (low < 1.5) & (area > 4); ground.add(new['R'][m], new['pos'][m], new['size'][m]); ground.done(close=8, fill=True)
    for cx, cz, r in life('clear'):     # остатки старой карты, которые команда велела убрать: круг x, z, радиус
        zz, xx = np.ogrid[:ground.a.shape[0], :ground.a.shape[1]]; ground.a |= (xx * CELL + ground.x - cx) ** 2 + (zz * CELL + ground.z - cz) ** 2 < r * r
    memo = {}
    def path(r):
        r = int(r)
        if r == -1: return ()
        if r not in memo: memo[r] = path(p.par[r]) + ((r, p.name(r)),)
        return memo[r]
    x, z = pos[:, 0], pos[:, 2]; near = np.flatnonzero((x > box[0]) & (x < box[2]) & (z > box[1]) & (z < box[3]) & (size.max(1) < 250))
    names = {i: path(refs[i])[1:] for i in near}
    kept, joints, avenue = [], [], []
    for i, a in names.items():
        if a[0][1] != 'Map': continue
        if a[1][1] == 'RoadV2': (avenue.append(i) if len(a) > 3 and a[2][1] != 'Props' else None)
        elif len(a) > 3 and a[2][1] == 'Roads': (joints if a[3][1] == 'Joint' else kept).append(i) if a[3][1] not in SMALL_ROADS else None
    street = Spot(box); street.add(R[kept], pos[kept], size[kept]); street.done()
    joints = [i for i in joints if street(x[i], z[i])]
    wide = Spot(box); k = np.array(kept + joints); wide.add(R[k], pos[k], size[k]); wide.done(grow=10)
    v2 = Spot(box); k = np.array(avenue); v2.add(R[k], pos[k], size[k]); v2.done(close=4, grow=2, fill=False)
    road = wide.a | v2.a
    gone = np.zeros(len(pos), bool); houses = collections.defaultdict(list); hold = set(kept) | set(joints); count = collections.Counter()
    under = ground(x, z); cut = Spot(box); cut.a = ground.a & ~road; free = cut(x, z)
    for i in near:
        a = names[i]
        if a[0][1] != 'Map' or a[1][1] in ('RoadV2', 'CityLight') or i in hold: continue
        if len(a) > 2 and a[2][1] in ('Ground',): continue
        if len(a) > 3 and a[2][1] in ('DetailedBuildings', 'Buildings', 'Landmarks', 'Hokimiyat'):
            if a[2][1] != 'Hokimiyat' or a[3][1] not in KEEP: houses[a[3][0]].append(i)
            continue
        if size[i].max() > 4:      # длинное: убираем, если под новым местом больше половины
            q = (GRID * size[i]) @ R[i].T + pos[i]
            if cut(q[:, 0], q[:, 2]).mean() > .5: gone[i] = True; count['дорог и дорожек'] += 1
        elif free[i]: gone[i] = True; count['мелочь'] += 1
    over = bridge()(x, z)
    for i in near:
        a = names[i]
        if over[i] and len(a) > 3 and a[0][1] == 'Map' and a[1][1] == 'RoadV2' and a[2][1] == 'Props': gone[i] = True; count['столбы у моста'] += 1
    for rows in houses.values():
        if under[rows].mean() > .3: gone[rows] = True; count['домов'] += 1
    # новое на проезжей части и её обочине: мелкое и плоское не ставим
    on = road[((new['pos'][:, 2] - box[1]) / CELL).astype(int), ((new['pos'][:, 0] - box[0]) / CELL).astype(int)]
    drop = on & ((np.maximum(new['size'][:, 0], new['size'][:, 2]) < 6) | (top < .5))
    b = np.array([p['name'].startswith(BRIDGE) for p in spots])[new['place']]; drop &= ~b | (top < 1.6)
    c = [i for i, p in enumerate(spots) if p['name'].startswith('Центр: хокимият')]
    if c:                               # деревья парка на новой стоянке у хокимията
        q = Spot(box); m = (new['place'] == c[0]) & (low < 1.5) & (area > 4); q.add(new['R'][m], new['pos'][m], new['size'][m]); q.done(close=8); drop |= new['park'] & q(new['pos'][:, 0], new['pos'][:, 2])
    count['новых деталей на проспектах'] = int(drop.sum())
    wall = Spot(box); m = ~drop & new['cc'] & (top > 1) & (low < 1.6) & (new['size'].max(1) > .8); wall.add(new['R'][m], new['pos'][m], new['size'][m]); wall.done()
    out = ROOT / 'assets/map/spots.npz'; out.parent.mkdir(parents=True, exist_ok=True)
    np.savez_compressed(out, box=np.array(box), cut=cut.a, wall=wall.a, road=road)
    print('Новые места:', len(spots), '| новых деталей', int((~drop).sum()), '| убрано', dict(count))
    return gone, {k: v[~drop] for k, v in new.items() if k != 'park'}, extra


def spots():
    s = np.load(ROOT / 'assets/map/spots.npz'); out = {}
    for k in ('cut', 'wall', 'road'): q = object.__new__(Spot); q.x, q.z = s['box'][:2]; q.a = s[k]; out[k] = q
    return out


def bridge(r=62):
    """круг у моста, где старые деревья, фонари и провода проткнули бы навес"""
    c = next(((p['x'], p['z']) for p in places() if p['name'].startswith(BRIDGE)), None)
    return lambda x, z: np.zeros(np.shape(x), bool) if c is None else (np.asarray(x) - c[0]) ** 2 + (np.asarray(z) - c[1]) ** 2 < r * r


def trim(folder):
    """новые деревья и фонари карты, которые попали под новые места"""
    import green
    area = spots()['cut']; over = bridge(); cut = lambda x, z: bool(area(x, z)) or bool(over(x, z)); f = pathlib.Path(folder) / 'green.json'; g = json.load(open(f, encoding='utf-8')); n = [0, 0]
    for c in g['chunks'].values():
        for i, (key, ix, iz) in enumerate((('t', 1, 3), ('l', 2, 4))):
            keep = [t for t in c[key] if not cut(t[ix], t[iz])]; n[i] += len(c[key]) - len(keep); c[key] = keep
    green.LAST['new'] = [t for t in green.LAST['new'] if not cut(t[2] * STUD, t[4] * STUD)]
    json.dump(g, open(f, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':')); print('Деревьев и фонарей убрано:', n)


def clean():
    """данные игры: дороги трафика, дорожки, точки жителей, предметы; кнопки «Сесть»"""
    s = spots(); cut, wall, road = s['cut'], s['wall'], s['road']; data = ROOT / 'assets/data'
    def read(n): return json.load(open(data / n, encoding='utf-8'))
    def save(n, d): json.dump(d, open(data / n, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    def cross(nodes, links, ix, iz, area, share):
        a = np.array([[nodes[l[0] - 1][ix], nodes[l[0] - 1][iz]] for l in links]) * STUD; b = np.array([[nodes[l[1] - 1][ix], nodes[l[1] - 1][iz]] for l in links]) * STUD
        t = np.linspace(0, 1, 25); hit = np.array([area(a[:, 0] + (b - a)[:, 0] * k, a[:, 1] + (b - a)[:, 1] * k) for k in t]); return hit.mean(0) > share
    g = read('road_graph.json'); bad = cross(g['nodes'], g['links'], 0, 1, cut, .25); g['links'] = [l for l, q in zip(g['links'], bad) if not q]; save('road_graph.json', g); print('Дорог трафика убрано:', int(bad.sum()))
    g = read('foot_graph.json'); bad = cross(g['nodes'], g['links'], 0, 2, wall, 0); g['links'] = [l for l, q in zip(g['links'], bad) if not q]; save('foot_graph.json', g); print('Дорожек сквозь стены убрано:', int(bad.sum()))
    g = read('npc_poi.json'); k = [q for q in g if not wall(q['x'] * STUD, q['z'] * STUD)]; save('npc_poi.json', k); print('Точек жителей убрано:', len(g) - len(k))
    g = read('prop_index.json'); k = [q for q in g if not cut(q[2] * STUD, q[3] * STUD)]; save('prop_index.json', k); print('Предметов убрано:', len(g) - len(k))
    save('new_places.json', {p['name']: {'x': round(p['x'], 2), 'z': round(p['z'], 2), 'yaw': p['yaw']} for p in places()})
    d = read('places.json'); rows = d if isinstance(d, list) else d['places']; rows[:] = [q for q in rows if not q['id'].startswith('new_')]
    for p in places():
        for n in p['files']:
            m = json.load(open(ROOT / f'inbox/buildings/{n}/{n}.json', encoding='utf-8'))
            if not m['PROMPTS']: continue
            half = [round(max(abs(q[i]) for q in m['PROMPTS']) + 8, 1) for i in (0, 2)]
            rows.append({'id': 'new_' + n, 'kind': 'new_' + n, 'x': round(p['x'] / STUD, 1), 'y': 0.0, 'z': round(p['z'] / STUD, 1), 'yaw': p['yaw'], 'palette': 1, 'name': p['name'], 'half': half})
            save(f'rooms/new_{n}.json', {**m, 'GROUPS': [], 'SIGNS': [], 'LIGHTS': []})
    json.dump(d, open(data / 'places.json', 'w', encoding='utf-8'), ensure_ascii=False, indent=1); print('Мест с кнопками:', sum(q['id'].startswith('new_') for q in rows))


if __name__ == '__main__':
    for s in (sys.stdout, sys.stderr): s.reconfigure(encoding='utf-8', errors='replace')
    clean()

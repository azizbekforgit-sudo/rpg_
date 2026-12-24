"""Жизнь новых районов: дороги машин, тротуары, жители, предметы, магазины из docs/plan6/life/zone_A1.json ... zone_A4.json (пишет команда 4).
  python tools/port/city_life.py check A2     за секунды говорит, что в файле зоны записано неверно. Игру не трогает
Сам по себе не запускать: его зовёт build_city.py. Все координаты в файлах зон: метры карты [x, z]."""
import json, math, pathlib, sys
sys.path.insert(0, str(pathlib.Path(__file__).parent))
import numpy as np
import city_new

ROOT = city_new.ROOT; DATA = ROOT / 'assets/data'; LIFE = city_new.LIFE; S = city_new.STUD
KINDS = ('bench', 'bin', 'stop', 'atm', 'door', 'post', 'photo', 'stall', 'taxi', 'sport', 'music')
ZONES = ('avenue', 'yard', 'gov', 'market', 'sport', 'culture', 'park')
KEYS = {'roads', 'yards', 'walks', 'people', 'objects', 'shops', 'clear', 'skip', 'note'}
HOTEL = 'Центр: хокимият'


def read(f): return json.load(open(f, encoding='utf-8'))
def save(f, d): json.dump(d, open(f, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))


class Net:
    """граф дорог или тротуаров, метры; новые линии сами цепляются к старым и режут их на перекрёстках"""
    def __init__(self, nodes, links, ix, iz): self.n, self.l, self.ix, self.iz = nodes, links, ix, iz; self.p = [(q[ix] * S, q[iz] * S) for q in nodes]; self.new = set(); self.far = []

    def node(self, x, z, r):
        a = np.array(self.p); d = np.hypot(a[:, 0] - x, a[:, 1] - z); d[[i for i in range(len(d)) if d[i] < r and not self.used(i)]] = 1e9; i = int(d.argmin()); return i if d[i] < r else None

    def used(self, i): return i in self.new or i + 1 in self.live

    def refresh(self): self.live = {q for l in self.l for q in l[:2]}; a = np.array(self.p); e = np.array([l[:2] for l in self.l]) - 1; self.a, self.b = a[e[:, 0]], a[e[:, 1]]

    def link(self, x, z, r):
        q = np.array([x, z]); v = self.b - self.a; t = np.clip(((q - self.a) * v).sum(1) / np.maximum((v ** 2).sum(1), 1e-9), 0, 1); d = np.hypot(*(self.a + v * t[:, None] - q).T); i = int(d.argmin())
        return (i, float(t[i])) if d[i] < r else None

    def add(self, x, z, make): self.n.append(make(x, z)); self.p.append((x, z)); self.new.add(len(self.p) - 1); return len(self.p) - 1

    def split(self, i, t, make):
        l = self.l[i]; (ax, az), (bx, bz) = self.p[l[0] - 1], self.p[l[1] - 1]; k = self.add(ax + (bx - ax) * t, az + (bz - az) * t, make)
        self.l.append([k + 1, l[1], *l[2:]]); l[1] = k + 1; self.refresh(); return k

    def line(self, pts, make, tail, near, reach):
        """pts [[x, z]]; near: сливаем с узлом ближе, reach: как далеко конец ищет старую дорогу"""
        self.refresh(); pts = [tuple(map(float, p[:2])) for p in pts]; full = [pts[0]]
        for a, b in zip(pts, pts[1:]):                                 # перекрёстки с тем, что уже есть
            d = np.array(b) - a; e = self.b - self.a; w = self.a - np.array(a); det = d[0] * e[:, 1] - d[1] * e[:, 0]; ok = np.abs(det) > 1e-6; det[~ok] = 1
            t = (w[:, 0] * e[:, 1] - w[:, 1] * e[:, 0]) / det; u = (w[:, 0] * d[1] - w[:, 1] * d[0]) / det
            full += [(a[0] + d[0] * k, a[1] + d[1] * k) for k in sorted(t[ok & (t > .001) & (t < .999) & (u >= 0) & (u <= 1)].tolist())] + [b]
        ids = []
        for k, (x, z) in enumerate(full):
            end = k in (0, len(full) - 1); i = self.node(x, z, near)
            if i is None:
                q = self.link(x, z, reach if end else .5)
                if q: i = self.node(*(self.a[q[0]] + (self.b[q[0]] - self.a[q[0]]) * q[1]), 1.0); i = self.split(*q, make) if i is None else i
                else:
                    i = self.add(x, z, make)
                    if end: self.far.append((round(x), round(z)))
            if not ids or ids[-1] != i: ids.append(i)
        have = {frozenset(l[:2]) for l in self.l}
        for a, b in zip(ids, ids[1:]):
            if frozenset((a + 1, b + 1)) not in have: self.l.append([a + 1, b + 1, *tail]); have.add(frozenset((a + 1, b + 1)))


class Floor:
    """высота земли под точкой, м: верх самой высокой плиты ниже 1.6"""
    def __init__(self):
        import cover
        A = cover.load()[0]; half = np.abs(A[:, 4:7]).sum(1) / 2; top = A[:, 7] + half; size = np.sqrt(np.stack([(A[:, [i, i + 4, i + 8]] ** 2).sum(1) for i in range(3)], 1)); m = (top < 1.6) & (np.sort(size, 1)[:, 1] > .8)
        poly, _ = cover.outline(A[m]); self.top = top[m]; self.c = poly.mean(1); self.u = poly[:, 1] - poly[:, 0]; self.v = poly[:, 3] - poly[:, 0]; self.o = poly[:, 0]; self.r = np.abs(poly - self.c[:, None]).max((1, 2))

    def __call__(self, x, z):
        i = np.flatnonzero((np.abs(self.c[:, 0] - x) <= self.r) & (np.abs(self.c[:, 1] - z) <= self.r)); w = np.array([x, z]) - self.o[i]
        inside = np.ones(len(i), bool)
        for e in (self.u[i], self.v[i]): k = (w * e).sum(1) / np.maximum((e ** 2).sum(1), 1e-9); inside &= (k >= 0) & (k <= 1)
        return float(max(0.0, self.top[i][inside].max(initial=0.0)))


def through(d):
    """дороги сквозь дома: длинный кусок линии внутри стен"""
    wall = city_new.spots()['wall']; out = []
    for k in ('roads', 'yards', 'walks'):
        for i, l in enumerate(d.get(k, [])):
            for a, b in zip(np.array(l, float), np.array(l, float)[1:]):
                t = np.arange(0, 1, .5 / max(1, np.hypot(*(b - a)))); q = a + (b - a) * t[:, None]; run = 0
                for p, h in zip(q, wall(q[:, 0], q[:, 1])):
                    run = run + 1 if h else 0
                    if run == 12: out.append(f'{k}[{i}] идёт сквозь дом или забор около {p.round().astype(int).tolist()}'); break
    return out


def yaw(q):
    x, z = q['p']; lx, lz = q.get('look') or (x, z - 1); return math.atan2(-(lx - x), -(lz - z))


def problems(d, name=''):
    """простым языком: что в файле зоны неверно"""
    out = []; info = read(DATA / 'object_info.json'); shops = {q['id'] for q in read(DATA / 'places.json')}
    def num(p, n): return isinstance(p, (list, tuple)) and len(p) == n and all(isinstance(v, (int, float)) and abs(v) < 6000 for v in p)
    for k in d:
        if k not in KEYS: out.append(f'лишний раздел «{k}», есть только {sorted(KEYS)}')
    for k in ('roads', 'yards', 'walks'):
        for i, l in enumerate(d.get(k, [])):
            if not isinstance(l, list) or len(l) < 2 or not all(num(p, 2) for p in l): out.append(f'{k}[{i}]: нужна линия [[x, z], [x, z], ...]')
    for i, q in enumerate(d.get('people', [])):
        if not isinstance(q, dict) or q.get('kind') not in KINDS or not num(q.get('p'), 2) or (q.get('look') and not num(q['look'], 2)): out.append(f'people[{i}]: нужно {{"kind": одно из {KINDS}, "p": [x, z], "look": [x, z]}}')
        elif q.get('zone', 'yard') not in ZONES: out.append(f'people[{i}]: zone одно из {ZONES}')
    for i, q in enumerate(d.get('objects', [])):
        if not isinstance(q, dict) or not num(q.get('p'), 2) or (q.get('look') and not num(q['look'], 2)): out.append(f'objects[{i}]: нужно {{"n": имя, "p": [x, z], "look": [x, z]}}')
        elif q.get('n') not in info: out.append(f'objects[{i}]: нет предмета «{q.get("n")}», имена в assets/data/object_info.json')
    for k, v in d.get('shops', {}).items():
        if k not in shops or not num(v, 3): out.append(f'shops «{k}»: нужно "p05": [x, z, поворот]')
    for i, c in enumerate(d.get('clear', [])):
        if not num(c, 3) or c[2] > 60: out.append(f'clear[{i}]: нужно [x, z, радиус], радиус не больше 60')
    for n in d.get('skip', []):
        if not (ROOT / f'inbox/buildings/{n}').is_dir(): out.append(f'skip: нет папки {n}')
    return [f'{name} {q}'.strip() for q in out]


def places():
    """магазины на новых местах. До export_map.py: карта и трава знают, где они"""
    f = DATA / 'places.json'; d = read(f); rows = d if isinstance(d, list) else d['places']; c = next((p for p in city_new.places() if p['name'].startswith(HOTEL)), None); new = {}
    if c:                                                              # площадь с ёлкой: на место ёлки новой площади
        a = math.radians(c['yaw']); new['p14'] = [c['x'] + 33 * math.cos(a) - 38 * math.sin(a), c['z'] - 33 * math.sin(a) - 38 * math.cos(a), c['yaw']]
    for f2 in sorted(LIFE.glob('zone_*.json')): new.update(read(f2).get('shops') or {})
    for q in rows:
        if q['id'] in new: x, z, t = new[q['id']]; q.update(x=round(x / S, 1), z=round(z / S, 1), yaw=round(t, 1))
    json.dump(d, open(f, 'w', encoding='utf-8'), ensure_ascii=False, indent=1); print('Магазинов переставлено:', len(new))


def open_streets(g, wall, road):
    """снимает флаг 16 «дорогу перекрыл дом» с двусторонних городских улиц, где стен нет и по всей ширине асфальт: иначе навигатор везёт в объезд"""
    n = []
    for i, l in enumerate(g['links']):
        if not int(l[8]) & 16 or int(l[6]) < 1 or l[2] < 1 or l[3] < 1: continue
        a, b = (np.array(g['nodes'][q - 1][:2]) * S for q in l[:2]); m = float(np.hypot(*(b - a))); u = (b - a) / max(m, .01); half = ((l[2] + l[3]) * l[4] + l[5]) / 2 * S * .9
        t = np.linspace(0, m, int(m) + 2); q = [a + u * t[:, None] + np.array([-u[1], u[0]]) * half * k for k in (-1, -.5, 0, .5, 1)]
        if not any(wall(p[:, 0], p[:, 1]).any() for p in q) and min(road(p[:, 0], p[:, 1]).mean() for p in q) > .97: l[8] = int(l[8]) & ~16; n.append(i + 1)
    return n


def merge():
    """после city_new.clean(): дороги, тротуары, люди, предметы"""
    get = city_new.life; floor = Floor(); st = city_new.spots(); wall, road = st['wall'], st['road']
    g = read(DATA / 'road_graph.json'); net = Net(g['nodes'], g['links'], 0, 1); mk = lambda x, z: [round(x / S, 2), round(z / S, 2), 0, 0]
    for l in get('roads'): net.line(l, mk, [1, 1, 12.5, 0.0, 1, 0.3, 0, 'residential'], 4, 18)
    for l in get('yards'): net.line(l, mk, [1, 1, 8.04, 0.0, 0, 0.05, 8, 'service'], 3, 15)
    deg = {}
    for l in g['links']:
        for q in l[:2]: deg[q] = deg.get(q, 0) + 1
    for i in net.new: g['nodes'][i][2] = int(deg.get(i + 1, 0) > 2)
    print('Открыто улиц, помеченных как перекрытые:', open_streets(g, wall, road))
    save(DATA / 'road_graph.json', g); print('Дорог:', len(get('roads')), 'дворовых:', len(get('yards')), '| концы никуда не ведут:', net.far)
    g = read(DATA / 'foot_graph.json'); net = Net(g['nodes'], g['links'], 0, 2); mk = lambda x, z: [round(x / S, 1), round(.9 + floor(x, z) / S, 1), round(z / S, 1), 7.1, 0]; bad = 0
    for l in get('walks'):
        k = len(net.l); net.line(l, mk, [0], 1.5, 12)
        for q in net.l[k:]:
            (ax, az), (bx, bz) = net.p[q[0] - 1], net.p[q[1] - 1]; t = np.linspace(0, 1, 15); x, z = ax + (bx - ax) * t, az + (bz - az) * t; q[2] = int(road(x, z).any()); bad += int(wall(x, z).mean() > .2)
    save(DATA / 'foot_graph.json', g); print('Тротуаров:', len(get('walks')), '| сквозь стены:', bad, '| концы никуда не ведут:', len(net.far))
    poi = [q for q in read(DATA / 'npc_poi.json') if not str(q['id']).startswith('life')]
    def point(kind, x, z, turn, cap=1, zone='yard', hours=None, name=None, y=None):
        poi.append({'id': f'life{len(poi)}', 'kind': kind, 'x': round(x / S, 1), 'y': round(.9 + (floor(x, z) if y is None else y) / S, 1), 'z': round(z / S, 1), 'yaw': round(turn, 2), 'capacity': cap, 'zone': zone, 'hours': hours, 'name': name})
    for q in get('people'): point(q['kind'], *q['p'], yaw(q), int(q.get('cap', 1)), q.get('zone', 'yard'), q.get('hours'), q.get('name'))
    f = DATA / 'objects.json'; rows = [q for q in read(f) if q.get('by') != 'life']; old = len(rows); rows = [q for q in rows if q['at'] or not wall(q['p'][0], q['p'][2])]; gone = old - len(rows); lost = 0
    for q in get('objects'):
        x, z = q['p']
        if wall(x, z) or road(x, z): lost += 1; continue
        rows.append({'n': q['n'], 'at': '', 'by': 'life', 'p': [x, round(floor(x, z), 2), z], 'yaw': round(math.degrees(yaw(q)), 1)})
        if q['n'] in ('skameyka', 'axlat_qutisi'): point('bench' if q['n'] == 'skameyka' else 'bin', x, z, yaw(q), 2 if q['n'] == 'skameyka' else 1)
    f.write_text('[\n' + ',\n'.join(json.dumps(q, ensure_ascii=False) for q in rows) + '\n]\n', encoding='utf-8'); save(DATA / 'npc_poi.json', poi)
    print('Точек жителей:', len(poi), '| предметов:', len(get('objects')) - lost, '| не встали (стена или проезжая часть):', lost, '| старых убрано из стен:', gone)


if __name__ == '__main__':
    for s in (sys.stdout, sys.stderr): s.reconfigure(encoding='utf-8', errors='replace')
    if len(sys.argv) != 3 or sys.argv[1] != 'check': raise SystemExit(__doc__)
    f = LIFE / f'zone_{sys.argv[2]}.json'
    if not f.exists(): raise SystemExit(f'нет файла {f}')
    try: d = read(f)
    except ValueError as e: raise SystemExit(f'файл не читается: {e}')
    bad = problems(d); bad = bad or through(d); print('\n'.join(bad) if bad else 'OK ' + ', '.join(f'{k} {len(v)}' for k, v in d.items() if k != 'note')); raise SystemExit(bool(bad))

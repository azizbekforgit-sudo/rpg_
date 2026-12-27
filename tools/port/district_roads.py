#!/usr/bin/env python3
"""Дороги трафика и дорожки жителей в новых районах: убирает связи, которые упираются в стены районов.
Столкновения самих домов лежат в кусках assets/districts (их пишет districts.py), здесь только графы.
Узкий проезд, где стены задевают только края полос, не убирается, а сужается (полосы ближе к оси).
  python tools/port/district_roads.py [--only mikro5,...] [--dry]
  python tools/port/district_roads.py --narrow [--dry]   узкие места из docs/plan15/narrow_links.json (нужен кэш build_streets.py)
Повторный запуск ничего не меняет: убранных связей уже нет, суженные проходят.
lane_mask(d) для districts.py: мелкие детали районов на полосах дорог (столбы, заборы), им не нужны столкновения."""
import json, math, sys
import numpy as np
sys.path.insert(0, str(__import__('pathlib').Path(__file__).parent))
from city_new import ROOT, STUD, LAT0, LON0, KX, KZ, GRID, turn, tops, Spot

DATA = ROOT / 'assets/data'
STEP = 0.5      # м, шаг проверки вдоль связи
ROAD_HIT = 1.5  # м: столько дороги подряд в стене - связь убираем
LANE_MIN = 2.6  # м, уже этого узкие места плана 15 не делаем
HALF = 0.95     # м, полуширина машины
# просьба A4 (задача 29, бордюры): номер связи с нуля -> ширина полосы, studs. Найдены tools/port/check_lanes.py
CURBS = {1433: 11.5, 1712: 9.5, 1715: 7, 2212: 11.5, 2726: 9.5, 2728: 9.5, 2922: 10.5, 2924: 10.5, 3877: 11.5, 3889: 9.5, 4075: 11.5,
         6721: 8.5, 7043: 10.5, 7297: 10.5, 7298: 10.5, 7494: 8.5, 7519: 9.5, 7525: 9.5, 7729: 8.5, 7734: 7, 8062: 9.5, 8082: 11.5}
LINKS = 8582    # столько связей в графе, для которого записаны номера в narrow_links.json и CURBS
NARROW = 7.0    # studs, ширина полосы в узком проезде (машины ещё расходятся)
SMALL = 8.0     # м: деталь длиннее уже не мелочь
CLEAR = 1       # клеток по 0,5 м в каждую сторону от середины полосы, где мелочи не мешают
POST = 0.6      # м: стоячая деталь тоньше этого: столб любой высоты (фонари бывают 8,4 м)
POST_CLEAR = 2  # клеток для столбов: метр с лишним, половина ширины машины. Стены и заборы так далеко не трогаем
# проспект у вокзала в vyol: граф карты обрывается на перекрёстке (x 1905), а асфальт района идёт дальше. Метры игры
MAIN = [1, 1, 12.5, 0.0, 2, 0.8, 0, 'secondary']
YARD = [1, 1, 8.04, 0.0, 0, 0.05, 8, 'service']
STATION = [(MAIN, [(1895, 3242), (1905, 3242), (1983, 3243), (2107, 3247), (2145, 3247), (2177, 3239), (2245, 3237)]),
    (YARD, [(1822, 3244), (1821, 3300)]),     # к стоянке вокзала
    (YARD, [(1983, 3243), (1983, 3300)])]     # к площади с востока


def read(f): return json.load(open(f, encoding='utf-8'))


def districts(only):
    """[(id, x, z, yaw, [файлы])] из всех inbox/_info_areas_*/placement.json"""
    out = []
    for f in sorted((ROOT / 'inbox').glob('_info_areas_*/placement.json')):
        d = read(f)
        for p in d if isinstance(d, list) else d.get('places', [d]):
            names = [n for step in p['load_order'].values() for n in step] if 'load_order' in p else list(p['files'])
            key = names[0].split('_')[0]
            if only and key not in only: continue
            out.append((key, (p['lon'] - LON0) * KX, -(p['lat'] - LAT0) * KZ, p['rotation_y_deg'], names))
    return out


def walls(x, z, yaw, names):
    """пятно стен района: всё твёрдое, что мешает машине и человеку (выше метра и начинается у земли)"""
    Y = turn(0, yaw, 0); o = np.array([x, 0, z]); R, pos, size = [], [], []
    for name in names:
        if 'daraxt' in name: continue   # стволы не рвут улицу: деревья на дороге прячет districts.py
        for g in read(ROOT / f'inbox/buildings/{name}/{name}.json')['GROUPS']:
            if isinstance(g['set'], dict) and g['set'].get('Auto'): continue   # двери открыты
            for q in g['parts']:
                if q[7][2:] == 'n': continue   # проходимое
                R.append(Y @ turn(*q[8:11]) if len(q) > 8 else Y); pos.append(Y @ np.array(q[3:6], float) * STUD + o); size.append(np.array(q[:3], float) * STUD)
    if not R: return None
    R, pos, size = np.array(R), np.array(pos), np.array(size)
    low, top = tops(R, pos, size); m = (top > 1) & (low < 1.6) & (size.max(1) > .3)
    if not m.any(): return None
    reach = size[m].max() + 5
    box = (pos[m, 0].min() - reach, pos[m, 2].min() - reach, pos[m, 0].max() + reach, pos[m, 2].max() + reach)
    s = Spot(box); s.add(R[m], pos[m], size[m]); return s.done()


def blocked(a, b, spot, offsets=(0.0,)):
    """самый длинный кусок отрезка a-b (м) внутри стен; из полос offsets берём худшую"""
    d = b - a; n = float(np.hypot(*d))
    if n < 1e-6: return 0.0
    t = np.linspace(0, 1, max(2, int(n / STEP) + 1)); line = a + d * t[:, None]; side = np.array([-d[1], d[0]]) / n
    return max(run(spot(line[:, 0] + side[0] * k, line[:, 1] + side[1] * k)) for k in offsets) * STEP


def run(mask):
    """самая длинная череда True"""
    edge = np.flatnonzero(np.diff(np.concatenate(([0], np.asarray(mask, np.int8), [0]))))
    return int((edge[1::2] - edge[::2]).max()) if len(edge) else 0


def cut(graph, iz, spots, lanes, hit):
    """убрать связи графа, у которых в стенах больше hit метров. iz: где в узле лежит z
    lanes (дороги): сначала пробуем сузить полосы. Возвращает (убрано, сужено)"""
    nodes = np.array([[n[0], n[iz]] for n in graph['nodes']], float) * STUD
    keep = []; narrowed = 0
    for l in graph['links']:
        a, b = nodes[l[0] - 1], nodes[l[1] - 1]
        lo, hi = np.minimum(a, b) - 8, np.maximum(a, b) + 8
        near = [s for s in spots if not (hi[0] < s.x or hi[1] < s.z or lo[0] > s.x + s.a.shape[1] * .5 or lo[1] > s.z + s.a.shape[0] * .5)]
        def bad(w):
            offsets = (0.0, w * STUD / 2, -w * STUD / 2) if lanes else (0.0,)
            return any(blocked(a, b, s, offsets) > hit for s in near)
        if not bad(l[4] if lanes else 0):
            keep.append(l)
        elif lanes and l[2] <= 1 and l[3] <= 1 and not l[5] and l[4] > NARROW and not bad(NARROW):
            l[4] = NARROW; narrowed += 1; keep.append(l)
    gone = len(graph['links']) - len(keep); graph['links'] = keep; return gone, narrowed


def linked(links):
    """узлы самой большой связной сети"""
    adj = {}
    for l in links: adj.setdefault(l[0], []).append(l[1]); adj.setdefault(l[1], []).append(l[0])
    best, seen = set(), set()
    for start in adj:
        if start in seen: continue
        part, todo = {start}, [start]
        while todo:
            for j in adj[todo.pop()]:
                if j not in part: part.add(j); todo.append(j)
        seen |= part
        if len(part) > len(best): best = part
    return best


def extend(graph, roads):
    """дописать дороги в граф: готовый узел ближе 2 м берётся как есть, готовая связь не повторяется"""
    nodes, links = graph['nodes'], graph['links']
    def node(p):
        for i, n in enumerate(nodes):
            if math.dist((n[0] * STUD, n[1] * STUD), p) < 2: return i + 1
        nodes.append([round(p[0] / STUD, 2), round(p[1] / STUD, 2), 0, 0]); return len(nodes)
    have = {frozenset(l[:2]) for l in links}; added = 0
    for kind, line in roads:
        ids = [node(p) for p in line]
        for a, b in zip(ids, ids[1:]):
            if frozenset((a, b)) not in have: links.append([a, b, *kind]); have.add(frozenset((a, b))); added += 1
    return added


def lane_points(graph, step=0.4):
    """точки на серединах полос всех дорог, метры"""
    nodes = np.array([[n[0], n[1]] for n in graph['nodes']], float) * STUD
    out = []
    for l in graph['links']:
        a, b = nodes[l[0] - 1], nodes[l[1] - 1]; d = b - a; n = float(np.hypot(*d))
        if n < 1: continue
        side = np.array([-d[1], d[0]]) / n; w = l[4] * STUD; fwd, back, median = l[2], l[3], l[5] * STUD
        if back == 0: offs = [(k - .5 - fwd / 2) * w for k in range(1, fwd + 1)]
        elif fwd == 0: offs = [(k - .5 - back / 2) * w for k in range(1, back + 1)]
        else: offs = [s * (median / 2 + (k - .5) * w) - (fwd - back) * w / 2 for s, c in ((1, fwd), (-1, back)) for k in range(1, c + 1)]   # RoadGraph.lane_offset
        line = a + d * np.linspace(0, 1, int(n / step) + 2)[:, None]
        out += [line + side * o for o in offs]
    return np.concatenate(out)


def lane_mask(d, graph=None):
    """d: детали city_new.load (R, pos, size, cc). True: твёрдая мелкая деталь на полосе дороги на высоте машины"""
    p = lane_points(graph or read(DATA / 'road_graph.json'))
    low, top = tops(d['R'], d['pos'], d['size'])
    near = d['cc'] & (top > .3) & (low < 2.0)
    long = d['size'].max(1)
    post = (np.sort(d['size'], axis=1)[:, 1] <= POST) & (top - low > long * .8)
    return _on_lanes(d, p, near & (long <= SMALL), CLEAR) | _on_lanes(d, p, near & post, POST_CLEAR)


def _on_lanes(d, p, which, clear):
    """какие из which задевают полосы p, расширенные на clear клеток"""
    lo = p.min(0) - 2; im = np.zeros(((p.max(0) - lo + 4) / .5).astype(int), bool)
    at = ((p - lo) / .5).astype(int)
    for i in range(-clear, clear + 1):
        for k in range(-clear, clear + 1): im[at[:, 0] + i, at[:, 1] + k] = True
    rows = np.flatnonzero(which)
    out = np.zeros(len(d['pos']), bool)
    for part in np.array_split(rows, len(rows) // 20000 + 1):
        q = np.einsum('gj,nj,nij->ngi', GRID, d['size'][part], d['R'][part]) + d['pos'][part][:, None, :]
        c = np.floor((q[:, :, [0, 2]] - lo) / .5).astype(int)
        ok = ((c >= 0) & (c < im.shape)).all(2)
        c = np.clip(c, 0, np.array(im.shape) - 1)
        out[part] = (ok & im[c[:, :, 0], c[:, :, 1]]).any(1)
    return out


def house_walls():
    """STRtree стен всех домов чистой карты (кэш build_streets.py): то, во что упрётся машина"""
    import shapely
    sys.path.insert(0, str(ROOT / 'tools/port/streets_lib'))
    from raster import City, load
    from friend import houses
    from blocks import BLDG
    P, cl = load(); own = np.load(ROOT / 'tools/port/streets_lib/cache/own.npy', allow_pickle=True)
    Q = P[houses(own, P) | np.array([bool(BLDG.search(str(o))) for o in own])]; c = City(Q, cl)
    long = np.sqrt(np.stack([(Q[:, [k, k + 4, k + 8]] ** 2).sum(1) for k in range(3)], 1)).max(1)
    return shapely.STRtree(shapely.polygons(c.poly[(c.top > 1) & (c.low < 1.6) & (long > .3) & (c.area > .001)]))


def fits(graph, l, tree):
    """машина (полуширина HALF) проходит по всем полосам связи, не задевая домов дольше ROAD_HIT метров"""
    import shapely
    a, b = (np.array(graph['nodes'][i - 1][:2], float) * STUD for i in l[:2]); d = b - a; n = float(np.hypot(*d))
    if n < 1: return True
    fwd, back, w, median = l[2], l[3], l[4] * STUD, l[5] * STUD
    if 0 in (fwd, back): offs = [(k - .5 - (fwd + back) / 2) * w for k in range(1, fwd + back + 1)]
    else: offs = [s * (median / 2 + (k - .5) * w) - (fwd - back) * w / 2 for s, c in ((1, fwd), (-1, back)) for k in range(1, c + 1)]   # RoadGraph.lane_offset
    line = a + d * np.linspace(0, 1, int(n / STEP) + 2)[:, None]; side = np.array([-d[1], d[0]]) / n
    for off in offs:
        mask = np.zeros(len(line), bool)
        for dx in (-HALF, 0, HALF): mask[tree.query(shapely.points(line + side * (off + dx)), predicate='intersects')[0]] = True
        if run(mask) * STEP > ROAD_HIT: return False
    return True


def narrow(dry):
    """связи, где дом заходит на полосу: ширина LANE_MIN (уже уже - не трогаем); машина всё равно не проходит - не появляется"""
    f = DATA / 'road_graph.json'; g = read(f); before = json.dumps(g)
    if len(g['links']) != LINKS:   # другой граф: по старым номерам сузились бы чужие дороги
        print('узкие места пропущены: в графе', len(g['links']), 'связей, номера записаны для', LINKS); return
    tree = house_walls()
    width = math.ceil(LANE_MIN / STUD * 100) / 100; thin = closed = 0
    for i in read(ROOT / 'docs/plan15/narrow_links.json'):     # номера с нуля, как в links
        l = g['links'][i]
        if l[4] > width: l[4] = width; thin += 1
        if not fits(g, l, tree): closed += l[7] != 0; l[7] = 0
    curbs = 0
    for i, w in CURBS.items():
        if g['links'][i][4] > w: g['links'][i][4] = w; curbs += 1
    print('узкие места | сужено', thin, '| выключено появление машин', closed, '| у бордюров', curbs)
    if json.dumps(g) != before and not dry: json.dump(g, open(f, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))


def main():
    a = sys.argv[1:]
    if '--narrow' in a: return narrow('--dry' in a)
    only = set(a[a.index('--only') + 1].split(',')) if '--only' in a else set(); dry = '--dry' in a
    spots = []
    for key, x, z, yaw, names in districts(only):
        s = walls(x, z, yaw, names)
        if s is None: continue
        spots.append(s)
        print('район', key, '| файлов', len(names))
    if not spots: raise SystemExit('ОШИБКА: районов не найдено')
    for name, iz, lanes, hit in (('road_graph', 1, True, ROAD_HIT), ('foot_graph', 2, False, 0.4)):
        f = DATA / f'{name}.json'; g = read(f); before = json.dumps(g)
        added = extend(g, STATION) if lanes and (not only or 'vyol' in only) else 0
        net = linked(g['links']) if lanes else set()
        gone, narrowed = cut(g, iz, spots, lanes, hit)
        if lanes:   # обрубки, отрезанные этой обрезкой: по ним навигатор никуда не проложит путь
            off = net - linked(g['links']); n = len(g['links'])
            g['links'] = [l for l in g['links'] if l[0] not in off]; gone += n - len(g['links'])
        print(name, '| добавлено', added, '| убрано связей', gone, '| сужено', narrowed, '| осталось', len(g['links']))
        if json.dumps(g) != before and not dry: json.dump(g, open(f, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    f = DATA / 'npc_poi.json'; g = read(f); k = [q for q in g if not any(s(q['x'] * STUD, q['z'] * STUD) for s in spots)]
    print('точки жителей в стенах', len(g) - len(k))   # файл не наш (A4): только сообщаем


if __name__ == '__main__':
    for s in (sys.stdout, sys.stderr): s.reconfigure(encoding='utf-8', errors='replace')
    main()

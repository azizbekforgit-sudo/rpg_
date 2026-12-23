"""Замена старых зданий карты новыми моделями из assets/data/rooms (docs/plan2/PLAN.md).
Зовёт export_map.py: mask() убирает старые здания и мелочь под новыми, trim() чистит деревья, свет и вывески.
  python tools/port/landmarks.py     записать здания в assets/data/places.json и новые *.json в rooms (без выгрузки карты)
Место: x, z в studs (центр модели), yaw в градусах. Сверено с контурами OpenStreetMap, менять только здесь."""
import json, math, pathlib, sys
import numpy as np

STUD = 1 / 3.571
PLACES = [
    {'id': 'farhod', 'kind': 'Farhod', 'src': 'farhod_saroyi', 'x': 1969.4, 'z': 3509.0, 'yaw': -68.9, 'name': 'Дворец культуры «Фарход»'},
    {'id': 'sport', 'kind': 'SportPalace', 'src': 'sport_saroyi', 'x': 1369.8, 'z': 3753.3, 'yaw': 111.2, 'name': 'Дворец спорта'},
    {'id': 'sport_square', 'kind': 'SportSquare', 'src': 'sport_saroyi_maydoni', 'x': 1369.8, 'z': 3753.3, 'yaw': 111.2, 'name': 'Площадь спорта'},
    {'id': 'tsum', 'kind': 'Tsum', 'src': 'tsum', 'x': 322.7, 'z': 1213.3, 'yaw': 111.7, 'name': 'ЦУМ'},
]
# группы старой карты, которые уходят целиком: Map/<участок>/Landmarks/<имя>
OLD = {('xd_s1', 'farhod'), ('xd_s1', 's1_b27'), ('xd_s1', 's1_b25'), ('xd_s1', 'sport'), ('xd_s2', 's2_b21'), ('xd_s3', 's3_b27'), ('xd_s3', 's3_b17')}
# мелочь под новыми зданиями: место, x от, x до, z от, z до в метрах по осям здания; что убирать (папки карты)
SMALL = ('Props', 'Sidewalks', 'RoadMarks')
BOXES = [
    ('farhod', -50.5, 50.5, -32, 78.5, SMALL + ('footway',)),
    ('sport', -39, 39, -41.5, 46.5, SMALL),
    ('sport', -50.5, 34.5, 40, 60.0, SMALL),      # площадь: зелень и бордюр проезда; сам проезд остаётся
    ('sport', 31, 124.5, 0.5, 44, SMALL),         # северное крыло
    ('tsum', -77.5, 77.5, -24.5, 25.5, SMALL),
]


def local(pid, x, z):
    """точка мира (м) -> оси здания (м)"""
    q = next(q for q in PLACES if q['id'] == pid)
    a = math.radians(q['yaw']); dx, dz = x - q['x'] * STUD, z - q['z'] * STUD
    return dx * math.cos(a) - dz * math.sin(a), dx * math.sin(a) + dz * math.cos(a)


def inside(x, z, what=None):
    out = np.zeros(np.shape(x), bool)
    for pid, x0, x1, z0, z1, _ in BOXES:
        lx, lz = local(pid, x, z); out |= (lx > x0) & (lx < x1) & (lz > z0) & (lz < z1)
    return out


def path(p, r):
    o = []
    while r != -1: o.append(p.name(r)); r = int(p.par[r])
    return o[::-1][1:]


def old(p, r):
    a = path(p, r)
    return len(a) > 3 and a[2] == 'Landmarks' and (a[1], a[3]) in OLD


def mask(p, refs, pos):
    """pos в studs. True: деталь старой карты больше не нужна"""
    x, z = pos[:, 0] * STUD, pos[:, 2] * STUD; out = np.zeros(len(refs), bool); count = {}
    near = np.zeros(len(refs), bool)
    for q in PLACES: near |= np.hypot(x - q['x'] * STUD, z - q['z'] * STUD) < 160
    for i in np.flatnonzero(near):
        a = path(p, int(refs[i])); why = None
        if len(a) > 3 and a[2] == 'Landmarks' and (a[1], a[3]) in OLD: why = '/'.join(a[1:4])
        elif a[0] == 'Map' and a[1] != 'RoadV2':
            for pid, x0, x1, z0, z1, kinds in BOXES:
                lx, lz = local(pid, x[i], z[i])
                if x0 < lx < x1 and z0 < lz < z1 and any(k in a for k in kinds): why = 'мелочь ' + pid; break
        if why: out[i] = True; count[why] = count.get(why, 0) + 1
    print('Убрано под новые здания:', count)
    return out


def trim(folder):
    """новые деревья и фонари, которые попали под здания (green.json и свет для relamp)"""
    import green
    f = pathlib.Path(folder) / 'green.json'; g = json.load(open(f, encoding='utf-8')); n = [0, 0]
    for c in g['chunks'].values():
        for i, (key, ix, iz) in enumerate((('t', 1, 3), ('l', 2, 4))):
            keep = [t for t in c[key] if not inside(np.array(t[ix]), np.array(t[iz]))]; n[i] += len(c[key]) - len(keep); c[key] = keep
    green.LAST['new'] = [t for t in green.LAST['new'] if not inside(np.array(t[2] * STUD), np.array(t[4] * STUD))]
    json.dump(g, open(f, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':')); print('Убрано новых деревьев и фонарей:', n)


def install(root):
    root = pathlib.Path(root); f = root / 'assets/data/places.json'; d = json.load(open(f, encoding='utf-8')); rows = d if isinstance(d, list) else d['places']
    rows[:] = [q for q in rows if q['id'] not in {p['id'] for p in PLACES}]
    for q in PLACES:
        rows.append({'id': q['id'], 'kind': q['kind'], 'x': q['x'], 'y': 0.0, 'z': q['z'], 'yaw': q['yaw'], 'palette': 1, 'name': q['name']})
        data = json.load(open(root / f"inbox/buildings/{q['src']}/{q['src']}.json", encoding='utf-8'))
        if q['kind'] == 'SportSquare':     # плита площади: до зелёной полосы проспекта, остановка остаётся
            for g in data['GROUPS']:
                for r in g['parts']:
                    if g['name'] == 'Plaza' and r[2] > 60 and r[1] < 1: z0 = r[5] - r[2] / 2; r[2] = round(60 / STUD - z0, 3); r[5] = round(z0 + r[2] / 2, 3)
        json.dump(data, open(root / f"assets/data/rooms/{q['kind']}.json", 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    json.dump(d, open(f, 'w', encoding='utf-8'), ensure_ascii=False, indent=1); print('Мест стало:', len(rows))


if __name__ == '__main__':
    for s in (sys.stdout, sys.stderr): s.reconfigure(encoding='utf-8', errors='replace')
    install(pathlib.Path(__file__).resolve().parents[2])

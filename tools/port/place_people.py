#!/usr/bin/env python3
"""Точки жителей и дорожки у новых мест (план 3, задача 20). Повторный запуск безопасен.
Запускать после city_new.py, если карту пересобрали."""
import json, math, pathlib, sys
import numpy as np
sys.path.insert(0, str(pathlib.Path(__file__).parent))
import city_new

ROOT = pathlib.Path(__file__).resolve().parents[2]; DATA = ROOT / 'assets/data'; S = 1 / 3.571
def read(n): return json.load(open(DATA / n, encoding='utf-8'))
def save(n, d): json.dump(d, open(DATA / n, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))

spots = city_new.spots(); wall, road = spots['wall'], spots['road']
places = {p['id']: p for p in read('places.json') if p['id'].startswith('new_')}
fresh = read('new_places.json')

def world(at, x, z):
    """метры по осям места -> метры карты (как objects.gd)"""
    p = fresh[at]; a = math.radians(p['yaw'])
    return p['x'] + x * math.cos(a) + z * math.sin(a), p['z'] - x * math.sin(a) + z * math.cos(a)

def clear(x, z, r=.8):
    dx, dz = np.meshgrid(np.linspace(-r, r, 5), np.linspace(-r, r, 5))
    return not (wall(x + dx.ravel(), z + dz.ravel()).any() or road(x + dx.ravel(), z + dz.ravel()).any())

taken = []
def free(x, z):
    for ring in range(60):
        for k in range(max(1, ring * 6)):
            a = k / max(1, ring * 6) * math.tau; u, v = x + ring * .8 * math.cos(a), z + ring * .8 * math.sin(a)
            if clear(u, v) and all(math.dist((u, v), t) > 2 for t in taken):
                taken.append((u, v)); return u, v
    raise SystemExit(f'нет места у {x}, {z}')

def benches(files, n):
    out = []
    for f in files:
        place = places['new_' + f]; name = place['name']
        room = read(f'rooms/new_{f}.json')
        out += [(name, q[0] * S, q[2] * S) for q in room['PROMPTS'] if q[3] == 'sit']
    step = max(1, len(out) // n)
    return out[::step][:n]

rows, count = [], {}
def add(kind, x, z, zone, look, hours=None, name=None, capacity=1):
    count[kind] = count.get(kind, 0) + 1
    yaw = math.atan2(-(look[0] - x), -(look[1] - z))
    rows.append({'id': f'a3_{kind}{count[kind]}', 'kind': kind, 'x': round(x / S, 1), 'y': 0.9, 'z': round(z / S, 1),
        'yaw': round(yaw, 2), 'capacity': capacity, 'zone': zone, 'hours': hours, 'name': name})

def seats(files, n, zone):
    """скамейки мест: сидят лицом к середине места"""
    for name, x, z in benches(files, n):
        w = world(name, x, z); taken.append(w); add('bench', *w, zone, (fresh[name]['x'], fresh[name]['z']), capacity=2)

def stand(kind, at, x, z, zone, n=1, gap=4.0, hours=None):
    """n точек рядком от (x, z) по осям места, лицом к середине места"""
    for i in range(n):
        w = free(*world(at, x + (i - (n - 1) / 2) * gap, z))
        add(kind, *w, zone, world(at, x, z + 8), hours, at, 4 if kind == 'stop' else 1)

B, P, V = 'Центральный базар', 'Весь парк у озера', 'Вокзал'
# базар 15
stand('stall', B, 0, -8, 'market', 5, hours=[7, 20]); stand('stall', B, 0, 4, 'market', 5, hours=[7, 20])
seats(['markaziy_bozor', 'markaziy_bozor_shimol'], 5, 'market')
# парк 15
tea = benches(['park_choyxona'], 4)
for i, (name, x, z) in enumerate(tea):
    w = free(*world(name, x + 3, z + 3)); add(['music', 'music', 'stall', 'stall'][i], *w, 'culture', world(name, x, z), [10, 23] if i > 1 else [17, 23], 'Чайхана')
w = free(*world('Вход в парк', 0, 8)); add('music', *w, 'culture', world('Вход в парк', 0, 0), [17, 23], 'Вход в парк')
for name, x, z in benches(['park_charxpalak', 'bog_kirish_maydoni'], 3):
    w = free(*world(name, x + 2.5, z)); add('photo', *w, 'culture', world(name, x, z), [9, 20], 'Парк')
seats(['park_sohil', 'park_xiyobon', 'bog_xiyoboni', 'park_attraksion'], 7, 'culture')
# вокзал 6
seats(['navoiy_vokzali_maydoni', 'navoiy_vokzali_ichi'], 3, 'avenue')
for k, x in (('taxi', -20), ('taxi', 20), ('stop', 0)):
    w = free(*world(V, x, 36)); add(k, *w, 'avenue', world(V, x, 0), None, V, 4 if k == 'stop' else 1)
# мечеть 4, церковь 3, театр 1
stand('photo', 'Мечеть', 0, 8, 'culture', 2, 6, [9, 20]); seats(['masjid_hovlisi'], 2, 'culture')
stand('photo', 'Церковь', 0, 22, 'culture', 1, hours=[9, 20]); seats(['sergiy_hovlisi'], 2, 'culture')
stand('photo', 'Детский театр', 0, 6, 'culture', 1, hours=[9, 20])
# стадион 4, университет 5, «Восход» 8
stand('sport', 'Стадион', 0, 20, 'sport', 3, 8, [6, 21]); seats(['sogdiyona_stadioni'], 1, 'sport')
seats(['kon_universiteti'], 3, 'school'); stand('post', 'Горный университет', 0, 34, 'school', 2, 6)
seats(['vosxod_kocha', 'vosxod_galereya'], 4, 'yard')
for name, x, z in benches(['vosxod_savdo_markazi'], 1) + benches(['vosxod_galereya'], 3)[1:]:
    w = free(*world(name, x + 3, z)); add('stall' if count.get('post', 0) < 3 and count['stall'] < 14 else 'post', *w, 'yard', world(name, x, z), [7, 20], 'Восход')
w = free(*world('Район «Восход»', 0, 0)); add('post', *w, 'yard', world('Район «Восход»', 0, 8), None, 'Восход')
w = free(*world('Район «Восход»', 6, 0)); add('photo', *w, 'yard', world('Район «Восход»', 6, 8), [9, 20], 'Восход')
# ёлка у хокимията: Дед Мороз и Снегурочка выходят как музыканты
w = free(-8, 20); add('music', *w, 'gov', (-8, 30), [10, 23], 'Новогодняя ёлка')

poi = [q for q in read('npc_poi.json') if not q['id'].startswith('a3_')]
save('npc_poi.json', poi + rows)

# дорожки: к точке дальше 10 м от узла тянем новый узел от ближайшего старого (не сквозь стены)
g = read('foot_graph.json')
old = sum(len(n) < 6 for n in g['nodes'])
g['nodes'] = g['nodes'][:old]; g['links'] = [l for l in g['links'] if l[0] <= old and l[1] <= old]
xz = np.array([[n[0] * S, n[2] * S] for n in g['nodes']])
used = sorted({i for l in g['links'] for i in l[:2]})
def open_line(a, b):
    d = math.dist(a, b); t = np.linspace(0, max(0, 1 - 1.5 / max(d, 1.5)), max(2, int(d)))  # у самой точки может стоять скамейка
    return not wall(a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t).any()
made = lost = 0
for q in rows:
    p = (q['x'] * S, q['z'] * S)
    d = np.hypot(*(xz - p).T)
    if d[[i - 1 for i in used]].min() < 10: continue
    for i in sorted(used, key=lambda i: d[i - 1]):
        if d[i - 1] > 250: lost += 1; print('  без дорожки', q['id'], q['name'], round(p[0]), round(p[1])); break
        a = tuple(xz[i - 1])
        if not open_line(a, p): continue
        n = max(1, math.ceil(d[i - 1] / 15)); prev = i
        for k in range(1, n + 1):
            u = (a[0] + (p[0] - a[0]) * k / n, a[1] + (p[1] - a[1]) * k / n)
            g['nodes'].append([round(u[0] / S, 1), 0.9, round(u[1] / S, 1), 8.0, 0, 3]); g['links'].append([prev, len(g['nodes']), 0])
            prev = len(g['nodes']); xz = np.vstack([xz, u]); used.append(prev); made += 1
        break
    else: lost += 1; print('  без дорожки', q['id'], q['name'], round(p[0]), round(p[1]))
save('foot_graph.json', g)
print('точек', len(rows), count, '| новых узлов', made, '| без дорожки', lost)

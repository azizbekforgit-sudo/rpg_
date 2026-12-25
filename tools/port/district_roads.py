#!/usr/bin/env python3
"""Дороги трафика и дорожки жителей в новых районах: убирает связи, которые упираются в стены районов.
Столкновения самих домов лежат в кусках assets/districts (их пишет districts.py), здесь только графы.
  python tools/port/district_roads.py [--only mikro5,...] [--dry]
Повторный запуск ничего не меняет: связи только убираются, уже убранных нет."""
import json, math, sys
import numpy as np
sys.path.insert(0, str(__import__('pathlib').Path(__file__).parent))
from city_new import ROOT, STUD, LAT0, LON0, KX, KZ, turn, tops, Spot

DATA = ROOT / 'assets/data'
STEP = 0.5      # м, шаг проверки вдоль связи
ROAD_HIT = 1.5  # м: столько дороги подряд в стене - связь убираем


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
    """убрать связи графа, у которых в стенах больше hit метров. iz: где в узле лежит z"""
    nodes = np.array([[n[0], n[iz]] for n in graph['nodes']], float) * STUD
    keep = []
    for l in graph['links']:
        a, b = nodes[l[0] - 1], nodes[l[1] - 1]
        offsets = (0.0, l[4] * STUD / 2, -l[4] * STUD / 2) if lanes else (0.0,)
        lo, hi = np.minimum(a, b) - 8, np.maximum(a, b) + 8
        bad = any(not (hi[0] < s.x or hi[1] < s.z or lo[0] > s.x + s.a.shape[1] * .5 or lo[1] > s.z + s.a.shape[0] * .5) and blocked(a, b, s, offsets) > hit for s in spots)
        if not bad: keep.append(l)
    gone = len(graph['links']) - len(keep); graph['links'] = keep; return gone


def main():
    a = sys.argv[1:]; only = set(a[a.index('--only') + 1].split(',')) if '--only' in a else set(); dry = '--dry' in a
    spots = []
    for key, x, z, yaw, names in districts(only):
        s = walls(x, z, yaw, names)
        if s is None: continue
        spots.append(s)
        print('район', key, '| файлов', len(names))
    if not spots: raise SystemExit('ОШИБКА: районов не найдено')
    for name, iz, lanes, hit in (('road_graph', 1, True, ROAD_HIT), ('foot_graph', 2, False, 0.4)):
        f = DATA / f'{name}.json'; g = read(f); gone = cut(g, iz, spots, lanes, hit)
        print(name, '| убрано связей', gone, '| осталось', len(g['links']))
        if gone and not dry: json.dump(g, open(f, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    f = DATA / 'npc_poi.json'; g = read(f); k = [q for q in g if not any(s(q['x'] * STUD, q['z'] * STUD) for s in spots)]
    print('точки жителей в стенах', len(g) - len(k))   # файл не наш (A4): только сообщаем


if __name__ == '__main__':
    for s in (sys.stdout, sys.stderr): s.reconfigure(encoding='utf-8', errors='replace')
    main()

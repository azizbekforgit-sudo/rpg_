#!/usr/bin/env python3
"""Формы для карты и мини-карты: дома, газоны, тротуары, вода -> assets/data/map_shapes.json. Игру не открывает.
  python tools/ui/map_bake.py
Нужен кэш сборки улиц tools/port/streets_lib/cache/street.pkl (появляется после build_streets.py) и assets/map/shore.*.
Формат: {"cell": 256, "layers": {"bld": {"ix_iz": [[x0,z0,x1,z1,...], ...]}, "lawn": {...}, "walk": {...}, "water": {...}}}
Метры, x восток, z юг. Каждый многоугольник: внешний контур без повтора первой точки. Лежит в клетке, где его середина."""
import json, math, pathlib, pickle, sys
import numpy as np
from shapely.geometry import Polygon
from shapely import unary_union
for s in (sys.stdout, sys.stderr): s.reconfigure(encoding='utf-8', errors='replace')
ROOT = pathlib.Path(__file__).resolve().parents[2]; CELL = 256
D = pickle.load(open(ROOT / 'tools/port/streets_lib/cache/street.pkl', 'rb'))

def water():
    import cv2
    im = cv2.imdecode(np.fromfile(str(ROOT / 'assets/map/shore.png'), np.uint8), 0); n = im.shape[0]; out = []
    for x0, z0, x1, z1, s, ox, oz in json.load(open(ROOT / 'assets/map/shore.json')):
        a, b = max(int((x0 * s + ox) * n), 0), max(int((z0 * s + oz) * n), 0)
        sub = (im[b:int(math.ceil((z1 * s + oz) * n)) + 1, a:int(math.ceil((x1 * s + ox) * n)) + 1] > 0).astype(np.uint8)
        for c in cv2.findContours(sub, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)[0]:
            if len(c) >= 3:
                p = Polygon([(((q[0][0] + a + .5) / n - ox) / s, ((q[0][1] + b + .5) / n - oz) / s) for q in c]).buffer(0)
                if p.area > 30: out.append(p)
    return unary_union(out)

def cells(geom, simp, least):
    out = {}
    stack = [geom]
    while stack:
        g = stack.pop()
        if hasattr(g, 'geoms'): stack += list(g.geoms); continue
        if g.geom_type != 'Polygon': continue
        g = g.simplify(simp)
        if g.is_empty or g.area < least: continue
        c = g.representative_point()
        ring = [round(v, 1) for xy in list(g.exterior.coords)[:-1] for v in xy]
        if len(ring) >= 6: out.setdefault(f'{math.floor(c.x / CELL)}_{math.floor(c.y / CELL)}', []).append(ring)
    return out

L = {'bld': cells(D['B'], 0.6, 12.0), 'lawn': cells(D['lawn'], 1.0, 40.0), 'walk': cells(D['walk'], 1.0, 60.0), 'water': cells(water(), 0.8, 30.0)}
f = ROOT / 'assets/data/map_shapes.json'
f.write_text(json.dumps({'cell': CELL, 'layers': L}, separators=(',', ':')), encoding='utf-8')
print('записано', f.name, round(f.stat().st_size / 1e6, 2), 'МБ', {k: sum(len(v) for v in d.values()) for k, d in L.items()})

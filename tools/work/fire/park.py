#!/usr/bin/env python3
"""Куда встаёт пожарная машина: синий прямоугольник для каждой задачи. Берёт сетку из pick.py.
Место свободно на всю длину машины, к нему можно доехать с дороги, стоит вдоль дороги; лестница или пушка достаёт до цели."""
import math
import numpy as np
from scipy.ndimage import label
from pick import C, road

LONG, WIDE = 4.5, 1.35      # м: половины машины
ROOM = .45                  # м: запас по бокам
TAIL = 1.9                  # м за задним бортом: круг, где стоит герой
ROOF, PIVOT = 3.05, 2.45    # м: высота и вынос поворотного круга лестницы
REACH = 14.2                # м: длина лестницы с запасом

def open_ground(g):
    """всё, куда машина доезжает с дороги, не задевая стен"""
    if not hasattr(g, 'open'):
        free = g.all > WIDE + ROOM - .2; parts, _ = label(free)
        on = parts[(g.way < 1.) & free]; g.open = parts == np.bincount(on[on > 0]).argmax()
    return g.open

def fits(g, x, z, yaw):
    dx, dz = -math.sin(yaw), -math.cos(yaw)
    for t in np.arange(-LONG - 1.5, LONG + 1.51, .5):
        if g.at(g.all, x + dx * t, z + dz * t) < WIDE + ROOM: return False
    return all(g.at(g.all, x + dx * t, z + dz * t) > .8 for t in (-LONG - TAIL, LONG + TAIL))

def find(g, name, x, z, high=None, near=0., far=11., out=None, side=2.4):
    """[x, z, yaw°]. high: сюда должна достать лестница. out: наружу от дома, машина с этой стороны"""
    ok = open_ground(g); best = None
    step = .5 if far < 12 else 1.
    for px in np.arange(x - far, x + far + .1, step):
        for pz in np.arange(z - far, z + far + .1, step):
            d = math.hypot(px - x, pz - z)
            if not near <= d <= far: continue
            r, c = int((pz - g.z0) / C), int((px - g.x0) / C)
            if not (0 <= r < g.h and 0 <= c < g.w) or not ok[r, c]: continue
            if out is not None and (px - x) * out[0] + (pz - z) * out[1] < .35 * d: continue
            q = road(px, pz)
            for turn in (0, 90):
                yaw = math.radians(q[2] + turn)
                if high is not None:
                    ends = [math.dist((px + s * math.sin(yaw) * PIVOT, ROOF, pz + s * math.cos(yaw) * PIVOT), (x, high, z)) for s in (-1, 1)]
                    if max(ends) - .7 > REACH or min(ends) < 4.5: continue
                if not fits(g, px, pz, yaw): continue
                k = abs(q[0] - side) + turn / 15 + d * .05
                if best is None or k < best[0]: best = (k, px, pz, (math.degrees(yaw) + 180) % 360 - 180, q[0], d)
                break
    if best is None: print('НЕТ МЕСТА ДЛЯ МАШИНЫ:', name); return None
    print(f'{name}: машина ({best[1]:.1f}, {best[2]:.1f}) поворот {best[3]:.0f}, до дороги {best[4]:.1f}, до цели {best[5]:.1f}')
    return [round(float(v), 2) for v in best[1:4]]

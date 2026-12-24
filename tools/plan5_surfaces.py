#!/usr/bin/env python3
"""План 5: из assets/map делает assets/sounds/surfaces.dat: по 2 бита на метр, что под ногами (gzip).
0 асфальт, 1 плитка, 2 трава, 3 дерево. Впереди 4 числа int32: X0, Z0, ширина, высота."""
import gzip, json, pathlib, struct, sys
from concurrent.futures import ThreadPoolExecutor
import numpy as np
sys.stdout.reconfigure(encoding='utf-8')
ROOT = pathlib.Path(__file__).resolve().parents[1]; MAP = ROOT / 'assets/map'
KIND = dict(asphalt=0, stone=1, plastic=9, fabric=1, metal=1, glass=1, neon=1, grass=2, ground=2, wood=3)
index = json.loads((MAP / 'index.json').read_text(encoding='utf-8')); C = index['classes']; S = int(index['chunk'])
names = [n for n in index['chunks'] if n != 'big']; xy = np.array([[int(v) for v in n.split('_')] for n in names])
x0, z0 = xy.min(0) * S; w, h = (xy.max(0) - xy.min(0) + 1) * S

def floors(name):
    b = (MAP / f'{name}.nvm').read_bytes(); _, count, _ = struct.unpack_from('<3I', b, 0); o = 12; out = []
    ox, oz = (0, 0) if name == 'big' else [int(v) * S for v in name.split('_')]
    for _ in range(count):
        shape, cl, _, k = struct.unpack_from('<4I', b, o); o += 16
        t = np.frombuffer(b, '<f4', k * 16, o).reshape(k, 16)[:, :12].reshape(k, 3, 4); o += k * 64
        if shape != 0: continue
        tall = np.abs(t[:, 1, :3]).sum(1); top = t[:, 1, 3] + tall / 2
        area = np.abs(np.cross(t[:, [0, 2], :3][:, 0], t[:, [0, 2], :3][:, 1])).max(1)
        for i in np.nonzero((top > -0.6) & (top < 0.75) & (tall < 2.0) & (area > 1.0))[0]:
            out.append((float(top[i]), KIND[C[cl]], t[i, 0, :3], t[i, 2, :3], t[i, 0, 3] + ox, t[i, 2, 3] + oz))
    return out

with ThreadPoolExecutor(4) as pool: parts = [p for l in pool.map(floors, names + ['big']) for p in l]
parts.sort(key=lambda p: p[0]) # верхняя деталь ложится последней
grid = np.full((h, w), 2, np.uint8) # пусто: земля
for _, kind, rx, rz, px, pz in parts:
    ex, ez = np.abs(rx).sum() / 2, np.abs(rz).sum() / 2
    a, b = max(0, int(px - ex - x0)), min(w, int(px + ex - x0) + 1); c, d = max(0, int(pz - ez - z0)), min(h, int(pz + ez - z0) + 1)
    if a >= b or c >= d: continue
    # две самые длинные оси детали, лежащие в плоскости пола
    axes = sorted(([rx[i], rz[i]] for i in range(3)), key=lambda v: -np.hypot(*v))[:2]; m = np.array(axes).T
    if abs(np.linalg.det(m)) < 1e-6: continue
    X, Z = np.meshgrid(np.arange(a, b) + 0.5 + x0 - px, np.arange(c, d) + 0.5 + z0 - pz); q = np.linalg.inv(m) @ np.stack([X.ravel(), Z.ravel()])
    inside = (np.abs(q) <= 0.5).all(0).reshape(X.shape); part = grid[c:d, a:b]
    if kind == 9: inside &= part != 0; kind = 1 # разметка на дороге остаётся асфальтом
    part[inside] = kind
g = grid.reshape(-1, 4); packed = (g[:, 0] | g[:, 1] << 2 | g[:, 2] << 4 | g[:, 3] << 6).astype(np.uint8).tobytes()
(ROOT / 'assets/sounds/surfaces.dat').write_bytes(struct.pack('<4i', x0, z0, w, h) + gzip.compress(packed, 9, mtime=0))
print('X0', x0, 'Z0', z0, 'размер', w, h, 'деталей', len(parts), 'доли', np.bincount(grid.ravel(), minlength=4) / grid.size)
for n, x, z in [('площадь', 31, 3), ('такси?', 0, 48), ('базар', 537, -321)]: print(n, grid[z - z0, x - x0], np.bincount(grid[z - z0 - 30:z - z0 + 30, x - x0 - 30:x - x0 + 30].ravel(), minlength=4))

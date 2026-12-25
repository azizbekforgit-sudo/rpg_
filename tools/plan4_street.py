"""Улица ролика на настоящей улице города: assets/data/film_street.json и story_places.json. python tools/plan4_street.py
Дорога и граф не меняются. Дома встают только туда, где на карте пусто."""
import json, math, random, struct
import numpy as np
S = 1 / 3.571
A, B = np.array([258.6, 481.9]), np.array([-543.0, 790.0])
D = (B - A) / np.linalg.norm(B - A)          # вдоль улицы, на запад
R = np.array([-D[1], D[0]])                  # вправо по ходу
YAW = math.atan2(-D[0], -D[1])
FROM, TO, FRONT = 34.0, 640.0, 12.4          # м вдоль улицы; отступ фасада от середины
random.seed(7)
at = lambda t, r=0.0: A + D * t + R * r

# что уже стоит: всё выше 1,3 м
info = json.load(open('assets/map/index.json')); cs = info['chunk']; solid = []
def read(name, ox, oz):
    b = open(f'assets/map/{name}.nvm', 'rb').read(); _, cnt, _ = struct.unpack_from('<III', b); o = 12
    for _ in range(cnt):
        c = struct.unpack_from('<IIII', b, o)[3]; o += 16
        a = np.frombuffer(b, '<f4', c * 16, o).reshape(c, 16)[:, :12].reshape(c, 3, 4); o += c * 64
        ext = np.abs(a[:, :, :3]).sum(2) / 2; ctr = a[:, :, 3] + np.array([ox, 0, oz])
        top = ctr[:, 1] + ext[:, 1]; low = ctr[:, 1] - ext[:, 1]
        rel = ctr[:, [0, 2]] - A; t = rel @ D; r = rel @ R
        et = np.abs(np.einsum('nij,i->nj', a[:, [0, 2], :3], D)).sum(1) / 2; er = np.abs(np.einsum('nij,i->nj', a[:, [0, 2], :3], R)).sum(1) / 2
        ok = (top > 1.3) & (low < 25) & (t + et > 0) & (t - et < TO + 40) & (np.abs(r) - er < 34) & (np.abs(r) + er > FRONT - .5)
        solid.append(np.stack([t - et, t + et, r - er, r + er], 1)[ok])
read('big', 0, 0)
for n in info['chunks']:
    x, z = map(int, n.split('_')) if n != 'big' else (0, 0)
    c = np.array([(x + .5) * cs, (z + .5) * cs]) - A
    if n != 'big' and -cs < c @ D < TO + cs and abs(c @ R) < cs + 40: read(n, x * cs, z * cs)
solid = np.concatenate(solid)

g = json.load(open('assets/data/road_graph.json')); roads = []
for l in g['links']:
    p, q = (np.array(g['nodes'][int(l[i]) - 1][:2]) * S for i in (0, 1))
    half = ((l[2] + l[3]) * l[4] + l[5]) * S / 2
    n = max(2, int(np.linalg.norm(q - p) / 2))
    for i in range(n + 1):
        v = p + (q - p) * i / n - A; t, r = v @ D, v @ R
        if -30 < t < TO + 60 and 6 < abs(r) < 40: roads.append((t, r, half + 5.5))
roads = np.array(roads)
# настоящая ось дороги чуть гуляет вокруг прямой A-B
axis = []
for l in g['links']:
    p, q = (np.array(g['nodes'][int(l[i]) - 1][:2]) * S - A for i in (0, 1))
    if abs(p @ R) < 9 and abs(q @ R) < 9 and l[2] == l[3] == 1: axis += [(p @ D, p @ R), (q @ D, q @ R)]
axis = np.array(sorted(axis)); shift = lambda t: float(np.interp(t, axis[:, 0], axis[:, 1]))
print('ось гуляет на', round(float(np.abs(axis[(axis[:, 0] > 0) & (axis[:, 0] < TO)][:, 1]).max()), 2), 'м')

def free(t0, t1, r0, r1):
    if ((solid[:, 0] < t1) & (solid[:, 1] > t0) & (solid[:, 2] < r1) & (solid[:, 3] > r0)).any(): return False
    dt = np.maximum(np.maximum(t0 - roads[:, 0], roads[:, 0] - t1), 0); dr = np.maximum(np.maximum(r0 - roads[:, 1], roads[:, 1] - r1), 0)
    return not (np.hypot(dt, dr) < roads[:, 2]).any()

houses = []
for side in (-1, 1):
    t = FROM; last = -1
    while t < TO:
        done = False
        for w in random.sample([30, 26, 22, 18], 4) + [14, 11]:
            for depth in (12.0, 9.0, 6.5):
                r0, r1 = sorted((side * FRONT, side * (FRONT + depth)))
                if free(t, t + w, r0, r1):
                    style = random.choice([s for s in (0, 0, 1, 2, 2) if s != last]); last = style
                    c = at(t + w / 2, side * (FRONT + depth / 2))
                    # фасад смотрит на улицу: -Z дома к середине
                    yaw = math.atan2(side * R[0], side * R[1])
                    houses.append([round(float(c[0]), 2), round(float(c[1]), 2), round(yaw, 5), w, depth, random.choice([5, 5, 6, 7, 8, 9] if w > 16 else [5, 6]), style, random.randrange(1000)])
                    t += w + random.choice([.4, .4, 2.5]); done = True; break
            if done: break
        if not done: t += 2.0
lamps = []
for i, t in enumerate(np.arange(FROM, TO, 26.0)):
    for side in (-1, 1):
        tt = t + (13 if side > 0 else 0); r = side * 4.35
        if len(roads) and (np.hypot(roads[:, 0] - tt, roads[:, 1] - r) < roads[:, 2] - 1).any(): continue
        p = at(tt, r + shift(tt)); lamps.append([round(float(p[0]), 2), round(float(p[1]), 2), round(math.atan2(side * R[0], side * R[1]), 5)])
json.dump({'yaw': YAW, 'houses': houses, 'lamps': lamps}, open('assets/data/film_street.json', 'w', encoding='utf-8'))
L = sum(h[3] for h in houses); print('домов', len(houses), 'фасадов м', L, 'из', 2 * (TO - FROM), 'фонарей', len(lamps), 'yaw', YAW)

old = json.load(open('assets/data/story_places.json', encoding='utf-8'))
def place(t):
    p = at(t, shift(t)) / S
    return {'x': round(float(p[0]), 1), 'y': .66, 'z': round(float(p[1]), 1), 'yaw': round(YAW - math.pi, 4)}
new = {k: v for k, v in old.items() if k not in ('start', 'drop', 'ambush', 'crash')}
# глава едет по улице на восток, к проспекту: плотная часть улицы (30-190 м) достаётся засаде, встрече, аварии и драке
new.update(start=place(500), ambush=place(260), drop=place(180), crash=place(125))
# портал библиотеки: справа от прежней точки library, лицом к дороге
lib = old['library']; ly = lib['yaw']; right = np.array([math.cos(ly), -math.sin(ly)]); back = np.array([math.sin(ly), math.cos(ly)])
pp = np.array([lib['x'], lib['z']]) + (right * 19 + back * 12) / S
new['portal'] = {'x': round(float(pp[0]), 1), 'y': 0.4, 'z': round(float(pp[1]), 1), 'yaw': round(ly + math.pi / 2, 4)}
def side(t, x): # x studs вправо от оси, если ехать на восток
    p = at(t, shift(t) - x * S) / S
    return {'x': round(float(p[0]), 1), 'y': .66, 'z': round(float(p[1]), 1), 'yaw': round(YAW - math.pi, 4)}
new['taxi'] = side(690, 8.4)   # та же улица, у бордюра, 190 м до профессора
new['spawn'] = side(693, 16.5) # новый игрок: на тротуаре рядом с такси
for i, (x, z) in enumerate(((2, 508), (-98, 522), (218, 414))): # дворы, где не видно с улицы
    new[f'yard_{i + 1}'] = {'x': round(x / S, 1), 'y': .5, 'z': round(z / S, 1), 'yaw': 0.0}
json.dump(new, open('assets/data/story_places.json', 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
print(new)

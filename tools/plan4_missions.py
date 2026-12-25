"""Миссия Умара заново: inbox/story/<id>/story.lua -> assets/data/missions/<id>.json, её места и недостающие голоса.
python tools/plan4_missions.py osh     одна миссия за раз, чужие файлы и места не трогает.
Гонку делает tools/plan7_race.py: отсюда её больше не пишем, старое кольцо 269 м.
Осторожно: правки, сделанные в самом json руками, пропадут, а места после правок дорог могут переехать. Мелочь правь прямо в json.
Ролики: tools/films.py. Слова, выборы, числа и награды берутся из story.lua без правок; здесь только места и постановка сценок."""
import collections, heapq, json, math, pathlib, re, shutil, struct, subprocess, sys
import numpy as np
sys.stdout.reconfigure(encoding='utf-8')
S = 1 / 3.571
ROOT = pathlib.Path('inbox/story')
ONLY = sys.argv[1] if len(sys.argv) > 1 else ''
if ONLY not in ('birthday', 'osh', 'fire'): sys.exit(__doc__)

# ---------- story.lua ----------
TOKEN = re.compile(r'\s+|--[^\n]*|(?P<s>"(?:\\.|[^"\\])*")|(?P<n>-?\d+(?:\.\d+)?)|(?P<w>[A-Za-z_]\w*)|(?P<p>[{}=,\[\];])')
def lua(text):
    toks = []; i = 0
    while i < len(text):
        m = TOKEN.match(text, i); assert m, text[i:i + 40]; i = m.end()
        if m.lastgroup: toks.append((m.lastgroup, m.group()))
    pos = 0
    def value():
        nonlocal pos
        k, v = toks[pos]; pos += 1
        if k == 's': return json.loads(v)
        if k == 'n': return float(v) if '.' in v else int(v)
        if k == 'w': return {'true': True, 'false': False, 'nil': None}[v]
        assert v == '{'; arr, obj = [], {}
        while toks[pos][1] != '}':
            if toks[pos][0] == 'w' and toks[pos + 1][1] == '=':
                key = toks[pos][1]; pos += 2; obj[key] = value()
            else: arr.append(value())
            if toks[pos][1] in ',;': pos += 1
        pos += 1
        return obj if obj else arr
    assert toks[0] == ('w', 'return'); pos = 1
    return value()

# ---------- дороги ----------
g = json.load(open('assets/data/road_graph.json')); N = [None] + [np.array(n[:2]) for n in g['nodes']]
LINKS = [None] + g['links']
def ok(l): return int(l[6]) != 0 and not int(l[8]) & (8 + 16)
def spot(x, z, room=60):
    """место на оси дороги рядом с точкой (м); точка остаётся справа по ходу. half: полуширина дороги, studs"""
    p = np.array([x, z]) / S; best = None
    for l in LINKS[1:]:
        if not ok(l): continue
        a, b = N[int(l[0])], N[int(l[1])]; L = np.linalg.norm(b - a)
        if L < room: continue
        u = (b - a) / L; t = min(max((p - a) @ u, room / 2), L - room / 2); q = a + u * t; d = np.linalg.norm(p - q)
        if best is None or d < best[0]:
            right = np.array([-u[1], u[0]])
            if (p - q) @ right < 0 and l[3] > 0: u = -u # едем так, чтобы место было справа
            best = (d, q, u, ((l[2] + l[3]) * l[4] + l[5]) / 2)
    d, q, u, half = best
    return {'x': round(float(q[0]), 1), 'y': .66, 'z': round(float(q[1]), 1), 'yaw': round(math.atan2(-u[0], -u[1]), 4), 'half': round(half, 1)}

OUT = collections.defaultdict(list)  # узел -> [(связь, куда, длина)]
for i, l in enumerate(LINKS):
    if l is None or int(l[8]) & 16: continue
    a, b = int(l[0]), int(l[1]); L = float(np.linalg.norm(N[b] - N[a]))
    if l[2]: OUT[a].append((i, b, L))
    if l[3]: OUT[b].append((i, a, L))
def ang(a, b, c):
    u, v = N[b] - N[a], N[c] - N[b]
    return abs((math.atan2(v[1], v[0]) - math.atan2(u[1], u[0]) + math.pi) % (2 * math.pi) - math.pi)

def loop(cx, cz, reach, lo, hi):
    """кольцо по улицам: связь туда, кратчайший путь обратно без разворотов"""
    c = np.array([cx, cz]) / S; found = {}
    good = lambda i: ok(LINKS[i])
    for i in range(1, len(LINKS)):
        if not good(i) or np.linalg.norm(N[int(LINKS[i][0])] - c) > reach / S: continue
        for a, b in ((int(LINKS[i][0]), int(LINKS[i][1])), (int(LINKS[i][1]), int(LINKS[i][0]))):
            if not any(k == i and v == b for k, v, _ in OUT[a]): continue
            q = [(float(np.linalg.norm(N[b] - N[a])), b, a, i, (a, b))]; seen = {}
            while q:
                d, v, u, k, path = heapq.heappop(q)
                if d > hi or (v, k) in seen: continue
                seen[(v, k)] = 1
                if v == a:
                    if d >= lo and ang(u, a, b) < 2.2: found[frozenset(path)] = (d, path[:-1])
                    break
                for k2, w, L in OUT[v]:
                    if k2 != k and good(k2) and ang(u, v, w) < 2.2 and (w == a or w not in path): heapq.heappush(q, (d + L, w, v, k2, path + (w,)))
    return sorted(found.values(), key=lambda r: r[0])

NODES = [i for i in range(1, len(N)) if OUT[i]]; XY = np.array([N[i] for i in NODES])
def node(p): return NODES[int(np.argmin(((XY - np.array([p['x'], p['z']])) ** 2).sum(1)))]
def ways(place):
    """от места до всех узлов: длина по улицам, studs, и поворотов"""
    q = [(0.0, 0.0, node(place), 0, 0)]; seen = {}
    while q:
        d, L0, v, u, turns = heapq.heappop(q)
        if v in seen: continue
        seen[v] = (L0, turns)
        for k2, w, L in OUT[v]:
            if w not in seen: heapq.heappush(q, (d + L * (1 if ok(LINKS[k2]) else 1.5), L0 + L, w, v, turns + ((ang(u, v, w) if u else 0) > .6)))
    return seen
def route(place, goal): return ways(place).get(node(goal), (math.inf, 0))

GRID = [spot(x, z) for x in range(-200, 900, 40) for z in range(380, 1100, 40)]
def after(key, frm, x, z, lo, hi, turns=0):
    """место ближе всего к (x, z), куда от frm ехать lo..hi studs"""
    seen = ways(PLACES[frm]); best = None
    for p in GRID:
        if min(math.hypot(p['x'] - q['x'], p['z'] - q['z']) for q in PLACES.values()) < 260: continue
        far = math.hypot(p['x'] * S - x, p['z'] * S - z); L, n = seen.get(node(p), (math.inf, 0))
        if lo <= L <= hi and n >= turns and (best is None or far < best[0]): best = (far, L, n, p)
    if best is None: return False
    PLACES[key] = best[3]; print(key, 'от', frm, round(best[1] * S), 'м, поворотов', best[2], 'в', round(best[3]['x'] * S), round(best[3]['z'] * S)); return True

# ---------- этапы ----------
CHAIN = ['chapter_one', 'birthday', 'osh', 'race', 'fire']
def scene(i, place, cast, lines, nxt, **more): return dict(id=i, type='scene', place=place, actors=cast, lines=lines, next=nxt, **more)
def load(name):
    d = lua((ROOT / name / 'story.lua').read_text(encoding='utf-8'))
    for w, c in d['cast'].items():
        if w == 'player': c['look'] = 'Hero'
    d['cast']['hero'] = {'name': 'Вы', 'look': 'Hero'}
    if name == 'fire': d['cast'].update(neighbor_1={'name': 'Сосед', 'look': 'Farmer Joseph'}, neighbor_2={'name': 'Соседка', 'look': 'Amina Yusuf'})
    d['after'] = CHAIN[CHAIN.index(name) - 1] # одна открывает следующую
    return d, {s['id']: s for s in d['stages']}
def start(d, who, mark, car='taxi'):
    d['mark'] = mark
    return dict(id='meet', type='go_to', who=who, place=d['id'] + '_start', car=car, next='start')

PLACES = {}
def put(key, x, z, room=60): PLACES[key] = spot(x, z, room); return key
WALK = 9 # studs от края дороги: тротуар
# места, подобранные по дорогам после открытия улиц: игрок подъезжает своей стороной, лоток на его тротуаре, на месте ничего не стоит
FIXED = {
    'birthday_flowers': {'x': 720.4, 'y': .66, 'z': 1801.8, 'yaw': -1.2064, 'half': 12.5},
    'birthday_cakes': {'x': 4.1, 'y': .66, 'z': 2366.9, 'yaw': -2.778, 'half': 12.5},
    'birthday_radio': {'x': 1501.5, 'y': .66, 'z': 3978.5, 'yaw': -1.2093, 'half': 12.5},
    'osh_wedding': {'x': -610.4, 'y': .66, 'z': 2729.3, 'yaw': .3792, 'half': 12.5}, # 334 м и 4 поворота от osh_start
}
ARRIVE = 25 # км/ч: медленнее этого у цели сценка начинается сама, вставать не надо (как в главе 1)
# плов, studs/с². У такси на полном руле около 59, пробел 30, педаль S 24: поворот до 35 км/ч и педаль не льют ничего
SPILL = {'sideways': 32, 'braking': 26}
LEVEL = {'birthday': 1, 'osh': 2, 'fire': 4} # рейтинг такси, с которого миссия открыта
def side(key, extra=0): return PLACES[key]['half'] + WALK + extra

out = []
# --- birthday ---
d, st = load('birthday'); pl = {}
put('birthday_start', 150, 700); after('birthday_flowers', 'birthday_start', 312, 700, 700, 2300); after('birthday_cakes', 'birthday_flowers', 312, 532, 700, 2300); after('birthday_gifts', 'birthday_cakes', 374, 900, 900, 2600); after('birthday_radio', 'birthday_gifts', 560, 700, 900, 2600)
PLACES.update({k: v for k, v in FIXED.items() if k.startswith('birthday_')})
names = ['birthday_start', 'birthday_flowers', 'birthday_cakes', 'birthday_gifts', 'birthday_radio']
way = sum(route(PLACES[a], PLACES[b])[0] for a, b in zip(names, names[1:]))
c = d['clock']; d['clock']['seconds'] = max(c['min'], round(way * c['per_stud'] + c['add']))
w = side('birthday_start')
stages = [start(d, 'otabek', '2'), scene('start', 'birthday_start', {'hero': [w - 1, 1], 'otabek': [w, -8]}, st['meet']['lines'], 'flowers', enter={'otabek': [w + 2, -34]}, board=['otabek', 'hero'], reset=True)]
order = [('flowers', 'cakes'), ('cakes', 'gifts'), ('gifts', 'radio')]
for a, b in order:
    s = dict(st[a], place='birthday_' + a, passenger='otabek', stop_within=43, hear=True, clock=True, next='choose_' + a); stages.append(s)
    stages.append(dict(st['choose_' + a], next=b))
stages.append(dict(st['radio'], place='birthday_radio', passenger='otabek', stop_within=43, arrive_kmh=ARRIVE, clock=True, clock_end=True, next='end'))
w = side('birthday_radio')
e = st['end']; stages.append(scene('end', 'birthday_radio', {'nilufar': [w + 4, -10], 'otabek': [w - 2, -4], 'hero': [w - 4, 2]}, e['lines'], 'done', lines_if=e['lines_if'], lines_end=e['lines_end'], props=[['bouquet', 'otabek']]))
d['stages'] = stages
d['props'] = [['stall', 'birthday_flowers', 'ЦВЕТЫ', 'flowers'], ['stall', 'birthday_cakes', 'ТОРТЫ', 'cakes'], ['stall', 'birthday_gifts', 'ПОДАРКИ', 'gifts'], ['radio', 'birthday_radio', 'РАДИО НАВОИ']]
out.append(d); print('birthday: путь', round(way * S), 'м, часы', d['clock']['seconds'])

# --- osh ---
d, st = load('osh'); 
for p in sorted(GRID, key=lambda p: math.hypot(p['x'] * S - 330, p['z'] * S - 700)): # начало там, откуда есть путь с четырьмя поворотами
    if min(math.hypot(p['x'] - q['x'], p['z'] - q['z']) for q in PLACES.values()) < 260: continue
    PLACES['osh_start'] = p
    if after('osh_wedding', 'osh_start', p['x'] * S, p['z'] * S, 850, 1500, 4): break
PLACES['osh_wedding'] = FIXED['osh_wedding']
w = side('osh_start'); v = side('osh_wedding')
s = dict(st['drive'], place='osh_wedding', stop_within=43, arrive_kmh=ARRIVE, next='arrive'); s['cargo']['spill_when'] = SPILL
a = st['arrive']; q = st['puppy']; q['next'] = 'done'
d['stages'] = [start(d, 'tolqin', '3'),
    scene('start', 'osh_start', {'tolqin': [w, -4], 'hero': [w - 1, 5]}, st['meet']['lines'], 'drive', enter={'hero': [w, 30]}, props=[['kazan', w + 7, -5]], board=['hero'], reset=True), s,
    scene('arrive', 'osh_wedding', {'host': [v + 2, -6], 'hero': [v, 3]}, [], 'puppy', lines_if=a['lines_if'], lines_end=a['lines_end'], props=[['kazan', v + 8, -8], ['puppy', v + 3, -1]]), q]
d['props'] = [['stall', 'osh_start', 'ОШ МАРКАЗИ', 'food'], ['wedding', 'osh_wedding', 'ТЎЙ']]
out.append(d)

# --- race ---
d, st = load('race'); rings = loop(420, 560, 900, 700, 1100)
print('колец', len(rings), [round(r[0]) for r in rings[:8]])
def straight(r): # самый длинный прямой кусок: там старт
    p = r[1]; n = len(p); best = (0, 0)
    for i in range(n):
        L, k = 0.0, 0
        while k < n:
            a, b, c2 = p[(i + k) % n], p[(i + k + 1) % n], p[(i + k + 2) % n]; L += float(np.linalg.norm(N[b] - N[a])); k += 1
            if ang(a, b, c2) > .35: break
        best = max(best, (L, i))
    return best
turns = lambda r: sum(ang(r[1][i - 1], r[1][i], r[1][(i + 1) % len(r[1])]) > .5 for i in range(len(r[1])))
rings = [r for r in rings if turns(r) >= 3]
ring = max(rings, key=lambda r: straight(r)[0] - (300 if r[0] > 1000 else 0)); L, i = straight(ring)
path = [N[n] for n in ring[1][i:] + ring[1][:i]]; u = (path[1] - path[0]) / np.linalg.norm(path[1] - path[0])
def width(a, b):
    for l in LINKS[1:]:
        if {int(l[0]), int(l[1])} == {a, b}: return ((l[2] + l[3]) * l[4] + l[5]) / 2, l[3] > 0
ids = ring[1][i:] + ring[1][:i]; half, two = width(ids[0], ids[1])
q = path[0] + u * min(L * .5, 150)
PLACES['race_start'] = {'x': round(float(q[0]), 1), 'y': .66, 'z': round(float(q[1]), 1), 'yaw': round(math.atan2(-u[0], -u[1]), 4), 'half': round(half, 1)}
print('race: круг', round(ring[0]), 'studs, прямая', round(L), 'поворотов', turns(ring), 'центр', [round(float(v) * S) for v in np.mean(path, 0)], 'полуширина', half, 'двусторонняя', two)
w = side('race_start'); r = st['race']
r.update(place='race_start', loop=[[round(float(p[0]), 1), round(float(p[1]), 1)] for p in path], widths=[round(width(ids[k], ids[(k + 1) % len(ids)])[0], 1) for k in range(len(ids))], base=78, next='win', win='win', help='help', fail=['car_destroyed', 'knocked_out', 'race_lost'])
grid = {'taxi': [half * .5, 16], 'lola_car': [half * .5, 0], 'temur_car': [-half * .5, 0], 'jasmina_car': [-half * .5, 16]}
d['cars']['police'] = {'model': 'PoliceCar'} # приезжает к Лоле, только для вида
r['grid'] = grid
d['stages'] = [start(d, 'lola', '4'),
    scene('start', 'race_start', {'lola': [w, -2], 'hero': [w - 2, 6], 'temur': [w + 4, -12], 'jasmina': [w + 7, -8]}, st['meet']['lines'], 'race', cars=grid, enter={'hero': [w, 30]}, board=['lola', 'hero'], reset=True), r,
    scene('help', '', {'lola': [w - 4, -6], 'hero': [w - 6, 3]}, st['help']['lines'], 'done', here=True, reward=0, remember='lola_helped', cars={'lola_car': [half * .5, -14]}, smoke='lola_car'),
    scene('win', 'race_start', {'lola': [w - 2, -4], 'hero': [w - 4, 4], 'temur': [w + 3, -10], 'jasmina': [w + 5, -6]}, st['win']['lines'], 'done', bonus=150000, cars=grid, cheer=['temur', 'jasmina'])]
out.append(d)

# --- fire ---
d, st = load('fire'); put('fire_start', 440, 640)
info = json.load(open('assets/map/index.json')); cs = info['chunk']
def solids(x, z, reach):
    res = []
    for n in info['chunks']:
        cx, cz = map(int, n.split('_')) if n != 'big' else (0, 0)
        if n != 'big' and (abs((cx + .5) * cs - x) > cs / 2 + reach or abs((cz + .5) * cs - z) > cs / 2 + reach): continue
        ox, oz = (cx * cs, cz * cs) if n != 'big' else (0, 0)
        b = open(f'assets/map/{n}.nvm', 'rb').read(); _, cnt, _ = struct.unpack_from('<III', b); o = 12
        for _ in range(cnt):
            k = struct.unpack_from('<IIII', b, o)[3]; o += 16
            a = np.frombuffer(b, '<f4', k * 16, o).reshape(k, 16)[:, :12].reshape(k, 3, 4); o += k * 64
            ext = np.abs(a[:, :, :3]).sum(2) / 2; c = a[:, :, 3] + np.array([ox, 0, oz])
            m = (c[:, 1] + ext[:, 1] > .9) & (c[:, 1] - ext[:, 1] < 6) & (np.abs(c[:, 0] - x) - ext[:, 0] < reach) & (np.abs(c[:, 2] - z) - ext[:, 2] < reach)
            res.append(np.concatenate([a[m][:, [0, 2], :3].reshape(-1, 6), c[m][:, [0, 2]]], 1))
    return np.concatenate(res)
HOUSE_W, HOUSE_D = 13.0, 11.0 # м
found = None
for x, z in sorted(((x, z) for x in range(150, 1100, 45) for z in range(350, 1300, 45)), key=lambda p: math.hypot(p[0] - 520, p[1] - 700)):
    p = spot(x, z); near = math.hypot(p['x'] * S - x, p['z'] * S - z)
    if near > 60: continue
    L, _ = route(PLACES['fire_start'], p)
    if not 1100 < L < 4000: continue
    f = np.array([-math.sin(p['yaw']), -math.cos(p['yaw'])]); r_ = np.array([-f[1], f[0]]); mid = np.array([p['x'], p['z']]) * S
    r0 = p['half'] * S + 9.0; c = mid + r_ * (r0 + HOUSE_D / 2)
    s = solids(*c, 14); rel = s[:, 6:] - c
    ef = np.abs(np.einsum('nij,i->nj', s[:, :6].reshape(-1, 2, 3), f)).sum(1) / 2; er = np.abs(np.einsum('nij,i->nj', s[:, :6].reshape(-1, 2, 3), r_)).sum(1) / 2
    if ((np.abs(rel @ f) - ef < HOUSE_W / 2 + .5) & (rel @ r_ - er < HOUSE_D / 2 + .5) & (rel @ r_ + er > -HOUSE_D / 2 - 3)).any(): continue
    # других дорог на участке нет
    clear = True
    for l in LINKS[1:]:
        a, b = N[int(l[0])] * S, N[int(l[1])] * S
        if min(np.linalg.norm(a - c), np.linalg.norm(b - c)) > 80: continue
        t = np.clip((c - a) @ (b - a) / max(1e-6, (b - a) @ (b - a)), 0, 1); h = ((l[2] + l[3]) * l[4] + l[5]) * S / 2
        if np.linalg.norm(a + (b - a) * t - c) < h + 9.5 and np.linalg.norm(a + (b - a) * t - mid) > 1: clear = False; break
    if clear: found = (p, c, L); break
assert found, 'нет места для дома'
p, c, L = found; PLACES['fire_house'] = p
# старт там, откуда большой машине ехать почти прямо
best = None
for q in sorted(GRID, key=lambda q: abs(math.hypot(q['x'] - p['x'], q['z'] - p['z']) - 1300)):
    if min(math.hypot(q['x'] - o['x'], q['z'] - o['z']) for k, o in PLACES.items() if k != 'fire_start') < 260: continue
    L, n = route(q, p)
    if 1000 <= L <= 2300 and (best is None or n < best[1]): best = (q, n, L)
    if best and best[1] <= 1: break
PLACES['fire_start'], n, L = best; print('fire: старт', round(best[0]['x'] * S), round(best[0]['z'] * S), 'поворотов', n)
PLACES['fire_home'] = {'x': round(float(c[0]) / S, 1), 'y': .5, 'z': round(float(c[1]) / S, 1), 'yaw': round(p['yaw'] + math.pi / 2, 4)} # фасад (-Z дома) к дороге
print('fire: дом', [round(float(v)) for v in c], 'путь', round(L), 'studs')
w = side('fire_start'); v = side('fire_house')
gx = v - 1 # сад: тротуар в стороне от дома
dr = dict(st['drive'], place='fire_house', car='taxi', stop_within=60, arrive_kmh=ARRIVE, next='fight_fire', bot_speed=85); ff = dict(st['fight_fire'], place='fire_house', home='fire_home', passenger='komil', garden=[gx, 30], next='end')
d['stages'] = [start(d, 'komil', '5', 'fire_engine'),
    scene('start', 'fire_start', {'komil': [w, -4], 'hero': [w - 1, 5]}, st['meet']['lines'], 'drive', enter={'hero': [w, 28]}, board=['komil', 'hero'], reset=True), dict(dr, passenger='komil'), ff,
    scene('end', 'fire_house', {'zulfiya': [gx, 27], 'komil': [gx - 5, 22], 'rustam': [gx + 5, 36], 'hero': [gx - 3, 33]}, st['end']['lines'], 'done', props=[['cat', gx + 2, 25]])]
d['cars'] = {'taxi': d['cars']['fire_engine']} # машина игрока в коде всегда taxi
d['props'] = [['home', 'fire_home', '']]
out.append(d)

# подсказка в начале этапа: что делать и как. {gas} и другие метки игра заменит на клавиши или кнопки телефона
RADIO = ('Едь по стрелке и остановись у прилавка. Слушай радио: что она любит?', "Strelka bo'ylab yurib, do'kon yonida to'xtang. Radioni tinglang: u nimani yaxshi ko'radi?")
HOW = {
    ('birthday', 'flowers'): RADIO, ('birthday', 'cakes'): RADIO, ('birthday', 'gifts'): RADIO,
    ('birthday', 'radio'): ('Едь по стрелке и остановись. Справа сверху время до конца смены', "Strelka bo'ylab yurib to'xtang. O'ngda tepada smena oxirigacha vaqt"),
    ('osh', 'drive'): ('Полоска «ПЛОВ»: сколько осталось. Тормози заранее ({brake}), в повороте не быстрее 35 км/ч, но не ползи: догонят собаки', "«OSH» chizig'i: qancha qoldi. Oldindan tormoz bering ({brake}), burilishda 35 km/soatdan oshmang, lekin sudralmang: itlar yetib oladi"),
    ('race', 'race'): ('Проезжай ворота по порядку, 3 круга. {gas} газ, перед поворотом {brake}', "Darvozalardan ketma-ket o'ting, 3 aylana. {gas} gaz, burilishdan oldin {brake}"),
    ('fire', 'drive'): ('Ты за рулём пожарной. Она тяжёлая: тормози раньше. Едь по стрелке', "Siz o't o'chirish mashinasidasiz. U og'ir: ertaroq tormoz bering. Strelka bo'ylab yuring"),
    ('fire', 'fight_fire'): ('Держи {water}: пушка сама бьёт по ближнему огню. Потом выйди ({exit}), потуши комнаты и выведи людей', "{water} bosib turing: suv yaqin olovga o'zi tegadi. Keyin tushing ({exit}), xonalarni o'chiring va odamlarni olib chiqing"),
}
# film: у этой сценки может быть готовый ролик assets/story/<миссия>_<film>.ogv (tools/films.py)
FILM = {('birthday', 'start'): 'start', ('birthday', 'end'): 'end', ('osh', 'start'): 'start', ('osh', 'arrive'): 'end',
    ('race', 'start'): 'start', ('race', 'win'): 'end', ('fire', 'start'): 'start', ('fire', 'end'): 'end'}
for m in out:
    if m['id'] in LEVEL: m['level'] = LEVEL[m['id']]
    for s in m['stages']:
        if (m['id'], s['id']) in HOW: s['how'], s['how_uz'] = HOW[m['id'], s['id']]
        if (m['id'], s['id']) in FILM: s['film'] = FILM[m['id'], s['id']]

old = json.load(open('assets/data/story_places.json', encoding='utf-8')); old.update({k: v for k, v in PLACES.items() if k.startswith(ONLY + '_')})
json.dump(old, open('assets/data/story_places.json', 'w', encoding='utf-8', newline='\n'), ensure_ascii=False, indent=1)
m = next(m for m in out if m['id'] == ONLY)
json.dump(m, open(f'assets/data/missions/{ONLY}.json', 'w', encoding='utf-8', newline='\n'), ensure_ascii=False, indent=1)
dst = pathlib.Path('assets/story/voice'); dst.mkdir(parents=True, exist_ok=True); n = 0
for f in (ROOT / 'voice').glob(ONLY + '_*.mp3'):
    if not (dst / f.name).exists(): shutil.copyfile(f, dst / f.name); n += 1 # готовый голос не затирает: его могли исправить
print('новых голосов', n, 'без голоса', [i for i in m['lines'] if not (dst / f'{ONLY}_{i}.mp3').exists()])

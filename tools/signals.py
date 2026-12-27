#!/usr/bin/env python3
"""План 11: где в Навои светофоры, переходы и знаки -> assets/data/signals.json и docs/plan11/SIGNALS.md. Игру не запускает.
  python tools/signals.py          источники: OpenStreetMap (нужен интернет, ответ хранится в docs/plan11/osm.json), столбы карты, узлы road_graph
  python tools/signals.py --off    без интернета
  python tools/signals.py --wave   только цикл и зелёная волна в готовом signals.json, остальное не трогает
Все места в метрах (x восток, z юг), углы yaw в радианах как rotation.y в Godot (у модели лицо смотрит в -Z).
cycle: {"cross"|"walk": [[с, цвет A, цвет B, можно ли пешеходам]]}: по нему живёт scripts/cars/signals.gd
junctions: {id, x, z, kind: "cross"|"walk", shift, from: [источники], ways: [{link, dir, stop, phase: "A"|"B", pole: [x, z, yaw], has}]}
  link, dir  связь road_graph (с 1) и направление, по которому едут К перекрёстку (dir 1: a->b)
  stop       м от узла до стоп-линии по связи: здесь должен встать ПЕРЕДНИЙ БАМПЕР
  has        1: рядом уже стоит светофор карты, свой столб не ставить
zebras: [[x, z, yaw, длина поперёк дороги, junction или 0]]; signs: [[вид, x, z, yaw]] вид: walk (5.16), yield (2.4), main (2.1)"""
import collections, json, math, pathlib, random, sys, urllib.parse, urllib.request
for s in (sys.stdout, sys.stderr): s.reconfigure(encoding='utf-8', errors='replace')
ROOT = pathlib.Path(__file__).resolve().parents[1]; A = ROOT / 'assets/data'; DOC = ROOT / 'docs/plan11'; S = 0.28
LAT0, LON0 = 40.10332, 65.37386; KX, KZ = 111320 * math.cos(math.radians(LAT0)), 110540   # те же, что в tools/port/city_new.py
BOX = (40.070, 65.335, 40.140, 65.415); DEEP = 4.0; GAP = 1.0   # м: ширина зебры и просветы

def osm():
    f = DOC / 'osm.json'
    if f.exists(): return json.load(open(f, encoding='utf-8'))
    if '--off' in sys.argv: return []
    b = ','.join(map(str, BOX))
    q = f'[out:json][timeout:60];(node[highway=traffic_signals]({b});node[highway=crossing]({b});node[traffic_sign]({b});node[highway=stop]({b});node[highway=give_way]({b}););out;'
    try:
        r = urllib.request.Request('https://overpass-api.de/api/interpreter', urllib.parse.urlencode({'data': q}).encode(), {'User-Agent': 'navoi-game-signals/1.0'})
        d = json.load(urllib.request.urlopen(r, timeout=90))['elements']
    except Exception as e:
        print('OpenStreetMap не ответил, беру данные карты игры:', e); return []
    out = [{'x': (n['lon'] - LON0) * KX, 'z': -(n['lat'] - LAT0) * KZ, 't': n.get('tags', {})} for n in d]
    if out: json.dump(out, open(f, 'w', encoding='utf-8'), ensure_ascii=False)
    return out

class Roads:
    def __init__(s):
        g = json.load(open(A / 'road_graph.json', encoding='utf-8')); s.N = [None] + [(n[0] * S, n[1] * S, n[2], n[3]) for n in g['nodes']]
        s.L = [None] + [dict(a=l[0], b=l[1], fwd=l[2], back=l[3], w=l[4] * S, med=l[5] * S, speed=l[6]) for l in g['links']]; s.at = collections.defaultdict(list); s.grid = collections.defaultdict(set)
        for i, l in enumerate(s.L):
            if not l: continue
            s.at[l['a']].append(i); s.at[l['b']].append(i); a, b = s.N[l['a']], s.N[l['b']]; l['len'] = math.dist(a[:2], b[:2]); n = int(l['len'] // 20) + 1
            for k in range(n + 1): s.grid[int((a[0] + (b[0] - a[0]) * k / n) // 40), int((a[1] + (b[1] - a[1]) * k / n) // 40)].add(i)
    def width(s, l): return (l['fwd'] + l['back']) * l['w'] + l['med']
    def big(s, i): return s.L[i]['speed'] >= 1 or s.L[i]['w'] >= 2.9
    def near(s, x, z, r, only=None):
        """(расстояние, связь, доля) ближайшей связи"""
        best = (r, 0, 0); c = int(r // 40) + 1
        for cx in range(-c, c + 1):
            for cz in range(-c, c + 1):
                for i in s.grid.get((int(x // 40) + cx, int(z // 40) + cz), ()):
                    l = s.L[i]
                    if only and not only(i) or l['len'] < .5: continue
                    a, b = s.N[l['a']], s.N[l['b']]; t = min(1, max(0, ((x - a[0]) * (b[0] - a[0]) + (z - a[1]) * (b[1] - a[1])) / l['len'] ** 2))
                    d = math.hypot(x - a[0] - (b[0] - a[0]) * t, z - a[1] - (b[1] - a[1]) * t)
                    if d < best[0]: best = (d, i, t)
        return best
    def cross(s, x, z, r):
        """узел перекрёстка (3 и больше дорог, хотя бы две широкие) не дальше r"""
        best = (r, 0)
        for i in range(1, len(s.N)):
            n = s.N[i]
            if abs(n[0] - x) > r or abs(n[1] - z) > r or len(s.at[i]) < 3 or sum(s.big(k) for k in s.at[i]) < 2: continue
            d = math.hypot(n[0] - x, n[1] - z)
            if d < best[0]: best = (d, i)
        return best[1]
    def side(s, l, d):
        """м от оси связи до правого края по ходу d"""
        if l['fwd'] and l['back']: return l['med'] / 2 + (l['fwd'] if d > 0 else l['back']) * l['w']
        return s.width(l) / 2

def yaw(ux, uz): return math.atan2(-ux, -uz)   # -Z модели смотрит вдоль (ux, uz)

CYCLE = dict(cross=[[22, 'green', 'red', False], [3, 'yellow', 'red', False], [1, 'red', 'red', False], [18, 'red', 'green', False], [3, 'red', 'yellow', False],
                    [1, 'red', 'red', False], [10, 'red', 'red', True], [2, 'red', 'red', False]],
             walk=[[38, 'green', 'green', False], [3, 'yellow', 'yellow', False], [1, 'red', 'red', False], [14, 'red', 'red', True], [4, 'red', 'red', False]])
SPEED = [5.6, 11.1, 16.7]   # м/с по speed связи: 20, 40, 60 км/ч, как SPEEDS в traffic_core.gd

def wave(J, R):
    """сдвиг каждого перекрёстка, чтобы тронувшиеся на зелёный успевали на следующий зелёный. Перебор по одному, пока становится лучше"""
    P = sum(c[0] for c in CYCLE['cross']); assert P == sum(c[0] for c in CYCLE['walk']); n = P * 2; green = {}
    for kind, rows in CYCLE.items():
        for k, ph in ((1, 'A'), (2, 'B')): green[kind, ph] = [r[k] == 'green' for r in rows for _ in range(r[0] * 2)]
    ends = lambda k, d: (R.L[k]['a'], R.L[k]['b']) if d > 0 else (R.L[k]['b'], R.L[k]['a'])
    lanes = lambda k, d: R.L[k]['fwd'] if d > 0 else R.L[k]['back']
    def unit(k, d): a, b = ends(k, d); l = R.L[k]['len'] or 1; return (R.N[b][0] - R.N[a][0]) / l, (R.N[b][1] - R.N[a][1]) / l
    dot = lambda p, q: p[0] * q[0] + p[1] * q[1]
    by = {j['id']: j for j in J}; at = {m: j['id'] for j in J for m in j['nodes']}; pairs = []
    for j in J:
        for w in j['ways']:   # назад по улице до прошлого светофора, не дальше 400 м
            cur = (w['link'], w['dir']); u = unit(*cur); seen = {cur}; far = R.L[cur[0]]['len']; t = far / SPEED[R.L[cur[0]]['speed']]
            while far < 400:
                a = ends(*cur)[0]
                if a in at and at[a] != j['id']:
                    best = max(by[at[a]]['ways'], key=lambda q: dot(u, unit(q['link'], q['dir'])))
                    if dot(u, unit(best['link'], best['dir'])) > .8: pairs.append((at[a], best['phase'], j['id'], w['phase'], t, lanes(w['link'], w['dir'])))
                    break
                more = [(dot(unit(k, d), unit(*cur)), k, d) for k in R.at[a] for d in (1, -1) if k != cur[0] and ends(k, d)[1] == a and lanes(k, d) and (k, d) not in seen]
                if not more or max(more)[0] <= .7: break
                cur = max(more)[1:]; seen.add(cur); far += R.L[cur[0]]['len']; t += R.L[cur[0]]['len'] / SPEED[R.L[cur[0]]['speed']]
    memo = {}
    def hit(p, gap):   # какая доля уехавших на зелёный попадает на следующий зелёный
        k = (*p[:5], gap % n)
        if k not in memo:
            a, b = green[by[p[0]]['kind'], p[1]], green[by[p[2]]['kind'], p[3]]
            memo[k] = sum(b[(i + int((p[4] / f + 2) * 2) + gap) % n] for f in (.75, .95, 1.1) for i in range(n) if a[i]) / (3 * sum(a))
        return memo[k]
    near = collections.defaultdict(list)
    for p in pairs: near[p[0]].append(p); near[p[2]].append(p)
    def cost(j, v, s):
        got = [(hit(p, s[p[2]] - v) if p[0] == j else hit(p, v - s[p[0]]), p[5]) for p in near[j]]
        return sum((h - .6 * (h < .15)) * w for h, w in got)
    rnd = random.Random(3); best = (-9, None); total = sum(p[5] for p in pairs) or 1
    for turn in range(14):
        s = {j['id']: 0 if turn == 0 else rnd.randrange(n) for j in J}
        for _ in range(12):
            moved = False; order = list(s); rnd.shuffle(order)
            for j in order:
                if not near[j]: continue
                v = max(range(0, n, 2), key=lambda v: cost(j, v, s))
                if cost(j, v, s) > cost(j, s[j], s) + 1e-9: s[j] = v; moved = True
            if not moved: break
        h = [hit(p, s[p[2]] - s[p[0]]) for p in pairs]; mark = sum(x * p[5] for x, p in zip(h, pairs)) / total - .3 * sum(x < .1 for x in h) / max(1, len(h))
        if mark > best[0]: best = (mark, s, h)
    for j in J: j['shift'] = best[1][j['id']] / 2
    return f"Зелёная волна: участков {len(pairs)}, на зелёный попадают {100 * sum(best[2]) / max(1, len(pairs)):.0f} %, почти всегда красный на {sum(x < .1 for x in best[2])}. Цикл {P} с."

def main():
    R = Roads()
    if '--wave' in sys.argv:
        f = A / 'signals.json'; d = json.load(open(f, encoding='utf-8')); print(wave(d['junctions'], R)); d = dict(cycle=CYCLE, junctions=d['junctions'], zebras=d['zebras'], signs=d['signs'])
        f.write_text(json.dumps(d, ensure_ascii=False, separators=(',', ':')), encoding='utf-8'); return
    O = osm(); seeds = collections.defaultdict(set); walks = []
    poles = [(r[2] * S, r[3] * S) for r in json.load(open(A / 'prop_index.json', encoding='utf-8')) if r[1] == 'traffic_light']
    def put(x, z, src):
        n = R.cross(x, z, 32)
        if n: seeds[n].add(src); return
        d, i, t = R.near(x, z, 16, lambda k: R.L[k]['speed'] >= 1)
        if i: walks.append((i, t, src))
    for i in range(1, len(R.N)):
        if R.N[i][3]: put(R.N[i][0], R.N[i][1], 'граф')
    for p in poles: put(*p, 'столб карты')
    for o in O:
        if o['t'].get('highway') == 'traffic_signals' or o['t'].get('crossing') == 'traffic_signals': put(o['x'], o['z'], 'OSM')
    # один большой перекрёсток: узлы, между которыми короткие перемычки
    group = {n: {n} for n in seeds}
    def join(a, b):
        if group[a] is group[b]: return
        g = group[a] | group[b]
        for n in g: group[n] = g
    for n in list(seeds):
        todo = [(n, 0.0)]; seen = {n}
        while todo:
            c, d = todo.pop()
            for k in R.at[c]:
                l = R.L[k]; o = l['b'] if l['a'] == c else l['a']; e = d + l['len']
                if o in seen or e > 34 or not R.big(k): continue
                seen.add(o); todo.append((o, e))
                if len(R.at[o]) >= 3 and sum(R.big(q) for q in R.at[o]) >= 2:
                    if o not in group: group[o] = {o}
                    join(n, o)
    J = []; zebras = []; used = set()
    def way(link, d, stop, phase):
        l = R.L[link]; to = R.N[l['b'] if d > 0 else l['a']]; fr = R.N[l['a'] if d > 0 else l['b']]; ux, uz = (to[0] - fr[0]) / l['len'], (to[1] - fr[1]) / l['len']
        e = R.side(l, d) + 0.8; x, z = to[0] - ux * stop - uz * e, to[1] - uz * stop + ux * e
        has = any(math.hypot(p[0] - x, p[1] - z) < 12 for p in poles)
        return dict(link=link, dir=d, stop=round(stop, 2), phase=phase, pole=[round(x, 2), round(z, 2), round(yaw(-ux, -uz), 3)], has=int(has)), (ux, uz)
    for g in {id(v): v for v in group.values()}.values():
        ins = []
        for n in g:
            for k in R.at[n]:
                l = R.L[k]
                for d in (1, -1):
                    if (l['b'] if d > 0 else l['a']) != n or not (l['fwd'] if d > 0 else l['back']) or (l['a'] if d > 0 else l['b']) in g or l['len'] < 6: continue
                    ins.append((k, d, n))
        if len(ins) < 2: continue
        head = lambda k, d: math.atan2(*[(R.N[R.L[k]['b']][i] - R.N[R.L[k]['a']][i]) * d for i in (0, 1)])
        top = max(ins, key=lambda q: (R.L[q[0]]['speed'], R.width(R.L[q[0]]))); axis = head(*top[:2]); ways = []; jid = len(J) + 1
        for k, d, n in ins:
            a = head(k, d); half = 0.0
            for m in g:
                off = (R.N[m][0] - R.N[n][0]) * -math.sin(a) + (R.N[m][1] - R.N[n][1]) * -math.cos(a)   # насколько узел m ближе к подъезду
                for q in R.at[m]:
                    if q == k: continue
                    bend = abs(math.sin(head(q, 1) - a))
                    if bend > .5: half = max(half, R.width(R.L[q]) / 2 * bend + max(-1e9, off))
            stop = min(half + GAP + DEEP + GAP, max(3.0, R.L[k]['len'] - 3.0)); turn = abs((a - axis + math.pi / 2) % math.pi - math.pi / 2)
            w, u = way(k, d, stop, 'A' if turn < math.pi / 4 else 'B'); ways.append(w); to = R.N[n]
            if k not in used and R.L[k]['speed'] >= 1 and half + GAP + DEEP < R.L[k]['len']:
                used.add(k); c = half + GAP + DEEP / 2; zebras.append([round(to[0] - u[0] * c, 2), round(to[1] - u[1] * c, 2), round(yaw(*u), 3), round(R.width(R.L[k]), 1), jid])
        src = set().union(*(seeds.get(n, set()) for n in g)); xs = [R.N[n] for n in g]
        J.append(dict(id=jid, x=round(sum(p[0] for p in xs) / len(xs), 1), z=round(sum(p[1] for p in xs) / len(xs), 1), kind='cross', nodes=sorted(g), **{'from': sorted(src)}, ways=ways))
    # отдельные переходы со светофором посреди улицы
    spots = []
    for i, t, src in walks:
        l = R.L[i]; a, b = R.N[l['a']], R.N[l['b']]; x, z = a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t
        if any(math.hypot(x - j['x'], z - j['z']) < 45 for j in J): continue
        s = next((s for s in spots if math.hypot(s[0] - x, s[1] - z) < 40), None)
        if s: s[3].add(src); s[2].add(i)
        else: spots.append([x, z, {i}, {src}])
    for x, z, ids, src in spots:
        first = R.L[min(ids)]; a, b = R.N[first['a']], R.N[first['b']]; ux, uz = (b[0] - a[0]) / first['len'], (b[1] - a[1]) / first['len']; near = set(ids); ways = []; jid = len(J) + 1
        for r in range(-30, 31, 3):   # встречная половина проспекта отдельной связью
            d, i, t = R.near(x - uz * r, z + ux * r, 4, lambda k: R.L[k]['speed'] >= 1)
            if i and abs((R.N[R.L[i]['b']][0] - R.N[R.L[i]['a']][0]) * ux + (R.N[R.L[i]['b']][1] - R.N[R.L[i]['a']][1]) * uz) > .9 * R.L[i]['len']: near.add(i)
        for k in near:
            l = R.L[k]; p, q = R.N[l['a']], R.N[l['b']]; t = ((x - p[0]) * (q[0] - p[0]) + (z - p[1]) * (q[1] - p[1])) / l['len']
            if not 5 < t < l['len'] - 5: continue
            for d in (1, -1):
                if not (l['fwd'] if d > 0 else l['back']): continue
                left = (l['len'] - t if d > 0 else t) + DEEP / 2 + GAP
                if left < l['len'] - 2: ways.append(way(k, d, left, 'A')[0])
            vx, vz = (q[0] - p[0]) / l['len'], (q[1] - p[1]) / l['len']; zebras.append([round(p[0] + vx * t, 2), round(p[1] + vz * t, 2), round(yaw(vx, vz), 3), round(R.width(l), 1), jid])
        if ways: J.append(dict(id=jid, x=round(x, 1), z=round(z, 1), kind='walk', nodes=[], **{'from': sorted(src)}, ways=ways))
        else: zebras = [q for q in zebras if q[4] != jid]
    print(wave(J, R))
    # переходы без светофора: OSM и тропинки людей через широкие дороги
    F = json.load(open(A / 'foot_graph.json', encoding='utf-8')); more = [(o['x'], o['z']) for o in O if o['t'].get('highway') == 'crossing' and o['t'].get('crossing') != 'traffic_signals']
    more += [((F['nodes'][a - 1][0] + F['nodes'][b - 1][0]) / 2 * S, (F['nodes'][a - 1][2] + F['nodes'][b - 1][2]) / 2 * S) for a, b, f in F['links'] if f & 1 and not f & 6]
    signs = []; free = 0
    for x, z in more:
        d, i, t = R.near(x, z, 9, lambda k: R.L[k]['speed'] >= 1)
        if not i: continue
        l = R.L[i]; a, b = R.N[l['a']], R.N[l['b']]; ux, uz = (b[0] - a[0]) / l['len'], (b[1] - a[1]) / l['len']; m = t * l['len']; px, pz = a[0] + ux * m, a[1] + uz * m
        if min(m, l['len'] - m) < 7 or any(math.hypot(q[0] - px, q[1] - pz) < 28 for q in zebras) or any(math.hypot(px - j['x'], pz - j['z']) < 40 for j in J): continue
        zebras.append([round(px, 2), round(pz, 2), round(yaw(ux, uz), 3), round(R.width(l), 1), 0]); free += 1
        for d in (1, -1):
            if l['fwd'] if d > 0 else l['back']:
                e = R.side(l, d) + .7; vx, vz = ux * d, uz * d; signs.append(['walk', round(px - vx * 3 - vz * e, 2), round(pz - vz * 3 + vx * e, 2), round(yaw(-vx, -vz), 3)])
    # уступи дорогу и главная дорога: перекрёстки без светофора, где дороги разного размера
    lit = {n for j in J for n in j['nodes']}
    for n in range(1, len(R.N)):
        ks = [k for k in R.at[n] if R.L[k]['len'] > 14]
        if n in lit or len(ks) < 3 or not any(R.L[k]['speed'] == 2 for k in ks): continue
        for k in ks:
            l = R.L[k]; d = 1 if l['b'] == n else -1
            if not (l['fwd'] if d > 0 else l['back']) or not (R.big(k) and l['speed'] < 2): continue
            half = max([R.width(R.L[q]) / 2 for q in ks if R.L[q]['speed'] == 2]); w, _ = way(k, d, min(half + 2, l['len'] - 3), 'A'); signs.append(['yield', *w['pole']])
        for k in ks:
            l = R.L[k]; d = 1 if l['b'] == n else -1
            if l['speed'] == 2 and (l['fwd'] if d > 0 else l['back']) and l['len'] > 45 and any(R.big(q) and R.L[q]['speed'] < 2 for q in ks): signs.append(['main', *way(k, d, 40, 'A')[0]['pole']])
    out = []
    for s in signs:   # не чаще одного знака на 6 м и не на дороге
        if any(o[0] == s[0] and math.hypot(o[1] - s[1], o[2] - s[2]) < 25 or math.hypot(o[1] - s[1], o[2] - s[2]) < 6 for o in out): continue
        d, i, _ = R.near(s[1], s[2], 12)
        if i and d < R.width(R.L[i]) / 2 + .2: continue
        out.append(s)
    json.dump(dict(cycle=CYCLE, junctions=J, zebras=zebras, signs=out), open(A / 'signals.json', 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    c = collections.Counter(j['kind'] for j in J); src = collections.Counter(s for j in J for s in j['from']); sg = collections.Counter(s[0] for s in out)
    both = sum(len({w['phase'] for w in j['ways']}) == 1 for j in J if j['kind'] == 'cross')
    t = [f"Перекрёстков со светофором {c['cross']}, переходов со светофором {c['walk']}. Подъездов {sum(len(j['ways']) for j in J)}, новых столбов {sum(1 - w['has'] for j in J for w in j['ways'])}.",
         f"Откуда известно: {dict(src)}. Ответ OpenStreetMap: {len(O)} точек.", f"Зебр {len(zebras)}, из них без светофора {free}. Знаки: {dict(sg)}. Перекрёстков с одной фазой: {both}."]
    rows = ['# Светофоры, переходы и знаки', '', 'Данные карты: © OpenStreetMap contributors, ODbL.', '', *t, '', '| № | Вид | Место, м | Подъездов | Откуда |', '| --- | --- | --- | --- | --- |'] + [f"| {j['id']} | {j['kind']} | {j['x']:.0f}, {j['z']:.0f} | {len(j['ways'])} | {', '.join(j['from'])} |" for j in J]
    DOC.mkdir(parents=True, exist_ok=True); (DOC / 'SIGNALS.md').write_text('\n'.join(rows) + '\n', encoding='utf-8'); print('\n'.join(t))
if __name__ == '__main__': main()

#!/usr/bin/env python3
"""Новые районы (inbox/_info_areas_*/placement.json) -> assets/districts в том же формате, что assets/map.
  python tools/port/districts.py [--only mikro5,mikro8]
Каждый раз собирает assets/districts заново. Модели не меняются.
Пишет: *.nvm (куски 64 м), index.json, extra.json (огни и вывески), districts.json, hide.json, docs/plan8/HIDDEN.md.
Деревья прошлых моделей, названные в PLACEMENT.md, и старое место передвинутых (MOVED) вырезает из assets/map (повторный запуск ничего не портит;
после новой выгрузки карты export_map.py запусти этот скрипт ещё раз)."""
import collections, json, math, pathlib, re, struct, sys
import numpy as np
sys.path.insert(0, str(pathlib.Path(__file__).parent))
import city_new
from export_map import CLASS, CLASSES, CHUNK, BIG, BLOCK, CYL, BALL

ROOT, STUD = city_new.ROOT, city_new.STUD
OUT, MAP = ROOT / 'assets/districts', ROOT / 'assets/map'
# прошлая модель, которую новая посылка велела передвинуть (раздел «Исправления» PLACEMENT.md areas_11): ставим вместе с районом
MOVED = {'kombinat_idorasi': {'district': 'amir', 'lat': 40.10165, 'lon': 65.36355, 'yaw': 21}}
HIDE_CELL = 4.0     # м, клетка пятна, под которым прячется простая карта
KEEP_CELL = 2.0     # м, клетка пятна прошлых моделей: под ним ничего не прячется
# строка таблицы PLACEMENT.md: | `файл` | 768–771 | x | z | `дом` |  (номера с 0, включительно)
TREE_ROW = re.compile(r'^\|\s*`(\w+)`\s*\|\s*(\d+)\s*[–-]\s*(\d+)\s*\|.*\|\s*`(\w+)`\s*\|\s*$', re.M)


# areas_8 пишет деревья текстом в строке района: «shoh_daraxt_4, детали 1025–1026 и 1041–1042» (номера с 1, крона: ещё 2 детали следом)
TREE_TEXT = re.compile(r'(\w+_daraxt_\d+),? детал[ьи] ((?:\d+\s*[–-]\s*\d+(?:,\s*|\s+и\s+)?)+)')


def read_json(f): return json.load(open(f, encoding='utf-8'))
def write_json(f, d): json.dump(d, open(f, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
def game_xz(p): return (p['lon'] - city_new.LON0) * city_new.KX, -(p['lat'] - city_new.LAT0) * city_new.KZ


def districts():
    """все районы из всех посылок, в порядке посылок"""
    out = []
    for f in sorted((ROOT / 'inbox').glob('_info_areas_*/placement.json')):
        d = read_json(f)
        for p in d if isinstance(d, list) else d['places']:
            order = p.get('load_order')
            files = [n for k in sorted(order) for n in order[k]] if order else list(p['files'])
            files.sort(key=lambda n: (0 if '_yer' in n else 2 if '_daraxt' in n else 1))      # земля, дома, деревья
            x, z = game_xz(p)
            out.append({'id': files[0].split('_')[0], 'name': p['place'], 'files': files, 'x': x, 'z': z, 'y': p.get('y_m', 0), 'yaw': p['rotation_y_deg']})
    return out


def removed_trees(ids):
    """{файл: номера деталей}, {файл: {дом}}: деревья, попавшие в дома выбранных районов"""
    parts, why = collections.defaultdict(set), collections.defaultdict(set)
    for f in sorted((ROOT / 'inbox').glob('_info_areas_*/PLACEMENT.md')):
        text = f.read_text(encoding='utf-8')
        for name, a, b, house in TREE_ROW.findall(text):
            if house.split('_')[0] in ids:
                parts[name] |= set(range(int(a), int(b) + 1)); why[name].add(house)
        for row in text.splitlines():
            house = re.search(r'\|\s*(\w+?)_\* \(', row)
            if not house or house[1] not in ids: continue
            for name, nums in TREE_TEXT.findall(row):
                for a, b in re.findall(r'(\d+)\s*[–-]\s*(\d+)', nums):
                    parts[name] |= set(range(int(a) - 1, int(b) + 2)); why[name].add(house[1] + '_*')
    return parts, why


def split_long(d):
    """бруски длиннее BIG режем на равные куски (вид тот же): иначе они в общем куске и загружены всегда"""
    keys = [k for k in d if k != 'park']
    for axis in range(3):
        long = (d['size'][:, axis] > BIG) & ((d['shape'] == BLOCK) | ((d['shape'] == CYL) & (axis == 0)))
        rows = np.flatnonzero(long)
        if not len(rows): continue
        n = np.ceil(d['size'][rows, axis] / BIG).astype(int)
        idx = np.repeat(rows, n); k = np.concatenate([np.arange(m) for m in n]); m = np.repeat(n, n)
        new = {key: d[key][idx] for key in keys}
        step = new['size'][:, axis] / m
        new['pos'] = new['pos'] + new['R'][:, :, axis] * ((k + .5) * step - new['size'][:, axis] / 2)[:, None]
        new['size'][:, axis] = step
        d = {key: np.concatenate([d[key][~long], new[key]]) for key in keys}
    return d


def rects(a):
    """клетки True -> прямоугольники (x0, z0, x1, z1) в клетках"""
    out, open_ = [], {}
    for z in range(a.shape[0] + 1):
        runs = set()
        if z < a.shape[0]:
            edge = np.flatnonzero(np.diff(np.concatenate([[0], a[z].astype(np.int8), [0]])))
            runs = set(zip(edge[::2].tolist(), edge[1::2].tolist()))
        for r in [r for r in open_ if r not in runs]:
            out.append((r[0], open_.pop(r), r[1], z))
        for r in runs: open_.setdefault(r, z)
    return out


def footprint(d):
    """пятно земли и домов района прямоугольниками в метрах"""
    low, _ = city_new.tops(d['R'], d['pos'], d['size'])
    m = (low < 1.5) & (d['size'][:, 0] * d['size'][:, 2] > 4)
    x0, z0 = np.floor(d['pos'][:, [0, 2]].min(0) - 40); x1, z1 = np.ceil(d['pos'][:, [0, 2]].max(0) + 40)
    spot = city_new.Spot((x0, z0, x1, z1)); spot.add(d['R'][m], d['pos'][m], d['size'][m]); spot.done(close=8, fill=True)
    k = int(HIDE_CELL / city_new.CELL); a = spot.a
    a = np.pad(a, ((0, -a.shape[0] % k), (0, -a.shape[1] % k)))
    a = a.reshape(a.shape[0] // k, k, a.shape[1] // k, k).mean((1, 3)) > .5
    return [[round(float(v), 1) for v in (x0 + i * HIDE_CELL, z0 + j * HIDE_CELL, x0 + u * HIDE_CELL, z0 + w * HIDE_CELL)] for i, j, u, w in rects(a)]


def old_places():
    """наши прошлые модели (все _info_* кроме новых районов), включая ЦУМ, «Фарход» и спорт"""
    for f in sorted((ROOT / 'inbox').glob('_info_*/placement.json')):
        if f.parent.name.startswith('_info_areas_'): continue
        d = read_json(f)
        for p in d.get('places', [d]):
            if 'lat' not in p: continue
            x, z = game_xz(p); dx, dz = city_new.SHIFT.get(p['place'], (0, 0))
            for n in p['files']:
                if (ROOT / f'inbox/buildings/{n}/{n}.json').exists(): yield {'name': p['place'], 'files': [n], 'x': x + dx, 'z': z + dz, 'yaw': p['rotation_y_deg']}


def keep_boxes():
    """пятно деталей прошлых моделей, клетки KEEP_CELL. Не общий прямоугольник на файл: он бывает в километр, и под ним торчала простая карта"""
    d, _, _ = city_new.load([p for p in old_places() if p['files'][0] not in MOVED])
    x0, z0 = np.floor(d['pos'][:, [0, 2]].min(0) - 80); x1, z1 = np.ceil(d['pos'][:, [0, 2]].max(0) + 80)
    spot = city_new.Spot((x0, z0, x1, z1)); spot.add(d['R'], d['pos'], d['size']); spot.done()
    k = int(KEEP_CELL / city_new.CELL); a = spot.a
    a = np.pad(a, ((0, -a.shape[0] % k), (0, -a.shape[1] % k)))
    a = a.reshape(a.shape[0] // k, k, a.shape[1] // k, k).any((1, 3))
    return [[round(float(v), 1) for v in (x0 + i * KEEP_CELL, z0 + j * KEEP_CELL, x0 + u * KEEP_CELL, z0 + w * KEEP_CELL)] for i, j, u, w in rects(a)]


def map_parts():
    """все детали assets/map: центр, полные размеры по осям мира, базис с размерами, лежит ли в общем куске"""
    B, P, big = [], [], []
    for name in read_json(MAP / 'index.json')['chunks']:
        org = np.zeros(3) if name == 'big' else np.array([int(name.split('_')[0]), 0, int(name.split('_')[1])]) * [CHUNK, 0, CHUNK]
        b = (MAP / f'{name}.nvm').read_bytes(); n_groups, n_solid = struct.unpack_from('<2I', b, 4); at = 12
        for g in range(n_groups + 1):
            solid = g == n_groups
            n = n_solid if solid else struct.unpack_from('<4I', b, at)[3]; at += 0 if solid else 16
            a = np.frombuffer(b, '<f4', n * 16, at).reshape(-1, 16).astype(float); at += n * 64
            M = a[:, :12].reshape(-1, 3, 4)
            B.append(M[:, :, :3] * a[:, None, 12:15] if solid else M[:, :, :3]); P.append(M[:, :, 3] + org); big.append(np.full(n, name == 'big'))
    B = np.concatenate(B)
    return np.concatenate(P), np.abs(B).sum(2), B, np.concatenate(big)


def stray_boxes(boxes, keep):
    """Игра прячет деталь по центру, а длинную только когда спрятана вся площадь: крыши и стены простых домов оставались висеть
    в новых. Возвращает точечные квадраты в hide: под деталь, чьё пятно спрятано на 60% и больше, и под деревья и фонари у новых стен."""
    every = np.array(boxes + keep)
    x0, z0 = np.floor(every[:, :2].min(0) - 100); x1, z1 = np.ceil(every[:, 2:].max(0) + 100)
    cell = city_new.CELL; W, H = int((x1 - x0) / cell) + 1, int((z1 - z0) / cell) + 1
    def grid(rows):
        a = np.zeros((H, W), bool)
        for r in rows:
            i0, j0, i1, j1 = (np.ceil((np.array(r) - [x0, z0, x0, z0]) / cell - .5)).astype(int)
            a[max(j0, 0):max(j1, 0), max(i0, 0):max(i1, 0)] = True
        return a
    kept = grid(keep); hid = grid(boxes) & ~kept
    def cells(x, z):
        i = np.clip(((np.asarray(x) - x0) / cell).astype(int), 0, W - 1); j = np.clip(((np.asarray(z) - z0) / cell).astype(int), 0, H - 1)
        return j, i
    out = []
    def dot(x, z): out.append([round(float(x) - .3, 1), round(float(z) - .3, 1), round(float(x) + .3, 1), round(float(z) + .3, 1)])

    P, full, B, big = map_parts()
    raised = (P[:, 1] + full[:, 1] / 2 > .8) & (full[:, 1] > .4)
    lo, hi = P[:, [0, 2]] - full[:, [0, 2]] / 2, P[:, [0, 2]] + full[:, [0, 2]] / 2
    ja, ia = cells(lo[:, 0], lo[:, 1]); jb, ib = cells(hi[:, 0], hi[:, 1])
    total = np.zeros((H + 1, W + 1), np.int32); total[1:, 1:] = hid.cumsum(0, dtype=np.int32).cumsum(1, dtype=np.int32)
    touch = total[jb + 1, ib + 1] - total[ja, ib + 1] - total[jb + 1, ia] + total[ja, ia] > 0
    seen = set()
    for n in np.flatnonzero(raised & touch & (big | ~hid[cells(P[:, 0], P[:, 2])])):
        key = tuple(np.round(P[n], 2))
        if key in seen: continue      # та же деталь в столкновениях
        seen.add(key)
        q = (city_new.CORNERS @ B[n].T + P[n])[:, [0, 2]]; c = q.mean(0); q = q[np.argsort(np.arctan2(q[:, 1] - c[1], q[:, 0] - c[0]))]
        q = q[city_new.hull(q)]
        if len(q) < 3: continue
        j0, i0, j1, i1 = ja[n], ia[n], jb[n], ib[n]
        im = city_new.Image.new('1', (int(i1 - i0) + 1, int(j1 - j0) + 1))
        city_new.ImageDraw.Draw(im).polygon([((x - x0) / cell - i0, (z - z0) / cell - j0) for x, z in q], fill=1)
        m = np.array(im)
        if not m.any() or hid[j0:j1 + 1, i0:i1 + 1][m].mean() < .6: continue
        if not big[n]: dot(P[n, 0], P[n, 2]); continue
        # те же точки, что проверяет Hide.covers (scripts/world/hide.gd, STEP = 4 м)
        nx, nz = (max(1, math.ceil(full[n, a] / 4)) for a in (0, 2))
        gx, gz = np.meshgrid(lo[n, 0] + full[n, 0] * (np.arange(nx + 1) / nx * .98 + .01), lo[n, 1] + full[n, 2] * (np.arange(nz + 1) / nz * .98 + .01))
        at = cells(gx.ravel(), gz.ravel())
        if kept[at].any(): continue      # под частью детали стоит прошлая модель
        for x, z, done in zip(gx.ravel(), gz.ravel(), hid[at]):
            if not done: dot(x, z)

    green = read_json(MAP / 'green.json')['chunks'].values()
    at = np.array([(t[1], t[3]) for c in green for t in c['t']] + [(l[2], l[4]) for c in green for l in c['l']])
    near = ~hid[cells(at[:, 0], at[:, 1])] & ~kept[cells(at[:, 0], at[:, 1])]
    r = int(1.5 / cell)
    for x, z in at[near]:
        j, i = cells(x, z)
        if hid[max(j - r, 0):j + r + 1, max(i - r, 0):i + r + 1].any(): dot(x, z)
    return out


def cut_map(parts):
    """вырезать названные детали прошлых моделей (деревья, передвинутые дома) из кусков assets/map. Возвращает, сколько записей убрано сейчас"""
    spots = {p['files'][0]: p for p in old_places()}
    gone = collections.defaultdict(list)
    for name, nums in parts.items():
        if name not in spots: continue
        p = spots[name]; Y = city_new.turn(0, p['yaw'], 0); o = np.array([p['x'], 0, p['z']])
        flat = [q for g in read_json(ROOT / f'inbox/buildings/{name}/{name}.json')['GROUPS'] for q in g['parts']]
        for i in nums:
            at = Y @ np.array(flat[i][3:6], float) * STUD + o
            gone['%d_%d' % tuple(np.floor(at[[0, 2]] / CHUNK).astype(int))].append(at)
            gone['big'].append(at)      # длинные детали export_map.py кладёт в общий кусок
    total = 0
    for chunk, points in gone.items():
        f = MAP / f'{chunk}.nvm'
        if not f.exists(): continue
        org = np.zeros(3) if chunk == 'big' else np.array([int(chunk.split('_')[0]), 0, int(chunk.split('_')[1])]) * [CHUNK, 0, CHUNK]
        points = np.array(points) - org; b = f.read_bytes(); n_groups, n_solid = struct.unpack_from('<2I', b, 4); at = 12; cut = 0
        def keep(count):
            nonlocal at, cut
            a = np.frombuffer(b, '<f4', count * 16, at).reshape(-1, 16); at += count * 64
            hit = (np.abs(a[:, [3, 7, 11]][:, None, :] - points[None]).max(2) < .02).any(1) if count else np.zeros(0, bool)
            cut += int(hit.sum()); return a[~hit]
        body = bytearray(); groups = 0
        for _ in range(n_groups):
            shape, cls, lod, n = struct.unpack_from('<4I', b, at); at += 16
            a = keep(n)
            if len(a): body += struct.pack('<4I', shape, cls, lod, len(a)) + a.tobytes(); groups += 1
        solid = keep(n_solid)
        if cut: f.write_bytes(b'NVM1' + struct.pack('<2I', groups, len(solid)) + bytes(body) + solid.tobytes()); total += cut
    return total


def cut_map_signs(names):
    """вывески передвинутых домов на старом месте: убрать из assets/map/extra.json"""
    spots = [p for p in old_places() if p['files'][0] in names]
    if not spots: return 0
    old = city_new.load(spots)[1]['signs']; f = MAP / 'extra.json'; extra = read_json(f); n = 0
    for c in extra.values():
        keep = [s for s in c['signs'] if not any(s['text'] == o['text'] and math.dist(s['pos'], o['pos']) < .1 for o in old)]
        n += len(c['signs']) - len(keep); c['signs'] = keep
    if n: json.dump(extra, open(f, 'w', encoding='utf-8'), ensure_ascii=False)
    return n


def write_chunks(d):
    pos, size, R, sh = d['pos'], d['size'].copy(), d['R'], d['shape']
    size[sh == BALL] = size[sh == BALL].min(1, keepdims=True)
    c = sh == CYL; size[c, 1:] = size[c, 1:].min(1, keepdims=True)
    mx = size.max(1); srgb = d['rgb'] / 255.0
    lin = np.where(srgb <= 0.04045, srgb / 12.92, ((srgb + 0.055) / 1.055) ** 2.4)
    cls = np.array([CLASSES.index(CLASS.get(int(x), 'plastic')) for x in range(2400)])[d['mat']]
    cls[(d['tr'] > 0.02) & (cls != CLASSES.index('neon'))] = CLASSES.index('glass')
    lod = np.where(mx >= 3.0, 0, np.where(mx >= 0.9, 1, 2))
    lod = np.where(d['tree'], np.maximum(lod, 1), lod)      # деревья грузятся ближе домов
    ch = np.floor(pos[:, [0, 2]] / CHUNK).astype(int); big = mx > BIG + .01
    key = np.where(big[:, None], 9999, ch)
    order = np.lexsort((lod, cls, sh, key[:, 1], key[:, 0]))
    ko = key[order]; cut = np.flatnonzero(np.any(ko[1:] != ko[:-1], 1)) + 1; index = {}
    for part in np.split(order, cut):
        kx, kz = key[part[0]]; name = 'big' if kx == 9999 else '%d_%d' % (kx, kz)
        org = np.zeros(3) if name == 'big' else np.array([kx * CHUNK, 0, kz * CHUNK])
        body = bytearray(); groups = 0
        v = part[d['tr'][part] < 0.99]
        g = np.column_stack([sh[v], cls[v], lod[v]])
        for idx in (np.split(v, np.flatnonzero(np.any(g[1:] != g[:-1], 1)) + 1) if len(v) else []):
            B = R[idx] * size[idx][:, None, :]
            a = np.zeros((len(idx), 16), '<f4'); q = pos[idx] - org
            for row in range(3): a[:, row * 4:row * 4 + 3] = B[:, row, :]; a[:, row * 4 + 3] = q[:, row]
            a[:, 12:15] = lin[idx]; a[:, 15] = 1 - d['tr'][idx]
            body += struct.pack('<4I', int(sh[idx[0]]), int(cls[idx[0]]), int(lod[idx[0]]), len(idx)) + a.tobytes(); groups += 1
        k = part[d['cc'][part] & (mx[part] >= 0.25) & ~((sh[part] == BALL) & (cls[part] == CLASSES.index('grass')))]
        low = pos[k][:, 1] - size[k].min(1) / 2; k = k[(low < 6) | (mx[k] >= 3)]
        s = np.zeros((len(k), 16), '<f4'); q = pos[k] - org
        for row in range(3): s[:, row * 4:row * 4 + 3] = R[k][:, row, :]; s[:, row * 4 + 3] = q[:, row]
        s[:, 12:15] = size[k]; s[:, 15] = sh[k]
        (OUT / f'{name}.nvm').write_bytes(b'NVM1' + struct.pack('<2I', groups, len(k)) + bytes(body) + s.tobytes())
        index[name] = len(part)
    write_json(OUT / 'index.json', {'chunk': CHUNK, 'classes': CLASSES, 'chunks': index})
    return index


def write_hidden(chosen, why, parts, moved, boxes, dots):
    rows = ['# Что спрятано и почему', '', 'Пишет tools/port/districts.py. Простые объекты карты не удалены, а спрятаны.', '',
            '## Простые дома, дороги и деревья карты под районами (assets/districts/hide.json)',
            'Почему: на этом месте стоит готовая модель района, простые объекты торчали бы сквозь неё. Земля карты не прячется, дыр не остаётся.',
            f'Прямоугольников пятна: {boxes}, точечных квадратов: {dots}. Районы:']
    rows += [f"- `{p['id']}`: {p['name']}" for p in chosen]
    rows += ['', 'Не прячется только пятно деталей наших прошлых моделей (keep, клетки %d м).' % KEEP_CELL,
             'Крыши, стены, деревья и фонари простой карты, торчащие из-за края пятна, спрятаны точечными квадратами 0,6 м.',
             'Спрятано не всё: часть полос крыш на высоте остаётся в новых домах, потому что scripts/world/hide.gd считает их землёй (PLAN.md, решения A2, 52).']
    rows += ['', '## Деревья прошлых моделей и соседей, попавшие в новые дома',
             'Почему: так велят PLACEMENT.md посылок, дерево росло бы внутри дома. Вырезаны из assets/map и районов, файлы inbox не тронуты.']
    rows += [f"- `{n}`, детали {', '.join(map(str, sorted(parts[n])))}: мешают {', '.join(sorted(why[n]))}" for n in sorted(parts)] or ['- нет']
    rows += ['', '## Передвинутые прошлые модели (на старом месте вырезаны из assets/map)']
    rows += [f"- `{n}`: стоит в районе `{MOVED[n]['district']}`" for n in moved] or ['- нет']
    rows += ['', '## Столкновения и точки жителей',
             '- Мелкие детали районов на полосах дорог (столбы, заборы, ветки) видны, но без столкновений (district_roads.lane_mask).',
             '- Старые точки жителей assets/data/npc_poi.json, оказавшиеся внутри новых стен, отключены списком skip_poi в district_life.json (A4): спрятаны, не удалены.']
    (ROOT / 'docs/plan8').mkdir(parents=True, exist_ok=True)
    (ROOT / 'docs/plan8/HIDDEN.md').write_text('\n'.join(rows) + '\n', encoding='utf-8')


def main(only):
    all_ = districts()
    chosen = [p for p in all_ if not only or p['id'] in only]
    if only and set(only) - {p['id'] for p in chosen}: raise SystemExit('Нет таких районов: %s. Есть: %s' % (set(only) - {p['id'] for p in chosen}, [p['id'] for p in all_]))
    parts, why = removed_trees({p['id'] for p in chosen})
    OUT.mkdir(parents=True, exist_ok=True)
    for f in OUT.glob('*.nvm'): f.unlink()
    whole, extra, info, hide = [], collections.defaultdict(lambda: {'lights': [], 'signs': []}), [], []
    ids = {p['id'] for p in chosen}
    moved = [n for n, m in MOVED.items() if m['district'] in ids]
    for p in chosen:
        files = [n for n in p['files'] if (ROOT / f'inbox/buildings/{n}/{n}.json').exists()]
        if len(files) < len(p['files']): print('НЕТ ПАПОК:', sorted(set(p['files']) - set(files)))
        d, ex, spots = city_new.load([{**p, 'files': [n], 'drop': parts.get(n, ())} for n in files])
        d['tree'] = np.array(['_daraxt' in s['files'][0] for s in spots])[d['place']]
        del d['park'], d['place']
        _, high = city_new.tops(d['R'], d['pos'], d['size'])
        hide += footprint(d)
        xz = d['pos'][:, [0, 2]]
        info.append({'id': p['id'], 'name': p['name'], 'x': round(p['x'], 2), 'z': round(p['z'], 2),
                     'box': [round(float(v), 1) for v in (*xz.min(0), *xz.max(0))]})
        for what, rows in ex.items():
            for q in rows: extra['%d_%d' % (math.floor(q['pos'][0] / CHUNK), math.floor(q['pos'][2] / CHUNK))][what].append(q)
        whole.append(d)
        print(p['id'], '| файлов', len(files), '| деталей', len(d['pos']))
    for name in moved:
        m = MOVED[name]; x, z = game_xz(m)
        d, ex, _ = city_new.load([{'name': name, 'files': [name], 'x': x, 'z': z, 'yaw': m['yaw']}])
        d['tree'] = np.zeros(len(d['pos']), bool); del d['park'], d['place']
        hide += footprint(d); whole.append(d)
        for what, rows in ex.items():
            for q in rows: extra['%d_%d' % (math.floor(q['pos'][0] / CHUNK), math.floor(q['pos'][2] / CHUNK))][what].append(q)
        print(name, '| передвинут | деталей', len(d['pos']))
    d = {k: np.concatenate([w[k] for w in whole]) for k in whole[0]}
    import district_roads
    free = district_roads.lane_mask(d); d['cc'] &= ~free      # столбы и заборы на полосах: видны, но без столкновений
    print('без столкновений на полосах', int(free.sum()))
    d = split_long(d)
    index = write_chunks(d)
    write_json(OUT / 'extra.json', extra)
    write_json(OUT / 'districts.json', info)
    listed = dict(parts)        # в список идут только деревья, без передвинутых домов
    for name in moved:
        parts[name] = set(range(sum(len(g['parts']) for g in read_json(ROOT / f'inbox/buildings/{name}/{name}.json')['GROUPS'])))
    cut = cut_map(parts)
    signs = cut_map_signs(moved)
    keep = keep_boxes(); dots = stray_boxes(hide, keep); hide += dots      # после cut_map: читает уже вырезанную карту
    write_json(OUT / 'hide.json', {'boxes': hide, 'keep': keep})
    write_hidden(chosen, why, listed, moved, len(hide) - len(dots), len(dots))
    print('точечных квадратов под крыши, стены и деревья', len(dots))
    mb = sum(f.stat().st_size for f in OUT.glob('*.nvm')) / 1e6
    print('Районов:', len(chosen), '| деталей', len(d['pos']), '| кусков', len(index), '| в big', index.get('big', 0), '| МБ %.1f' % mb, '| прямоугольников hide', len(hide), '| вырезано из assets/map', cut, '| вывесок', signs)


if __name__ == '__main__':
    for s in (sys.stdout, sys.stderr): s.reconfigure(encoding='utf-8', errors='replace')
    if len(sys.argv) not in (1, 3) or len(sys.argv) == 3 and sys.argv[1] != '--only': raise SystemExit(__doc__)
    main(sys.argv[2].split(',') if len(sys.argv) == 3 else None)

#!/usr/bin/env python3
"""Предметы в комнатах (план 3, задача 21). Меняет только свои строки objects.json ("by": "A3")."""
import json, math, pathlib
import numpy as np

ROOT = pathlib.Path(__file__).resolve().parents[2]; DATA = ROOT / 'assets/data'; S = 1 / 3.571
def read(n): return json.load(open(DATA / n, encoding='utf-8'))
TABLE = {
    'Cafe': 'samovar choynak_piyola osh_lagani somsa_lagani non_savat meva_kosasi navvot_idishi devor_soati xona_guli',
    'FoodShop': 'oshxona_tarozisi xarid_savati karton_quti tuzlama_tokchasi',
    'Laundry': 'ventilyator kiyim_shkafi asbob_qutisi ot_ochirgich',
    'CarWash': 'shina_taxlami domkrat asbob_qutisi ustaxona_stoli kanistra ot_ochirgich',
    'CarShowroom': 'ofis_kreslosi kompyuter printer shina_taxlami ventilyator',
    'Mansion': 'divan yumshoq_kreslo televizor_tumba pol_lampasi bir_kishilik_karavot oyna_stendi gilam_rulon sandiq xontaxta '
               'korpacha_rulon gaz_plita rakovina_tumba elektr_choynak mikroto_lqinli_pech dutor rubob',
    'Farhod': 'globus kitoblar_garami hujjat_javoni xamsa_kitobi sinf_doskasi maktab_partasi doira karnay sopol_koza sopol_lagan',
    'Tsum': 'toqimachilik_dastgohi tikuv_mashinasi chamadon posilka_shkafi sopol_koza sopol_lagan',
}
STATION = 'chamadon posilka_shkafi chamadon'
info = read('object_info.json')

def shape(n):
    """ширина, высота, глубина и низ модели (м)"""
    b = np.array([r[:6] for r in info.get(n) or [[.4, .4, .4, 0, .2, 0]]], float)
    lo = (b[:, 3:] - b[:, :3] / 2).min(0); hi = (b[:, 3:] + b[:, :3] / 2).max(0)
    return 2 * max(-lo[0], hi[0]), hi[1] - lo[1], 2 * max(-lo[2], hi[2]), lo[1]

def rot(rx, ry, rz):
    def m(a, i, j):
        r = np.eye(3); c, s = math.cos(math.radians(a)), math.sin(math.radians(a)); r[i, i] = r[j, j] = c; r[i, j] = -s; r[j, i] = s; return r
    return m(ry, 2, 0) @ m(rx, 1, 2) @ m(rz, 0, 1)

def boxes(room):
    """(низ, верх) каждой детали комнаты, studs по осям места"""
    out = []
    for g in room['GROUPS']:
        for p in g['parts']:
            r = rot(*(list(p[8:11]) + [0, 0, 0])[:3]); h = np.abs(r) @ np.array(p[:3], float) / 2; c = np.array(p[3:6], float) + np.array(g.get('pivot', [0, 0, 0]), float) * 0
            out.append((c - h, c + h))
    return np.array([a for a, _ in out]), np.array([b for _, b in out])

def place_kind(kind, names, lo, hi, room):
    size = hi - lo; area = size[:, 0] * size[:, 2]
    flat = (size[:, 1] < 5) & (hi[:, 1] < 6)
    f = int(np.argmax(area * flat)); floor = hi[f, 1]; x0, z0, x1, z1 = lo[f, 0], lo[f, 2], hi[f, 0], hi[f, 2]
    if kind == 'Mansion':  # пол всей комнаты это участок с двором; нужен первый этаж самого дома
        floor, x0, z0, x1, z1 = 1.42, -42, -28, 42, 28.5
    roof = (lo[:, 1] > floor + 7) & (size[:, 0] > 6) & (size[:, 2] > 6)
    def inside(x, z): return bool((roof & (lo[:, 0] < x) & (hi[:, 0] > x) & (lo[:, 2] < z) & (hi[:, 2] > z)).any())
    solid = (hi[:, 1] > floor + .15) & (lo[:, 1] < floor + 6)
    marks = [(p[0], p[2]) for p in room['PROMPTS']]
    used, out, miss = [], [], []
    def hit(a, b, mask):
        return bool((mask & (lo[:, 0] < b[0]) & (hi[:, 0] > a[0]) & (lo[:, 2] < b[1]) & (hi[:, 2] > a[1])).any()) or \
               any(u[0] < b[0] and u[2] > a[0] and u[1] < b[1] and u[3] > a[1] for u in used)
    for n in names:
        w, h, d, base = shape(n); W, H, D = w / S, h / S, d / S
        spot = None
        if n == 'devor_soati':
            walls = np.flatnonzero((size[:, 2] < 1.5) & (size[:, 0] > 10) & (hi[:, 1] > floor + 10) & (lo[:, 2] < (z0 + z1) / 2))
            if len(walls):
                i = walls[np.argmax(hi[walls, 2])]; spot = ((lo[i, 0] + hi[i, 0]) / 2, floor + 9, hi[i, 2] + D / 2, 180)
        if spot is None and max(w, d) < .75 and h < .7:  # мелочь на стол или прилавок
            top = np.flatnonzero((hi[:, 1] > floor + 2) & (hi[:, 1] < floor + 4.8) & (size[:, 0] > W) & (size[:, 2] > D) & (area < 400))
            for i in sorted(top, key=lambda i: -area[i]):
                y = hi[i, 1]; above = (hi[:, 1] > y + .1) & (lo[:, 1] < y + H)
                for x in np.arange(lo[i, 0] + W / 2, hi[i, 0] - W / 2 + .01, max(W, .8) + .4):
                    z = (lo[i, 2] + hi[i, 2]) / 2
                    if not (inside(x, z) and x0 < x < x1 and z0 < z < z1): continue
                    if not hit((x - W / 2, z - D / 2), (x + W / 2, z + D / 2), above): spot = (x, y, z, 180); break
                if spot: break
        if spot is None:  # на полу вдоль задней и боковых стен, спиной к стене
            for gap in np.arange(.3, 90, 1.0):
                line = [(x, z0 + gap + D / 2, 180, W, D) for x in np.arange(x0 + 2 + W / 2, x1 - 2 - W / 2, 1.0)]
                for z in np.arange(z0 + 2, z0 + (z1 - z0) * .7, 1.0):
                    line += [(x0 + gap + D / 2, z, -90, D, W), (x1 - gap - D / 2, z, 90, D, W)]
                for x, z, yaw, ex, ez in line:
                    a, b = (x - ex / 2 - .4, z - ez / 2 - .4), (x + ex / 2 + .4, z + ez / 2 + .4)
                    if inside(x, z) and not hit(a, b, solid) and all(math.dist((x, z), m) > max(ex, ez) / 2 + 3 for m in marks): spot = (x, floor, z, yaw); break
                if spot: break
        if spot is None: miss.append(n); continue
        x, y, z, yaw = spot; ex, ez = (D, W) if abs(yaw) == 90 else (W, D)
        used.append((x - ex / 2, z - ez / 2, x + ex / 2, z + ez / 2))
        out.append((n, [round(float(x) * S, 2), round(float(y) * S - min(base, 0), 2), round(float(z) * S, 2)], yaw))
    return out, miss

def station():
    """вокзал собран из деталей города: чемоданы у скамеек, шкаф рядом"""
    room = read('rooms/new_navoiy_vokzali_ichi.json')
    seats = [(p[0] * S, p[1] * S, p[2] * S) for p in room['PROMPTS'] if p[3] == 'sit']
    xs = [s[0] for s in seats]
    spots = [(seats[0][0] - 1.0, 0, seats[0][2], 180), (max(xs) + 2.5, 0, seats[0][2], 90), (seats[-1][0] + 1.0, 0, seats[-1][2], 180)]
    return [(n, [round(x, 2), .2, round(z, 2)], yaw) for n, (x, _, z, yaw) in zip(STATION.split(), spots)]

def main():
    places = read('places.json'); rows = []
    for kind, names in TABLE.items():
        room = read(f'rooms/{kind}.json'); found, miss = place_kind(kind, names.split(), *boxes(room), room)
        ids = [p['id'] for p in places if p['kind'] == kind]
        rows += [{'n': n, 'at': i, 'p': p, 'yaw': yaw, 'by': 'A3'} for i in ids for n, p, yaw in found]
        print(kind, 'мест', len(ids), 'предметов', len(found), 'не влезли', miss)
    rows += [{'n': n, 'at': 'Вокзал', 'p': p, 'yaw': yaw, 'by': 'A3'} for n, p, yaw in station()]
    f = DATA / 'objects.json'
    old = [r for r in (json.load(open(f, encoding='utf-8')) if f.exists() else []) if r.get('by') != 'A3']
    f.write_text('[\n' + ',\n'.join(json.dumps(r, ensure_ascii=False, sort_keys=True) for r in old + rows) + '\n]\n', encoding='utf-8')
    print('мои строки', len(rows), '| чужие сохранены', len(old))

main()

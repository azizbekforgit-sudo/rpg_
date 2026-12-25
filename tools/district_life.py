#!/usr/bin/env python3
"""Предметы, зоны жителей и точки дел в новых районах -> assets/data/district_life.json (читают objects.gd, npc_zones.gd, poi.gd).
  python tools/district_life.py
Только районы из assets/districts/districts.json (их ставит districts.py): поставили новые, запусти ещё раз. Повторный запуск даёт тот же файл.
skip_poi и skip_objects: старые точки из npc_poi.json и строки objects.json, оказавшиеся внутри стен новых домов.
Предмет стоит спиной к сплошной стене или ограде, под открытым небом, на свободном месте: не на дороге, не в проёме, не в доме."""
import json, math, pathlib, random, sys, zlib
import numpy as np
from scipy import ndimage, spatial

sys.path.insert(0, str(pathlib.Path(__file__).parent / 'port'))
import city_new, districts, district_roads

ROOT, STUD, CELL = city_new.ROOT, city_new.STUD, city_new.CELL
GAP = 9.0       # м между предметами
PER_FILE = 3    # не больше предметов на один файл модели

# слово в имени файла -> (зона жителей, предметы по смыслу). Первое подходящее
THEMES = [
    ('yer daraxt kocha yollar yolak quvur rels temir_ poyezd vagon kopriq silos', None, ''),
    ('bozor rasta qatori', 'market', 'meva_rastasi qovunlar ziravorlar non_rastasi aravacha karton_quti xarid_savati'),
    ('dokon market gilam mebel_ savdo gum bank aloqa art_house bellagio darxon texno sotuv xizmat', 'shop', 'reklama_doskasi posilka_shkafi karton_quti skameyka axlat_qutisi gulzor tortmali_stol'),
    ('kafe restoran oshxona shirin choyxona', 'shop', 'soyabon_stul tapchan samovar mangal osh_qozoni axlat_qutisi xontaxta'),
    ('bogcha quyoshli baxt', 'school', 'belanchak bolalar_aravachasi velosiped varrak skameyka gulzor'),
    ('maktab litsey kollej institut universitet fakultet texnikum yotoq prezident ilm', 'school', 'skameyka velosiped ryukzak axlat_qutisi gulzor gazeta_javoni yol_belgisi kichik_darvoza'),
    ('klinika shifo tibbiyot perinatal onko ftizia endokrin teri shoshilinch sanepid bolimlar travmat', 'hospital', 'skameyka nogironlar_aravachasi gulzor axlat_qutisi suv_jomragi'),
    ('sport boks stadion tribuna suzish olympia strong', 'sport', 'turniklar stol_tennisi basketbol_stendi futbol_tupi skameyka suv_jomragi kichik_darvoza gantella_javoni'),
    ('kino cherkov markazi majmua maydon bog teatr mumtoz muzey favvora galaba', 'culture', 'skameyka park_chirogi gulzor axlat_qutisi oyoq_kiyim_tozalash kichik_archa ovoz_kolonka foto_shtativ'),
    ('hokim idora adliya sud ofis matbuot televid milliy mehmonxona prokurat', 'gov', 'skameyka gulzor kichik_archa axlat_qutisi park_chirogi'),
    ('qurilish', 'yard', 'gisht_taxlami sement_qopi zambil_arava konus yol_tosigi kabel_galtak narvon generator ish_chirogi'),
    ('avto garaj ustaxona ehtiyot ombor un_zavodi toqimachilik', 'yard', 'shina_taxlami domkrat kanistra asbob_qutisi ustaxona_stoli ot_ochirgich svetofor'),
    ('dacha_ hovli xovli', 'dacha', 'tandir tovuq_uyasi otin_garami tok_sori tapchan kir_ipi sopol_koza leyka xontaxta beshik chelak togora_taglik panjara ariq'),
    ('', 'yard', 'skameyka axlat_qutisi kir_ipi belanchak velosiped tapchan gulzor gaz_qutisi shaxmat_taxtasi bolalar_aravachasi supurgi'),
]
POI = {'skameyka': ('bench', 2), 'tapchan': ('bench', 3), 'meva_rastasi': ('stall', 2), 'non_rastasi': ('stall', 2),
       'soyabon_stul': ('stall', 2), 'axlat_qutisi': ('bin', 1), 'turniklar': ('sport', 2), 'stol_tennisi': ('sport', 2)}
# мелочь не лежит на земле, а стоит на мебели: (предмет, на чём, x, высота, z в осях хозяина, сколько раз)
ON = [('archa_yulduzi', 'kichik_archa', 0.0, .83, 0.0, 6), ('pol_yostiq', 'tapchan', .7, .55, .35, 6), ('qozonlar_garami', 'tapchan', -.7, .55, .4, 4),
      ('tova', 'xontaxta', -.22, .372, 0.0, 4), ('xamir_taxtasi', 'xontaxta', .24, .372, 0.0, 4), ('xamsa_varagi', 'skameyka', .6, .49, -.05, 2)]


# районы, чьё имя само совпадает со словом темы (bank_*, maktab16_*): тему ищем без приставки
PREFIX = ('bank_', 'maktab16_', 'zavod_', 'bogj_')


def theme(name):
    if name.startswith(PREFIX):
        name = name.split('_', 1)[1]
    for words, zone, props in THEMES:
        if not words or any(w in name for w in words.split()):
            return zone, props.split()


def main():
    built = {p['id'] for p in json.load(open(ROOT / 'assets/districts/districts.json', encoding='utf-8'))}
    spots = [{**p, 'files': [n]} for p in districts.districts() if p['id'] in built for n in p['files'] if (ROOT / f'inbox/buildings/{n}/{n}.json').exists()]
    d, _, _ = city_new.load(spots)
    low, high = city_new.tops(d['R'], d['pos'], d['size'])
    x, z = d['pos'][:, 0], d['pos'][:, 2]
    x0, z0 = math.floor(x.min() - 40), math.floor(z.min() - 40)
    box = (x0, z0, math.ceil(x.max() + 40), math.ceil(z.max() + 40))
    tree = np.array(['_daraxt' in s['files'][0] for s in spots])[d['place']]

    def mask(m):
        s = city_new.Spot(box); s.add(d['R'][m], d['pos'][m], d['size'][m]); return s.done().a

    solid = mask((high > .3) & (low < 2.0) & (high > low + .12))      # всё, что мешает поставить
    wall = mask(d['cc'] & ~tree & (high > .9) & (low < .8) & (d['size'].max(1) > 1.0))
    roof = mask(~tree & (low >= 2.0) & (d['size'][:, 0] * d['size'][:, 2] > 3))
    ground = np.zeros(solid.shape, np.float32)                           # высота земли в клетке
    flat = np.flatnonzero((high <= .3) & (high > -.2) & (d['size'][:, 0] * d['size'][:, 2] > 1))
    for i in flat[np.argsort(high[flat])]:
        r = np.abs(d['R'][i][[0, 2], :]) @ d['size'][i] / 2
        a, b = max(0, int((z[i] - r[1] - z0) / CELL)), int((z[i] + r[1] - z0) / CELL) + 1
        c, e = max(0, int((x[i] - r[0] - x0) / CELL)), int((x[i] + r[0] - x0) / CELL) + 1
        ground[a:b, c:e] = high[i]
    free = ndimage.distance_transform_edt(~solid) * CELL
    far, near = ndimage.distance_transform_edt(~wall, return_indices=True)
    far *= CELL
    lanes = spatial.cKDTree(district_roads.lane_points(json.load(open(ROOT / 'assets/data/road_graph.json', encoding='utf-8'))))
    info = json.load(open(ROOT / 'assets/data/object_info.json', encoding='utf-8'))
    have = {f.stem for f in (ROOT / 'assets/props/new').glob('*.glb')}

    def radius(name):
        r = [max(abs(b[3]) + b[0] / 2, abs(b[5]) + b[2] / 2) for b in info.get(name, [])]
        return min(max(r, default=.6), 2.0)

    def at(px, pz):
        return int((pz - z0) / CELL), int((px - x0) / CELL)

    objects, zones, poi, taken, used = [], [], [], {}, {}

    def crowded(px, pz):
        cx, cz = int(px // GAP), int(pz // GAP)
        return any((px - a) ** 2 + (pz - b) ** 2 < GAP * GAP for i in (-1, 0, 1) for j in (-1, 0, 1) for a, b in taken.get((cx + i, cz + j), []))

    for n, s in enumerate(spots):
        name = s['files'][0]
        zone, props = theme(name)
        m = d['place'] == n
        if zone is None or not m.any():
            continue
        bx0, bz0, bx1, bz1 = x[m].min(), z[m].min(), x[m].max(), z[m].max()
        if zone != 'yard':
            zones.append([zone, round(float(bx0 + bx1) / 2, 1), round(float(bz0 + bz1) / 2, 1), round(min(60.0, math.hypot(bx1 - bx0, bz1 - bz0) / 2 + 8), 1)])
        props = [p for p in props if p in have]
        rng = random.Random(zlib.crc32(name.encode()))
        rows = np.flatnonzero(m & d['cc'] & (high > 1.5) & (low < .8) & (d['size'].max(1) > 2.5))
        want = min(PER_FILE, 1 + int((bx1 - bx0) * (bz1 - bz0) / 3000)) if len(rows) else 0
        placed = 0
        for attempt in range(want * 60):
            if placed >= want:
                break
            # сначала то, чего в городе меньше всего; не влезает за 20 попыток - берём следующее
            prop = sorted(props, key=lambda q: used.get(q, 0) / (4 if q in POI else 1))[(attempt // 20) % len(props)]
            r = radius(prop)
            i = rng.choice(rows)
            px = x[i] + rng.uniform(-1, 1) * (d['size'][i].max() / 2 + 2)
            pz = z[i] + rng.uniform(-1, 1) * (d['size'][i].max() / 2 + 2)
            k = at(px, pz)
            if not (0 <= k[0] < solid.shape[0] and 0 <= k[1] < solid.shape[1]):
                continue
            if roof[k] or free[k] < r + .2 or not r + .2 <= far[k] <= r + 1.1 or crowded(px, pz) or lanes.query((px, pz))[0] < r + 1.8:        # 1,8 м: полполосы
                continue
            wz, wx = near[0][k] * CELL + z0 + CELL / 2, near[1][k] * CELL + x0 + CELL / 2
            back = np.array([wx - px, wz - pz]); back /= np.linalg.norm(back)
            side = np.array([-back[1], back[0]])
            # за спиной стена на всю ширину (не проём), перед лицом свободно
            behind = all(any(wall[at(*(np.array([px, pz]) + side * o + back * t))] for t in np.arange(r, r + 2.0, CELL / 2)) for o in (-r - .7, 0, r + .7))
            front = not any(solid[at(*(np.array([px, pz]) - back * (r + t)))] for t in (.5, 1.0, 1.5))
            if not behind or not front:
                continue
            y = round(float(ground[k]), 3)
            yaw = round(math.degrees(math.atan2(back[0], back[1])), 1)          # перёд (-Z) от стены
            objects.append({'n': prop, 'at': '', 'p': [round(float(px), 2), y, round(float(pz), 2)], 'yaw': yaw})
            if prop in POI:
                kind, room = POI[prop]
                fx, fz = px - back[0] * (r + .5), pz - back[1] * (r + .5)
                poi.append({'id': f'd{len(poi)}', 'kind': kind, 'x': round(float(fx) / STUD, 1), 'y': round((y + .02) / STUD, 1), 'z': round(float(fz) / STUD, 1),
                            'yaw': yaw, 'capacity': room, 'zone': zone})
            taken.setdefault((int(px // GAP), int(pz // GAP)), []).append((px, pz))
            used[prop] = used.get(prop, 0) + 1
            placed += 1
    for prop, host, dx, up, dz, times in ON:
        hosts = [o for o in objects if o['n'] == host]
        for o in hosts[::max(1, len(hosts) // times)][:times] if prop in have else []:
            turn = math.radians(o['yaw'])
            objects.append({'n': prop, 'at': '', 'yaw': o['yaw'], 'p': [round(o['p'][0] + dx * math.cos(turn) + dz * math.sin(turn), 2),
                            round(o['p'][1] + up, 3), round(o['p'][2] - dx * math.sin(turn) + dz * math.cos(turn), 2)]})
    inside = mask(d['cc'] & ~tree & (high > 1) & (low < 1.6) & (d['size'].max(1) > .3))

    def buried(px, pz):
        k = at(px, pz)
        return 0 <= k[0] < inside.shape[0] and 0 <= k[1] < inside.shape[1] and bool(inside[k])

    old = json.load(open(ROOT / 'assets/data/npc_poi.json', encoding='utf-8'))
    skip_poi = [r['id'] for r in old if buried(r['x'] * STUD, r['z'] * STUD)]
    old = json.load(open(ROOT / 'assets/data/objects.json', encoding='utf-8'))
    skip_objects = [i for i, r in enumerate(old) if r['at'] == '' and buried(r['p'][0], r['p'][2])]
    out = ROOT / 'assets/data/district_life.json'
    json.dump({'objects': objects, 'zones': zones, 'poi': poi, 'skip_poi': skip_poi, 'skip_objects': skip_objects}, open(out, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    print('Предметов', len(objects), '| видов', len({o['n'] for o in objects}), '| зон', len(zones), '| точек дел', len(poi), '| спрятано старых точек', len(skip_poi), 'и предметов', len(skip_objects), '| районов', len(built), '| КБ', out.stat().st_size // 1024)


if __name__ == '__main__':
    sys.stdout.reconfigure(encoding='utf-8', errors='replace')
    main()

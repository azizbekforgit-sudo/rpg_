"""Уличные предметы: таблица зон -> assets/data/objects.json (строки "by": "A1"). Нужен assets/map/spots.npz (city_new.py).
  python tools/port/place_street.py      кандидаты мимо дорог и стен, высота пола лучом вниз в Godot"""
import json, math, pathlib, random, sys
sys.path.insert(0, str(pathlib.Path(__file__).parent)); sys.path.insert(0, str(pathlib.Path(__file__).parents[1]))
import city_new, godot

ROOT = city_new.ROOT; DATA = ROOT / 'assets/data'; TMP = ROOT / '.agents/team3/tmp'
# зона: (якоря (x, z) м карты, радиус м, поворот рядов, {предмет: штук на ВСЮ зону})
ZONES = {
    'bazar': ([(520, -285), (480, -300)], 32, -21.7, dict(non_rastasi=4, tandir=2, meva_rastasi=6, qovunlar=5, ziravorlar=4, aravacha=4, mangal=3, osh_qozoni=2,
              muzlatgich=2, xarid_savati=5, karton_quti=6, zambil_arava=2, gosht_qiymalagich=1)),
    'park': ([(-60, -135), (-440, -30), (-620, -20), (-420, -360)], 40, 0, dict(skameyka=12, park_chirogi=12, axlat_qutisi=8, gulzor=6, belanchak=2,
             stol_tennisi=2, turniklar=2, basketbol_stendi=2, soyabon_stul=6, varrak=2, velosiped=3)),
    'voshod': ([(560, 1390), (640, 1300), (450, 1450), (520, 1200)], 35, 0, dict(tapchan=5, kir_ipi=5, antenna=2, gaz_qutisi=4, suv_jomragi=4, tovuq_uyasi=3,
               tok_sori=4, otin_garami=3, darvoza=2, velosiped=4, bolalar_aravachasi=3)),
    'stop_vokzal': ([(1900, 3275)], 30, 0, None), 'stop_tsum': ([(90, 280)], 70, 0, None),
    'stop_bazar': ([(500, -255)], 35, 0, None), 'stop_univer': ([(1010, 880)], 35, 0, None),
    'sq_masjid': ([(1200, 1578)], 25, 114, None), 'sq_teatr': ([(1103, -455)], 25, -161, None),
    'sq_hotel': ([(2, 160)], 25, -159, None), 'sq_vokzal': ([(1925, 3298)], 25, -180, None),
    'ny_hokim': ([(30, -12)], 30, 0, dict(shar_arkasi=1, qor_odam=2, kichik_archa=5, sovga_garami=2, sovga_qutisi=4, qand_tayoq=4, qogoz_fonar=3, bayram_chiroqlari=2, chana=1)),
    'ny_park': ([(-48, -122)], 16, 66, dict(qor_odam=2, kichik_archa=3, sovga_qutisi=2, qand_tayoq=2, chana=1)),
    'remont': ([(700, 1150)], 14, 0, dict(konus=6, yol_tosigi=3, gisht_taxlami=3, sement_qopi=3, generator=1, kabel_galtak=2, ish_chirogi=2, narvon=1, boyoq_bankalari=2)),
}
for z in ZONES:
    if z.startswith('stop_'): ZONES[z] = (*ZONES[z][:3], dict(avtobus_bekati=1, bekat_belgisi=1, gazeta_javoni=1, reklama_doskasi=1, posilka_shkafi=1))
    if z.startswith('sq_'): ZONES[z] = (*ZONES[z][:3], dict(gulzor=2, skameyka=2, axlat_qutisi=1, chamadon=1, safar_sumkasi=1, oyoq_kiyim_tozalash=1, ochiq_cholgu_gilofi=1))


def main():
    info = json.load(open(DATA / 'object_info.json', encoding='utf-8')); s = city_new.spots(); road, wall = s['road'], s['wall']
    rz, rx = road.a.nonzero(); rx = rx * city_new.CELL + road.x; rz = rz * city_new.CELL + road.z
    rnd = random.Random(7); items = []
    for zone, (anchors, radius, yaw, what) in ZONES.items():
        k = 0
        for name, count in what.items():
            b = info.get(name) or [[.4, .4, .4, 0, .2, 0]]
            hw = max(.2, max(abs(q[3]) + q[0] / 2 for q in b)); hd = max(.2, max(abs(q[5]) + q[2] / 2 for q in b))
            for _ in range(count):
                ax, az = anchors[k % len(anchors)]; k += 1; cand = []; r = math.hypot(hw, hd)
                for i in range(600):
                    d = radius * math.sqrt(rnd.random()) * (.3 if i < 100 else .7 if i < 300 else 1.6); a = rnd.random() * math.tau
                    x, z = ax + d * math.cos(a), az + d * math.sin(a)
                    ring = [(x, z)] + [(x + (r + .4) * math.cos(t), z + (r + .4) * math.sin(t)) for t in (0, 1.57, 3.14, 4.71)]
                    if not any(road(px, pz) or wall(px, pz) for px, pz in ring): cand.append([round(x, 2), round(z, 2)])
                    if len(cand) >= 60: break
                if name == 'avtobus_bekati' or zone.startswith('stop_'):      # остановки ближе к дороге и лицом к ней
                    cand.sort(key=lambda c: ((rx - c[0]) ** 2 + (rz - c[1]) ** 2).min())
                turn = yaw + rnd.choice((0, 180)) if zone == 'bazar' else rnd.uniform(0, 360) if name in ('velosiped', 'karton_quti', 'xarid_savati', 'konus', 'sovga_qutisi', 'qand_tayoq', 'chamadon') else yaw + rnd.choice((0, 90, 180, -90))
                items.append({'n': name, 'zone': zone, 'hw': hw, 'hd': hd, 'yaw': round(turn, 1), 'c': cand})
    TMP.mkdir(parents=True, exist_ok=True); json.dump(items, open(TMP / 'street_in.json', 'w'))
    with godot.Lock():
        godot.run(['--headless', '--import'], 900)
        code, out = godot.run(['--headless', '-s', 'res://tools/port/place_street.gd'], 600)
    print('\n'.join(out[-8:]))
    got = json.load(open(TMP / 'street_out.json'))
    for q in got:
        if q.pop('face'):
            x, _, z = q['p']; i = ((rx - x) ** 2 + (rz - z) ** 2).argmin()
            q['yaw'] = round(math.degrees(math.atan2(-(rx[i] - x), -(rz[i] - z))), 1)
    f = DATA / 'objects.json'; rows = json.load(open(f, encoding='utf-8')) if f.exists() else []
    rows = [q for q in rows if q.get('by') != 'A1'] + got
    f.write_text('[\n' + ',\n'.join(json.dumps(q, ensure_ascii=False) for q in rows) + '\n]\n', encoding='utf-8')
    print('поставлено', len(got), 'из', len(items))


if __name__ == '__main__':
    for s in (sys.stdout, sys.stderr): s.reconfigure(encoding='utf-8', errors='replace')
    main()

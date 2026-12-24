"""Вид сверху куска города, без запуска игры (10-20 с): дома, дороги, сетка 50 м с метрами карты и всё из docs/plan6/life.
  python tools/port/zone_map.py x0 z0 x1 z1 файл.png [точек на метр, обычно 2]
Голубое: дороги машин в игре. Жёлтое: тротуары. Красное: ваши линии из файлов зон (roads толще, walks тоньше). Точки: синие жители, розовые предметы. Белые метки: магазины."""
import json, math, pathlib, sys
sys.path.insert(0, str(pathlib.Path(__file__).parent))
import numpy as np
from PIL import Image, ImageDraw
import cover, city_new
S = city_new.STUD; DATA = city_new.DATA if hasattr(city_new, 'DATA') else city_new.ROOT / 'assets/data'


def main():
    x0, z0, x1, z1 = map(float, sys.argv[1:5]); k = float(sys.argv[6]) if len(sys.argv) > 6 else 2.0
    if (x1 - x0) * k > 2400 or (z1 - z0) * k > 2400: raise SystemExit('Слишком большая картинка: возьми кусок меньше или масштаб мельче')
    A = cover.load()[0]; m = (A[:, 3] > x0 - 60) & (A[:, 3] < x1 + 60) & (A[:, 11] > z0 - 60) & (A[:, 11] < z1 + 60) | (np.abs(A[:, [0, 1, 2, 8, 9, 10]]).max(1) > 60); A = A[m]
    poly, area = cover.outline(A); top = A[:, 7] + np.abs(A[:, 4:7]).sum(1) / 2; order = np.argsort(top); P = (poly - [x0, z0]) * k; C = (cover.srgb(A[:, 12:15]) * 255).astype(int)
    im = Image.new('RGB', (int((x1 - x0) * k), int((z1 - z0) * k)), (90, 86, 78)); d = ImageDraw.Draw(im)
    for i in order.tolist():
        if area[i] * k * k > .6: d.polygon([tuple(q) for q in P[i]], fill=tuple(C[i].tolist()))
    pt = lambda x, z: ((x - x0) * k, (z - z0) * k)
    for name, ix, iz, col in (('foot_graph', 0, 2, (250, 220, 60)), ('road_graph', 0, 1, (0, 235, 255))):
        g = json.load(open(DATA / f'{name}.json', encoding='utf-8')); n = g['nodes']
        for l in g['links']:
            a, b = n[l[0] - 1], n[l[1] - 1]; p, q = (a[ix] * S, a[iz] * S), (b[ix] * S, b[iz] * S)
            if x0 - 50 < p[0] < x1 + 50 and z0 - 50 < p[1] < z1 + 50: d.line([pt(*p), pt(*q)], fill=col, width=2 if ix == 0 and iz == 1 else 1)
    for v in range(math.ceil(x0 / 50) * 50, int(x1) + 1, 50): d.line([pt(v, z0), pt(v, z1)], fill=(200, 0, 200)); d.rectangle([*pt(v, z0), pt(v, z0)[0] + 32, 12], fill=(255, 255, 255)); d.text((pt(v, z0)[0] + 2, 0), str(v), fill=(200, 0, 0))
    for v in range(math.ceil(z0 / 50) * 50, int(z1) + 1, 50): d.line([pt(x0, v), pt(x1, v)], fill=(200, 0, 200)); d.rectangle([0, pt(x0, v)[1], 32, pt(x0, v)[1] + 12], fill=(255, 255, 255)); d.text((2, pt(x0, v)[1]), str(v), fill=(200, 0, 0))
    for key, w in (('roads', 5), ('yards', 4), ('walks', 2)):
        for l in city_new.life(key): d.line([pt(*q[:2]) for q in l], fill=(255, 40, 40), width=w)
    for key, col in (('people', (30, 60, 255)), ('objects', (255, 90, 200))):
        for q in city_new.life(key): x, z = pt(*q['p']); d.ellipse([x - 4, z - 4, x + 4, z + 4], fill=col)
    places = json.load(open(DATA / 'places.json', encoding='utf-8'))
    for q in (places if isinstance(places, list) else places['places']):
        if q['id'].startswith('new_'): continue
        x, z = pt(q['x'] * S, q['z'] * S); a = math.radians(q['yaw']); d.ellipse([x - 5, z - 5, x + 5, z + 5], fill=(255, 255, 255)); d.line([(x, z), (x + 14 * math.sin(a), z + 14 * math.cos(a))], fill=(255, 255, 255), width=3); d.text((x + 7, z - 6), q['id'], fill=(255, 255, 255))
    im.save(sys.argv[5]); print(sys.argv[5], im.size)


if __name__ == '__main__':
    for s in (sys.stdout, sys.stderr): s.reconfigure(encoding='utf-8', errors='replace')
    main()

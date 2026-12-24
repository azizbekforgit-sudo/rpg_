#!/usr/bin/env python3
"""15 новых машин из inbox/cars: GLB → assets/cars, коробки/сиденья/колёса → car_parts.json.
Запускать после export_cars.py (тот переписывает car_parts.json целиком)."""
import json, pathlib, re, shutil, struct

ROOT = pathlib.Path(__file__).resolve().parents[2]
K = 1.08
HIP = 0.47  # enter.seat_top ставит таз на столько выше точки сиденья


def read(path):
    """узлы GLB: имя -> (низ, верх, центр узла), studs модели"""
    d = path.read_bytes()
    j = json.loads(d[20:20 + struct.unpack('<I', d[12:16])[0]])
    out = {}
    for n in j['nodes']:
        if 'mesh' not in n:
            continue
        at = n.get('translation', [0, 0, 0])
        acc = [j['accessors'][p['attributes']['POSITION']] for p in j['meshes'][n['mesh']]['primitives']]
        out[n['name']] = ([min(a['min'][i] for a in acc) + at[i] for i in range(3)],
                          [max(a['max'][i] for a in acc) + at[i] for i in range(3)], at)
    return out


def box(nodes, pattern):
    hit = [v for n, v in nodes.items() if re.search(pattern, n)]
    return [min(v[0][i] for v in hit) for i in range(3)], [max(v[1][i] for v in hit) for i in range(3)]


r3 = lambda v: [round(float(x), 3) for x in v]
file = ROOT / 'assets/data/car_parts.json'
cars = json.loads(file.read_text(encoding='utf-8'))
folders = sorted(p for p in (ROOT / 'inbox/cars').iterdir() if p.is_dir())
for folder in folders:
    key = folder.name
    nodes = read(folder / f'{key}.glb')
    shutil.copyfile(folder / f'{key}.glb', ROOT / f'assets/cars/{key}.glb')
    text = (folder / 'PASSPORT.md').read_text(encoding='utf-8')
    radius = float(re.search(r'радиус колеса ([\d,]+)', text).group(1).replace(',', '.'))
    places = re.search(r'^Места.*?:\s*водитель(.*)$', text, re.M).group(1)
    seats = [[float(x.replace(',', '.')) for x in m.split(';')] for m in re.findall(r'\(([^)]*;[^)]*)\)', places)]

    body = box(nodes, r'Body_Paint$')
    glass = box(nodes, r'Body_Glass$')
    hood = box(nodes, r'Hood_Paint$')
    centre = (radius + 1.0) * K          # как у старых: центр чуть ниже оси + 1 stud
    belt = hood[1][1] * K                # линия капота: верх нижней коробки
    roof = body[1][1] * K
    low = 2 * centre - belt
    chassis = [(body[1][0] - body[0][0]) * K, belt - low, (body[1][2] - body[0][2]) * K]
    front, back = glass[0][2] * K, max(glass[1][2], body[1][2] - 2.0 if roof - belt > 2.6 else glass[1][2]) * K
    cabin = {'pos': r3([0, (roof + belt) / 2 - centre, (front + back) / 2]),
             'size': r3([(glass[1][0] - glass[0][0]) * K * 0.92, roof - belt, back - front - 1.0])}
    out = {'chassis': r3(chassis), 'cabin': [cabin], 'seats': [], 'wheels': {}}
    for i, (x, y, z) in enumerate(seats):
        out['seats'].append({'driver': i == 0, 'pos': r3([x * K, y * K - HIP - centre, z * K])})
    for name, (_, _, at) in nodes.items():
        m = re.search(r'Tyre_([FR][LR])$', name)
        if m:
            out['wheels'][m.group(1)] = {'pos': r3([at[0] * K, at[1] * K - centre, at[2] * K]), 'radius': round(radius * K, 3)}
    d = out['seats'][0]['pos']
    out['eye'] = r3([d[0], min(d[1] + 3.4, roof - centre - 0.45), d[2] + 0.5])
    assert len(out['wheels']) == 4 and out['seats'], (key, out)
    cars[key] = out
    print(key, out['chassis'], 'мест', len(seats), 'крыша', round(roof, 2))
file.write_text(json.dumps(cars, ensure_ascii=False, indent=1), encoding='utf-8')
print('машин:', len(cars))

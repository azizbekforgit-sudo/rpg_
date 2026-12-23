#!/usr/bin/env python3
"""Коробки, сиденья и колёса 15 машин из старой карты → assets/data/car_parts.json.
Всё в studs относительно центра Chassis, вперёд = -Z, масштаб 1.08 уже учтён.
Старые файлы только читаются."""
import collections, json, pathlib, re, sys
import numpy as np
ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools/port'))
from rbxl import Place

OLD = pathlib.Path('C:/Users/ASUS/Desktop/navoi-gta')
P = Place(str(OLD / 'tools/push/out/game_fix.rbxl'))
kids = collections.defaultdict(list)
for r in range(len(P.par)):
    if P.par[r] >= 0 and P.kind[r]:
        kids[int(P.par[r])].append(r)
size, cf = {}, {}
for cn in ('Part', 'MeshPart', 'Seat', 'VehicleSeat'):
    if P.has(cn, 'CFrame'):
        R, pos = P.get(cn, 'CFrame')
        s = P.get(cn, 'size' if P.has(cn, 'size') else 'Size')
        for k, r in enumerate(P.refs(cn).tolist()):
            size[r], cf[r] = s[k], (R[k], pos[k])

eyes = {} # атрибут Eye водительского кресла (CarCamera берёт его ×1.08)
for cn in ('Seat', 'VehicleSeat'):
    if P.has(cn, 'AttributesSerialize'):
        for k, r in enumerate(P.refs(cn).tolist()):
            a = P.get(cn, 'AttributesSerialize')[k]
            a = a.encode('latin-1') if isinstance(a, str) else bytes(a)
            i = a.find(b'\x03\x00\x00\x00Eye\x11')
            if i >= 0:
                eyes[r] = np.frombuffer(a[i + 8:i + 20], '<f4') * 1.08

r3 = lambda v: [round(float(x), 3) for x in v]
models = {P.path(m): m for m in P.refs('Model').tolist()}


def template(path):
    parts = [c for c in kids[models[path]] if c in cf]
    chassis = next(c for c in parts if P.name(c) == 'Chassis')
    R, c = cf[chassis]
    local = lambda p: R.T @ (cf[p][1] - c)
    out = {'chassis': r3(size[chassis]), 'cabin': [], 'seats': [], 'wheels': {}}
    for p in parts:
        n = P.name(p)
        if n == 'CabinCollider':
            out['cabin'].append({'pos': r3(local(p)), 'size': r3(size[p])})
        elif n in ('DriverSeat', 'PassengerSeat', 'Seat'):
            out['seats'].append({'driver': n != 'PassengerSeat', 'pos': r3(local(p))})
            if n == 'DriverSeat' and p in eyes:
                out['eye'] = r3(eyes[p])
        else:
            m = re.fullmatch(r'\w*?(?:Tyre|^Wheel)_([FRM][LR])', n)
            if m:
                out['wheels'][m.group(1)] = {'pos': r3(local(p)), 'radius': round(float(size[p][1]) / 2, 3)}
    out['seats'].sort(key=lambda s: (not s['driver'], -s['pos'][2] < -1, s['pos'][0]))
    return out


def built(key, glb_wheels):
    """4 машины, которые старая игра собирала кодом: числа из CarBuild_<id>.luau"""
    text = (OLD / f'src/server/Story/CarBuild_{key}.luau').read_text(encoding='utf-8')
    num = r'(-?[\d.]+)'
    vec = rf'Vector3\.new\({num}, {num}, {num}\)'
    f = lambda g: np.array([float(x) for x in g]) * 1.08
    m = re.search(rf'"Chassis", {vec}, {vec}', text)
    csize, centre = f(m.groups()[:3]), f(m.groups()[3:])
    out = {'chassis': r3(csize), 'cabin': [], 'seats': [], 'wheels': {}}
    for m in re.finditer(rf'"CabinCollider", {vec}, {vec}', text):
        out['cabin'].append({'pos': r3(f(m.groups()[3:]) - centre), 'size': r3(f(m.groups()[:3]))})
    y = float(re.search(r'helper\(class, name, Vector3\.new\([^)]*\), Vector3\.new\(x, ([\d.]+), z\)\)', text).group(1))
    for m in re.finditer(rf'addSeat\("(\w+)", "(\w+)", {num}, {num}', text):
        pos = f((m.group(3), y, m.group(4))) - centre
        out['seats'].append({'driver': m.group(2) == 'DriverSeat', 'pos': r3(pos)})
    eye_y = re.search(r'SetAttribute\("Eye", Vector3\.new\(x, ([\d.]+) - ([\d.]+), eyeZ\)\)', text)
    seat = re.search(rf'addSeat\("\w+", "DriverSeat", {num}, {num}, {num}', text)
    out['eye'] = r3(f((seat.group(1), float(eye_y.group(1)) - float(eye_y.group(2)), seat.group(3))))
    radius = float(re.search(r'"Skid", Vector3\.new\(([\d.]+)', text).group(1)) / 2
    # середина осей в старой системе земли: ground = середина + back * k
    shift = -float(re.search(r'local ground = .*back \* (-?[\d.]+)', text).group(1))
    mid = (glb_wheels['FL'][2] + glb_wheels['RL'][2]) / 2
    for tag, g in glb_wheels.items():
        pos = np.array([g[0], radius, g[2] - mid + shift]) * 1.08 - centre
        out['wheels'][tag] = {'pos': r3(pos), 'radius': round(radius * 1.08, 3)}
    return out


def glb_wheels(key):
    import struct
    d = (ROOT / f'assets/cars/{key}.glb').read_bytes()
    n = struct.unpack('<I', d[12:16])[0]
    out = {}
    for node in json.loads(d[20:20 + n])['nodes']:
        m = re.fullmatch(r'\w*?Tyre_([FRM][LR])', node.get('name', ''))
        if m:
            out[m.group(1)] = node['translation']
    return out


fleet = json.loads((ROOT / 'assets/data/fleet.json').read_text(encoding='utf-8'))
cars = {}
for key in fleet['Order']:
    path = 'ServerStorage/CarTemplates/' + fleet['Cars'][key]['Model']
    cars[key] = template(path) if path in models else built(key, glb_wheels(key))
cars['gentra'] = template('Workspace/Gentra')
# gentra.fbx без материалов: цвета деталей берём из старой карты
colours = {}
for r in kids[models['Workspace/Gentra']]:
    if P.kind[r] == 'MeshPart':
        rgb = P.get('MeshPart', 'Color3uint8')[P.idx[r]]
        clear = float(P.get('MeshPart', 'Transparency')[P.idx[r]])
        colours[P.name(r)] = [int(v) for v in rgb] + [round(clear, 2)]
cars['gentra']['colours'] = colours
# у этих деталей в Roblox были текстуры из облака (SurfaceAppearance), в проекте их нет:
# плоские цвета по рендеру assets/vehicles/gentra/renders/game_hero.png
for part, rgb in {'Body': (232, 233, 235), 'Door_Body': (232, 233, 235), 'Interior': (52, 52, 56),
                  'Lights': (200, 206, 214), 'Wheel_FL': (34, 34, 36), 'Wheel_FR': (34, 34, 36),
                  'Wheel_RL': (34, 34, 36), 'Wheel_RR': (34, 34, 36)}.items():
    colours[part] = [*rgb, 0.0]
for key, c in cars.items():
    assert len(c['wheels']) >= 4, (key, c['wheels'])
    assert any(s['driver'] for s in c['seats']), key
(ROOT / 'assets/data/car_parts.json').write_text(json.dumps(cars, ensure_ascii=False, indent=1), encoding='utf-8')
print('машин:', len(cars))
for key, c in cars.items():
    d = next(s for s in c['seats'] if s['driver'])
    print(key, c['chassis'], 'колёса', sorted(c['wheels']), c['wheels']['FL']['pos'], 'водитель', d['pos'], 'мест', len(c['seats']))

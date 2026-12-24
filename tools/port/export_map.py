#!/usr/bin/env python3
"""Карта Навои из .rbxl в куски для Godot. Roblox Studio не нужен.
  python tools/port/export_map.py <game_fix.rbxl> <папка проекта Godot>
Пишет assets/map/*.nvm (куски 64 м), index.json и report.json (сверка: сколько деталей было и сколько ушло)."""
import json, pathlib, struct, sys, collections, time
import numpy as np
for _s in (sys.stdout, sys.stderr): _s.reconfigure(encoding='utf-8', errors='replace')
sys.path.insert(0, str(pathlib.Path(__file__).parent))
from rbxl import Place
import green, landmarks, city_new

STUD = 1 / 3.571          # метров в одном studs
CHUNK = 64.0              # метров
BIG = 60.0                # деталь длиннее: в общий кусок, он загружен всегда
SKIP = {'CityLight'}      # облегчённая копия ext_s10, иначе район рисуется дважды
CLASS = {288: 'neon', 512: 'wood', 528: 'wood', 1088: 'metal', 1040: 'metal', 1056: 'metal', 1280: 'grass', 1284: 'grass', 1312: 'fabric',
         1376: 'asphalt', 1360: 'ground', 1344: 'ground', 1568: 'glass', 784: 'stone', 800: 'stone', 816: 'stone', 832: 'stone', 836: 'stone', 848: 'stone',
         880: 'stone', 912: 'stone', 2310: 'stone'}   # остальное: plastic
CLASSES = ['plastic', 'neon', 'wood', 'metal', 'grass', 'fabric', 'asphalt', 'ground', 'glass', 'stone']
BLOCK, CYL, BALL, WEDGE = range(4)

def main(src, out):
    t0 = time.time(); p = Place(src); out = pathlib.Path(out) / 'assets' / 'map'; out.mkdir(parents=True, exist_ok=True)
    for f in out.glob('*.nvm'): f.unlink()
    ws = int(p.refs('Workspace')[0]); kids = collections.defaultdict(list)
    for c, q in zip(p.child.tolist(), p.parent.tolist()): kids[q].append(c)
    mp = next(k for k in kids[ws] if p.name(k) == 'Map')
    keep = np.zeros(len(p.par), bool); area = np.full(len(p.par), -1)
    names = []
    for k in kids[mp]:
        names.append(p.name(k))
        st = [k]
        while st:
            x = st.pop(); keep[x] = names[-1] not in SKIP; area[x] = len(names) - 1; st += kids.get(x, [])
    cols = collections.defaultdict(list); rep = {'source': {}, 'areas': {}}
    for cn in ('Part', 'WedgePart'):
        r = p.refs(cn); m = keep[r]; R, pos = p.get(cn, 'CFrame'); size = p.get(cn, 'size')
        shape = np.full(len(r), WEDGE) if cn == 'WedgePart' else np.array([BALL, BLOCK, CYL])[p.get(cn, 'shape')]
        cols['R'].append(R[m]); cols['pos'].append(pos[m]); cols['size'].append(size[m]); cols['shape'].append(shape[m]); cols['ref'].append(r[m])
        cols['rgb'].append(p.get(cn, 'Color3uint8')[m]); cols['mat'].append(p.get(cn, 'Material')[m]); cols['tr'].append(p.get(cn, 'Transparency')[m]); cols['cc'].append(p.get(cn, 'CanCollide')[m])
        rep['source'][cn] = int(m.sum())
    d = {k: np.concatenate(v) for k, v in cols.items()}; n = len(d['pos'])
    for i, a in enumerate(names): rep['areas'][a] = int((area[d['ref']] == i).sum())
    removed = green.build(p, d['ref'], d['shape'], d['mat'], d['rgb'], d['size'].astype(np.float64), d['R'], d['pos'].astype(np.float64),
                          pathlib.Path(__file__).resolve().parents[2] / 'assets' / 'data', out)   # деревья рисуем новыми моделями
    removed |= landmarks.mask(p, d['ref'], d['pos']); landmarks.trim(out)   # старые ЦУМ, Фарход и спорт: вместо них новые модели
    pos = d['pos'] * STUD; size = d['size'].astype(np.float64) * STUD; R = d['R']; sh = d['shape']
    size[sh == BALL] = size[sh == BALL].min(1, keepdims=True)
    c = sh == CYL; size[c, 1:] = size[c, 1:].min(1, keepdims=True)
    # под центром лежат плиты земли и бетона на одной высоте: мерцают. Бетон на 3 см ниже, подложку на 6
    slab = (d['mat'] == 816) & (d['size'][:, 0] > 900) & (d['size'][:, 2] > 900)
    pos[slab, 1] -= np.where(d['size'][slab, 0] > 1500, 0.06, 0.03)
    # новые места города: старое под ними убрать, новое добавить к деталям карты
    drop, fresh, new_extra = city_new.prepare(p, d['ref'], R, pos, size, d['tr']); city_new.trim(out)
    removed |= drop; gone = set(d['ref'][removed].tolist())
    R = np.concatenate([R, fresh['R']]); pos = np.concatenate([pos, fresh['pos']]); size = np.concatenate([size, fresh['size']]); sh = np.concatenate([sh, fresh['shape']])
    for k in ('mat', 'rgb', 'tr', 'cc'): d[k] = np.concatenate([d[k], fresh[k].astype(d[k].dtype)])
    removed = np.concatenate([removed, np.zeros(len(fresh['pos']), bool)]); n = len(pos); rep['added'] = len(fresh['pos'])
    mx = size.max(1); srgb = d['rgb'] / 255.0
    lin = np.where(srgb <= 0.04045, srgb / 12.92, ((srgb + 0.055) / 1.055) ** 2.4)
    cls = np.array([CLASSES.index(CLASS.get(int(x), 'plastic')) for x in range(2400)])[d['mat']]
    glassy = (d['tr'] > 0.02) & (cls != CLASSES.index('neon')); cls[glassy] = CLASSES.index('glass')
    lod = np.where(mx >= 3.0, 0, np.where(mx >= 0.9, 1, 2))
    ch = np.floor(pos[:, [0, 2]] / CHUNK).astype(int); big = mx > BIG
    order = np.lexsort((lod, cls, sh, ch[:, 1], ch[:, 0], ~big))
    key = np.column_stack([np.where(big, 9999, ch[:, 0]), np.where(big, 9999, ch[:, 1])])
    # свет и вывески
    extra = collections.defaultdict(lambda: {'lights': [], 'signs': []})
    P = {}
    for cn in ('Part',):
        RR, PP = p.get(cn, 'CFrame'); P[cn] = (RR, PP, p.get(cn, 'size'))
    def place(ref):
        while ref != -1 and p.kind[ref] != 'Part': ref = int(p.par[ref])
        if ref == -1 or not keep[ref] or ref in gone: return None
        i = p.idx[ref]; return P['Part'][0][i], P['Part'][1][i] * STUD, P['Part'][2][i] * STUD
    def ck(q): return '%d_%d' % (int(np.floor(q[0] / CHUNK)), int(np.floor(q[2] / CHUNK)))
    FACE = {0: (1, 0, 0), 1: (0, 1, 0), 2: (0, 0, 1), 3: (-1, 0, 0), 4: (0, -1, 0), 5: (0, 0, -1)}
    for cn in ('SpotLight', 'PointLight', 'SurfaceLight'):
        col, br, rg = p.get(cn, 'Color'), p.get(cn, 'Brightness'), p.get(cn, 'Range')
        face = p.get(cn, 'Face') if p.has(cn, 'Face') else None
        for k, ref in enumerate(p.refs(cn).tolist()):
            a = place(ref)
            if a is None: continue
            dirv = (a[0] @ np.array(FACE[int(face[k])])).round(3).tolist() if face is not None else None
            extra[ck(a[1])]['lights'].append({'kind': cn, 'pos': a[1].round(3).tolist(), 'dir': dirv, 'color': col[k].round(3).tolist(), 'energy': round(float(br[k]), 2), 'range': round(float(rg[k]) * STUD, 2)})
    tx, tc = p.get('TextLabel', 'Text'), p.get('TextLabel', 'TextColor3')
    bg, bt = p.get('TextLabel', 'BackgroundColor3'), p.get('TextLabel', 'BackgroundTransparency')
    for k, ref in enumerate(p.refs('TextLabel').tolist()):
        a = place(ref); g = int(p.par[ref])
        while g != -1 and p.kind[g] != 'SurfaceGui': g = int(p.par[g])
        if a is None or g == -1 or landmarks.old(p, ref): continue
        f = np.array(FACE[int(p.get('SurfaceGui', 'Face')[p.idx[g]])]) ; nrm = a[0] @ f; ax = int(np.abs(f).argmax())
        w, h = (a[2][2], a[2][1]) if ax == 0 else (a[2][0], a[2][2]) if ax == 1 else (a[2][0], a[2][1])
        up = a[0] @ (np.array([0, 1, 0]) if ax != 1 else np.array([0, 0, -1]))
        extra[ck(a[1])]['signs'].append({'text': tx[k].decode('utf8', 'replace'), 'pos': (a[1] + nrm * (a[2][ax] / 2 + 0.01)).round(3).tolist(), 'normal': nrm.round(4).tolist(), 'up': up.round(4).tolist(),
            'w': round(float(w), 3), 'h': round(float(h), 3), 'color': tc[k].round(3).tolist()})
        if bt[k] < 0.5: extra[ck(a[1])]['signs'][-1]['bg'] = bg[k].round(3).tolist()   # фон щита
    for what, rows in new_extra.items():
        for q in rows: extra[ck(q['pos'])][what].append(q)
    # куски
    ko = key[order]; cut = np.flatnonzero(np.any(ko[1:] != ko[:-1], 1)) + 1; index, vis, col = {}, 0, 0
    for part in np.split(order, cut):
        part = part[~removed[part]]
        if not len(part): continue
        kx, kz = key[part[0]]; name = 'big' if kx == 9999 else '%d_%d' % (kx, kz)
        org = np.zeros(3) if name == 'big' else np.array([kx * CHUNK, 0, kz * CHUNK])
        body = bytearray(); groups = 0
        v = part[d['tr'][part] < 0.99]
        g = np.column_stack([sh[v], cls[v], lod[v]])
        for idx in (np.split(v, np.flatnonzero(np.any(g[1:] != g[:-1], 1)) + 1) if len(v) else []):
            B = R[idx] * size[idx][:, None, :]          # столбцы базиса умножены на размер
            a = np.zeros((len(idx), 16), '<f4'); q = pos[idx] - org
            for row in range(3): a[:, row * 4:row * 4 + 3] = B[:, row, :]; a[:, row * 4 + 3] = q[:, row]
            a[:, 12:15] = lin[idx]; a[:, 15] = 1 - d['tr'][idx]
            body += struct.pack('<4I', int(sh[idx[0]]), int(cls[idx[0]]), int(lod[idx[0]]), len(idx)) + a.tobytes(); groups += 1; vis += len(idx)
        k = part[d['cc'][part] & (mx[part] >= 0.25) & ~((sh[part] == BALL) & (cls[part] == CLASSES.index('grass')))]
        low = pos[k][:, 1] - size[k].min(1) / 2; k = k[(low < 6) | (mx[k] >= 3)]
        s = np.zeros((len(k), 16), '<f4'); q = pos[k] - org
        for row in range(3): s[:, row * 4:row * 4 + 3] = R[k][:, row, :]; s[:, row * 4 + 3] = q[:, row]
        s[:, 12:15] = size[k]; s[:, 15] = sh[k]; col += len(k)
        (out / f'{name}.nvm').write_bytes(b'NVM1' + struct.pack('<2I', groups, len(k)) + bytes(body) + s.tobytes())
        index[name] = len(part)
    json.dump({'chunk': CHUNK, 'classes': CLASSES, 'chunks': index}, open(out / 'index.json', 'w', encoding='utf-8'))
    green.relamp(extra)   # свет фонарей переносим в новые плафоны
    json.dump(extra, open(out / 'extra.json', 'w', encoding='utf-8'), ensure_ascii=False)
    rep.update(total=n, replaced=int(removed.sum()), visible=vis, invisible=int(((d['tr'] >= .99) & ~removed).sum()), solid=col, chunks=len(index), big=int(big.sum()), lights=sum(len(x['lights']) for x in extra.values()),
               signs=sum(len(x['signs']) for x in extra.values()), megabytes=round(sum(f.stat().st_size for f in out.glob('*.nvm')) / 1e6, 1), seconds=round(time.time() - t0, 1),
               ok=bool(vis + int(((d['tr'] >= .99) & ~removed).sum()) + int(removed.sum()) == n == sum(index.values()) + int(removed.sum())))
    json.dump(rep, open(out / 'report.json', 'w', encoding='utf-8'), ensure_ascii=False, indent=1); print(json.dumps(rep, ensure_ascii=False, indent=1))
    if not rep['ok']: raise SystemExit('ОШИБКА: часть деталей потерялась')

if __name__ == '__main__':
    if len(sys.argv) != 3: raise SystemExit(__doc__)
    main(sys.argv[1], sys.argv[2])

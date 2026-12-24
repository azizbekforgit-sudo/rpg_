"""Новые предметы и жители из inbox в игру. Повторный запуск безопасен: python tools/port/new_things.py"""
import json, pathlib, shutil, sys
ROOT = pathlib.Path(__file__).resolve().parents[2]
WEAPONS = {'ajdar', 'boron', 'burgut', 'chaqmoq', 'lochin', 'momaqaldiroq', 'mushak', 'qoplon', 'sher', 'yulduz'}   # отдельная работа


def read(p): return json.load(open(p, encoding='utf-8'))
def save(p, d, **k): json.dump(d, open(p, 'w', encoding='utf-8'), ensure_ascii=False, **k)


def props():
    info = {}
    for f in (ROOT / 'inbox').glob('_info_*/objects.json'): info.update({o['name']: o['collision_boxes'] for o in read(f)['objects']})
    for f in (ROOT / 'inbox').glob('_info_*/manifest.json'): info.update({o['name']: o['collision_boxes'] for o in read(f)['items'] if o['type'] == 'prop'})
    out = ROOT / 'assets/props/new'; out.mkdir(parents=True, exist_ok=True); n = 0
    for f in sorted((ROOT / 'inbox/props').glob('*/*.glb')):
        if f.stem in WEAPONS or f.stem == 'farhod_haykali': continue
        if not (out / f.name).exists() or (out / f.name).stat().st_size != f.stat().st_size: shutil.copy2(f, out / f.name)
        n += 1
    save(ROOT / 'assets/data/object_info.json', info, separators=(',', ':'))
    if not (ROOT / 'assets/data/objects.json').exists(): save(ROOT / 'assets/data/objects.json', [])
    print('Предметов в игре:', n, '| без коробок:', sorted(f.stem for f in out.glob('*.glb') if f.stem not in info))


def people():
    f = ROOT / 'assets/people/people.json'; d = read(f); have = {p['key'] for p in d.values()}; new = 0
    for q in sorted((ROOT / 'inbox/people').glob('*/*.json')):
        p = read(q)
        if p['key'] in have: continue
        d[str(len(d) + 1)] = p; new += 1
    save(f, d, separators=(',', ':')); print('Жителей добавлено:', new, 'всего:', len(d))


if __name__ == '__main__':
    for s in (sys.stdout, sys.stderr): s.reconfigure(encoding='utf-8', errors='replace')
    props(); people()

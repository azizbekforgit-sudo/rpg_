#!/usr/bin/env python3
"""92 жителя из src/shared/Npc в assets/people/people.json.
  python tools/port/export_people.py <navoi-gta> <проект Godot>"""
import json, pathlib, re, sys
for _s in (sys.stdout, sys.stderr): _s.reconfigure(encoding='utf-8', errors='replace')
sys.path.insert(0, str(pathlib.Path(__file__).parent))
from lua2json import load
src, out = pathlib.Path(sys.argv[1]) / 'src/shared/Npc', pathlib.Path(sys.argv[2]) / 'assets/people'
cat = {int(m[1]): dict(name=m[3], key=m[2], role=m[4], stat=m[5], height=float(m[6])) for m in re.finditer(
    r'\{ id = (\d+), key = "([^"]*)", name = "([^"]*)", role = "([^"]*)", stat = "([^"]*)", height = ([\d.]+)', (src / 'NpcCatalog.luau').read_text(encoding='utf8'))}
people = {}
for f in sorted((src / 'Models').glob('Part*.luau')):
    d = load(f); pal = d['palette']
    m = d['models']; m = {str(i + 1): x for i, x in enumerate(m)} if isinstance(m, list) else m
    for i, x in m.items():
        if int(i) not in cat: continue
        c = {k: pal[x[k] - 1] for k in ('skin', 'torso', 'larm', 'rarm', 'lleg', 'rleg')}
        people[i] = {**cat[int(i)], **c, 'details': [q[:8] + [pal[q[8] - 1]] + q[9:] for q in x['details']]}
out.mkdir(parents=True, exist_ok=True); json.dump(people, open(out / 'people.json', 'w', encoding='utf8'), ensure_ascii=False, separators=(',', ':'))
print('в каталоге', len(cat), 'собрано', len(people), 'нет:', sorted(set(cat) - set(map(int, people))))

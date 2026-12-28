#!/usr/bin/env python3
"""Проверка целей прохожих (план 21, задача 21), игру не запускает.
  python tools/port/goals_check.py        GOALS_OK или список ошибок и код 1
Цель стоит на узле тротуара; из 200 случайных узлов есть путь до ближней цели каждого вида; все причины и виды есть в словах; у каждой причины есть место."""
import collections, json, math, random, re, sys
import goals as G

STUB = 60       # PIECE в foot_graph.gd: на меньших кусках тротуара люди не появляются
WHY = re.compile(r'^\t(\w+) = \{kind = "(\w+)", tags = \[([^\]]*)\], hours = \[(\d+), (\d+)\]', re.M)


def reasons():
    """{причина: (вид, [tag], с, до)} из словаря WHY в npc_life.gd"""
    text = (G.ROOT / 'scripts/people/npc_life.gd').read_text(encoding='utf-8'); body = text[text.index('const WHY := {'):]; body = body[:body.index('\n}')]
    out = {m[1]: (m[2], re.findall(r'"(\w+)"', m[3]), int(m[4]), int(m[5])) for m in WHY.finditer(body)}
    assert len(out) == body.count('kind = "'), 'строка WHY написана не по образцу'; return out


def lines(bad, talk, part, key, n, place=False):
    rows = talk.get(part, {}).get(key)
    if not isinstance(rows, list) or len(rows) < n: bad.append(f'слова: {part}/{key} меньше {n}'); return
    for r in rows:
        if len(r) != 2 or not all(isinstance(t, str) and t.strip() for t in r): bad.append(f'слова: {part}/{key} пустая строка {r}'); continue
        if ('{place}' in r[0]) != ('{place}' in r[1]): bad.append(f'слова: {part}/{key} место только в одном языке: {r}')
        if re.search('[а-яёА-ЯЁ]', r[0]): bad.append(f'слова: {part}/{key} кириллица в узбекском: {r[0]}')
    if place and not any('{place}' in r[0] for r in rows): bad.append(f'слова: {part}/{key} нигде нет места')


def main():
    bad = []; rows = G.read(G.OUT); foot = G.Foot(); foot.join(G.read(G.LINKS)); why = reasons()
    pos = {}; home = {}
    for i in foot.live: pos[round(foot.pos[i][0], 2), round(foot.pos[i][2], 2)] = i
    ids = collections.Counter(g['id'] for g in rows); bad += [f'номер {k} у {n} целей' for k, n in ids.items() if n > 1]
    for g in rows:
        if g['kind'] not in G.KINDS: bad.append(f"{g['id']}: неизвестный вид {g['kind']}")
        i = pos.get((g['x'], g['z'])); home[g['id']] = i
        if i is None: bad.append(f"{g['id']} {g['ru']}: не на тротуаре ({g['x']}, {g['z']})")
        elif foot.part[i] != 1: bad.append(f"{g['id']} {g['ru']}: на отрезанном куске тротуара")
        if 'at' in g and math.dist(g['at'], (g['x'], g['z'])) > G.REACH + 1: bad.append(f"{g['id']} {g['ru']}: дверь дальше {G.REACH} м от тротуара")
    by = collections.defaultdict(set); tags = collections.Counter()
    for g in rows: by[g['kind']].add(foot.part[home[g['id']]] if home[g['id']] else 0); tags[g['kind'], g['tag']] += 1
    rng = random.Random(21); lost = collections.Counter(); far = 0
    for i in rng.sample(foot.live, 200):
        if foot.part[i] != 1 and foot.sizes[foot.part[i] - 1] < STUB: far += 1; continue      # огрызок тропинки: люди там не появляются (people.gd)
        for k in G.KINDS:
            if foot.part[i] not in by[k]: lost[k] += 1
    bad += [f'нет пути до вида {k} из {n} узлов из 200' for k, n in lost.items()]
    for k, (kind, tag, a, b) in why.items():
        if not (sum(tags[kind, t] for t in tag) if tag else len(by[kind])): bad.append(f'причина {k}: в городе нет места {kind} {tag}')
        for t in tag:
            if not tags[kind, t]: bad.append(f'причина {k}: нет ни одного {kind}/{t}')
        h = G.HOURS.get(kind)
        if h and (b <= h[0] or a >= h[1]): bad.append(f'причина {k}: в её часы закрыто')
    if len(why) < 30: bad.append(f'причин {len(why)}, нужно 30')
    f = G.DATA / 'npc_goal_talk.json'; talk = G.read(f) if f.exists() else {}
    if not talk: bad.append('нет npc_goal_talk.json')
    for k in G.KINDS: lines(bad, talk, 'go', k, 4, True); lines(bad, talk, 'from', k, 2)
    for k in why: lines(bad, talk, 'why', k, 2)
    for k in set(talk.get('why', {})) - set(why): bad.append(f'слова: лишняя причина {k}')
    lines(bad, {'bye': {'bye': talk.get('bye', [])}}, 'bye', 'bye', 6)
    empty, cells = G.empty(rows); bad += [f'клетка {c}: целей рядом {n}' for c, n, _ in empty]
    print(f'целей {len(rows)}, причин {len(why)}, клеток {cells}, узлов на огрызках из 200: {far}')
    print('\n'.join(bad) if bad else 'GOALS_OK'); return bool(bad)


if __name__ == '__main__': sys.exit(main())

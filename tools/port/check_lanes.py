#!/usr/bin/env python3
"""Машины и бордюры: середины полос (через 1 м) и дуги поворотов так, как их строит scripts/cars/traffic_core.gd.
  python tools/port/check_lanes.py [другой road_graph.json] [--all]
Ошибка: середина ближе 0,95 м к краю проезжей части или на острове (street.pkl: road уже без med).
Числа полос и дуг повторяют traffic_core.gd: поменял там, поменяй здесь. Код 1, если на больших дорогах не 0."""
import json, math, pathlib, pickle, sys, collections
for _s in (sys.stdout, sys.stderr): _s.reconfigure(encoding='utf-8', errors='replace')
import numpy as np, shapely

ROOT = pathlib.Path(__file__).resolve().parents[2]
M = 1 / 0.28                 # studs в метре, как TrafficCore.M
LEN, BODY = 16.0, 7.0        # studs, traffic_core.gd
LINE_ROOM = 1.0 * M
END_ROOM = 11.0
EDGE = .95                   # м


class Graph:
    def __init__(self, path):
        data = json.load(open(path, encoding='utf-8'))
        self.nodes = [None] + [(np.array(n[:2], float), []) for n in data['nodes']]
        self.links = [None]
        for l in data['links']:
            i = len(self.links); a, b = int(l[0]), int(l[1])
            d = self.nodes[b][0] - self.nodes[a][0]
            self.links.append(dict(a=a, b=b, fwd=int(l[2]), back=int(l[3]), w=float(l[4]), median=float(l[5]), speed=int(l[6]), len=float(np.hypot(*d))))
            self.nodes[a][1].append(i); self.nodes[b][1].append(i)
        walls = json.load(open(ROOT / 'assets/data/road_blocks.json', encoding='utf-8')).get('walls', [])
        self.walled = {int(w[0]) for w in walls}
        sig = json.load(open(ROOT / 'assets/data/signals.json', encoding='utf-8'))
        self.stop = {(int(w['link']), int(w['dir'])): float(w['stop']) for j in sig['junctions'] for w in j['ways']}

    def count(self, link, d):
        return self.links[link]['fwd' if d > 0 else 'back']

    def ends(self, link, d):
        l = self.links[link]
        return (l['a'], l['b']) if d > 0 else (l['b'], l['a'])

    def narrow(self, link):
        l = self.links[link]
        return max(l['fwd'], l['back']) < 2 and l['speed'] == 0

    def lane_point(self, link, d, i, t):
        """RoadGraph.lane_point: точка и направление, studs (x, z)"""
        l = self.links[link]; s, e = (self.nodes[n][0] for n in self.ends(link, d))
        u = (e - s) / max(l['len'], 1e-6); right = np.array([-u[1], u[0]])
        if l['back'] == 0:
            off = (i - .5 - l['fwd'] / 2) * l['w']
        elif l['fwd'] == 0:
            off = (i - .5 - l['back'] / 2) * l['w']
        else:
            off = l['median'] / 2 + (i - .5) * l['w'] - d * (l['fwd'] - l['back']) * l['w'] / 2
        return s + (e - s) * t + right * off, u

    def setback(self, node, link):
        links = self.nodes[node][1]
        if not any(k != link and k not in self.walled and ((o['a'] == node and o['fwd'] > 0) or (o['b'] == node and o['back'] > 0)) for k in links for o in (self.links[k],)):
            return min(END_ROOM, self.links[link]['len'] * .45)
        if len(links) < 3:
            return 0.0
        half = max((((o['fwd'] + o['back']) * o['w'] / 2 + o['median'] / 2) for k in links if k != link for o in (self.links[k],)), default=0.0)
        return min(half + 3.0, self.links[link]['len'] * .45)

    def span(self, link, d):
        """[начало, длина] полосы без перекрёстков (TrafficCore._span со светофорами)"""
        e = self.ends(link, d); full = self.links[link]['len']
        a = self.setback(e[0], link); b = self.setback(e[1], link)
        line = self.stop.get((link, d), 0.0) * M
        if line > 0:
            b = min(line + LEN / 2, full - 1.0); a = min(a, max(0.0, full - b - 1.0))
        elif len(self.nodes[e[1]][1]) >= 3:
            b = min(b - 3.0 + LINE_ROOM + LEN / 2, full * .45)
        return a, max(1.0, full - a - b)

    def lane_pos(self, link, d, i, s):
        l = self.links[link]
        p, u = self.lane_point(link, d, i, (self.span(link, d)[0] + s) / max(l['len'], 1e-6))
        if l['w'] < BODY and l['fwd'] > 0 and l['back'] > 0:
            p = p + np.array([-u[1], u[0]]) * ((BODY - l['w']) / 2)
        return p, u

    def exits(self, link, d):
        to = self.ends(link, d)[1]; out = []
        for k in self.nodes[to][1]:
            o = self.links[k]
            if k == link or k in self.walled:
                continue
            if o['a'] == to and o['fwd'] > 0:
                out.append((k, 1))
            elif o['b'] == to and o['back'] > 0:
                out.append((k, -1))
        if not out and self.count(link, -d) > 0:
            out = [(link, -d)]
        return out

    def turn(self, link, d, i, to, td):
        """дуга TrafficCore._make_turn с полосы на полосу"""
        u = self.lane_point(link, d, i, 1.0)[1]; v = self.lane_point(to, td, 1, 0.0)[1]
        cross = u[0] * v[1] - u[1] * v[0]
        side = 0 if float(u @ v) > .7 else (1 if cross > 0 else -1)
        n = self.count(to, td); j = n if side == 1 else (1 if side == -1 else min(i, n))
        p0, u0 = self.lane_pos(link, d, i, self.span(link, d)[1]); p2, u2 = self.lane_pos(to, td, j, 0.0)
        cross = u0[0] * u2[1] - u0[1] * u2[0]; p1 = (p0 + p2) * .5
        if float(u0 @ u2) < -.9:
            p1 = p1 + u0 * 14.0
        elif abs(cross) > .2:
            r = p2 - p0; k = (r[0] * u2[1] - r[1] * u2[0]) / cross
            if 0 < k < 140:
                p1 = p0 + u0 * k
        return j, p0, p1, p2


def check(path):
    G = Graph(path)
    street = pickle.load(open(ROOT / 'tools/port/streets_lib/cache/street.pkl', 'rb'))
    inner = street['road'].buffer(-EDGE); shapely.prepare(inner)
    keys, pts = [], []
    for link in range(1, len(G.links)):
        if link in G.walled:
            continue
        for d in (1, -1):
            for i in range(1, G.count(link, d) + 1):
                length = G.span(link, d)[1]
                for s in np.linspace(0, length, int(length / M) + 2):
                    keys.append(('lane', link, d, i)); pts.append(G.lane_pos(link, d, i, s)[0])
                for to, td in G.exits(link, d):
                    j, p0, p1, p2 = G.turn(link, d, i, to, td)
                    rough = np.hypot(*(p1 - p0)) + np.hypot(*(p2 - p1))
                    for t in np.linspace(0, 1, int(rough / M) + 2):
                        keys.append(('arc', link, d, i, to, td, j)); pts.append(p0 * (1 - t) ** 2 + p1 * (2 * (1 - t) * t) + p2 * t * t)
    xz = np.array(pts) / M
    bad = collections.OrderedDict()
    for k in np.flatnonzero(~shapely.contains_xy(inner, xz[:, 0], xz[:, 1])):
        bad.setdefault(keys[k], []).append(xz[k])
    return G, len(set(keys)), bad


def big(G, key):
    return not G.narrow(key[1]) and (key[0] == 'lane' or not G.narrow(key[4]))


def main():
    args = [a for a in sys.argv[1:] if a != '--all']
    G, total, bad = check(args[0] if args else ROOT / 'assets/data/road_graph.json')
    count = collections.Counter((k[0], big(G, k)) for k in bad)
    print(f'полос и дуг: {total}; с ошибкой: {len(bad)}')
    print(f'большие дороги: полосы {count["lane", True]}, дуги {count["arc", True]}; дворы и узкие: полосы {count["lane", False]}, дуги {count["arc", False]}')
    main_ = sorted((k for k in bad if big(G, k)), key=lambda k: -len(bad[k]))
    for k in (main_ if '--all' in sys.argv else main_[:20]):
        p = bad[k][len(bad[k]) // 2]
        what = f'связь {k[1] - 1} полоса {k[2] * k[3]}' if k[0] == 'lane' else f'дуга {k[1] - 1}({k[2] * k[3]}) -> {k[4] - 1}({k[5] * k[6]})'
        print(f'  {what}: x {p[0]:.1f} z {p[1]:.1f}, точек {len(bad[k])}')
    if main_:
        raise SystemExit(1)
    print('LANES_OK')


if __name__ == '__main__':
    main()

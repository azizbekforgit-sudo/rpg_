#!/usr/bin/env python3
"""Дороги Навои как на спутнике 2026 года (план 17): без зелёной полосы посередине, шире, встречные полосы разделяет белая линия.
  python tools/port/roads2026.py      правит assets/data/road_graph.json и ширину зебр в signals.json. Повторный запуск ничего не меняет.
Замер: 74 места на 9 снимках Google © 2026. d: расстояние между осями встречных полос на карте, полотно выходит d + 9,5 м.
widths(): где край асфальта у каждой связи. Его читает streets.py. Сами оси дорог не двигаются: они сняты с карты и лежат верно."""
import collections, json, math, pathlib, sys
import numpy as np
for _s in (sys.stdout, sys.stderr): _s.reconfigure(encoding='utf-8', errors='replace')
ROOT = pathlib.Path(__file__).resolve().parents[2]; DATA = ROOT / 'assets/data'; S = .28
JOIN = 14.5          # м: оси встречных дальше друг от друга: это две разные дороги
WIDE = 9.3           # м: с такого расстояния между осями в каждую сторону три полосы
BIG = (9.5, 15., 24.); SMALL = (6.5, 11., 15.)     # полотно = d + a, не уже b, не шире c: улицы и проспекты; малые улицы (по полосе в сторону)
TWO = {2: 9.6, 1: 9.0, 0: 0.}                      # двусторонняя одной линией, не уже: большая, средняя
HOME = 7.6; SIDE = .45                             # жилая улица; прибавка к дворовому проезду с каждой стороны
LANE = 3.5                                         # ШНҚ 2.07.06-24: 3,0-3,5 м


def twins(N, L):
    """связь -> (расстояние до встречной оси, +1 встречная слева по ходу / -1 справа, номер встречной)"""
    idx = [i for i, l in enumerate(L) if l[6] >= 1 and (l[2] == 0) != (l[3] == 0)]
    if not idx: return {}
    A = np.array([N[L[i][0] - 1] for i in idx]); B = np.array([N[L[i][1] - 1] for i in idx])
    back = np.array([L[i][2] == 0 for i in idx]); A[back], B[back] = B[back].copy(), A[back].copy()
    D = B - A; ln = np.hypot(*D.T); D = D / np.maximum(ln, 1e-6)[:, None]; M = (A + B) / 2; out = {}
    for k, i in enumerate(idx):
        if ln[k] < .3: continue
        d = D[k]; left = np.array([d[1], -d[0]]); v = M - M[k]; s = v @ left; t = np.abs(v @ d)
        ok = (D @ d < -.94) & (t < (ln + ln[k]) / 2 + 1) & (np.abs(s) > 2.5) & (np.abs(s) < JOIN)
        if ok.any():
            j = np.flatnonzero(ok)[np.argmin(np.abs(s[ok]))]; out[i] = (float(abs(s[j])), 1 if s[j] > 0 else -1, idx[j])
    # короткий кусок у перекрёстка без пары: как у соседа по той же улице
    at = collections.defaultdict(list)
    for i in idx:
        for e in L[i][:2]: at[e].append(i)
    kd = {i: D[k] for k, i in enumerate(idx)}; lk = {i: ln[k] for k, i in enumerate(idx)}
    for _ in range(4):
        add = {}
        for i in idx:
            if i in out or lk[i] > 40: continue
            near = [j for e in L[i][:2] for j in at[e] if j in out and kd[i] @ kd[j] > .97 and L[j][9] == L[i][9]]
            if near: add[i] = out[near[0]]
        if not add: break
        out.update(add)
    return out


def streets_of(N, L, T):
    """одинаковое d на всю улицу, пока она не сузилась больше чем на 1,5 м: иначе линии разметки прыгают на каждом стыке"""
    head = {}; at = collections.defaultdict(list)
    for i in T:
        e = N[L[i][1] - 1] - N[L[i][0] - 1]; head[i] = e / max(math.hypot(*e), 1e-6) * (1 if L[i][2] else -1)
        for n in L[i][:2]: at[n].append(i)
    near = lambda i: [j for n in L[i][:2] for j in at[n] if j != i and head[i] @ head[j] > .9]
    d = {i: T[i][0] for i in T}
    for _ in range(12): d = {i: float(np.median([d[i], *[d[j] for j in near(i)]])) for i in T}      # выбросы у перекрёстков
    seen, out = set(), {}
    for i in sorted(T, key=lambda i: d[i]):
        if i in seen: continue
        part, todo = [i], [i]; seen.add(i)
        while todo:
            for j in near(todo.pop()):
                if j not in seen and abs(d[j] - d[i]) < 1.5 and (d[j] >= WIDE) == (d[i] >= WIDE): seen.add(j); part.append(j); todo.append(j)
        low = float(np.percentile([d[j] for j in part], 25))
        for j in part: out[j] = low
    return out


def widths(N, L):
    """по каждой связи (влево, вправо) от оси до края асфальта, м, по направлению a -> b"""
    T = twins(N, L); out = []
    for i, l in enumerate(L):
        n = l[2] + l[3]; half = (n * l[4] + l[5]) * S / 2
        if i in T:
            d, side = T[i][:2]; a, lo, hi = BIG if n >= 2 else SMALL; W = min(max(d + a, lo), hi)
            inner, outer = d / 2 + .3, max(W / 2 - d / 2, half)
            pair = (inner, outer) if side > 0 else (outer, inner)      # по ходу движения
            out.append(pair if l[2] else pair[::-1]); continue
        if l[6] >= 1 and l[2] and l[3]: half = max(half + .5, (HOME if l[9] == 'residential' else TWO[int(l[6])]) / 2)
        elif l[6] >= 1: half += 1.
        else: half += SIDE
        out.append((half, half))
    return out


# Ошибка 11: у этих мест середина полосы машин ближе 0,95 м к бордюру (check_lanes.py). Узлы и связи найдены по месту, м.
NARROW = [((461.87, -228.76), (499.47, -242.94), 2.75), ((543.71, -260.02), (576.8, -272.89), 2.75),
          ((574.78, -284.81), (540.51, -270.85), 3.0), ((1904.08, 3234.49), (1889.39, 3210.24), 3.0)]
NUDGE = [((-79.2, -1713.84), (-1.4, .54)), ((-604.34, -1276.06), (-.56, .22)), ((778.28, -1065.24), (.56, -.22)), ((574.78, -284.81), (-.23, -.56)),
         ((540.51, -270.85), (-.23, -.56)), ((510.62, -247.17), (-.54, -1.4)), ((543.71, -260.02), (-.54, -1.4)), ((-871.76, -80.84), (-.84, .33)),
         ((1320.04, 568.36), (-1.11, -.45)), ((2858.67, 627.0), (.33, -1.17)), ((551.75, 1278.16), (1.07, -.54)), ((562.55, 1299.46), (1.07, -.54)),
         ((1411.01, 2412.4), (-1.34, -.66)), ((1343.77, 2547.29), (-.27, -.13)), ((1456.89, 2542.79), (-.59, -1.38)), ((1488.61, 2529.2), (-.21, -.56)),
         ((1811.49, 3011.36), (-.56, .22)), ((1904.08, 3234.49), (-1.28, .78)), ((1889.39, 3210.24), (-1.28, .78))]


def fit(g):
    """сужает полосы и сдвигает узлы по спискам выше. Повторно ничего не меняет: сдвинутый узел на старом месте уже не находится"""
    at = {(round(n[0] * S, 2), round(n[1] * S, 2)): i for i, n in enumerate(g['nodes'], 1)}
    done = 0
    for a, b, w in NARROW:
        for l in g['links']:
            if (l[0], l[1]) == (at.get(a), at.get(b)) and l[4] * S > w + .01: l[4] = round(w / S, 3); done += 1
    for p, (dx, dz) in NUDGE:
        if p in at: n = g['nodes'][at[p] - 1]; n[0] = round(n[0] + dx / S, 3); n[1] = round(n[1] + dz / S, 3); done += 1
    return done


def main():
    f = DATA / 'road_graph.json'; g = json.load(open(f, encoding='utf-8')); L = g['links']; N = np.array(g['nodes'])[:, :2] * S; stat = collections.Counter()
    if g.get('roads') != 2026:
        T = twins(N, L); street = streets_of(N, L, T)
        for i, l in enumerate(L):
            n = l[2] + l[3]
            if l[6] < 2 or n < 2: continue
            if i in T:
                d = street[i]; now = l[4] * S; k = 3 if d >= WIDE and (now > 2.95 or n > 2) else 2
                w = min(LANE, max((d / 2 - .2) * 2 / k, 2.75)); w = min(w, max(now, w if n > k else 0)) if now < 2.95 else w
                if (n, round(now, 2)) != (k, round(w, 2)): stat[f'{n} полосы по {now:.1f} м -> {k}'] += 1
                l[2], l[3], l[5] = (k, 0, 0.) if l[2] else (0, k, 0.); l[4] = round(w / S, 3)
            elif n == 4 and l[9].startswith('primary') and l[2] and l[3]:
                l[2] = l[3] = 3; l[4] = round(min(l[4] * S, 3.3) / S, 3); l[5] = 0.; stat['проспект одной линией: 3 + 3'] += 1
        g['roads'] = 2026; stat['записано'] += 1
    moved = fit(g)
    if stat or moved:
        json.dump(g, open(f, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
        N = np.array(g['nodes'])[:, :2] * S
    print('полосы', dict(stat), '| подогнано под бордюр', moved)
    # зебра от бордюра до бордюра
    W = widths(N, L); f = DATA / 'signals.json'; sg = json.load(open(f, encoding='utf-8')); M = np.array([(N[l[0] - 1] + N[l[1] - 1]) / 2 for l in L]); fixed = 0
    for z in sg['zebras']:
        c = np.array(z[:2]); r = np.array([math.cos(z[2]), -math.sin(z[2])]); best = None
        for i in np.flatnonzero(np.hypot(*(M - c).T) < 160):
            a, b = N[L[i][0] - 1], N[L[i][1] - 1]; e = b - a; n = math.hypot(*e)
            if n < .3 or abs(e @ r) / n > .35: continue
            t = float(np.clip((c - a) @ e / n ** 2, 0, 1)); q = a + e * t; dist = math.hypot(*(c - q)) + (0 if 0 < t < 1 else .5)
            if dist < 9 and (best is None or dist < best[0]): best = (dist, i, q, e / n)
        if not best: continue
        _, i, q, u = best; right = np.array([-u[1], u[0]]); a, b = W[i]; p = q + right * (b - a) / 2 + u * ((c - q) @ u); w = a + b
        if math.hypot(*(p - c)) > .05 or abs(w - z[3]) > .05: z[0], z[1], z[3] = round(float(p[0]), 2), round(float(p[1]), 2), round(w, 2); fixed += 1
    json.dump(sg, open(f, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':')); print('зебр от бордюра до бордюра', fixed, 'из', len(sg['zebras']))


if __name__ == '__main__': main()

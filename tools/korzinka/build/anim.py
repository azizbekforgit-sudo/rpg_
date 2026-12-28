"""Клипы магазина: руки приходят в нужную точку (метры от ступней, лицо в -z). Углы как в Pose: плечо +X вперёд, порядок XYZ."""
import json, sys, numpy as np
from scipy.optimize import minimize
K = 1.75 / 5.1
def E(d):
    a, b, c = np.radians(d); cx, sx, cy, sy, cz, sz = np.cos(a), np.sin(a), np.cos(b), np.sin(b), np.cos(c), np.sin(c)
    return np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]]) @ np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]]) @ np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]])
def hand(side, waist, sh, el, y=0.):
    s = -1 if side == 'L' else 1; W = E(waist); S = E(sh); L = E(el); p = np.array([0, 2.4 + y, 0]) + W @ (np.array([s * 1., 1.1, 0]) + S @ (np.array([s * .5, -.35, 0]) + L @ np.array([0, -1.05, 0]))); return p * K
def arm(side, target, waist=(0, 0, 0), y=0., bend=30):
    s = -1 if side == 'L' else 1; t = np.array(target, float)
    f = lambda v: 60 * np.sum((hand(side, waist, v[:3], (v[3], 0, 0), y) - t) ** 2) + 2e-6 * (v[1] ** 2 + 1.3 * v[2] ** 2) + 1e-6 * (v[3] - bend) ** 2
    best = min((minimize(f, x0, bounds=[(-40, 175), (-70, 70), (-45, 45), (4, 135)], method='L-BFGS-B') for x0 in ([50, 0, 0, bend], [90, s * 20, 0, 20], [30, 0, 0, 90])), key=lambda r: r.fun); v = best.x
    return [round(float(q), 1) for q in v[:3]], [round(float(v[3]), 1), 0, 0], float(np.linalg.norm(hand(side, waist, v[:3], (v[3], 0, 0), y) - t))
def pose(R=None, L=None, waist=(0, 0, 0), neck=(0, 0, 0), y=0., legs=None, bend=30):
    p = {'Waist': list(waist), 'Neck': list(neck)}; e = []
    for s, n, t in (('R', 'Right', R), ('L', 'Left', L)):
        if t is not None: a, b, d = arm(s, t, waist, y, bend); p[n + 'Shoulder'] = a; p[n + 'Elbow'] = b; e.append(round(d, 3))
    if legs: p.update(legs)
    if y: p['y'] = y
    return p, e
CR = dict(LeftHip=[62, 0, -4], RightHip=[30, 0, 6], LeftKnee=[-78, 0, 0], RightKnee=[-70, 0, 0], LeftAnkle=[16, 0, 0], RightAnkle=[40, 0, 0])
rest = pose((.52, .72, -.05), (-.52, .72, -.05))[0]
C = {}; err = {}
def clip(name, length, frames, loop=False, upper=False, events=None):
    C[name] = dict(len=length, loop=loop, upper=upper, keys=[], events=events or {}); 
    for t, (p, e) in frames: C[name]['keys'].append([t, p]); err.setdefault(name, []).append(e)
cartin = lambda z=-.62: pose((.12, 1.02, z), (-.25, 1.05, -.46), (-14, 0, 0), (-12, 0, 0))
grip = pose((.27, 1.05, -.46), (-.27, 1.05, -.46), (-5, 0, 0), (0, 0, 0), bend=60)
clip('push_cart', 1.0, [(0, grip), (1.0, grip)], loop=True, upper=True)
for n, tgt, w, y, legs in (('take_high', (.12, 1.62, -.50), (0, 8, 0), 0, None), ('take_mid', (.14, 1.12, -.58), (-10, 8, 0), 0, None), ('take_low', (.14, .52, -.62), (-42, 8, 0), -.75, CR)):
    look = {'take_high': (12, 0, 0), 'take_mid': (-6, 0, 0), 'take_low': (-4, 0, 0)}[n]; go = pose(tgt, (-.27, 1.05, -.40) if y == 0 else (-.3, .7, -.4), w, look, y, legs)
    clip(n, 1.1, [(0, (rest, [])), (.38, go), (.55, go), (.95, pose((.16, 1.0, -.36), (-.45, .75, -.1), (-4, 0, 0), (-14, 0, 0))), (1.1, pose((.16, 1.0, -.36), (-.45, .75, -.1), (-2, 0, 0), (-10, 0, 0)))], events=dict(grab=.5))
clip('to_cart', .7, [(0, pose((.16, 1.0, -.36), (-.45, .75, -.1), (-2, 0, 0), (-10, 0, 0))), (.28, pose((.1, 1.12, -.6), (-.4, .8, -.2), (-10, 0, 0), (-16, 0, 0))), (.45, pose((.1, .92, -.56), (-.35, .85, -.25), (-24, 0, 0), (-14, 0, 0))), (.7, (rest, []))], events=dict(drop=.45))
clip('to_basket', .6, [(0, pose((.16, 1.0, -.36), (-.42, .8, -.3), (-2, 0, 0), (-10, 0, 0))), (.3, pose((-.22, .86, -.42), (-.42, .8, -.3), (-14, 18, 0), (-18, 20, 0))), (.6, (rest, []))], events=dict(drop=.32))
clip('put_belt', .9, [(0, (rest, [])), (.25, pose((.5, .85, -.38), (-.4, .8, -.2), (-18, -26, 0), (-14, -18, 0))), (.6, pose((.0, 1.05, -.62), (-.3, .95, -.4), (-14, 4, 0), (-16, 0, 0))), (.72, pose((.0, .98, -.62), (-.3, .95, -.4), (-18, 4, 0), (-16, 0, 0))), (.9, (rest, []))], events=dict(grab=.25, drop=.72))
clip('scan', .85, [(0, pose((.42, 1.02, -.44), (-.2, 1.0, -.46), (-8, -10, 0), (-16, -14, 0))), (.12, pose((.42, .98, -.48), (-.1, 1.0, -.48), (-10, -12, 0), (-18, -16, 0))), (.4, pose((.06, 1.06, -.52), (-.12, 1.04, -.5), (-8, 0, 0), (-18, 0, 0))), (.6, pose((.1, 1.02, -.48), (-.42, .99, -.46), (-10, 14, 0), (-16, 14, 0))), (.85, pose((.42, 1.02, -.44), (-.2, 1.0, -.46), (-8, -10, 0), (-16, -14, 0)))], loop=True, events=dict(grab=.12, beep=.4, drop=.62))
clip('cashier_idle', 3.0, [(0, pose((.24, 1.0, -.44), (-.24, 1.0, -.44), (-3, 0, 0), (-4, 0, 0), bend=70)), (1.5, pose((.24, 1.01, -.43), (-.24, 1.01, -.43), (-1.5, 0, 0), (-2, 6, 0), bend=70)), (3.0, pose((.24, 1.0, -.44), (-.24, 1.0, -.44), (-3, 0, 0), (-4, 0, 0), bend=70))], loop=True)
clip('pay_card', 1.6, [(0, (rest, [])), (.3, pose((.4, .75, .06), (-.45, .72, -.05), (0, -8, 0), (-10, 0, 0))), (.7, pose((.08, 1.16, -.58), (-.45, .72, -.05), (-6, 6, 0), (-8, 0, 0))), (1.2, pose((.08, 1.14, -.60), (-.45, .72, -.05), (-6, 6, 0), (-8, 0, 0))), (1.6, (rest, []))], events=dict(beep=.9))
clip('pack_bag', .7, [(0, (rest, [])), (.25, pose((.25, .98, -.56), (-.3, 1.0, -.42), (-16, -10, 0), (-18, 0, 0))), (.5, pose((-.02, 1.08, -.5), (-.2, 1.05, -.46), (-10, 6, 0), (-18, 0, 0))), (.7, (rest, []))], events=dict(grab=.25, drop=.52))
clip('carry_basket', 1.0, [(0, pose(None, (-.46, .80, -.16), bend=40)), (1.0, pose(None, (-.46, .80, -.16), bend=40))], loop=True, upper=True)
clip('carry_bag', 1.0, [(0, pose((.55, .68, -.02), bend=8)), (1.0, pose((.55, .68, -.02), bend=8))], loop=True, upper=True)
clip('bread_shovel', 2.4, [(0, pose((.25, 1.0, -.4), (-.1, 1.0, -.55), (-8, 0, 0), (-8, 0, 0))), (.8, pose((.15, 1.05, -.6), (-.1, 1.05, -.62), (-26, 0, 0), (-10, 0, 0))), (1.4, pose((.15, 1.05, -.6), (-.1, 1.05, -.62), (-24, 0, 0), (-10, 0, 0))), (2.4, pose((.25, 1.0, -.4), (-.1, 1.0, -.55), (-8, 0, 0), (-8, 0, 0)))], loop=True)
clip('chop', .6, [(0, pose((.15, 1.3, -.42), (-.2, .98, -.48), (-10, 0, 0), (-20, 0, 0))), (.18, pose((.12, 1.0, -.52), (-.2, .98, -.48), (-16, 0, 0), (-22, 0, 0))), (.6, pose((.15, 1.3, -.42), (-.2, .98, -.48), (-10, 0, 0), (-20, 0, 0)))], loop=True, events=dict(hit=.18))
if __name__ == '__main__':
    json.dump(dict(note='градусы, порядок XYZ, как в pose.gd; y: таз в единицах скелета; upper: только верх тела, ноги идут сами', clips=C), open(sys.argv[1], 'w'), separators=(',', ':')); print({k: v for k, v in err.items() if any(x > .05 for e in v for x in e)})

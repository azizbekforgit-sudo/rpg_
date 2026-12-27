#!/usr/bin/env python3
"""План 14: светофор-арка -> assets/props/new/svetofor_arka_{1,2,3}.glb (короткая, средняя, длинная). Нужен trimesh.
Лицо в -Z, низ столба на 0, дорога в сторону +X. Узлы для игры: LampRed, LampYellow, LampGreen (ближний), LampRed2, LampYellow2, LampGreen2 (дальний), Digits (центр табло)."""
import math, pathlib, numpy as np, trimesh
from trimesh.transformations import translation_matrix as T, rotation_matrix as RM
OUT = pathlib.Path(__file__).resolve().parents[1] / 'assets/props/new'
MIDDLE = {1: 3.0, 2: 4.6, 3: 7.9}   # м от столба до середины табло
TOP = 7.3; HEAD = 6.5; K = 1.32              # м: балка и середина светофоров; низ светофора 5,2 м; K: во сколько раз блок крупнее настоящего, проезжает и грузовик
def mat(n, c, m=0.0, r=.8): return trimesh.visual.TextureVisuals(material=trimesh.visual.material.PBRMaterial(name=n, baseColorFactor=[*c, 255], metallicFactor=m, roughnessFactor=r))
COL = {'Pole': ((176, 180, 184), .55, .4), 'Case': ((20, 21, 23), 0, .8), 'Rim': ((236, 238, 240), 0, .6), 'Screen': ((5, 5, 6), 0, .25)}
class Model:
    def __init__(s): s.sc = trimesh.Scene(); s.parts = {k: [] for k in COL}
    def box(s, p, size, at): m = trimesh.creation.box(size); m.apply_translation(at); s.parts[p].append(m)
    def pipe(s, pts, r0, r1, n=12):
        """труба по точкам, сужается от r0 к r1"""
        pts = np.array(pts, float); k = len(pts); v = []; f = []
        for i, p in enumerate(pts):
            d = pts[min(i+1, k-1)]-pts[max(i-1, 0)]; d /= np.linalg.norm(d); a = np.array([0, 0, 1.0]); b = np.cross(d, a); r = r0+(r1-r0)*i/(k-1)
            for q in range(n): t = 2*math.pi*q/n; v.append(p+(a*math.cos(t)+b*math.sin(t))*r)
        for i in range(k-1):
            for q in range(n): a = i*n+q; b = i*n+(q+1) % n; f += [[a, b, a+n], [b, b+n, a+n]]
        for e, o in ((0, 1), (k-1, -1)): c = len(v); v.append(pts[e]); f += [[c, e*n+(q+1) % n, e*n+q][::o] for q in range(n)]
        m = trimesh.Trimesh(v, f, process=False); trimesh.repair.fix_normals(m); s.parts['Pole'].append(m)
    def hood(s, x, y, z, r, deep):
        n = 12; v = []; f = []
        for i in range(n+1):
            a = math.pi*(i/n)*1.1-math.pi*.05
            for rr in (r, r+.02):
                for zz in (z, z-deep): v.append([x+math.cos(a)*rr, y+math.sin(a)*rr, zz])
        for i in range(n):
            a = i*4; b = a+4
            for p, q in ((0, 1), (3, 2), (1, 3), (2, 0)): f += [[a+p, a+q, b+q], [a+p, b+q, b+p]]
        s.parts['Case'].append(trimesh.Trimesh(v, f+[t[::-1] for t in f], process=False))
    def head(s, x, end):
        q = lambda *v: [a*K for a in v]
        s.box('Rim', q(.86, 2.02, .03), [x, HEAD, -.12]); s.box('Case', q(.78, 1.94, .04), [x, HEAD, -.15]); s.box('Case', q(.58, 1.78, .22), [x, HEAD, -.29])
        for n, y, c in (('LampRed', .57, (80, 14, 12)), ('LampYellow', 0, (80, 62, 12)), ('LampGreen', -.57, (12, 62, 32))):
            m = trimesh.creation.cylinder(.235*K, .014, sections=28); m.visual = mat(n+end, c); s.sc.add_geometry(m, node_name=n+end, geom_name=n+end, transform=T([x, HEAD+y*K, -.445])); s.hood(x, HEAD+y*K, -.435, .25*K, .28)
    def save(s, name, digits):
        for p, m in s.parts.items():
            g = trimesh.util.concatenate(m); g.unmerge_vertices(); c = COL[p]; g.visual = mat(p, *c); s.sc.add_geometry(g, node_name=p, geom_name=p)
        s.sc.graph.update(frame_to='Digits', matrix=T(digits)); OUT.mkdir(parents=True, exist_ok=True); (OUT/name).write_bytes(s.sc.export(file_type='glb')); print(name, sum(len(g.faces) for g in s.sc.geometry.values()), 'треугольников')
def arka(size):
    m = Model(); c = MIDDLE[size]; side = 1.18*K; tip = c+side+.3; R = 1.5
    m.box('Pole', [.6, .08, .6], [0, .04, 0]); m.pipe([[0, 0, 0], [0, .9, 0]], .2, .2)
    bend = [[R-R*math.cos(a), TOP-R+R*math.sin(a), 0] for a in np.linspace(0, math.pi/2, 9)]   # полуарка
    m.pipe([[0, .8, 0]]+bend, .15, .12); m.pipe([[R, TOP, 0], [tip, TOP+.12, 0]], .12, .075)
    m.pipe([[.02, TOP-2.7, 0], [R+.75, TOP, 0]], .05, .05)   # диагональная распорка
    for x in (c-side, c, c+side): m.box('Pole', [.09, .8, .09], [x, TOP-.32, -.03])
    m.head(c-side, ''); m.head(c+side, '2')
    m.box('Rim', [1.36*K, 1.2*K, .03], [c, HEAD, -.12]); m.box('Case', [1.3*K, 1.14*K, .27], [c, HEAD, -.26]); m.box('Screen', [1.2*K, 1.04*K, .01], [c, HEAD, -.4])
    m.save(f'svetofor_arka_{size}.glb', [c, HEAD, -.41])
if __name__ == '__main__': [arka(i) for i in MIDDLE]

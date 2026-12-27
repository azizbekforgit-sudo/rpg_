#!/usr/bin/env python3
"""План 13: модели светофоров -> assets/props/new/svetofor_mashina.glb и svetofor_piyoda.glb. Нужен trimesh. Лицо в -Z, низ на 0.
Узлы, которые красит игра: LampRed, LampYellow, LampGreen; WalkRed, WalkGreen. Digits: пустой узел, центр экрана табло."""
import math, pathlib, numpy as np, trimesh
from trimesh.transformations import translation_matrix as T, rotation_matrix as RM
OUT = pathlib.Path(__file__).resolve().parents[1] / 'assets/props/new'
def mat(n, c, m=0.0, r=.8): return trimesh.visual.TextureVisuals(material=trimesh.visual.material.PBRMaterial(name=n, baseColorFactor=[*c, 255], metallicFactor=m, roughnessFactor=r))
GREY = lambda: mat('Pole', (150, 153, 156), .6, .45); BLACK = lambda: mat('Case', (22, 23, 25)); GLASS = lambda: mat('Screen', (6, 6, 7), 0, .25)
class Model:
    def __init__(s): s.sc = trimesh.Scene(); s.parts = {'Pole': [], 'Case': [], 'Screen': []}
    def box(s, p, size, at): m = trimesh.creation.box(size); m.apply_translation(at); s.parts[p].append(m)
    def tube(s, p, r, h, y, x=0, z=0, n=14): m = trimesh.creation.cylinder(r, h, sections=n); m.apply_transform(RM(math.pi/2, [1, 0, 0])); m.apply_translation([x, y+h/2, z]); s.parts[p].append(m)
    def hood(s, x, y, z, r, deep):   # козырёк: верхняя половина трубы
        n = 10; v = []; f = []
        for i in range(n+1):
            a = math.pi*(i/n)*1.1-math.pi*.05
            for rr in (r, r+.012):
                for zz in (z, z-deep): v.append([x+math.cos(a)*rr, y+math.sin(a)*rr, zz])
        for i in range(n):
            a = i*4; b = a+4
            for p, q in ((0, 1), (3, 2), (1, 3), (2, 0)): f += [[a+p, a+q, b+q], [a+p, b+q, b+p]]
        s.parts['Case'].append(trimesh.Trimesh(v, f+[t[::-1] for t in f], process=False))
    def node(s, name, mesh, at, colour):
        mesh.visual = mat(name, colour); s.sc.add_geometry(mesh, node_name=name, geom_name=name, transform=T(at))
    def save(s, name, digits):
        for p, m in s.parts.items():
            g = trimesh.util.concatenate(m); g.unmerge_vertices(); g.visual = {'Pole': GREY, 'Case': BLACK, 'Screen': GLASS}[p](); s.sc.add_geometry(g, node_name=p, geom_name=p)
        s.sc.graph.update(frame_to='Digits', matrix=T(digits)); OUT.mkdir(parents=True, exist_ok=True); (OUT/name).write_bytes(s.sc.export(file_type='glb')); print(name, sum(len(g.faces) for g in s.sc.geometry.values()), 'треугольников')
def disc(r): m = trimesh.creation.cylinder(r, .012, sections=20); return m
def man(walk):
    """человечек: стоит или идёт"""
    def limb(a, b, w):
        d = np.subtract(b, a); L = np.hypot(*d); m = trimesh.creation.box([w, L+w*.6, .012]); m.apply_transform(RM(-math.atan2(d[0], d[1]), [0, 0, 1])); m.apply_translation([(a[0]+b[0])/2, (a[1]+b[1])/2, 0]); return m
    h = trimesh.creation.cylinder(.026, .012, sections=14); h.apply_translation([0, .095, 0]); p = [h]
    p += [limb((0, .055), (0, -.015), .05)]
    p += [limb((0, -.02), (.05, -.1), .024), limb((0, -.02), (-.045, -.1), .024), limb((0, .05), (.055, .0), .018), limb((0, .05), (-.05, .005), .018)] if walk else [limb((.014, -.02), (.014, -.105), .022), limb((-.014, -.02), (-.014, -.105), .022), limb((.034, .05), (.036, -.015), .016), limb((-.034, .05), (-.036, -.015), .016)]
    return trimesh.util.concatenate(p)
def car():
    m = Model(); m.tube('Pole', .11, .25, 0); m.tube('Pole', .06, 4.2, 0)
    m.box('Case', [.36, 1.08, .2], [0, 3.32, -.17]); m.box('Case', [.46, .36, .2], [0, 4.06, -.17]); m.box('Screen', [.41, .31, .01], [0, 4.06, -.273])
    for y in (2.75, 3.85): m.box('Pole', [.05, .05, .14], [0, y, -.06])
    for n, y, c in (('LampRed', 3.66, (90, 16, 14)), ('LampYellow', 3.32, (90, 70, 14)), ('LampGreen', 2.98, (14, 70, 36))): m.node(n, disc(.125), [0, y, -.276], c); m.hood(0, y, -.27, .135, .16)
    m.save('svetofor_mashina.glb', [0, 4.06, -.283])
def foot():
    m = Model(); m.tube('Pole', .09, .2, 0); m.tube('Pole', .045, 2.95, 0)
    m.box('Case', [.3, .6, .16], [0, 2.42, -.13]); m.box('Case', [.3, .24, .16], [0, 2.86, -.13]); m.box('Screen', [.26, .2, .01], [0, 2.86, -.213])
    for n, y, w, c in (('WalkRed', 2.56, False, (90, 16, 14)), ('WalkGreen', 2.28, True, (14, 70, 36))): m.box('Screen', [.25, .25, .01], [0, y, -.213]); m.node(n, man(w), [0, y, -.224], c)
    m.save('svetofor_piyoda.glb', [0, 2.86, -.223])
if __name__ == '__main__': car(); foot()

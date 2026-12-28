"""Маленький набор: сетки с цветом вершин, атлас, запись GLB. Метры, Y вверх, цвета sRGB 0..255."""
import json, math, struct, numpy as np
from PIL import Image, ImageDraw, ImageFont
import trimesh, shapely
from shapely.geometry import Polygon
from fontTools.ttLib import TTFont
from fontTools.pens.recordingPen import DecomposingRecordingPen

F = '/usr/share/fonts/truetype/google-fonts/'
BOLD = F + 'Poppins-Bold.ttf'
def font(size, path=BOLD): return ImageFont.truetype(path, size)
def lin(c):
    c = np.asarray(c, float) / 255
    return np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4)

class Atlas:
    """полки: картинки кладутся рядами; после pack() uv(name) даёт прямоугольник"""
    def __init__(s, size=2048): s.n = size; s.im = {}; s.at = {}
    def add(s, name, im): s.im[name] = im.convert('RGB'); return name
    def pack(s):
        out = Image.new('RGB', (s.n, s.n), (255, 255, 255)); x = y = h = 0; g = 4
        s.im['white'] = Image.new('RGB', (24, 24), (255, 255, 255))
        for k, im in sorted(s.im.items(), key=lambda q: -q[1].height):
            w, hh = im.size
            if x + w + 2 * g > s.n: x = 0; y += h; h = 0
            assert y + hh + 2 * g <= s.n, ('атлас полон', k)
            big = Image.new('RGB', (w + 2 * g, hh + 2 * g)); big.paste(im.resize((w + 2 * g, hh + 2 * g)), (0, 0)); big.paste(im, (g, g))
            out.paste(big, (x, y)); s.at[k] = ((x + g) / s.n, (y + g) / s.n, (x + g + w) / s.n, (y + g + hh) / s.n)
            x += w + 2 * g; h = max(h, hh + 2 * g)
        s.used = (y + h) / s.n; return out
    def uv(s, name): return s.at[name]

A = Atlas()

class Mesh:
    """материалы: store (атлас × цвет), metal, glass, glow, floor"""
    def __init__(s): s.p = {}
    def _g(s, m): return s.p.setdefault(m, [[], [], [], [], [], 0])
    def tri(s, mat, P, N, UV, C, I):
        g = s._g(mat); P = np.asarray(P, float); k = len(P)
        g[0].append(P); g[1].append(np.asarray(N, float)); g[2].append(np.asarray(UV, float))
        C = np.asarray(C, float); g[3].append(np.tile(C, (k, 1)) if C.ndim == 1 else C); g[4].append(np.asarray(I, int) + g[5]); g[5] += k
    def white(s): u = A.uv('white'); return ((u[0] + u[2]) / 2, (u[1] + u[3]) / 2)
    def quad(s, mat, a, b, c, d, color=(255, 255, 255), art=None, uv=None):
        """a низ-лево, b низ-право, c верх-право, d верх-лево, если смотреть на лицо"""
        P = np.array([a, b, c, d], float); n = np.cross(P[1] - P[0], P[3] - P[0]); n /= np.linalg.norm(n) or 1
        if uv is None:
            if art: u = A.uv(art); uv = [(u[0], u[3]), (u[2], u[3]), (u[2], u[1]), (u[0], u[1])]
            else: uv = [s.white()] * 4
        s.tri(mat, P, [n] * 4, uv, color, [[0, 1, 2], [0, 2, 3]])
    def box(s, mat, c, size, color=(255, 255, 255), yaw=0, art=None, skip='', shade=None, pitch=0):
        """art: {'f': имя,...} грани f(+z) b l r t d; color общий"""
        c = np.array(c, float); h = np.array(size, float) / 2; R = rot(yaw, pitch)
        f = {'f': ((-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1)), 'b': ((1, -1, -1), (-1, -1, -1), (-1, 1, -1), (1, 1, -1)),
             'r': ((1, -1, 1), (1, -1, -1), (1, 1, -1), (1, 1, 1)), 'l': ((-1, -1, -1), (-1, -1, 1), (-1, 1, 1), (-1, 1, -1)),
             't': ((-1, 1, 1), (1, 1, 1), (1, 1, -1), (-1, 1, -1)), 'd': ((-1, -1, -1), (1, -1, -1), (1, -1, 1), (-1, -1, 1))}
        for k, v in f.items():
            if k in skip: continue
            q = [c + R @ (np.array(w) * h) for w in v]; a = (art or {}).get(k)
            col = (255, 255, 255) if a else color
            if mat == 'floor': s.quad(mat, *q, color, uv=[(w[0] / 1.2, w[2] / 1.2) for w in q])
            else: s.quad(mat, *q, tuple(v * (shade or {}).get(k, 1) for v in col), a)
    def lathe(s, mat, c, prof, color, seg=12, art=None, band=None, colors=None):
        """prof: [(r, y)] снизу вверх; band=(i,j): между этими точками наклейка art вокруг"""
        c = np.array(c, float); u = A.uv(art) if art else None
        for i in range(len(prof) - 1):
            (r0, y0), (r1, y1) = prof[i], prof[i + 1]; on = art and band and band[0] <= i < band[1]; P = []; N = []; T = []
            for k in range(seg + 1):
                a = 2 * math.pi * k / seg; ca, sa = math.sin(a), math.cos(a); d = math.hypot(r1 - r0, y1 - y0) or 1; ny = -(r1 - r0) / d; nr = (y1 - y0) / d
                P += [c + (r0 * ca, y0, r0 * sa), c + (r1 * ca, y1, r1 * sa)]; N += [(nr * ca, ny, nr * sa)] * 2
                if on:
                    Y0, Y1 = prof[band[0]][1], prof[band[1]][1]; q = (k / seg * 2 + .5) % 2; q = q if q <= 1 else 2 - q
                    T += [(u[0] + (u[2] - u[0]) * q, u[3] + (u[1] - u[3]) * (y0 - Y0) / (Y1 - Y0)), (u[0] + (u[2] - u[0]) * q, u[3] + (u[1] - u[3]) * (y1 - Y0) / (Y1 - Y0))]
                else: T += [s.white()] * 2
            I = [t for k in range(seg) for t in ([2 * k, 2 * k + 2, 2 * k + 3], [2 * k, 2 * k + 3, 2 * k + 1])]
            s.tri(mat, P, N, T, (255, 255, 255) if on else (colors[i] if colors else color), I)
    def rod(s, mat, a, b, r, color, seg=6):
        a, b = np.array(a, float), np.array(b, float); d = b - a; L = np.linalg.norm(d); d /= L; x = np.cross(d, (0, 1, 0) if abs(d[1]) < .9 else (1, 0, 0)); x /= np.linalg.norm(x); y = np.cross(d, x)
        P = []; N = []
        for k in range(seg):
            n = x * math.cos(2 * math.pi * k / seg) + y * math.sin(2 * math.pi * k / seg); P += [a + n * r, b + n * r]; N += [n, n]
        I = [t for k in range(seg) for j in [(k + 1) % seg] for t in ([2 * k, 2 * k + 1, 2 * j + 1], [2 * k, 2 * j + 1, 2 * j])]
        s.tri(mat, P, N, [s.white()] * len(P), color, I)
    def ball(s, mat, c, r, color, seg=8, rings=5, squash=1.0):
        s.lathe(mat, c, [(r * math.sin(math.pi * i / rings) if 0 < i < rings else 0.001, -r * squash * math.cos(math.pi * i / rings)) for i in range(rings + 1)], color, seg)
    def poly(s, mat, pts, y0, y1, color, top=True, bottom=False, sides=True):
        """многоугольник на полу (x,z) по часовой или против, вытянут вверх"""
        g = Polygon(pts); g = shapely.geometry.polygon.orient(g, -1); q = list(g.exterior.coords)[:-1]
        if sides:
            for a, b in zip(q, q[1:] + q[:1]): s.quad(mat, (b[0], y0, b[1]), (a[0], y0, a[1]), (a[0], y1, a[1]), (b[0], y1, b[1]), color)
        v, f = trimesh.creation.triangulate_polygon(g, engine='earcut')
        for on, y, up in ((top, y1, 1), (bottom, y0, -1)):
            if not on: continue
            P = [(x, y, z) for x, z in v]; I = []
            for t in f:
                n = np.cross(np.subtract(P[t[1]], P[t[0]]), np.subtract(P[t[2]], P[t[0]])); I.append(t if n[1] * up > 0 else t[::-1])
            s.tri(mat, P, [(0, up, 0)] * len(P), [(x / 1.2, z / 1.2) for x, z in v] if mat == 'floor' else [s.white()] * len(P), color, I)
    def add(s, o, at=(0, 0, 0), yaw=0, scale=1.0):
        R = rot(yaw)
        for m, g in o.p.items():
            for P, N, T, C, i0 in zip(g[0], g[1], g[2], g[3], np.cumsum([0] + [len(x) for x in g[0]])[:-1]): pass
            P = np.concatenate(g[0]) * scale @ R.T + np.array(at, float); s.tri(m, P, np.concatenate(g[1]) @ R.T, np.concatenate(g[2]), np.concatenate(g[3]), np.concatenate(g[4]))
    def tris(s): return sum(len(np.concatenate(g[4])) for g in s.p.values())

def rot(yaw, pitch=0):
    a, b = math.radians(yaw), math.radians(pitch)
    return np.array([[math.cos(a), 0, math.sin(a)], [0, 1, 0], [-math.sin(a), 0, math.cos(a)]]) @ np.array([[1, 0, 0], [0, math.cos(b), -math.sin(b)], [0, math.sin(b), math.cos(b)]])

def text3d(m, mat, text, at, yaw, height, depth, color, path=BOLD, space=0.0, side=None):
    """объёмные буквы, середина в at, лицо в +z после поворота"""
    t = TTFont(path); gs = t.getGlyphSet(); cm = t.getBestCmap(); k = height / t['OS/2'].sCapHeight; x = 0; parts = []
    for ch in text:
        g = cm[ord(ch)]; pen = DecomposingRecordingPen(gs); gs[g].draw(pen); rings = []; cur = []
        for op, a in pen.value:
            if op == 'moveTo': cur = [a[0]]
            elif op == 'lineTo': cur.append(a[0])
            elif op == 'qCurveTo':
                pts = list(a); p0 = cur[-1]
                for i in range(len(pts) - 1):
                    c = pts[i]; e = pts[-1] if i == len(pts) - 2 else ((pts[i][0] + pts[i + 1][0]) / 2, (pts[i][1] + pts[i + 1][1]) / 2)
                    for q in (.33, .66, 1): cur.append(tuple((1 - q) ** 2 * p0[j] + 2 * q * (1 - q) * c[j] + q * q * e[j] for j in (0, 1)))
                    p0 = e
            elif op == 'curveTo':
                p0 = cur[-1]; b, c, e = a
                for q in (.25, .5, .75, 1): cur.append(tuple((1 - q) ** 3 * p0[j] + 3 * q * (1 - q) ** 2 * b[j] + 3 * q * q * (1 - q) * c[j] + q ** 3 * e[j] for j in (0, 1)))
            elif op in ('closePath', 'endPath'): rings.append(cur)
        shape = Polygon()
        for r in rings:
            if len(r) > 2: shape = shape.symmetric_difference(Polygon(r).buffer(0))
        parts.append((shape, x)); x += gs[g].width + space / k
    w = x * k; R = rot(yaw); at = np.array(at, float)
    for shape, dx in parts:
        for g in getattr(shape, 'geoms', [shape]):
            if g.is_empty: continue
            b = trimesh.creation.extrude_polygon(g, depth / k); b.unmerge_vertices(); V = b.vertices.copy() * k; V[:, 0] += dx * k - w / 2; V[:, 1] -= height / 2
            n = np.repeat(b.face_normals, 3, 0); s = V[b.faces].reshape(-1, 3)
            m.tri(mat, s @ R.T + at, n @ R.T, [m.white()] * len(s), np.where((b.face_normals.repeat(3, 0)[:, 2:] > .5), np.array(color, float), np.array(side or color, float)), np.arange(len(s)).reshape(-1, 3))
    return w

def glb(path, meshes):
    """meshes: {имя: Mesh}. Без текстур: материал назначает загрузчик по имени"""
    J = dict(asset=dict(version='2.0', generator='korzinka'), scene=0, scenes=[dict(nodes=[])], nodes=[], meshes=[], materials=[], accessors=[], bufferViews=[], buffers=[]); B = bytearray(); mats = {}
    def acc(a, ct, ty, target, mm=False):
        while len(B) % 4: B.append(0)
        o = len(B); B.extend(a.tobytes()); J['bufferViews'].append(dict(buffer=0, byteOffset=o, byteLength=a.nbytes, target=target)); d = dict(bufferView=len(J['bufferViews']) - 1, componentType=ct, count=len(a) if ty != 'SCALAR' else a.size, type=ty)
        if mm: d.update(min=a.min(0).tolist(), max=a.max(0).tolist())
        J['accessors'].append(d); return len(J['accessors']) - 1
    for name, m in meshes.items():
        pr = []
        for mat, g in m.p.items():
            if mat not in mats:
                mats[mat] = len(J['materials']); J['materials'].append(dict(name=mat, pbrMetallicRoughness=dict(baseColorFactor=[1, 1, 1, .35 if mat == 'glass' else 1], metallicFactor=0, roughnessFactor=.8), **({'alphaMode': 'BLEND'} if mat == 'glass' else {})))
            P, N, T, C, I = (np.concatenate(x) for x in g[:5]); q = np.column_stack([P.round(4), N.round(2), T.round(5), C.round(0)]); u, inv = np.unique(q, axis=0, return_inverse=True); I = inv.reshape(-1)[I.reshape(-1)]
            col = np.column_stack([lin(np.clip(u[:, 8:11], 0, 255)), np.ones(len(u))])
            pr.append(dict(attributes=dict(POSITION=acc(u[:, :3].astype('<f4'), 5126, 'VEC3', 34962, True), NORMAL=acc(u[:, 3:6].astype('<f4'), 5126, 'VEC3', 34962), TEXCOORD_0=acc(u[:, 6:8].astype('<f4'), 5126, 'VEC2', 34962), COLOR_0=acc(col.astype('<f4'), 5126, 'VEC4', 34962)),
                indices=acc(I.astype('<u4'), 5125, 'SCALAR', 34963), material=mats[mat]))
        J['meshes'].append(dict(name=name, primitives=pr)); J['nodes'].append(dict(name=name, mesh=len(J['meshes']) - 1)); J['scenes'][0]['nodes'].append(len(J['nodes']) - 1)
    while len(B) % 4: B.append(0)
    J['buffers'].append(dict(byteLength=len(B))); j = json.dumps(J, separators=(',', ':')).encode(); j += b' ' * (-len(j) % 4)
    open(path, 'wb').write(struct.pack('<4sII', b'glTF', 2, 12 + 8 + len(j) + 8 + len(B)) + struct.pack('<I4s', len(j), b'JSON') + j + struct.pack('<I4s', len(B), b'BIN\0') + bytes(B))

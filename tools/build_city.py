#!/usr/bin/env python3
"""Собирает город для Godot из старого проекта (только читает его).
  python -B tools/build_city.py ext_s10 [ext_s05 ...]
Выход: assets/city/tile_I_J.glb (квадрат 150x150 м, всё в метрах), city.json, windows.png.
Оси старого проекта (x = восток, z = юг) совпадают с Godot, меняется только масштаб.
Нужны numpy, shapely, mapbox_earcut."""
import json, math, os, pathlib, shutil, struct, sys, tempfile

import mapbox_earcut as earcut
import numpy as np
from shapely.geometry import Point, Polygon, box
from shapely.ops import unary_union

OLD = pathlib.Path(os.environ.get("NAVOI_OLD", r"C:\Users\ASUS\Desktop\navoi-gta"))
OUT = pathlib.Path(__file__).resolve().parents[1] / "assets" / "city"
STUD = 0.28          # метров в одном stud
TILE = 150.0         # метров, тот же квадрат, что в city_mesh.py старого проекта
ASPHALT_Y = 0.14     # разметка из моделей лежит на 0.176, тротуар на 0.25
SURFACE = {"asphalt": (ASPHALT_Y, (74, 76, 80)), "lawn": (0.10, (104, 134, 70)), "walk": (0.25, (188, 176, 154))}
PLAIN_UV = (0.02, 0.02)  # белая точка текстуры окон


def read(name):
    return json.loads((OLD / name).read_text(encoding="utf-8"))


def read_glb(path):
    """[(имя, pos, nrm, uv, col, idx)] в studs; формат пишет city_mesh.py: всё плотно упаковано."""
    raw = path.read_bytes()
    n = struct.unpack_from("<I", raw, 12)[0]
    doc, blob = json.loads(raw[20:20 + n]), raw[28 + n:]

    def arr(i):
        a = doc["accessors"][i]
        v = doc["bufferViews"][a["bufferView"]]
        kind = {5126: "<f4", 5121: "u1", 5125: "<u4"}[a["componentType"]]
        width = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
        out = np.frombuffer(blob, kind, a["count"] * width, v.get("byteOffset", 0))
        return out.reshape(-1, width) if width > 1 else out

    for node in doc["nodes"]:
        p = doc["meshes"][node["mesh"]]["primitives"][0]
        at = p["attributes"]
        pos = arr(at["POSITION"]) + np.array(node.get("translation", (0, 0, 0)), "<f4")
        yield node["name"], pos, arr(at["NORMAL"]), arr(at["TEXCOORD_0"]), arr(at["COLOR_0"]), arr(p["indices"])


def write_glb(meshes, path):
    blob, views, accs, gm, nodes = bytearray(), [], [], [], []

    def add(a, ctype, kind, target, **extra):
        while len(blob) % 4:
            blob.append(0)
        data = a.tobytes()
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(data), "target": target})
        blob.extend(data)
        accs.append({"bufferView": len(views) - 1, "componentType": ctype, "count": len(a), "type": kind, **extra})
        return len(accs) - 1

    for name, pos, nrm, uv, col, idx in meshes:
        pos = np.asarray(pos, "<f4")
        attrs = {
            "POSITION": add(pos, 5126, "VEC3", 34962, min=pos.min(0).tolist(), max=pos.max(0).tolist()),
            "NORMAL": add(np.asarray(nrm, "<f4"), 5126, "VEC3", 34962),
            "TEXCOORD_0": add(np.asarray(uv, "<f4"), 5126, "VEC2", 34962),
            "COLOR_0": add(np.asarray(col, "u1"), 5121, "VEC4", 34962, normalized=True),
        }
        ind = add(np.asarray(idx, "<u4"), 5125, "SCALAR", 34963)
        gm.append({"name": name, "primitives": [{"attributes": attrs, "indices": ind}]})
        nodes.append({"name": name, "mesh": len(gm) - 1})
    doc = {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": list(range(len(nodes)))}], "nodes": nodes,
           "meshes": gm, "accessors": accs, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
    js = json.dumps(doc, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    blob.extend(b"\0" * (-len(blob) % 4))
    path.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(js) + len(blob)) + struct.pack("<I4s", len(js), b"JSON")
                     + js + struct.pack("<I4s", len(blob), b"BIN\0") + bytes(blob))


def generate(district, tmp):
    """свежие модели района из данных тем же генератором старого проекта; в старую папку ничего не пишется.
    Готовые .glb в старом проекте старее генератора: в них нет стволов деревьев."""
    sys.dont_write_bytecode = True
    sys.path.insert(0, str(OLD / "tools" / "map"))
    import city_mesh
    city_mesh.OUT = tmp
    city_mesh.build(district)
    return tmp / f"{district}.glb", json.loads((tmp / f"{district}.json").read_text(encoding="utf-8"))["boxes"]


def polys(g):
    if g.geom_type == "Polygon":
        return [] if g.is_empty else [g]
    return [p for x in getattr(g, "geoms", []) for p in polys(x)]


def roads():
    """{вид: shapely в метрах}. road_hull уже в метрах и без проспекта, проспект в road_geom (studs)."""
    hull = [Polygon(p["outer"], p.get("holes", [])).buffer(0) for p in read("data/road_hull.json")["polygons"]]
    parts = {"asphalt": hull, "lawn": [], "walk": []}
    for chunk in read("data/road_geom.json")["chunks"]:
        for kind, tris in chunk["tris"].items():
            if kind in parts:
                parts[kind] += [Polygon([(x * STUD, z * STUD) for x, z in t]).buffer(0.01) for t in tris]
    return {k: unary_union(v) for k, v in parts.items()}


def flat_mesh(name, area, y, color):
    pos, idx = [], []
    for poly in polys(area):
        rings = [np.array(r.coords[:-1]) for r in [poly.exterior, *poly.interiors]]
        verts = np.concatenate(rings)
        ends = np.cumsum([len(r) for r in rings]).astype(np.uint32)
        tri = earcut.triangulate_float64(verts, ends).reshape(-1, 3)
        base = len(pos)
        pos += [(x, y, z) for x, z in verts]
        for a, b, c in tri:
            u, v = verts[b] - verts[a], verts[c] - verts[a]
            if u[1] * v[0] - u[0] * v[1] < 0:  # лицом вверх
                b, c = c, b
            idx += [base + a, base + b, base + c]
    if not idx:
        return None
    n = len(pos)
    return name, pos, [(0, 1, 0)] * n, [PLAIN_UV] * n, [(*color, 255)] * n, idx


def spawn_point(asphalt, tiles):
    """узел дорожного графа на асфальте, ближайший к хокимияту (0,0) внутри собранных квадратов"""
    graph = read("data/road_graph.json")
    nodes = [(n[0] * STUD, n[1] * STUD) for n in graph["nodes"]]
    links = [(int(l[0]), int(l[1])) for l in graph["links"]]
    best = None
    for a, b in links:
        a, b = a - 1, b - 1  # в графе номера с единицы
        (ax, az), (bx, bz) = nodes[a], nodes[b]
        m = ((ax + bx) / 2, (az + bz) / 2)
        if (math.floor(m[0] / TILE), math.floor(m[1] / TILE)) in tiles and math.dist((ax, az), (bx, bz)) > 30 \
                and asphalt.contains(Point(m).buffer(3)):
            d = math.hypot(*m)
            if best is None or d < best[0]:
                best = (d, m, math.atan2(-(bx - ax), -(bz - az)))  # перед машины смотрит в -Z
    _, m, yaw = best
    return [round(m[0], 2), round(m[1], 2), round(yaw, 4)], nodes


def build(districts):
    shutil.rmtree(OUT, ignore_errors=True)
    OUT.mkdir(parents=True)
    shutil.copyfile(OLD / "assets/city/windows.png", OUT / "windows.png")
    tiles, boxes = {}, []
    tmp = pathlib.Path(tempfile.mkdtemp(prefix="navoi_city_"))
    for d in districts:
        path, house_boxes = generate(d, tmp)
        for name, pos, nrm, uv, col, idx in read_glb(path):
            _, i, j, part = name.split("_")
            tiles.setdefault((int(i), int(j)), []).append((f"{d}_{part}", pos * STUD, nrm, uv, col, idx))
        for x, z, yaw, w, l, h in house_boxes:
            boxes.append((x * STUD, z * STUD, yaw, w * STUD, l * STUD, h * STUD))

    shutil.rmtree(tmp)
    road = roads()
    info = {}
    for (i, j), meshes in sorted(tiles.items()):
        cell = box(i * TILE, j * TILE, (i + 1) * TILE, (j + 1) * TILE)
        for kind, (y, color) in SURFACE.items():
            m = flat_mesh(kind, road[kind].intersection(cell), y, color)
            if m:
                meshes.append(m)
        write_glb(meshes, OUT / f"tile_{i}_{j}.glb")
        info[f"{i}_{j}"] = [[round(v, 3) for v in b] for b in boxes
                           if math.floor(b[0] / TILE) == i and math.floor(b[1] / TILE) == j]

    spawn, nodes = spawn_point(road["asphalt"], tiles)
    (OUT / "city.json").write_text(json.dumps(
        {"tile": TILE, "asphalt_y": ASPHALT_Y, "spawn": spawn, "boxes": info}, separators=(",", ":")), encoding="utf-8")
    check(road["asphalt"], boxes, nodes, tiles)


def check(asphalt, boxes, nodes, tiles):
    """совпадают ли дороги с домами: дома не должны стоять на асфальте, узлы графа должны быть на нём"""
    on_road, total, bad = 0.0, 0.0, 0
    for x, z, yaw, w, l, _ in boxes:
        c, s = math.cos(yaw), math.sin(yaw)
        foot = Polygon([(x + dx * c + dz * s, z - dx * s + dz * c) for dx, dz in
                        [(-w / 2, -l / 2), (-w / 2, l / 2), (w / 2, l / 2), (w / 2, -l / 2)]])
        over = foot.intersection(asphalt).area
        on_road, total, bad = on_road + over, total + foot.area, bad + (over > 0.1 * foot.area)
    inside = [p for p in nodes if (math.floor(p[0] / TILE), math.floor(p[1] / TILE)) in tiles]
    hit = sum(asphalt.distance(Point(p)) < 0.5 for p in inside)
    print(f"квадратов {len(tiles)}, коробок домов {len(boxes)}")
    print(f"площадь домов на асфальте: {100 * on_road / total:.2f}%, домов с заездом больше 10%: {bad}")
    print(f"узлы дорожного графа на асфальте: {hit} из {len(inside)} ({100 * hit / len(inside):.1f}%)")


if __name__ == "__main__":
    build(sys.argv[1:] or ["ext_s10"])

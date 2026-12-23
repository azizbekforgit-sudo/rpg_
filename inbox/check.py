#!/usr/bin/env python3
"""Проверка вещи перед сдачей. Ничего ставить не надо.
  python check.py person.json     фигурка человека
  python check.py car.glb car     машина (studs)
  python check.py bench.glb prop  предмет или мебель (метры)"""
import json, struct, sys
if hasattr(sys.stdout, "reconfigure"): sys.stdout.reconfigure(encoding="utf-8", errors="replace")
bad, warn = [], []
ROLES = "official medic police fireman seller builder postman taxi janitor guard pensioner student athlete tourist musician buyer criminal".split()
STATS = "street suit sensible shy old tough shopper taxi tourist sport cop medic fireman guard criminal".split()

def person(p):
    for k in ("name", "key", "role", "stat", "height", "skin", "torso", "larm", "rarm", "lleg", "rleg", "details"):
        if k not in p: bad.append(f"нет поля {k}")
    if bad: return
    rgb = lambda c: isinstance(c, list) and len(c) == 3 and all(isinstance(x, int) and 0 <= x <= 255 for x in c)
    for k in ("skin", "torso", "larm", "rarm", "lleg", "rleg"):
        if not rgb(p[k]): bad.append(f"{k}: нужен цвет [0-255, 0-255, 0-255]")
    if p["role"] not in ROLES: bad.append(f"role {p['role']}: нет такой роли")
    if p["stat"] not in STATS: bad.append(f"stat {p['stat']}: нет такого характера")
    if not 5.2 <= p["height"] <= 7.1: bad.append("height: взрослый от 5.2 до 7.1")
    eyes = 0
    for i, d in enumerate(p["details"], 1):
        if len(d) not in (9, 13): bad.append(f"деталь {i}: чисел {len(d)}, нужно 9 или 13"); continue
        if d[0] not in range(1, 16) or d[1] not in (1, 2, 3): bad.append(f"деталь {i}: часть 1-15, форма 1-3")
        if min(d[2:5]) <= 0: bad.append(f"деталь {i}: размер должен быть больше нуля")
        if not rgb(d[8]): bad.append(f"деталь {i}: плохой цвет")
        if max(d[2:5]) > 4 or max(map(abs, d[5:8])) > 3: warn.append(f"деталь {i}: очень большая или далеко от тела")
        eyes += d[0] == 3 and d[1] == 3 and d[2:5] == [.13, .24, .06]
    if eyes != 2: bad.append("лицо: нужны два стандартных глаза, скопируй из примера")
    n = len(p["details"])
    if n > 61: bad.append(f"деталей {n}, можно до 61")
    elif n > 45: warn.append(f"деталей {n}, обычно хватает 30-40")
    print("Фигурка", p["name"], "| деталей", n)

def glb(path, kind):
    b = open(path, "rb").read()
    if b[:4] != b"glTF": bad.append("это не GLB"); return
    j = json.loads(b[20:20 + struct.unpack_from("<I", b, 12)[0]]); acc = j["accessors"]
    names = [n.get("name", "") for n in j["nodes"]]; tris, lo, hi = 0, [9e9] * 3, [-9e9] * 3
    def walk(i, at):
        nonlocal tris
        n = j["nodes"][i]; t = [a + c for a, c in zip(at, n.get("translation", [0, 0, 0]))]
        if n.get("rotation", [0, 0, 0, 1])[3] < .9999 or any(abs(s - 1) > .001 for s in n.get("scale", [1, 1, 1])): warn.append(f"{n.get('name')}: примени поворот и масштаб (Apply All Transforms)")
        if "mesh" in n:
            for q in j["meshes"][n["mesh"]]["primitives"]:
                v = acc[q["attributes"]["POSITION"]]; tris += (acc[q["indices"]]["count"] if "indices" in q else v["count"]) // 3
                for a in range(3): lo[a] = min(lo[a], v["min"][a] + t[a]); hi[a] = max(hi[a], v["max"][a] + t[a])
        for c in n.get("children", []): walk(c, t)
    for r in j["scenes"][j.get("scene", 0)]["nodes"]: walk(r, [0, 0, 0])
    size = [h - l for h, l in zip(hi, lo)]
    if j.get("images"): bad.append("в файле картинки: у нас только цвета материалов")
    if j.get("animations") or j.get("skins"): bad.append("анимации и кости в GLB не нужны")
    if abs(lo[1]) > (.4 if kind == "car" else .03): bad.append(f"низ на высоте {lo[1]:.2f}, должен быть 0")
    if kind == "car":
        for w in ("FL", "FR", "RL", "RR"):
            for part in ("Tyre_", "Rim_"):
                if not any(n.endswith(part + w) for n in names): bad.append(f"нет детали ...{part}{w}")
        at = {w: next((n.get("translation", [0, 0, 0]) for n in j["nodes"] if n.get("name", "").endswith("Tyre_" + w)), None) for w in ("FL", "RL", "FR")}
        if at["FL"] and at["RL"] and at["FL"][2] >= at["RL"][2]: bad.append("машина задом наперёд: перёд должен смотреть в -Z")
        if at["FL"] and at["FR"] and at["FL"][0] >= at["FR"][0]: bad.append("левые колёса должны быть со стороны -X")
        if not any("Steering" in n for n in names): bad.append("нет руля ...Steering")
        if not any("DoorFL_Paint" in n for n in names): bad.append("нет отдельной двери ...DoorFL_Paint")
        if not 8 <= size[2] <= 45: bad.append(f"длина {size[2]:.1f}: машины делаем в studs (легковая около 16)")
        if tris > 12000: bad.append(f"треугольников {tris}, можно до 12000")
    elif tris > 1500: warn.append(f"треугольников {tris}, для предмета лучше до 1500")
    print(path, "| треугольников", tris, "| размер", [round(x, 2) for x in size], "| материалов", len(j.get("materials", [])))

if len(sys.argv) < 2: raise SystemExit(__doc__)
if sys.argv[1].endswith(".json"): person(json.load(open(sys.argv[1], encoding="utf-8-sig")))
else: glb(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else "prop")
for w in warn: print("  внимание:", w)
for x in bad: print("  ПЛОХО:", x)
print("НЕ СДАВАТЬ" if bad else "OK, можно сдавать"); raise SystemExit(1 if bad else 0)

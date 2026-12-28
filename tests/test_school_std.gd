extends RefCounted
## Единая школа (SchoolStd): 15 парт в каждом классе стоят на полу, от главного входа до доски каждого класса, до каждой
## комнаты, лестницы и выхода есть проход не уже 0,9 м. Считается точно по тем же коробкам, что и столкновения в игре:
## каждая коробка раздута на 0,45 м, дальше заливка по сетке из краёв коробок.

const HALF := 0.4499 ## половина прохода 0,9 м
const LOWEST := 0.36 ## на это герой шагнёт
const HIGHEST := 1.8


## что мешает идти по этажу f: прямоугольники в плане
func _rects(kind: String, f: int, gym: bool) -> Array:
	var y := SchoolStd.floor_y(f)
	var out := []
	for s: Array in SchoolStd.solids(kind, gym, 0) + SchoolFurniture.solids_of(SchoolStd.things(kind, f, gym)):
		var c: Vector3 = s[0]
		var size: Vector3 = s[1]
		if absf(s[2]) > 0.01 or c.y + size.y / 2.0 <= y + LOWEST or c.y - size.y / 2.0 >= y + HIGHEST:
			continue
		out.append(Rect2(c.x - size.x / 2.0 - HALF, c.z - size.z / 2.0 - HALF, size.x + 2.0 * HALF, size.z + 2.0 * HALF))
	return out


func _index(line: Array, v: float) -> int:
	return line.bsearch(v, false) - 1


func _marks(rects: Array, axis: int) -> Array:
	var set := {-60.0: true, 60.0: true}
	for r: Rect2 in rects:
		set[r.position[axis]] = true
		set[r.end[axis]] = true
	var out := set.keys()
	out.sort()
	return out


## дошли ли из from до каждой точки goals: имена тех, куда прохода нет
func _closed(kind: String, f: int, gym: bool, from: Vector2, goals: Dictionary) -> Array:
	var rects := _rects(kind, f, gym)
	var xs := _marks(rects, 0)
	var zs := _marks(rects, 1)
	var w := xs.size()
	var wall := PackedByteArray()
	wall.resize(w * zs.size())
	for r: Rect2 in rects:
		for i in range(xs.bsearch(r.position.x), xs.bsearch(r.end.x)):
			for k in range(zs.bsearch(r.position.y), zs.bsearch(r.end.y)):
				wall[k * w + i] = 1
	var start := Vector2i(_index(xs, from.x), _index(zs, from.y))
	var list: Array[Vector2i] = [start]
	wall[start.y * w + start.x] = 2
	while not list.is_empty():
		var c: Vector2i = list.pop_back()
		for s: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var n := c + s
			if n.x < 0 or n.y < 0 or n.x >= w - 1 or n.y >= zs.size() - 1 or wall[n.y * w + n.x] != 0:
				continue
			wall[n.y * w + n.x] = 2
			list.append(n)
	var out := []
	for name: String in goals:
		var p: Vector2 = goals[name]
		if wall[_index(zs, p.y) * w + _index(xs, p.x)] != 2:
			out.append(name)
	return out


func test_desks(t: Object) -> void:
	for kind: String in ["M", "S"]:
		for f in SchoolStd.FLOORS:
			var y := SchoolStd.floor_y(f)
			var things := SchoolStd.things(kind, f)
			var floors := SchoolStd.solids(kind, false, 0).filter(func(s: Array) -> bool: return absf(s[2]) < 0.01 and absf(s[0].y + s[1].y / 2.0 - y) < 0.01)
			for r: Dictionary in SchoolStd.rooms(kind, f):
				if r.type != "class":
					continue
				var room := Rect2(r.x - r.w / 2.0, minf(r.side * SchoolStd.ZR, r.side * SchoolStd.ZI), r.w, SchoolStd.DEEP)
				var n := 0
				for xf: Transform3D in things.desk:
					var p := xf.origin
					if not room.encloses(Rect2(p.x - 0.25, p.z - 0.6, 0.5, 1.2)):
						continue
					n += 1
					t.ok(absf(p.y - y) < 0.001 and floors.any(func(s: Array) -> bool: return absf(p.x - s[0].x) < s[1].x / 2.0 and absf(p.z - s[0].z) < s[1].z / 2.0),
						"%s этаж %d %s: парта не на полу" % [kind, f + 1, r.name])
				t.ok(n == 15, "%s этаж %d %s: парт %d вместо 15" % [kind, f + 1, r.name, n])


func test_passages(t: Object) -> void:
	for kind: String in ["M", "S"]:
		for gym: bool in [false, true]:
			for f in SchoolStd.FLOORS:
				var goals := {}
				for r: Dictionary in SchoolStd.rooms(kind, f):
					var at := func(x: float, v: float) -> Vector2: return Vector2(r.x + x, r.side * (SchoolStd.MID + v))
					goals[r.name] = Vector2(r.door, r.side * (SchoolStd.ZR + 0.6))
					if r.type == "class":
						goals[r.name + " доска"] = at.call(-r.w / 2.0 + 1.6, 0.3)
						for v: float in [1.21, -0.97]:
							goals["%s проход между партами %s" % [r.name, v]] = at.call(r.w / 2.0 - 0.9, v)
				var half := SchoolStd.length(kind) / 2.0
				for s: float in [-1.0, 1.0]:
					goals["лестница %d" % s] = Vector2(s * (half - 1.95), 0.8)
				if f == 0:
					goals["улица"] = Vector2(0, SchoolStd.ZF + 1.0)
					goals["двор"] = Vector2(0, -SchoolStd.ZF - 0.7)
					goals["левый запасный выход"] = Vector2(-half + 1.95, -SchoolStd.ZF - 0.7)
					goals["правый запасный выход"] = Vector2(half - 1.95, -SchoolStd.ZF - 0.7)
					if gym:
						goals["спортзал"] = Vector2(half - 12.0, -SchoolStd.ZF - 9.0)
				var bad := _closed(kind, f, gym, Vector2.ZERO, goals)
				t.ok(bad.is_empty(), "%s этаж %d зал %s: прохода 0,9 м нет: %s" % [kind, f + 1, gym, bad])


func test_contract(t: Object) -> void:
	t.near(SchoolStd.length("M"), 70.2, 0.01, "длина M")
	t.near(SchoolStd.length("S"), 52.2, 0.01, "длина S")
	for kind: String in ["M", "S"]:
		for n: String in ["class1", "class4", "class5", "class6", "hall", "canteen", "director", "med", "corridor", "stairs_l", "stairs_r", "porch", "yard"]:
			t.ok(not SchoolStd.room(kind, 1, n).is_empty(), "%s: нет комнаты %s" % [kind, n])
		t.ok(not SchoolStd.room(kind, 2, "class11").is_empty() and not SchoolStd.room(kind, 3, "class21").is_empty(), "%s: нет классов наверху" % kind)
	var ids := {}
	for s: Dictionary in SchoolStd.all():
		ids[s.id] = true
		t.ok(not s.old.is_empty(), "%s: не названы старые корпуса" % s.id)
	t.ok(ids.size() == 20, "школ на карте %d вместо 20" % ids.size())

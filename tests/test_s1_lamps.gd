extends RefCounted
## Фонари: чистка точек, свет в плафонах, бюджет треугольников (S1_GREEN, задача 8).

func test_points_and_light(t: Object) -> void:
	var green: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Trees.FILE)).chunks
	var extra: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/map/extra.json"))
	var lamps: Array = []
	for key: String in green:
		lamps.append_array(green[key].l)
	t.ok(lamps.size() > 6500 and lamps.size() < 7658, "фонарей %d" % lamps.size())
	var heads: Array = [] ## мировые места плафонов
	var cells := {}
	var close := 0
	for l: Array in lamps:
		var at := Vector2(l[2], l[4])
		var c := Vector2i((at / 8.0).floor())
		for x in range(-1, 2):
			for z in range(-1, 2):
				for other: Vector2 in cells.get(c + Vector2i(x, z), []):
					if at.distance_to(other) < 5.95:
						close += 1
		if not cells.has(c):
			cells[c] = []
		cells[c].append(at)
		for h: Vector3 in LampMesh.HEADS[int(l[1])]:
			heads.append(Vector3(l[2], l[3], l[4]) + Basis(Vector3.UP, float(l[5])) * h)
	t.near(close, 0, 0, "фонарей ближе 6 м")
	var near := {}
	for h: Vector3 in heads:
		var c := Vector2i((Vector2(h.x, h.z) / 4.0).floor())
		if not near.has(c):
			near[c] = []
		near[c].append(h)
	var street := 0
	var lost := 0
	for key: String in extra:
		for light: Dictionary in extra[key].lights:
			if not light.has("lamp"):
				continue
			street += 1
			var at := Vector3(light.pos[0], light.pos[1], light.pos[2])
			var found := false
			var c := Vector2i((Vector2(at.x, at.z) / 4.0).floor())
			for x in range(-1, 2):
				for z in range(-1, 2):
					for h: Vector3 in near.get(c + Vector2i(x, z), []):
						found = found or h.distance_to(at) < 0.3
			if not found:
				lost += 1
	t.near(street, heads.size(), 0, "ламп столько же, сколько плафонов")
	t.near(lost, 0, 0, "света из воздуха")


func test_budget(t: Object) -> void:
	for kind in 4:
		var full := TreeMesh.triangles(LampMesh.build(kind, 0))
		var far := TreeMesh.triangles(LampMesh.build(kind, 1))
		t.ok(full <= 500, "вид %d вблизи %d" % [kind, full])
		t.ok(far <= 80, "вид %d вдали %d" % [kind, far])

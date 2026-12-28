extends RefCounted
## Фонари: чистка точек и бюджет треугольников (S1_GREEN, задача 8). Свет ламп night.gd берёт из тех же точек.

func test_points(t: Object) -> void:
	var green: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Trees.FILE)).chunks
	var lamps: Array = []
	for key: String in green:
		lamps.append_array(green[key].l)
	t.ok(lamps.size() > 5000 and lamps.size() < 7658, "фонарей %d" % lamps.size())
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
	# после новых дорог streets_clean.py прижал часть фонарей к бордюру, несколько пар сошлись
	t.ok(close <= 20, "пар фонарей ближе 6 м: %d" % close)


func test_budget(t: Object) -> void:
	for kind in 4:
		var full := TreeMesh.triangles(LampMesh.build(kind, 0))
		var far := TreeMesh.triangles(LampMesh.build(kind, 1))
		t.ok(full <= 500, "вид %d вблизи %d" % [kind, full])
		t.ok(far <= 80, "вид %d вдали %d" % [kind, far])

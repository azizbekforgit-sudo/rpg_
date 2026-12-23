extends RefCounted
## Деревья: чистка точек, породы и бюджет треугольников (S1_GREEN, задача 7).

func test_points(t: Object) -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Trees.FILE))
	var cells := {}
	var total := 0
	var close := 0
	for key: String in data.chunks:
		for r: Array in data.chunks[key].t:
			var at := Vector2(r[1], r[3])
			var c := Vector2i((at / 4.0).floor())
			for x in range(-1, 2):
				for z in range(-1, 2):
					for other: Vector2 in cells.get(c + Vector2i(x, z), []):
						if at.distance_to(other) < 1.98:
							close += 1
			if not cells.has(c):
				cells[c] = []
			cells[c].append(at)
			total += 1
	t.near(close, 0, 0, "деревьев ближе 2 м друг к другу")
	t.ok(total > 29000 and total < 31589, "деревьев осталось %d" % total)
	var report: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/map/report.json"))
	t.ok(report.replaced > 600000, "старые детали деревьев убраны: %d" % report.replaced)


func test_species(t: Object) -> void:
	t.near(TreeMesh.species(1, 1, 1.5), TreeMesh.SPRUCE, 0, "ель по модели карты")
	t.near(TreeMesh.species(1, 0, 1.5), TreeMesh.CHINAR, 0, "проспект: чинар")
	t.near(TreeMesh.species(1, 0, 1.2), TreeMesh.KARAGACH, 0, "улица: карагач")
	t.near(TreeMesh.species(1, 0, 1.0), TreeMesh.MULBERRY, 0, "двор: шелковица")
	t.near(TreeMesh.species(11, 0, 1.2), TreeMesh.POPLAR, 0, "каждый восьмой тополь")
	t.near(Trees.street_trunk([[0, 0, 0, 0, 0, 1.0], [0, 0, 0, 0, 0, 1.5], [0, 0, 0, 0, 0, 1.5]]), 1.5, 0.001, "частый ствол куска")


func test_budget(t: Object) -> void:
	for kind in 6:
		for variant in 3:
			t.ok(TreeMesh.triangles(TreeMesh.build(kind, variant, 0)) <= 1200, "ближняя %d/%d: %d" % [kind, variant, TreeMesh.triangles(TreeMesh.build(kind, variant, 0))])
		t.ok(TreeMesh.triangles(TreeMesh.build(kind, 0, 1)) <= 300, "средняя %d: %d" % [kind, TreeMesh.triangles(TreeMesh.build(kind, 0, 1))])
	t.ok(TreeMesh.triangles(TreeMesh.build_far()) <= 60, "дальняя")

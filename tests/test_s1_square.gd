extends RefCounted
## Площадь с ёлкой перед хокимиятом (S1_GREEN, задача 9).

func test_place(t: Object) -> void:
	var list: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/places.json"))
	var places: Array = list if list is Array else list.places
	var p14: Dictionary = places.filter(func(p: Dictionary) -> bool: return p.id == "p14")[0]
	# площадь стоит на месте ёлки новой центральной площади: так её ставит tools/port/city_life.py, places()
	t.near(p14.x, 104.0, 0.1, "x площади")
	t.near(p14.z, 273.2, 0.1, "z площади")
	t.near(p14.yaw, 21, 0.1, "поворот")


func test_fir(t: Object) -> void:
	var box := RoomBuild.fir().get_aabb()
	t.ok(box.size.y > 18 and box.size.y < 20.5, "высота ёлки %s" % box.size.y)
	t.ok(box.size.x < 13 and box.size.x > 10, "ширина %s" % box.size.x)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/rooms/NewYearSquare.json"))
	var gone := 0
	var groups: Array = []
	for g: Dictionary in data.GROUPS:
		groups.append(g.name)
		if g.name == "Room":
			for d: Array in g.parts:
				gone += 1 if RoomBuild.old_fir(d) else 0
	t.ok(gone > 100 and gone < 260, "старых веток убрано %d" % gone)
	for n in ["Bulbs1", "Bulbs2", "Bulbs3", "Bulbs4", "Strings", "Star"]:
		t.ok(n in groups, "осталась группа " + n)

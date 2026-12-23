extends RefCounted
## Новые здания (A2-10): коробка + начинка = все детали файла, ни одна не потеряна.

const WANT := {"Farhod": 1386, "SportPalace": 1400, "SportSquare": 347, "Tsum": 1400}


func test_all_parts(t: Object) -> void:
	for kind: String in WANT:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/rooms/%s.json" % kind))
		var names := {}
		var shell := 0
		var inside := 0
		for g: Dictionary in data.GROUPS:
			names[g.name] = true
			# родитель обязан попасть в ту же половину, иначе часть повиснет не на месте
			t.ok(not (g.get("parent") is String) or g.parent == "" or names.has(g.parent), kind + ": родитель позже ребёнка " + g.name)
			for d: Array in g.parts:
				if RoomLogic.shell(kind, g.name, d):
					shell += 1
				else:
					inside += 1
		t.near(shell + inside, WANT[kind], 0, kind + ": всего деталей")
		t.ok(shell > 0, kind + ": пустая коробка")
		print("   ", kind, ": коробка ", shell, ", начинка ", inside)


## сколько стоит сборка (цифры в вывод; порог только на коробки: A2-10, не больше 1 с на запуск)
func test_build_time(t: Object) -> void:
	var city := City.new() # без карты: для сборки нужны только сетки и материалы
	city.classes = ["plastic", "glass", "neon", "wood", "metal", "stone", "fabric"]
	for i in 4:
		city._meshes.append(BoxMesh.new())
	for c in city.classes:
		city._mats.append(null)
	var shells := 0.0
	for kind: String in WANT:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/rooms/%s.json" % kind))
		var ms := {}
		for shell: bool in [true, false]:
			var root := Node3D.new()
			var from := Time.get_ticks_usec()
			RoomBuild.half(data, {kind = kind, palette = 1, name = kind}, city, root, shell)
			ms[shell] = (Time.get_ticks_usec() - from) / 1000.0
			root.free()
		shells += ms[true]
		print("   ", kind, ": коробка %.1f мс, начинка %.1f мс" % [ms[true], ms[false]])
	city.free()
	t.ok(shells < 1000.0, "коробки четырёх зданий %.0f мс" % shells)


## A2-13: «внутри» только за стенами, площадь это улица
func test_inside(t: Object) -> void:
	var places: Array = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/places.json"))
	for row: Array in [["farhod", -76.8, 50.0, true], ["farhod", -76.8, 150.0, false], ["farhod", 30.0, 200.0, false],
			["sport", -7.3, 50.0, true], ["sport", -7.3, 140.0, false], ["sport_square", 0.0, 0.0, false], ["tsum", 50.0, 0.0, true], ["tsum", 0.0, 100.0, false]]:
		var place: Dictionary = places.filter(func(p: Dictionary) -> bool: return p.id == row[0])[0]
		var a := deg_to_rad(float(place.yaw))
		var x: float = float(place.x) + row[1] * cos(a) + row[2] * sin(a)
		var z: float = float(place.z) - row[1] * sin(a) + row[2] * cos(a)
		var got := RoomLogic.at(places, x, float(place.y) + 4.0, z)
		if row[0] != "sport_square":
			t.ok((got == row[0]) == row[3], "%s %.0f,%.0f: at() = '%s'" % [row[0], row[1], row[2], got])
		else:
			t.ok(got != "sport_square", "площадь спорта: не заведение")


## A2-13: надпись не шире и не выше своего щита
func test_signs(t: Object) -> void:
	for kind: String in WANT:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/rooms/%s.json" % kind))
		for d: Array in data.SIGNS:
			var label := RoomBuild._sign(data, {kind = kind, name = ""}, d)
			var lines := label.text.split("\n")
			for line: String in lines:
				var size := ThemeDB.fallback_font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size) * label.pixel_size
				t.ok(size.x <= float(d[4]) * U.STUD + 0.01, "%s «%s»: ширина %.2f, щит %.2f м" % [kind, line, size.x, float(d[4]) * U.STUD])
				t.ok(size.y * lines.size() <= float(d[5]) * U.STUD * 1.15, "%s «%s»: высота %.2f, щит %.2f м" % [kind, line, size.y, float(d[5]) * U.STUD])
			label.free()

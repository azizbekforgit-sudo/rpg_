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

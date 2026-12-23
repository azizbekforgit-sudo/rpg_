extends RefCounted
## Сбиваемые предметы (задача 13).

const Props := preload("res://scripts/world/props.gd")


## [скорость studs/с, масса, держит, остаток] по формулам старого PropStrength
func test_like_roblox(t: Object) -> void:
	for r: Array in [[10, 1, 0.6, 6.399109442952778], [10, 1, 2, -1], [20, 1, 6, -1], [40, 1, 6, 31.77240967614628], [40, 1, 30, -1], [60, 1, 30, 25.44464743603986], [25, 2, 9, 13.494981010422189], [50, 0.6, 20, -1], [70, 1.4, 36, 48.674693481852735], [5, 1, 0.6, -1]]:
		t.near(PropStrength.after(r[0], r[1], r[2]), r[3], 0.001, "остаток при " + str(r))
	t.near(float(PropStrength.hold("tree", 1.5) == INF), 1, 0, "толстое дерево не сносится")


func test_touches(t: Object) -> void:
	var right := Vector2(1, 0)
	var look := Vector2(0, 1)
	var half := Vector2(3, 7)
	t.near(float(PropStrength.touches(Vector2(0, 15), right, look, Vector2(0, 40), half, 0.5, 0.25)), 1, 0, "впереди, доедет")
	t.near(float(PropStrength.touches(Vector2(0, -8), right, look, Vector2(0, 40), half, 0.5, 0.25)), 0, 0, "позади")
	t.near(float(PropStrength.touches(Vector2(9, 8), right, look, Vector2(0, 40), half, 0.5, 0.25)), 0, 0, "сбоку мимо")


func test_index(t: Object) -> void:
	var props := Props.new()
	props.load_index()
	var all := 0
	var lamps := 0
	for cell: Vector2i in props._grid:
		for row: PackedFloat64Array in props._grid[cell]:
			var p: Dictionary = props.record(row)
			all += 1
			lamps += int(p.source == "Lamps")
	t.near(lamps, 7414, 0, "фонарей как на карте")
	t.near(float(all > 41000), 1, 0, "предметов " + str(all))
	props.free()


func test_signal_lamps(t: Object) -> void:
	t.near(float(SignalLamps.section(Color8(200, 50, 40))), 0, 0, "красная секция")
	t.near(float(SignalLamps.section(Color8(90, 76, 30))), 1, 0, "жёлтая секция")
	t.near(float(SignalLamps.section(Color8(30, 80, 45))), 2, 0, "зелёная секция")
	t.near(float(SignalLamps.phase_of(Vector3(0.1, 0, 0.9)) == "NS" and SignalLamps.phase_of(Vector3(-1, 0, 0.2)) == "EW"), 1, 0, "фаза по взгляду лампы")

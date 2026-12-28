extends RefCounted
## Сбиваемые предметы (задача 13).

const Props := preload("res://scripts/world/props.gd")


## план 7, п. 11: с какой скорости сбивается и сколько скорости уходит
func test_speeds(t: Object) -> void:
	for r: Array in [["bin", 0.0, 10.0], ["bench", 0.0, 10.0], ["lamp_post", 0.0, 25.0], ["tree", 1.0, 40.0], ["tree", 1.3, 40.0]]:
		var need := PropStrength.from(r[0], r[1])
		t.near(need, r[2], 0.001, "порог " + r[0])
		t.ok(PropStrength.after((need - 1.0) / PropStrength.KMH, 1.0, need) < 0.0, r[0] + ": медленнее порога стоит")
		for k: float in [1.01, 1.7, 5.0]:
			var speed := need * k / PropStrength.KMH
			var lost := 1.0 - PropStrength.after(speed, 1.0, need) / speed
			t.ok(lost >= 0.0999 and lost <= 0.4001, "%s: ушло %.2f скорости" % [r[0], lost])


## план 19, задача 4: чинара и карагач со стволом от 0,25 м стоят как стена, остальные падают
func test_thick_trees(t: Object) -> void:
	var wide := 0.26 / U.STUD
	t.ok(PropStrength.from("tree", wide, TreeModel.CHINAR) == INF and PropStrength.from("tree", wide, TreeModel.KARAGACH) == INF, "толстые чинара и карагач стоят")
	t.near(PropStrength.from("tree", 0.24 / U.STUD, TreeModel.CHINAR), 40.0, 0.001, "тонкая чинара падает")
	t.near(PropStrength.from("tree", wide, TreeModel.POPLAR), 40.0, 0.001, "тополь падает")
	var chunks: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Trees.FILE)).chunks
	var all := 0
	var thick := 0
	var named := false # породу 10..14 пишет сборка карты
	for key: String in chunks:
		for row: Array in chunks[key].t:
			named = named or int(row[6]) >= 10
			var species := TreeModel.species(int(row[0]), int(row[6]), 0.0)
			if species == TreeModel.BUSH:
				continue
			all += 1
			thick += int(PropStrength.from("tree", PropStrength.trunk_of(PackedFloat64Array(row), species), species) == INF)
	if not named:
		print("  карта не собрана, пород нет: долю толстых деревьев не проверяем")
		return
	t.ok(thick > all * 0.35 and thick < all * 0.65, "стоят насмерть %d из %d" % [thick, all])


func test_touches(t: Object) -> void:
	var right := Vector2(1, 0)
	var look := Vector2(0, 1)
	var half := Vector2(3, 7)
	t.near(float(PropStrength.touches(Vector2(0, 15), right, look, Vector2(0, 40), half, 0.5, 0.25)), 1, 0, "впереди, доедет")
	t.near(float(PropStrength.touches(Vector2(0, -8), right, look, Vector2(0, 40), half, 0.5, 0.25)), 0, 0, "позади")
	t.near(float(PropStrength.touches(Vector2(9, 8), right, look, Vector2(0, 40), half, 0.5, 0.25)), 0, 0, "сбоку мимо")


func test_index(t: Object) -> void:
	Hide.open() # спрятанные под домами фонари в предметы не идут; без этого счёт зависит от порядка тестов
	var shown := 0
	var chunks: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Trees.FILE)).chunks
	for key: String in chunks:
		for l: Array in chunks[key].l:
			shown += int(not (Hide.point(l[2], l[4]) or Hide.on_road(l[2], l[4])))
	var props := Props.new()
	props.load_index()
	var all := 0
	var lamps := 0
	for cell: Vector2i in props._grid:
		for row: PackedFloat64Array in props._grid[cell]:
			var p: Dictionary = props.record(row)
			all += 1
			lamps += int(p.source == "Lamps")
	t.near(lamps, shown, 0, "фонарей как на карте")
	t.near(float(all > 39000), 1, 0, "предметов " + str(all))
	props.free()


func test_signal_lamps(t: Object) -> void:
	t.near(float(SignalLamps.section(Color8(200, 50, 40))), 0, 0, "красная секция")
	t.near(float(SignalLamps.section(Color8(90, 76, 30))), 1, 0, "жёлтая секция")
	t.near(float(SignalLamps.section(Color8(30, 80, 45))), 2, 0, "зелёная секция")
	t.near(float(SignalLamps.phase_of(Vector3(0.1, 0, 0.9)) == "NS" and SignalLamps.phase_of(Vector3(-1, 0, 0.2)) == "EW"), 1, 0, "фаза по взгляду лампы")

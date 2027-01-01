extends RefCounted
## План 7, п. 2: скорость и здоровье настоящей машины меняет только car.gd (и его часть car_physics.gd).

const R := preload("res://scripts/cars/crash_rules.gd")
const OWNERS := ["car.gd", "car_physics.gd"]
const FLYING := ["props.gd"] ## тут летят предметы, а не машины


func _files(dir: String) -> Array:
	var out := []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_files(dir + "/" + d))
	return out


func test_only_owner(t: Object) -> void:
	var re := RegEx.create_from_string("(linear_velocity|angular_velocity)(\\.[xyz])?\\s*[-+*]?=[^=]|apply_(central_)?(impulse|force)|apply_torque")
	for path: String in _files("res://scripts"):
		if path.get_file() in OWNERS or path.get_file() in FLYING:
			continue
		var n := 0
		for line in FileAccess.get_file_as_string(path).split("\n"):
			n += 1
			t.ok(re.search(line.get_slice("#", 0)) == null, "%s:%d меняет скорость сам" % [path, n])


func test_damage(t: Object) -> void:
	for row: Array in [[15, 0], [30, 7], [60, 20], [100, 38]]:
		t.near(R.damage(row[0]), row[1], 0.5, "урон при %d км/ч" % row[0])
	for row: Array in [[20, 0], [60, 6], [100, 12]]:
		t.near(R.player_damage(row[0]), row[1], 0.5, "урон машине игрока при %d км/ч" % row[0])
	for row: Array in [["supercar", 82], ["coupe", 70], ["police", 68], ["taxi", 56], ["van", 46], ["truck", 45]]:
		t.near(Car.limp_speed(row[0]), row[1], 0.5, "предел разбитой: " + row[0])
	t.ok(Car.smoke_level(51) == 0 and Car.smoke_level(50) == 1 and Car.smoke_level(25) == 2 and Car.smoke_level(0) == 2, "дым по здоровью")


func test_calls(t: Object) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if not tree.root.is_inside_tree(): # тесты стартуют до первого кадра: дерева ещё нет, а скорость считается от места машины
		await tree.process_frame
	var car := Car.create("sedan")
	tree.root.add_child(car)
	car.launch(36.0)
	t.near(car.speed, 10.0, 0.01, "launch")
	car.hit(Vector3(0, 0, 4), car.global_position)
	t.near(car.speed, 6.0, 0.01, "hit")
	car.halt()
	t.ok(car.freeze and car.speed == 0.0, "halt")
	car.toughness = 2.0
	car.hurt(60.0)
	t.near(car.health, 70.0, 0.01, "прочность делит урон")
	car.repair()
	t.near(car.health, 100.0, 0.01, "ремонт")
	car.free()

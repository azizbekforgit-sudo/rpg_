extends RefCounted
## Галерейные дома (план 19, задачи 5 и 11): входы по числу tower, путь капсулой от каждого входа наверх,
## проход по каждому этажу от торца до торца. Те же коробки, что ставит blocks.gd.

const RADIUS := 0.33
const HIGH := 1.68
const STEP := 0.35


func test_ends(t: Object) -> void:
	t.ok(GalleryKit.ends(0) == [0, 1, 0] and GalleryKit.ends(1) == [0, 1, 0] and GalleryKit.ends(-2) == [2, 0, 0], "короткий дом: одна башня")
	t.ok(GalleryKit.ends(121) == [2, 1, 1] and GalleryKit.ways(121) == [-1, 0, 1], "121: башни на обоих торцах и вход посередине")
	t.ok(GalleryKit.ways(11) == [-1, 1] and GalleryKit.ways(101) == [0, 1] and GalleryKit.ways(-1) == [-1], "входы вдоль дома")
	t.ok(GalleryKit.steps_x("G7", 60.0, 1).is_empty() and GalleryKit.steps_x("G7", 90.0, 111).size() == 3, "ступени на галерею только у длинного")
	for type: String in GalleryKit.TYPES:
		for tower: int in [1, -1, 2, -2, 11, 22, 101, 111, 121]:
			var n := GalleryKit.ways(tower).size()
			t.ok(HouseKit.doors(type, 90.0, 11.0, 1, tower).size() == n and HouseKit.stair_origins(type, 90.0, 11.0, 1, tower).size() == n, "%s %d: дверей и лестниц поровну" % [type, tower])
			var cover := 0.0 ## пролёты галереи закрывают корпус без щелей
			for p: Array in HouseKit.parts(type, 90.0, 11.0, 1, tower):
				cover += {"mid": p[1].basis.x.length() * GalleryKit.BAY, "core": GalleryKit.CORE, "gate": GalleryKit.GATE}.get(p[0], 0.0)
			var x := GalleryKit.body(90.0, tower)
			t.near(cover, x.y - x.x, 0.01, "%s %d: длина пролётов" % [type, tower])


func test_models(t: Object) -> void:
	for type: String in GalleryKit.TYPES:
		for lod in 3:
			for part: String in ["mid", "core", "well", "tower", "tower_l"]:
				t.ok(HouseKit.section(type, 7, lod, part).get_surface_count() == 1, "%s %s вид %d пуст" % [type, part, lod])
	t.ok(HouseKit.section("G7", 7, 0, "gate").get_surface_count() == 1 and HouseKit.section("G7", 7, 0, "steps").get_surface_count() == 1, "пролёт со ступенями")
	t.ok(HouseKit.stairs("G7", "core_floor").get_surface_count() == 1 and HouseKit.stairs("G7", "core_top").get_surface_count() == 1, "лестница посередине")


func test_walk(t: Object) -> void:
	# дом у ёлки 119 м, узкий дом 9,36 м, K4, D8 и короткий
	for v: Array in [["G7", 7, 119.0, 10.7, 111], ["G7", 7, 127.6, 9.36, 121], ["G7", 6, 65.0, 15.5, 12], ["K4", 4, 88.0, 11.6, 111], ["K4", 4, 64.0, 10.1, 11],
			["D8", 9, 83.6, 13.0, 112], ["G7", 7, 30.0, 10.7, 1], ["G7", 7, 30.0, 10.7, -2], ["D8", 9, 52.6, 12.2, 11]]:
		await _house(t, v[0], v[1], v[2], v[3], v[4])


func _house(t: Object, type: String, floors: int, length: float, width: float, tower: int) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var world := Node3D.new()
	tree.root.add_child(world)
	var name := "%s %.0f м, входы %d" % [type, length, tower]
	_body(world, [[Vector3(0, -0.1, 0), Vector3(length + 40, 0.2, width + 30), 0.0]], Transform3D.IDENTITY)
	_body(world, HouseKit.solids(type, floors, length, width, 1, tower), Transform3D.IDENTITY)
	var h := {type = type, tower = tower}
	var at := HouseKit.stair_origins(type, length, width, 1, tower)
	for n in at.size():
		var boxes := HouseStairs.solids(floors, HouseKit.H, not Blocks._core(h, n))
		for b: Array in boxes:
			b[0].x *= Blocks._side(h, n)
		_body(world, boxes, Transform3D(Blocks._turn(h, n), at[n]))
	var man := CharacterBody3D.new()
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = RADIUS
	capsule.height = HIGH
	shape.shape = capsule
	shape.position.y = HIGH / 2.0
	man.add_child(shape)
	world.add_child(man)
	await tree.physics_frame
	await tree.physics_frame
	for n in at.size():
		var why := _walk(man, HouseKit.walk_path(type, floors, length, width, 1, tower, n))
		t.ok(why == "", "%s, вход %d наверх: %s" % [name, n + 1, why])
	if _through_rail(man, type, length, width, tower):
		t.ok(false, name + ": робот прошёл сквозь перила")
	var x := GalleryKit.body(length, tower)
	var z := width / 2.0 - GalleryKit.depth(type) / 2.0 - 0.05
	for f in range(1 if type == "K4" else 0, floors):
		var y := HouseKit.LOW + HouseKit.H * f
		var why := _walk(man, [Vector3(x.x + 0.6, y, z), Vector3(x.y - 0.6, y, z)])
		t.ok(why == "", "%s, этаж %d из конца в конец: %s" % [name, f + 1, why])
	for sx: float in GalleryKit.steps_x(type, length, tower): # ступени с земли
		if type == "G7":
			var why := _walk(man, [Vector3(sx, 0, width / 2.0 + 2.8), Vector3(sx, HouseKit.LOW, z)])
			t.ok(why == "", "%s, ступени у %.1f: %s" % [name, sx, why])
	world.free()


## сам робот честный: мимо проёма, сквозь перила, он пройти не должен
func _through_rail(man: CharacterBody3D, type: String, length: float, width: float, tower: int) -> bool:
	var x := GalleryKit.body(length, tower)
	var at := lerpf(x.x, x.y, 0.3)
	return _walk(man, [Vector3(at, 0, width / 2.0 + 2.8), Vector3(at, HouseKit.LOW, width / 2.0 - GalleryKit.depth(type) / 2.0)]) == ""


func _body(world: Node3D, boxes: Array, xf: Transform3D) -> void:
	var body := StaticBody3D.new()
	for b: Array in boxes:
		var hold := CollisionShape3D.new()
		var form := BoxShape3D.new()
		form.size = b[1]
		hold.shape = form
		hold.transform = Transform3D(Basis(Vector3.RIGHT, b[2]), b[0])
		body.add_child(hold)
	body.transform = xf
	world.add_child(body)


## идёт короткими шагами: поднялся на ступеньку, вперёд, опустился на пол. "" или где застрял
func _walk(man: CharacterBody3D, way: Array) -> String:
	man.global_position = way[0] + Vector3.UP * 0.05
	for k in range(1, way.size()):
		var to: Vector3 = way[k]
		var left := 0
		while true:
			var d := Vector3(to.x - man.global_position.x, 0, to.z - man.global_position.z)
			if d.length() < 0.06:
				break
			left += 1
			if left > 4000:
				return "застрял у %s на пути к точке %d %s" % [man.global_position, k, to]
			man.move_and_collide(Vector3.UP * STEP)
			var hit := man.move_and_collide(d.normalized() * minf(0.05, d.length()))
			if hit:
				man.move_and_collide(hit.get_remainder().slide(hit.get_normal()) * Vector3(1, 0, 1))
			if man.move_and_collide(Vector3.DOWN * (STEP + 0.5)) == null:
				return "под ногами пусто у %s" % man.global_position
	return "" if absf(man.global_position.y - way[-1].y) < 0.12 else "высота %.2f вместо %.2f" % [man.global_position.y, way[-1].y]


## настоящий Blocks со строкой places.json: у длинного дома три входа, лестницы, створки только у башен
func test_blocks(t: Object) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var blocks := Blocks.new()
	blocks.set_process(false)
	tree.root.add_child(blocks)
	blocks.houses.clear()
	blocks._cells.clear()
	blocks.read({cell = 192, cells = {"0_0": [["test:0", "G7", 90.0, 0.1, 90.0, 0.4, 119.0, 10.7, 7, 1, -1, 200, 200, 200, 5, 121]]}})
	var h: Dictionary = blocks.houses[0]
	h.lod = 0
	blocks._leaves(h, true)
	t.ok(h.leaves.size() == 3 and h.leaves[1].mesh == null and h.leaves[0].mesh != null and h.leaves[2].mesh != null, "створки у башен, посередине проём")
	blocks._need(h, 0)
	while not blocks._want_mesh.is_empty():
		blocks._make_mesh()
	blocks._build(h.cell)
	t.ok(blocks._nodes[h.cell].get_child_count() == 8, "части дома: %d" % blocks._nodes[h.cell].get_child_count())
	for s in 3:
		var e := blocks._open_entrance(0, s)
		blocks._show_stairs(e, true, blocks.door_pos(h, s))
		t.ok(e.view != null and e.open_way == (s == 1), "вход %d" % s)
		blocks._swing(e, 1.0)
		blocks._close_entrance(e)
	blocks._active[0] = true
	t.ok(blocks.door_near(blocks.door_pos(h, 2)).section == 2, "ближайшая дверь это третий вход")
	h.type = "K4" # открытые галереи остались только у него (план 21)
	var top := HouseKit.LOW + HouseKit.H * 3
	t.ok(blocks.on_gallery(h.xf * Vector3(20, top, 4.6)) and blocks.inside(h.xf * Vector3(0, top, 1.5)), "галерея это улица, лестница внутри")
	t.ok(blocks.inside(h.xf * Vector3(119.0 / 2.0 + 2.0, top, 2.0)) and not blocks.inside(h.xf * Vector3(-119.0 / 2.0 - 2.0, top, 2.0)), "башня снаружи только у торца +X")
	blocks.free()

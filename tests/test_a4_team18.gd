extends RefCounted
## Работа команды 18 (план 19, задача 6): капсулой от земли до верха в новостройках N и в школах,
## в школе со всеми видами входа: двор, под вывеской, только под вывеской. Ходит робот из test_a4_gallery.gd.

var robot: RefCounted = load("res://tests/test_a4_gallery.gd").new()


func test_entrances(t: Object) -> void:
	t.ok(HouseKit.doors("N", 85.0, 13.1, 5).size() == 5, "у N дверь в каждом подъезде")
	t.ok(SchoolKit.doors("S", 60.0, 14.0, 1, 2000.0).is_empty() and SchoolKit.doors("S", 60.0, 14.0, 1, 1003.0).size() == 1, "школа без дворовой двери")


func test_walk(t: Object) -> void:
	for v: Array in [[7, 38.6, 11.3, 2], [6, 29.5, 15.2, 2], [9, 85.1, 13.1, 5], [10, 50.5, 16.0, 3], [8, 94.0, 17.0, 5]]:
		var man := await _place(HouseKit.solids("N", v[0], v[1], v[2], v[3]))
		var at := HouseKit.stair_origins("N", v[1], v[2], v[3])
		for n in at.size():
			var h := {type = "N", tower = 0}
			var side := Blocks._side(h, n)
			var boxes := HouseStairs.solids(v[0])
			for b: Array in boxes:
				b[0].x *= side
			robot._body(man.get_parent(), boxes, Transform3D(Basis.IDENTITY, at[n]))
		await (Engine.get_main_loop() as SceneTree).physics_frame
		await (Engine.get_main_loop() as SceneTree).physics_frame
		for n in at.size():
			var side := -1.0 if n % 2 else 1.0
			var way := [at[n] + Vector3(HouseKit.DOOR_OFF * side, 0, HouseStairs.D / 2 + 1.2)]
			for p: Vector3 in HouseStairs.path(v[0]):
				way.append(at[n] + p * Vector3(side, 1, 1))
			var why: String = robot._walk(man, way)
			t.ok(why == "", "N %s подъезд %d: %s" % [v, n + 1, why])
		man.get_parent().free()
	for v: Array in [[2, 36.0, 12.5], [4, 70.0, 12.0], [3, 29.5, 12.3], [4, 37.56, 18.06], [4, 46.0, 22.3], [2, 72.6, 13.2]]:
		for front: float in [NAN, 0.0, -5.9, 1000.0, 1004.0]:
			var man := await _place(SchoolKit.solids("S", v[0], v[1], v[2], 1, front))
			var why: String = robot._walk(man, SchoolKit.walk_path("S", v[0], v[1], v[2], 1, front))
			t.ok(why == "", "школа %s front %s: %s" % [v, front, why])
			man.get_parent().free()


func _place(boxes: Array) -> CharacterBody3D:
	var tree := Engine.get_main_loop() as SceneTree
	var world := Node3D.new()
	tree.root.add_child(world)
	robot._body(world, [[Vector3(0, -0.1, 0), Vector3(160, 0.2, 60), 0.0]], Transform3D.IDENTITY)
	robot._body(world, boxes, Transform3D.IDENTITY)
	var man := CharacterBody3D.new()
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = robot.RADIUS
	capsule.height = robot.HIGH
	shape.shape = capsule
	shape.position.y = robot.HIGH / 2.0
	man.add_child(shape)
	world.add_child(man)
	await tree.physics_frame
	await tree.physics_frame
	return man

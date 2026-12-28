extends RefCounted
## Прогон в настоящей физике: разгон как по старой формуле, стоянка не ползёт, бордюр не стена.


func _box(root: Node, size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	body.position = at
	root.add_child(body)
	return body


func _world(kind: String) -> Array:
	var tree := Engine.get_main_loop() as SceneTree
	var world := Node3D.new()
	tree.root.add_child(world)
	_box(world, Vector3(60, 1, 800), Vector3(0, -0.5, -300))
	var car := Car.create(kind)
	car.position = Vector3(0, car.height, 0)
	world.add_child(car)
	for i in 3:
		await tree.physics_frame
	car.wake()
	car.driver = "player"
	return [tree, world, car]


func _run(tree: SceneTree, seconds: float) -> void:
	for i in roundi(seconds * 60):
		await tree.physics_frame


func test_accel(t: Object) -> void:
	for kind: String in ["sedan", "gentra"]:
		var w := await _world(kind)
		var car: Car = w[2]
		await _run(w[0], 1.0)
		car.control(1, 0, false)
		await _run(w[0], 6.0)
		var c := CarPhysics.config(kind)
		var v := 0.0
		for i in 360:
			v += (c.accel + (c.accelTop - c.accel) * v / c.maxSpeed) / 60.0
		var got := car.speed / U.STUD
		t.near(got, v, v * 0.05, kind + ": скорость за 6 с, studs/с")
		t.near(car.global_position.x, 0.0, 0.5, kind + ": едет прямо")
		t.near(car.global_position.y, car.height, 0.15, kind + ": высота на ходу")
		w[1].free()


## план 17: пробел у игрока с 60 км/ч, стоп не дальше 5 м и по прямой
func test_hand_brake(t: Object) -> void:
	for kind: String in ["taxi", "sedan", "gentra"]:
		var w := await _world(kind)
		var car: Car = w[2]
		await _run(w[0], 0.5)
		car.launch(60.0)
		car.control(0, 0, true)
		var from := car.global_position
		var frames := 0
		while car.speed > 0.5 and frames < 300:
			await w[0].physics_frame
			frames += 1
		var way := from.distance_to(car.global_position)
		t.ok(way < 5.0 and frames > 15, "%s: тормозной путь %.1f м" % [kind, way])
		t.near(car.global_position.x, 0.0, 0.3, kind + ": по прямой")
		w[1].free()


func test_parked(t: Object) -> void:
	var w := await _world("sedan")
	var car: Car = w[2]
	await _run(w[0], 2.0)
	var from := car.global_position
	var shake := 0.0
	for i in 600:
		await w[0].physics_frame
		shake = maxf(shake, car.linear_velocity.length())
	t.near(car.global_position.distance_to(from), 0.0, 0.03, "за водителем без газа не ползёт")
	t.near(shake, 0.0, 0.05, "не дрожит")
	car.driver = ""
	await _run(w[0], 2.0)
	t.ok(car.freeze, "пустая машина замерла")
	w[1].free()


func test_curb(t: Object) -> void:
	for kind: String in Car.KINDS:
		var w := await _world(kind)
		var car: Car = w[2]
		_box(w[1], Vector3(60, 0.15, 300), Vector3(0, 0.075, -180)) # бордюр на z = -30
		await _run(w[0], 0.5)
		car.control(1, 0, false)
		var want := 30.0 / 3.6
		var frames := 0
		while car.global_position.z > -40.0 and frames < 900:
			car.control(1.0 if car.speed < want else 0.0, 0, false)
			await w[0].physics_frame
			frames += 1
		t.ok(car.global_position.z <= -40.0 and car.speed > want * 0.6,
			"%s переехал бордюр: z %.1f, %.1f м/с" % [kind, car.global_position.z, car.speed])
		t.ok(car.global_basis.y.y > 0.9, kind + " не перевернулся")
		w[1].free()

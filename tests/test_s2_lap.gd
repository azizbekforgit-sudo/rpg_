extends RefCounted
## Задача 27: каждая из 15 машин проезжает круг в настоящей физике. Все сразу, каждая на своём месте.


func test_every_car_laps(t: Object) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	t.ok(Car.KINDS.size() == 15, "15 машин")
	var world := Node3D.new()
	tree.root.add_child(world)
	var floor_ := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(2000, 1, 600)
	floor_.add_child(shape)
	floor_.position.y = -0.5
	world.add_child(floor_)
	var runs: Array = []
	for i in Car.KINDS.size():
		var car := Car.create(Car.KINDS[i])
		car.position = Vector3((i - 7) * 120.0, car.height, 0)
		world.add_child(car)
		runs.append({car = car, from = car.position, turned = 0.0, last = 0.0, up = 1.0, far = 0.0, done = 0.0})
	for i in 3:
		await tree.physics_frame
	for r: Dictionary in runs:
		r.car.wake()
		r.car.driver = "player"
		r.last = r.car.global_rotation.y
	var seconds := 0.0
	while seconds < 45.0 and runs.any(func(r: Dictionary) -> bool: return r.done == 0.0):
		for r: Dictionary in runs:
			var car: Car = r.car
			car.control(1.0 if r.done == 0.0 and car.speed < 6.0 else 0.0, 0.7, r.done > 0.0)
		await tree.physics_frame
		seconds += 1.0 / 60.0
		for r: Dictionary in runs:
			if r.done > 0.0:
				continue
			var car: Car = r.car
			r.turned += angle_difference(r.last, car.global_rotation.y)
			r.last = car.global_rotation.y
			r.up = minf(r.up, car.global_basis.y.y)
			r.far = maxf(r.far, car.global_position.distance_to(r.from))
			if absf(r.turned) >= TAU:
				r.done = seconds
	for r: Dictionary in runs:
		var car: Car = r.car
		t.ok(r.done > 0.0, "%s: круг за %.1f с" % [car.kind, r.done])
		t.ok(r.up > 0.85, "%s: не опрокинулась (%.2f)" % [car.kind, r.up])
		t.ok(r.far > 3.0 and absf(car.global_position.y - car.height) < 0.3, "%s: поперечник %.0f м, на колёсах" % [car.kind, r.far])
	world.free()

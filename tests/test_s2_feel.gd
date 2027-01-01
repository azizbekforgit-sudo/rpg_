extends RefCounted
## Занос держит угол, стена тормозит, трамплин даёт полёт. Настоящая физика, числа из docs/plan8/BUGS.md (2, 4, 5).


func _box(root: Node, size: Vector3, xf: Transform3D) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	body.transform = xf
	root.add_child(body)


func _car(world: Node, kind: String, yaw: float, kmh: float) -> Car:
	var car := Car.create(kind)
	car.transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(0, car.height, 0))
	world.add_child(car)
	car.driver = "player"
	car.launch(kmh)
	return car


func _world() -> Array:
	var tree := Engine.get_main_loop() as SceneTree
	var world := Node3D.new()
	tree.root.add_child(world)
	_box(world, Vector3(1000, 1, 1000), Transform3D(Basis(), Vector3(0, -0.5, 0)))
	await tree.physics_frame
	return [tree, world]


## угол между носом и движением, градусы
static func _angle(car: Car) -> float:
	var v := car.linear_velocity
	return absf(rad_to_deg(angle_difference(atan2(-v.x, -v.z), car.global_rotation.y)))


func test_drift(t: Object) -> void:
	for kind: String in ["gentra", "sport_sedan", "van"]:
		var w := await _world()
		var car := _car(w[1], kind, 0.0, 70.0)
		var most := 0.0
		for i in 180:
			car.control(1, 1, false)
			car.drift = true
			await w[0].physics_frame
			most = maxf(most, _angle(car))
		t.ok(most > 25.0 and most < 48.0, "%s: угол заноса %d°, а не разворот" % [kind, most])
		t.ok(_angle(car) > 25.0, kind + ": через 3 с всё ещё в заносе")
		t.ok(car.linear_velocity.length() * 3.6 > 55.0, "%s: скорость не пропала, %d км/ч" % [kind, car.linear_velocity.length() * 3.6])
		car.drift = false
		for i in 72:
			car.control(1, 0, false)
			await w[0].physics_frame
		t.ok(_angle(car) < 5.0, "%s: отпустил Shift, выровнялась (%d°)" % [kind, _angle(car)])
		w[1].free()


## план 25: занос поворачивает путь круче, чем руль, и на 70 км/ч держит скорость
func test_drift_path(t: Object) -> void:
	var w := await _world()
	var car := _car(w[1], "taxi", 0.0, 70.0)
	for i in 60:
		car.control(1, 1, false)
		car.drift = true
		await w[0].physics_frame
	var v := car.linear_velocity
	var path := absf(rad_to_deg(atan2(-v.x, -v.z)))
	t.ok(path > 50.0, "за 1 с путь повернул на %d°" % path)
	t.ok(v.length() * 3.6 > 60.0, "скорость %d км/ч" % (v.length() * 3.6))
	w[1].free()


## медленно: разворот вокруг передка, машина почти не уезжает
func test_pivot(t: Object) -> void:
	var w := await _world()
	var car := _car(w[1], "taxi", 0.0, 20.0)
	for i in 90:
		car.control(1, 1, false)
		car.drift = true
		await w[0].physics_frame
	t.ok(absf(rad_to_deg(car.global_rotation.y)) > 130.0, "за 1,5 с развернулась: %d°" % rad_to_deg(car.global_rotation.y))
	t.ok(car.global_position.length() < 6.0, "осталась на месте: %.1f м" % car.global_position.length())
	w[1].free()


func test_wall(t: Object) -> void:
	var w := await _world()
	_box(w[1], Vector3(1, 6, 300), Transform3D(Basis(), Vector3(8, 3, -100)))
	var car := _car(w[1], "gentra", -deg_to_rad(45), 60.0)
	for i in 60:
		car.control(0, 0, false)
		await w[0].physics_frame
	var kmh := car.linear_velocity.length() * 3.6
	t.ok(kmh < 40.0 and kmh > 5.0, "под 45° о стену теряет скорость, но не прилипает: %d км/ч" % kmh)
	w[1].free()


func test_ramp(t: Object) -> void:
	for kind: String in ["gentra", "monster"]:
		var w := await _world()
		var y := -0.2
		var z := -15.0
		for deg: float in [4.0, 8.0, 12.0, 16.0]:
			var a := deg_to_rad(deg)
			_box(w[1], Vector3(6, 0.4, 4.3), Transform3D(Basis(Vector3.RIGHT, a), Vector3(0, y + 2.0 * sin(a), z - 2.0 * cos(a))))
			y += 4.0 * sin(a)
			z -= 4.0 * cos(a)
		var car := _car(w[1], kind, 0.0, 90.0)
		var frames := 0
		var nose := 0.0
		for i in 300:
			car.control(0.5, 0, false)
			await w[0].physics_frame
			if car.physics.grounded() == 0:
				frames += 1
				nose = maxf(nose, absf(rad_to_deg(car.global_rotation.x)))
		t.ok(frames > 40 and frames < 130, "%s: в полёте %.2f с" % [kind, frames / 60.0])
		t.ok(nose < 30.0, "%s: носом не клюёт (%d°)" % [kind, nose])
		t.ok(car.global_basis.y.y > 0.95 and car.physics.grounded() == 4, kind + ": села на колёса")
		w[1].free()


## прыжок монстра и бордюр прежние: полёт только с трамплина
func test_hop_same(t: Object) -> void:
	var w := await _world()
	var car := _car(w[1], "monster", 0.0, 0.0)
	for i in 30:
		await w[0].physics_frame
	var from := car.global_position.y
	var top := from
	car.toss(Vector3.UP * Car.HOP_POWER * U.STUD, Vector3.ZERO)
	for i in 60:
		await w[0].physics_frame
		top = maxf(top, car.global_position.y)
	t.near(top - from, pow(Car.HOP_POWER * U.STUD, 2) / 2.0 / U.GRAVITY, 0.6, "прыжок монстра прежней высоты")
	w[1].free()

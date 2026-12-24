extends RefCounted
## План 3, задача 10: 15 новых машин стоят на колёсах, едут прямо, дверь открывается.


func test_new_cars_drive_and_open(t: Object) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var world := Node3D.new()
	tree.root.add_child(world)
	var floor_ := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(400, 1, 600)
	floor_.add_child(shape)
	floor_.position.y = -0.5
	world.add_child(floor_)
	var cars: Array[Car] = []
	for k: String in Car.BASE:
		var car := Car.create(k)
		car.position = Vector3((cars.size() - 7) * 12.0, car.height, 0)
		world.add_child(car)
		cars.append(car)
	t.near(cars.size(), 15, 0, "новых машин")
	for i in 3:
		await tree.physics_frame
	for car in cars:
		car.wake()
		car.driver = "player"
		car.control(1.0, 0.0, false)
	for i in 240:
		await tree.physics_frame
	for car in cars:
		var x := (cars.find(car) - 7) * 12.0
		t.ok(car.position.z < -5.0, "%s: уехала %.1f м" % [car.kind, -car.position.z])
		t.ok(absf(car.position.x - x) < 2.0, "%s: прямо (увод %.2f м)" % [car.kind, car.position.x - x])
		t.ok(car.global_basis.y.y > 0.95 and absf(car.position.y - car.height) < 0.3, "%s: на колёсах" % car.kind)
		t.ok(car.wheels.size() == 4 and car.doors.has("L") and car.doors.has("R") and car.steering != null, "%s: колёса, двери, руль" % car.kind)
		car.door("L", true)
	for i in 40:
		await tree.physics_frame
	for car in cars:
		t.near(car.doors.L.amount, 1.0, 0.05, "%s: дверь открыта" % car.kind)
	world.free()

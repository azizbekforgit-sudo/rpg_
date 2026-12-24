extends RefCounted
## Машины: все 15 собираются, стоят колёсами на земле, водитель слева, перёд в -Z.


func test_all_cars(t: Object) -> void:
	t.near(Car.KINDS.size(), 30, 0, "машин")
	for kind: String in Car.KINDS:
		var car := Car.create(kind)
		var fl: Dictionary = car.wheels.FL
		var rr: Dictionary = car.wheels.RR
		t.ok(fl.has("pivot") and rr.has("pivot"), kind + ": колёса отдельными узлами")
		t.ok(fl.base.x < 0 and fl.base.z < 0 and rr.base.x > 0 and rr.base.z > 0, kind + ": FL спереди слева")
		t.near(fl.base.y - fl.radius + car.height, 0.0, 0.12, kind + ": колесо на земле")
		t.ok(car.seats[car.driver_seat()].pos.x < 0, kind + ": водитель слева")
		t.ok(car.doors.has("L"), kind + ": дверь водителя")
		# руль впереди водителя и с его стороны: значит модель не задом наперёд
		if kind != "gentra": t.ok(car.steering != null, kind + ": есть руль")
		if car.steering:
			var at: Vector3 = car.steering.position
			t.ok(at.x < 0 and at.z < car.seats[car.driver_seat()].pos.z, "%s: руль перед водителем %s" % [kind, at])
		var surfaces := 0
		for mi: MeshInstance3D in car.find_children("*", "MeshInstance3D", true, false):
			surfaces += mi.mesh.get_surface_count()
		t.ok(surfaces <= 45, "%s: вызовов на машину %d" % [kind, surfaces])
		var body := car.model.get_node("Body") as MeshInstance3D
		t.near(body.mesh.get_aabb().get_center().x, 0.0, 0.1, kind + ": кузов по центру")
		car.free()


func test_clearance(t: Object) -> void:
	t.near(Car.clearance(2.32, 2.7), 1.84, 0.001, "низ кузова 1,4 над дорогой")
	t.near(Car.clearance(6.0, 2.7), 2.7, 0.001, "высокому кузову не режем")


func test_idle(t: Object) -> void:
	var Cars: GDScript = load("res://scripts/cars/cars.gd")
	t.near(Cars.idle_step(0.0, false, false, 400.0, 1.0)[0], 10.0, 0, "брошена далеко")
	t.ok(Cars.idle_step(300.0, false, false, 400.0, 1.0)[1], "через 300 с домой")
	t.ok(not Cars.idle_step(300.0, false, true, 400.0, 1.0)[1], "занятую не трогаем")

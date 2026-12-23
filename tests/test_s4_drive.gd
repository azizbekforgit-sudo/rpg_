extends RefCounted
## DriveLogic против эталона из старого кода (tools/team/luau.mjs) и удары машин главы.

const L := preload("res://scripts/game/drive_logic.gd")
const Cars := preload("res://scripts/game/story_cars.gd")

class FakeCar extends Node3D:
	signal crashed(car: Object, other: Object, zone: String, dv: float)
	var linear_velocity := Vector3.ZERO
	var driver := ""


func test_reference(t: Object) -> void:
	for row: Array in [[0, -10, 0, 100, 1.0, 0.0], [5, -10, 50, 100, 1.0, 0.9273], [-20, 5, 90, 100, -0.6, -1.0],
			[3, -30, 120, 98, -0.6, 0.1993], [1, -1, 0, 96, 1.0, 1.0]]:
		var out: Array = L.drive(row[0], row[1], row[2], row[3])
		t.near(out[0], row[4], 0.001, "газ %s" % [row])
		t.near(out[1], row[5], 0.001, "руль %s" % [row])
	for row: Array in [[true, 30, 33, 3], [false, 30, 15, 7.2], [true, 200, 60, 16], [false, 200, 60, 16]]:
		var dmg: Array = L.car_damage(row[0], row[1])
		t.near(dmg[0], row[2], 0.001, "урон врагу %s" % [row])
		t.near(dmg[1], row[3], 0.001, "урон такси %s" % [row])
	for i in 5:
		t.near(L.enemy_speed(100, i + 1), [100, 92, 84, 76, 76][i], 0.001, "скорость врага")


func test_rules(t: Object) -> void:
	var state := {slow = 0.0, back = 0.0}
	t.ok(not L.stuck(state, 0, 1.9) and L.stuck(state, 0, 0.2) and L.stuck(state, 50, 0.5), "застряла, сдаёт назад")
	t.ok(L.arrived(22, 20, 3) and not L.arrived(22, 20, 5) and not L.arrived(22, 23, 0), "приехал")
	t.ok(L.ends_early({studs = 110, seconds = 40}, 111, 1) and L.ends_early({studs = 110, seconds = 40}, 0, 40), "раньше")
	t.near(L.lost(1, 130, [{broken = true, distance = 5}, {broken = false, distance = 131}], 0.5), 1.5, 0, "отрыв")
	t.near(L.lost(1, 130, [{broken = false, distance = 100}], 0.5), 0, 0, "догнали")
	t.ok(L.mend(50, 100, 4.9, 0, 1)[0] == 50 and L.mend(50, 100, 5, 0, 1)[0] == 54, "чинится")


func test_crash(t: Object) -> void:
	var cars: Node = Cars.new()
	cars.game = Game.new()
	for name_: String in ["taxi", "red"]:
		var car := FakeCar.new()
		(Engine.get_main_loop() as SceneTree).root.add_child(car)
		cars.cars[name_] = {car = car, health = 100.0, top = 100.0, hurt_at = 0.0, bank = 0.0, vel = Vector3.ZERO, was = Vector3.ZERO}
	cars.cars.red.car.position = Vector3(0, 0, -5)
	cars.cars.taxi.was = Vector3(0, 0, -20) # таранит такси
	cars.set_health("red", 170)
	var hits := []
	var off: Callable = cars.on_hit(func(n: String, _a: float) -> void: hits.append(n))
	cars._clock = 10.0
	cars._crash(cars.cars.taxi.car, cars.cars.red.car, "front", 30.0 * U.STUD)
	t.near(cars.health("red"), 137, 0.01, "урон врагу")
	t.near(cars.health("taxi"), 97, 0.01, "урон такси")
	t.ok(hits == ["red", "taxi"], "слушатели: " + str(hits))
	cars._crash(cars.cars.red.car, cars.cars.taxi.car, "back", 30.0 * U.STUD)
	t.near(cars.health("red"), 137, 0.01, "не чаще раза в 0.7 с")
	cars._crash(cars.cars.taxi.car, null, "front", 40.0 * U.STUD)
	t.near(cars.health("taxi"), 91, 0.01, "о стену")
	off.call()
	cars.wreck("red")
	t.ok(cars.broken("red"), "разбита")
	for name_: String in cars.cars:
		cars.cars[name_].car.free()
	cars.game.free()
	cars.free()

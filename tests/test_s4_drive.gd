extends RefCounted
## DriveLogic против эталона из старого кода (tools/team/luau.mjs) и удары машин главы.

const L := preload("res://scripts/game/drive_logic.gd")
const Cars := preload("res://scripts/game/story_cars.gd")

func test_reference(t: Object) -> void:
	for row: Array in [[0, -10, 0, 100, 1.0, 0.0], [5, -10, 50, 100, 1.0, 0.9273], [-20, 5, 90, 100, -0.6, -1.0],
			[3, -30, 120, 98, -0.6, 0.1993], [1, -1, 0, 96, 1.0, 1.0]]:
		var out: Array = L.drive(row[0], row[1], row[2], row[3])
		t.near(out[0], row[4], 0.001, "газ %s" % [row])
		t.near(out[1], row[5], 0.001, "руль %s" % [row])
	for i in 5:
		t.near(L.enemy_speed(100, i + 1), [100, 92, 84, 76, 76][i], 0.001, "скорость врага")


func test_rules(t: Object) -> void:
	var state := {slow = 0.0, back = 0.0}
	t.ok(not L.stuck(state, 0, 1.9) and L.stuck(state, 0, 0.2) and L.stuck(state, 50, 0.5), "застряла, сдаёт назад")
	t.ok(L.arrived(22, 20, 3) and not L.arrived(22, 20, 5) and not L.arrived(22, 23, 0), "приехал")
	t.ok(L.ends_early({studs = 110, seconds = 40}, 111, 1) and L.ends_early({studs = 110, seconds = 40}, 0, 40), "раньше")
	t.near(L.lost(1, 130, [{broken = true, distance = 5}, {broken = false, distance = 131}], 0.5), 1.5, 0, "отрыв")
	t.near(L.lost(1, 130, [{broken = false, distance = 100}], 0.5), 0, 0, "догнали")


## здоровье одно, у самой машины; крепость врага из данных только делит урон
func test_health(t: Object) -> void:
	var cars: Node = Cars.new()
	cars.game = Game.new()
	for name_: String in ["taxi", "red"]:
		var car := Car.create("sedan")
		(Engine.get_main_loop() as SceneTree).root.add_child(car)
		cars._list(name_, car)
	cars.set_health("red", 200)
	var red: Car = cars.get_car("red")
	var taxi: Car = cars.get_car("taxi")
	t.ok(red.only_player and not taxi.only_player, "врага бьёт только игрок")
	var hits := []
	var off: Callable = cars.on_hit(func(n: String, _a: float) -> void: hits.append(n))
	red.driver = "story"
	red.hurt(10.0)
	t.near(cars.health("red"), 100.0 - 10.0 / (2.0 * Cars.ENEMY_TOUGH), 0.01, "урон врагу")
	taxi.hurt(10.0)
	t.near(cars.health("taxi"), 100.0 - 10.0 / Cars.TAXI_TOUGH, 0.01, "урон такси")
	t.ok(hits == ["red", "taxi"], "слушатели: " + str(hits))
	off.call()
	cars.wreck("red")
	t.ok(cars.broken("red") and red.driver == "", "разбита и встала")
	cars.release("taxi")
	t.ok(taxi.toughness == 1.0 and not taxi.health_changed.is_connected(cars._on_health), "отдана городу")
	red.free()
	taxi.free()
	cars.game.free()
	cars.free()

extends RefCounted
## Правила работы без окна: начальник, своя машина, служебная, значки, розыск, занятость.

const Engine_ := preload("res://tests/test_work_engine.gd")
const Mine := preload("res://scripts/work/work_mine.gd")


func test_boss(t: Object) -> void:
	var e := Engine_.new()
	var game: Game = await e._world()
	var work: Work = game._systems.work
	work.boss.look_around()
	t.ok(work.boss.npc != 0, "начальник не встал")
	var n: Variant = game._systems.people.get_npc(work.boss.npc)
	if n != null:
		var a: Dictionary = work.ask(n.pos + Vector3(1, 0, 0))
		t.ok(a.has("call") and a.text != "" and work.ask(n.pos + Vector3(4, 0, 0)).is_empty(), "подсказка E не с 2,5 м")
	t.ok(work.boss.rows().size() == 2, "до найма две строки")
	work.begin_shift("build", false)
	t.ok(work.boss.rows().size() == 3 and work.boss.head("build").contains("6"), "окно смены: " + work.boss.head("build"))
	var marks := work.marks()
	t.ok(marks.any(func(m: Array) -> bool: return m[0] == "w:build"), "нет значка стройки")
	game.focus().global_position = Vector3(300, 0, 0)
	work.boss.look_around()
	t.ok(work.boss.npc == 0, "начальник не убрался издали")
	e._close(game)


func test_cars(t: Object) -> void:
	var e := Engine_.new()
	var game: Game = await e._world()
	var work: Work = game._systems.work
	var cars: Node = game._systems.cars
	work.jobs.build.car = {kind = "truck", spots = [[8.0, 0.0, 14.0, 90.0]]}
	work.begin_shift("build", false)
	var first := work.car()
	t.ok(first != null and first.kind == "truck" and first.get_meta("work_car") == "build", "нет служебной машины")
	t.ok(not work.mine.fits(first), "служебная посчиталась своей")
	var money: int = game._systems.economy.money
	cars.remove(first)
	await (Engine.get_main_loop() as SceneTree).process_frame
	for i in 60:
		work._watch_car(0.1)
	t.ok(work.car() != null and game._systems.economy.money == money - 20000, "новая машина не за 20 000")
	work.end_shift()
	t.ok(cars.all.any(func(c: Car) -> bool: return c.has_meta("work_car") and c.has_meta("story_locked")), "во дворе её можно угнать")
	var own: Car = cars.spawn("sedan", Vector3(20, 0, 20), 1.0, {color = Color.RED})
	cars._homes[own] = {xform = own.transform, idle = 0.0}
	own.driver = "player"
	t.ok(work.mine.fits(own), "своя машина не подошла")
	work.mine.take(own)
	own.driver = ""
	work.mine._store()
	t.ok(own.has_meta("mine") and not cars._homes.has(own), "своя машина уедет на стоянку")
	t.ok(work.marks().any(func(m: Array) -> bool: return m[0] == "w:mine"), "нет значка своей машины")
	game._systems.save.store("my_car", JSON.parse_string(JSON.stringify(game._systems.save.take("my_car"))))
	var again := Mine.new()
	again.game = game
	again.work = work
	again.restore()
	t.ok(again.at() != null and again.at().distance_to(Vector3(20, 0, 20)) < 0.5, "место своей машины не сохранилось")
	again.free()
	e._close(game)


## служебную били на вызове: задача ждёт ту же машину, в которой сидит игрок
func test_car_survives(t: Object) -> void:
	var e := Engine_.new()
	var game: Game = await e._world()
	var work: Work = game._systems.work
	work.jobs.build.car = {kind = "truck", spots = [[8.0, 0.0, 14.0, 90.0]]}
	work.begin_shift("build", false)
	var car := work.car()
	for i in 20:
		car.hurt(1000.0)
	for i in 100:
		work._watch_car(0.1)
	t.ok(work.car() == car and car.health > 0.0, "вместо побитой служебной выдали другую")
	work.end_shift()
	t.ok(car.least_health == 0.0, "после смены машина осталась небьющейся")
	e._close(game)

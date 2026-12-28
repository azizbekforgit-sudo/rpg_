extends RefCounted
## Погоня на настоящей физике, без окна: четыре беглеца едут по своим кольцам, с дороги не съезжают и дольше 6 с не стоят.
## Упёрся в стену: сдаёт назад, на третий раз глохнет, водитель выходит.

const Rail := preload("res://scripts/work/police/rail.gd")
const Roads := preload("res://tests/test_police_roads.gd")
const Engine_ := preload("res://tests/test_work_engine.gd")
const Pursuit := preload("res://scripts/work/police/pursuit.gd")
const G := preload("res://scripts/cars/road_graph.gd")
const FAST := 4.0 ## во сколько раз быстрее часов
const LONG := 70.0 ## с игры
const DT := 1.0 / 60.0


func _quick(on: bool) -> void:
	Engine.physics_ticks_per_second = int(60 * FAST) if on else 60
	Engine.max_physics_steps_per_frame = 32 if on else 8
	Engine.time_scale = FAST if on else 1.0


func _floor(root: Node3D, at: Vector3, size: float) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(size, 1, size)
	body.add_child(shape)
	body.position = Vector3(at.x, at.y - 0.5, at.z)
	root.add_child(body)


func test_loops_on_wheels(t: Object) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	Game.testing = false
	var root := Node3D.new()
	tree.root.add_child(root)
	G.nearest_link(Vector3.ZERO) # читает дороги
	_floor(root, Vector3(300, G.y * U.STUD, 700), 6000.0)
	var runs := []
	for v: Dictionary in Roads.new()._variants("pursuit"):
		var game := Game.new()
		var hero := Node3D.new()
		root.add_child(hero)
		game._focus = hero
		var path := Rail.through(v.loop, true, 2)
		var car := Car.create(str(v.kind))
		root.add_child(car)
		car.driver = "npc"
		var rail := Rail.new()
		var top := 40.0
		rail.setup(game, car, path, top * Pursuit.BURST, top * Pursuit.TURN)
		rail.power = 17.0
		rail.place(6.0)
		runs.append({id = v.id, game = game, hero = hero, car = car, rail = rail, off = -INF, still = 0.0, most = 0.0, lag = 0.0, way = 0.0, was = car.position})
	_quick(true)
	for i in 3:
		await tree.physics_frame
	for i in int(LONG / DT):
		for r: Dictionary in runs:
			var car: Car = r.car
			r.hero.global_position = car.global_position + car.global_basis.z * 40.0
			r.rail.step(DT, 40.0 * Pursuit.TOP)
			if i % 6 == 0:
				r.off = maxf(r.off, Roads._outside(car.global_position))
				r.way += car.position.distance_to(r.was)
				r.was = car.position
				r.lag = maxf(r.lag, car.global_position.distance_to(Rail.Convoy.point(r.rail.path, r.rail.sums, r.rail.at)[0]))
				r.still = r.still + DT * 6.0 if r.rail.moving() < 1.0 else 0.0
				r.most = maxf(r.most, r.still)
		await tree.physics_frame
	_quick(false)
	for r: Dictionary in runs:
		print("      ", r.id, ": ", int(r.way), " м за ", int(LONG), " с, за край дороги ", snappedf(r.off, 0.1), " м, отставал ", snappedf(r.lag, 0.1), " м, стоял ", snappedf(r.most, 0.1), " с")
		t.ok(r.off < 1.0, "погоня %s: съехал с дороги на %.1f м" % [r.id, r.off])
		t.ok(r.most < 6.0, "погоня %s: стоял %.1f с" % [r.id, r.most])
		t.ok(r.way > LONG * 15.0, "погоня %s: проехал всего %d м" % [r.id, r.way])
		t.ok(r.car.global_basis.y.y > 0.9, "погоня %s: перевернулся" % r.id)
		r.game.free()
	root.free()


func test_stall(t: Object) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var game := await Engine_.new()._world(true)
	var work: Work = game._systems.work
	work.jobs.police.erase("car")
	work.begin_shift("police", false)
	var got := work.give("pursuit", "v1")
	var task: PoliceTask = work.task
	t.ok(got and task != null, "погоня началась")
	var root: Node3D = game.get_meta("root")
	var car: Car = task.car
	_floor(root, Vector3(car.position.x, G.y * U.STUD, car.position.z), 900.0)
	var ahead: Array = Rail.Convoy.point(task.rail.path, task.rail.sums, 24.0)
	var wall := StaticBody3D.new() # во всю дорогу
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(60, 6, 1)
	wall.add_child(shape)
	root.add_child(wall)
	wall.global_transform = Transform3D(Basis.looking_at(ahead[1]), ahead[0])
	game._systems.cars.process_mode = Node.PROCESS_MODE_INHERIT
	Game.testing = false
	_quick(true)
	var time := 0.0
	var most := 0
	while time < 60.0 and work.task != null and work.task.phase in ["go", "chase"]:
		game._systems.player.global_position = car.global_position + car.global_basis.z * 30.0
		work.tick(DT)
		time += DT
		most = maxi(most, task.stalls)
		await tree.physics_frame
	_quick(false)
	Game.testing = true
	t.ok(work.task != null and work.task.phase != "chase" and most >= Pursuit.STALLS, "у стены заглох: шаг %s, раз %d, за %d с" % [work.task.phase if work.task else "нет", most, time])
	print("      у стены: заглох за ", int(time), " с")
	work.end_shift()
	Engine_.new()._close(game)

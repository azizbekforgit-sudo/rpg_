extends SceneTree
## Живая проверка этапа 2 без окна: разбитая едет, R возвращает на дорогу, гудок, фары, E.
## godot --headless --path . -s tools/stage2_live.gd
var bad := 0
func ok(yes: bool, what: String) -> void:
	print(("ок: " if yes else "НЕТ: ") + what)
	bad += 0 if yes else 1
func hold(action: String, sec: float) -> void:
	Input.action_press(action)
	await create_timer(sec).timeout
	Input.action_release(action)
func _initialize() -> void:
	Game.testing = true
	Game.quality = "pc"
	var game: Game = load("res://scenes/navoi.tscn").instantiate()
	root.add_child(game)
	if not game.is_ready:
		await game.started
	await create_timer(1.0).timeout
	var cars := game.sys("cars")
	var enter := game.sys("enter")
	var traffic := game.sys("traffic")
	var player: Node3D = game.sys("player")
	var G := preload("res://scripts/cars/road_graph.gd")
	# длинная прямая рядом
	var best := 0
	for i in range(1, G.links.size()):
		if G.lane_count(i, 1) >= 1 and G.links[i].len > 320.0 and (best == 0 or G.lane_point(i, 1, 0.5)[0].distance_to(player.global_position / U.STUD) < G.lane_point(best, 1, 0.5)[0].distance_to(player.global_position / U.STUD)):
			best = i
	var p: Array = G.lane_point(best, 1, 0.08)
	var yaw := atan2(-p[1].x, -p[1].z)
	player.teleport(p[0] * U.STUD + Vector3.UP, yaw)
	await create_timer(3.0).timeout
	traffic.enabled = false
	await create_timer(1.0).timeout
	var car: Car = cars.spawn("taxi", p[0] * U.STUD + Vector3.UP, yaw)
	enter.put(car)
	await create_timer(0.5).timeout
	ok(enter.car_of_player() == car and car.driver == "player", "за рулём")
	# 11
	car.hurt(1000.0)
	var top := 0.0
	Input.action_press("move_forward")
	for i in 80:
		await create_timer(0.1).timeout
		top = maxf(top, car.speed * 3.6)
	Input.action_release("move_forward")
	ok(car.health == 0.0 and top > 38.0 and top < 52.0, "с нулём здоровья едет %.0f км/ч" % top)
	car.repair()
	ok(is_equal_approx(car.engine(), 1.0), "ремонт вернул мотор")
	# 12: стоит на колёсах в стороне от дороги
	var side: Vector3 = p[1].cross(Vector3.UP)
	await hold("handbrake", 2.0)
	var away := car.global_position + side * 14.0
	car.halt()
	car.place(Transform3D(Basis(Vector3.UP, yaw + 1.2), away + Vector3.UP * 0.5))
	await create_timer(1.0).timeout
	enter._jam = 3.0
	ok(enter.jammed(), "видит, что застрял")
	var from := car.global_position
	await hold("flip", 0.7)
	ok(car.global_position.distance_to(from) < 1.0, "короткое R не переносит")
	await create_timer(0.2).timeout
	await hold("flip", 1.8)
	ok(car.global_position.distance_to(from) > 4.0, "держал R: перенесло на %.0f м" % car.global_position.distance_to(from))
	ok(cars.road_under(car.global_position).pos.distance_to(car.global_position) < 3.0, "стоит на полосе")
	# 17 и 19
	traffic.enabled = true
	car.place(Transform3D(Basis(Vector3.UP, yaw), p[0] * U.STUD + Vector3(0, car.height, 0)))
	for id: int in traffic.core.cars.keys():
		traffic.remove(id)
	traffic.enabled = false
	await create_timer(0.7).timeout
	traffic.enabled = true
	var c: Object = traffic.core.add(best, 1, 0.08 * G.links[best].len + 45.0)
	ok(c != null, "попутная впереди есть")
	if c:
		await create_timer(0.5).timeout
		car.halt()
		var at: Vector3 = (c.pos - c.look * 38.0) * U.STUD
		car.place(Transform3D(Basis(Vector3.UP, atan2(-c.look.x, -c.look.z)), at + Vector3(0, car.height, 0)))
		await create_timer(0.1).timeout
		print("до копии м: ", snapped(traffic._ahead(car, c), 0.1))
		Input.action_press("horn")
		await create_timer(0.1).timeout
		Input.action_release("horn")
		ok(c.give > 0.0 and c.rush, "услышала гудок")
		await create_timer(2.5).timeout
		ok(c.shift > 1.0, "прижалась вправо: %.1f studs" % c.shift)
	await create_timer(6.0).timeout
	traffic._night = true
	traffic._headlights()
	var views: Array = traffic._views.values()
	var lit := views.filter(func(v: Car) -> bool: return v.extras.lights).size()
	var beams := views.filter(func(v: Car) -> bool: return not v.extras._beams.is_empty() and v.extras._beams[0].visible).size()
	ok(views.size() > 0 and lit == views.size() and beams <= 4, "ночью машин %d, горят %d, лучи у %d" % [views.size(), lit, beams])
	print("ИТОГО плохих ", bad)
	quit(bad)

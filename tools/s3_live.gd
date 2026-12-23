extends SceneTree
## Задача 55: мозг вживую. Каждый случай в настоящей игре и свой снимок docs/proof/s3_live_*.png.
## Аргументы: имя (не нужно), дальше случаи: car arrest medic thief talk shop

var game: Game
var cam: Camera3D
var people: Node
var brain: Node
var player: CharacterBody3D
var home := Vector3.ZERO


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	seed(12)
	Game.testing = true
	for a in InputMap.get_actions():
		InputMap.action_erase_events(a)
	game = load("res://scenes/navoi.tscn").instantiate()
	root.add_child(game)
	if not game.is_ready:
		await game.started
	people = game.sys("people")
	brain = game.sys("brain")
	player = game.sys("player")
	brain.director.enabled = false
	cam = Camera3D.new()
	cam.fov = 60
	game.add_child(cam)
	home = Game.SPAWN + Vector3(-6, -0.8, 6)
	await _wait(1.0)
	for name: String in args.slice(1):
		print("== ", name)
		await call("_case_" + name)
	print("статическая память ", int(OS.get_static_memory_usage() / 1048576), " МБ, видео ", int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576), " МБ")
	quit()


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _clean() -> void:
	for n: Variant in people.all():
		if not n.keep:
			people.despawn(n.id)


func _look(at: Vector3, from: Vector3) -> void:
	cam.look_at_from_position(at + from, at + Vector3.UP * 0.8)
	cam.make_current()


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://docs/proof/s3_live_%s.png" % name)


func _resident(model: int, at: Vector3, opts := {}) -> Variant:
	opts.keep = true
	return people.get_npc(people.spawn(model, at, opts))


## житель дерётся, а игрок за рулём: вытаскивает из машины
func _case_car() -> void:
	var enter: Node = game.sys("enter")
	var car: Node3D = null
	for c: Node3D in game.sys("cars").all:
		if not c.has_meta("story_locked") and c.kind == "gentra" or (car == null and not c.has_meta("story_locked")):
			car = c
	print("машин ", game.sys("cars").all.size(), ", беру ", car.kind, " место ", enter.door_spot(car, car.driver_seat(), -1.0))
	player.teleport(car.to_global(Vector3(-2.0, 0.3, 0)), 0.0)
	await _wait(1.0)
	_clean()
	enter.enter(car)
	await _wait(5.0)
	print("за рулём: ", enter.car_of_player() != null, " машина ", car.kind)
	var n: Variant = _resident(11, car.to_global(Vector3(-5.0, 0, 0)), {stat = "tough"})
	brain.force(n, "Fight", {enemy = {kind = "player", id = 1}, story = true})
	_look(car.global_position, Vector3(-6, 3, -4))
	for i in 20:
		await _wait(0.25)
		if enter.car_of_player() == null:
			break
	print("вытащил: ", enter.car_of_player() == null, " житель ", n.state, " до игрока ", snappedf(n.pos.distance_to(player.global_position), 0.1), " м")
	await _wait(0.4)
	await _shot("car")
	await _wait(3.0)
	print("после выхода: hp игрока ", player.hp)
	people.despawn(n.id)
	player.heal(100.0)


## розыск: полицейский подходит и берёт стоящего игрока
func _case_arrest() -> void:
	var wanted: Node = game.sys("wanted")
	player.teleport(home, 0.0)
	await _wait(1.0)
	_clean()
	var cop: Variant = _resident(people.service_models("police")[0], home + Vector3(0, 0, -9), {role = "police", stat = "cop"})
	var got := [0]
	wanted.busted.connect(func(n: int) -> void: got[0] = n, CONNECT_ONE_SHOT)
	wanted.report("hitCop", player.global_position)
	print("звёзд ", wanted.stars)
	_look(player.global_position, Vector3(5, 3, 1))
	for i in 160:
		await _wait(0.25)
		if got[0] > 0:
			break
		if i % 20 == 0:
			print("  полицейский ", cop.state, " задача ", brain.task_of(cop).get("type", "нет"), " до игрока ", snappedf(cop.pos.distance_to(player.global_position), 0.1))
	print("арест: ", got[0] > 0, " звёзд ", wanted.stars)
	await _shot("arrest")
	await _wait(3.0)
	wanted.clear()


## лежачий и вызов 103
func _case_medic() -> void:
	var wanted: Node = game.sys("wanted")
	player.teleport(home, 0.0)
	await _wait(11.0)
	_clean()
	var lying: Variant = _resident(12, home + Vector3(0, 0, -4))
	lying.hp = 0.0
	await _wait(1.5)
	print("лежит: ", lying.state, "; вызов принят ", wanted.call_service("103", lying.pos))
	_look(lying.pos, Vector3(4, 3, 2))
	var shot := false
	for i in 240:
		await _wait(0.25)
		for n: Variant in people.all():
			if not shot and n.anim == "heal":
				await _wait(1.0)
				await _shot("medic")
				shot = true
		if lying.state != "Down":
			break
		if i % 40 == 0:
			for n: Variant in people.all():
				if brain.task_of(n).get("type", "") == "medic":
					print("  медик ", n.id, " ", n.state, " до лежачего ", snappedf(n.pos.distance_to(lying.pos), 0.1))
	print("поднят: ", lying.state != "Down", " hp ", lying.hp, " лечение видели ", shot)
	if not shot:
		await _shot("medic")


## карманник: выходит из-за угла, хватает, убегает
func _case_thief() -> void:
	player.teleport(home + Vector3(0, 0, 14), 0.0)
	await _wait(1.0)
	_clean()
	people._clock += 130.0 # игрок больше не новичок
	var node := FootGraph.nearest(player.global_position + Vector3(0, 0, 6))
	var victim: Variant = _resident(3, FootGraph.pos[node], {stat = "suit"})
	brain.director.enabled = true
	brain.director._next = 0.0
	var thief: Variant = null
	var stage := ""
	for i in 240:
		await _wait(0.25)
		if not brain.director.jobs.is_empty():
			var id: int = brain.director.jobs.keys()[0]
			thief = people.get_npc(id)
			var now: String = brain.director.jobs[id].stage
			if thief:
				_look(thief.pos, Vector3(4, 4, 4))
				if now != stage:
					print("  преступник ", id, ": ", now, ", до жертвы ", snappedf(thief.pos.distance_to(people.get_npc(brain.director.jobs[id].victim).pos), 0.1), " м")
					stage = now
			if now == "escape":
				await _wait(0.5)
				break
	var mark: Variant = people.get_npc(brain.director.jobs.values()[0].victim) if not brain.director.jobs.is_empty() else null
	print("кража: ", stage == "escape", " преступник ", thief.state if thief else "нет", " жертва ", mark.state if mark else "нет")
	await _shot("thief")
	brain.director.enabled = false


## клавиша T рядом с прохожим
func _case_talk() -> void:
	player.teleport(home, 0.0)
	await _wait(1.0)
	_clean()
	var n: Variant = _resident(5, player.global_position + Vector3(0, 0, -1.4))
	await _wait(0.6)
	_look(n.pos, Vector3(3.5, 1.8, 1.5))
	var e := InputEventAction.new()
	e.action = "talk"
	e.pressed = true
	Input.parse_input_event(e)
	await _wait(0.8)
	print("разговор: ", n.state)
	await _shot("talk")
	people.despawn(n.id)


## вошли в заведение: приветствие; выстрел: гости бегут в дверь
func _case_shop() -> void:
	var rooms: Node = game.sys("rooms")
	var room: Dictionary = rooms.live.filter(func(r: Dictionary) -> bool: return r.place.kind == "Cafe")[0]
	var crew: Node = null
	for c: Node in people.get_children():
		if c is RoomPeople:
			crew = c
	player.teleport(RoomPeople.point(room.place, 0, 27) + Vector3.UP * 0.3, 0.0)
	await _wait(4.0)
	player.teleport(RoomPeople.point(room.place, 0, 12) + Vector3.UP * 0.3, 0.0)
	cam.look_at_from_position(RoomPeople.point(room.place, 12, 16) + Vector3.UP * 3.0, RoomPeople.point(room.place, -4, -6) + Vector3.UP * 1.0)
	cam.make_current()
	await _wait(1.0)
	var said := crew.get_children().filter(func(c: Node) -> bool: return c is Label3D)
	print("приветствие: ", said[0].text if not said.is_empty() else "нет")
	await _shot("hello")
	var crowd: Dictionary = crew.crowds[room.place.id]
	brain.emit("shot", player.global_position, {source = {kind = "player", id = 1}})
	await _wait(2.0)
	await _shot("flee")
	await _wait(3.0)
	for p: Dictionary in crowd.people:
		var n: Variant = people.get_npc(p.id)
		if n:
			print("  ", "работник" if p.worker else "гость", " ", n.state, " от центра ", snappedf(n.pos.distance_to(RoomPeople.point(room.place, 0, 0)), 0.1), " м, внутри ", RoomLogic.gap(room.place, n.pos.x / U.STUD, n.pos.z / U.STUD) == 0.0)


## плашка награды: подсказки «T» под ней нет
func _case_banner() -> void:
	player.teleport(home, 0.0)
	await _wait(1.0)
	_clean()
	var n: Variant = _resident(5, player.global_position + Vector3(0, 0, -1.4))
	await _wait(0.6)
	_look(n.pos, Vector3(3.5, 1.8, 1.5))
	await _wait(0.2)
	print("подсказка до плашки: ", brain._hint.visible)
	game.sys("hud").done("Седьмой пассажир", 500000)
	await _wait(0.6)
	print("подсказка под плашкой: ", brain._hint.visible)
	await _shot("banner")
	people.despawn(n.id)


## угонщик: идёт к медленной машине потока и уезжает
func _case_carjack() -> void:
	var traffic: Node = game.sys("traffic")
	var director: CrimeDirector = brain.director
	people._clock += 130.0
	var done := false
	var shot := false
	for attempt in 8:
		var slow := -1
		for i in 360:
			for c: Variant in traffic.core.cars.values():
				var at: Vector3 = c.pos * U.STUD
				if c.speed * U.STUD < 1.0 and at.distance_to(Game.SPAWN) > 25.0:
					slow = c.id
					break
			if slow >= 0:
				break
			if i % 120 == 0:
				player.teleport((home if i == 0 else _street(i)) + Vector3.UP * 0.3, 0.0)
			if i % 40 == 39:
				print("  ждём: машин в потоке ", traffic.core.cars.size(), ", самая медленная ", traffic.core.cars.values().map(func(c: Variant) -> float: return snappedf(c.speed * U.STUD, 0.1)).min())
			await _wait(0.5)
		if slow < 0:
			print("  медленной машины нет")
			return
		var car_pos: Vector3 = traffic.get_car(slow).pos
		var node := FootGraph.nearest(car_pos + Vector3(12, 0, 0))
		player.teleport(FootGraph.pos[node] + Vector3.UP * 0.3, 0.0)
		await _wait(0.5)
		_clean()
		var id: int = director._spawn_criminal(car_pos)
		if not id or traffic.get_car(slow).is_empty():
			continue
		brain.direct(id, true)
		director.jobs[id] = {kind = "carjack", victim = -1, car = slow, from = brain.now(), follow = 1.0, stage = "follow", move_at = 0.0, rewarded = false}
		director.enabled = true
		director._next = INF
		for i in 100:
			await _wait(0.25)
			var thief: Variant = people.get_npc(id)
			if thief == null:
				done = true
				break
			var info: Dictionary = traffic.get_car(slow)
			if info.is_empty() or not director.jobs.has(id):
				break
			var gap: float = thief.pos.distance_to(info.pos)
			_look(thief.pos, Vector3(4, 4, 4))
			if gap < 4.0 and not shot:
				shot = true
				await _shot("carjack")
		print("  попытка ", attempt + 1, ": машина ", slow, " угнана: ", done)
		director.enabled = false
		if done:
			break
	print("угон: ", done, " снимок ", shot)


## телефон: подпись без клавиши, кнопка «ГОВОРИТЬ» начинает разговор
func _case_phone() -> void:
	player.teleport(home, 0.0)
	await _wait(1.0)
	_clean()
	Game.quality = "phone"
	var touch: Node = game.sys("touch")
	touch.visible = true
	var n: Variant = _resident(5, player.global_position + Vector3(0, 0, -1.4))
	await _wait(0.8)
	_look(n.pos, Vector3(3.5, 1.8, 1.5))
	await _wait(0.3)
	print("подпись: ", brain._hint.text, ", кнопка на экране: ", touch._current().has("talk"))
	await _shot("phone_hint")
	touch._send("talk", 1.0)
	await _wait(0.3)
	touch._send("talk", 0.0)
	print("после кнопки состояние жителя: ", n.state)
	Game.quality = "pc"
	people.despawn(n.id)


## задача 65: сесть в каждую машину так же, как долгий прогон; где не вышло, почему
func _case_board() -> void:
	var enter: Node = game.sys("enter")
	var cars: Array = game.sys("cars").all.filter(func(c: Node3D) -> bool: return not c.has_meta("story_locked"))
	var bad := 0
	print("машин ", cars.size())
	for car: Node3D in cars:
		if not is_instance_valid(car):
			continue
		if enter.car_of_player() != null or enter.busy():
			enter.eject()
			await _wait(0.6)
		player.teleport(car.to_global(Vector3(-2.2, 0.3, 0)), 0.0)
		await _wait(0.8)
		enter.enter(car)
		var started: bool = enter.busy() or enter.car_of_player() != null
		await _wait(4.0)
		if enter.car_of_player() != null:
			continue
		bad += 1
		var seat: int = car.driver_seat()
		print("  не сел: ", car.kind, " начал=", started, " всё ещё идёт=", enter.busy(), " до сиденья=", snappedf(player.global_position.distance_to(car.seat_position(seat)) / U.STUD, 0.1),
			" двери=", [enter.door_spot(car, seat, -1.0) != null, enter.door_spot(car, seat, 1.0) != null], " половина=", snappedf(car.half.x, 0.1), "x", snappedf(car.half.z, 0.1),
			" скорость=", snappedf(car.linear_velocity.length() / U.STUD, 0.1), " наклон=", snappedf(car.global_basis.y.y, 0.01), " водитель=", car.driver, " hp=", player.hp)
		await _shot("board_%d" % bad)
	print("не сел в ", bad, " из ", cars.size())


func _street(i: int) -> Vector3:
	var node := 1 + (i * 37) % (FootGraph.pos.size() - 1)
	return FootGraph.pos[node]

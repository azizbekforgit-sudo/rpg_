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

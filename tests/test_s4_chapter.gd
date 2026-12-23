extends RefCounted
## ГЛАВНЫЙ ТЕСТ: робот-игрок в настоящей сцене проходит все 15 этапов и каждый провал.
## В погоне отставшее такси переставляется за красную (робот не умеет срезать по односторонним).
## Долгий (минуты), поэтому только отдельно: python tools/godot.py test s4_chapter
## Ролики пропускает кнопкой; за рулём жмёт действия управления, едет по графу; в драке
## подходит телепортом и бьёт настоящим ударом; к листу ставится телепортом.

const Logic := preload("res://scripts/game/drive_logic.gd")
const Graph := preload("res://scripts/cars/road_graph.gd")
const SCALE := 3.0

var tree: SceneTree
var game: Game
var story: Node
var _route := {points = [], age = 0.0}
var _stuck := {slow = 0.0, back = 0.0}
var _hit := 0.0
var _ram := 1.5
var _far := 0.0
var _best := INF
var _lost := 0.0


func test_chapter(t: Object) -> void:
	if not OS.get_cmdline_user_args().has("s4_chapter"):
		_log("test_s4_chapter ПРОПУЩЕН: запускать отдельно (test s4_chapter)")
		t.ok(true, "пропущен")
		return
	tree = Engine.get_main_loop() as SceneTree
	await tree.process_frame
	Game.testing = true
	Game.quality = "phone"
	game = load("res://scenes/navoi.tscn").instantiate()
	tree.root.add_child(game)
	if not game.is_ready:
		await game.started
	story = game.sys("story")
	Engine.time_scale = SCALE
	Engine.physics_ticks_per_second = int(60 * SCALE)
	Engine.max_physics_steps_per_frame = 32
	await _wait(1.0)
	await _whole(t)
	await _failures(t)
	_release()
	Engine.time_scale = 1.0
	game.queue_free()


## вывод тестов обрезается, поэтому ход пишем ещё и в файл
func _log(text: String) -> void:
	print("      ", text)
	var path := "res://.agents/team1/tmp/chapter_run.txt"
	var file := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
	if file:
		file.seek_end()
		file.store_line(text)


func _wait(seconds: float) -> void:
	await tree.create_timer(seconds).timeout


func _whole(t: Object) -> void:
	# первый этап: подойти к профессору и ответить E
	var places: Object = story._part("places")
	var start: Dictionary = places.get_place("start")
	_teleport(places.offset(start, 14, 3).pos)
	await _wait(1.0)
	var ask: Dictionary = story.ask(game.focus().global_position)
	t.ok(not ask.is_empty(), "профессор спрашивает")
	if ask.is_empty():
		return
	ask.call.call()
	var seen := ["meet"]
	var money: int = game.sys("economy").money
	var stage := ""
	var spent := 0.0
	while story.busy():
		if story.stage_id != stage:
			if stage != "":
				_log("этап %s пройден за %d с" % [stage, int(spent)])
			stage = story.stage_id
			seen.append(stage)
			spent = 0.0
			_best = INF
			_lost = 0.0
		if spent > 300.0:
			t.ok(false, "этап %s не проходится за 300 с: %s" % [stage, _state()])
			story.abort()
			break
		var dt := await _frame()
		if stage == "chase" and int((spent + dt) / 20.0) != int(spent / 20.0):
			var cars: Object = story._run.cars
			_log("погоня %d с: попытка %d, красная %d hp %s, такси %s" % [int(spent), story._run.try, int(cars.health("red")), _where("red"), _where("taxi")])
		spent += dt
		_play(dt)
	_release()
	var want := []
	for s: Dictionary in story.data.stages:
		want.append(s.id)
	t.ok(seen == want, "пройдены все этапы: %s" % [seen])
	t.ok(game.sys("economy").money - money == int(story.data.reward), "награда 500 000")


func _failures(t: Object) -> void:
	story.abort()
	for s: Dictionary in story.data.stages:
		for reason: String in s.get("fail", []):
			story.abort()
			await _wait(0.5)
			game.sys("player").hp = 100.0
			story.begin()
			story.stage_id = s.id
			await _wait(1.5)
			match reason:
				"car_destroyed":
					story._run.cars._damage("taxi", 1000.0)
				"knocked_out":
					game.sys("player").hurt(1000.0)
				"time":
					story._attempt.module._elapsed = 10000.0
				"busted":
					game.sys("wanted").busted.emit(3)
			var waited := 0.0
			while waited < 15.0 and not (story.busy() and story._run.try == 2 and not story._attempt.is_empty()):
				waited += await _frame()
			t.ok(waited < 15.0 and story.stage_id == s.id, "%s: провал %s повторяет только этап (%s)" % [s.id, reason, _state()])
	story.abort()


func _where(name_: String) -> Vector3:
	var car: Object = story._run.cars.get_car(name_)
	return (car.global_position / U.STUD).round() if car else Vector3.ZERO


func _state() -> String:
	var car: Object = game.sys("enter").car_of_player()
	return "этап %s, поз %s, в машине %s" % [story.stage_id, (game.focus().global_position / U.STUD).round(), car != null]


func _frame() -> float:
	var before := Time.get_ticks_usec()
	await tree.process_frame
	return (Time.get_ticks_usec() - before) / 1e6 * SCALE


func _teleport(studs: Vector3) -> void:
	game.sys("player").teleport((studs + Vector3(0, 3, 0)) * U.STUD)


func _release() -> void:
	for a: String in ["move_forward", "move_back", "move_left", "move_right", "handbrake"]:
		Input.action_release(a)


func _press(action: String, strength: float) -> void:
	if strength > 0.01:
		Input.action_press(action, minf(strength, 1.0))
	else:
		Input.action_release(action)


func _play(dt: float) -> void:
	var module: Object = story._attempt.get("module")
	if module == null or story._attempt.closed:
		_release()
		return
	var stage: Dictionary = {}
	for s: Dictionary in story.data.stages:
		if s.id == story.stage_id:
			stage = s
	var places: Object = story._run.places
	match stage.type:
		"video":
			_release()
			module._skipped = true
		"drive_to":
			_drive_stuck(places.get_place(stage.place), dt)
			_drive(places.get_place(stage.place).pos, dt, stage.has("stop_within"))
		"escape":
			_drive(places.get_place("drop").pos, dt, false)
		"chase":
			var red: Object = story._run.cars.get_car(stage.target.car)
			if red:
				_chase(red, dt)
		"fight":
			_release()
			_fight(stage, dt)
		"pickup":
			_teleport(module._at)
		"police":
			_release()


func _drive(to: Vector3, dt: float, stop: bool, top := 90.0) -> void:
	var car: Object = game.sys("enter").car_of_player()
	if car == null:
		_release()
		return
	var pos: Vector3 = car.global_position / U.STUD
	var look: Vector3 = -car.global_basis.z
	var away := Vector2(to.x - pos.x, to.z - pos.z).length()
	var goal := to
	if away > Logic.NEAR:
		_route.age -= dt
		if _route.age <= 0 or _route.points.is_empty():
			_route = {points = Logic.route(Graph, pos, look, to), age = 2.0}
		while _route.points.size() > 1 and Logic.passed(pos, look, _route.points[0]):
			_route.points.pop_front()
		goal = _route.points[0]
	var rel: Vector3 = car.global_transform.affine_inverse() * (goal * U.STUD) / U.STUD
	var speed := top
	if stop:
		speed = clampf((away - 8.0) * 0.6, 0.0, top)
	var forward: float = car.speed / U.STUD
	var out: Array = Logic.drive(rel.x, rel.z, forward, speed)
	if stop and away < 16.0:
		out = [-1.0 if forward > 3.0 else 0.0, 0.0]
	elif Logic.stuck(_stuck, car.linear_velocity.length() / U.STUD, dt):
		out = [-1.0, -out[1]]
		_route.points = []
	if car.global_basis.y.y < 0.4:
		car.flip()
	_press("move_forward", out[0])
	_press("move_back", -out[0])
	_press("move_right", out[1])
	_press("move_left", -out[1])
	_press("handbrake", 1.0 if stop and away < 16.0 and absf(forward) < 8.0 else 0.0)


## догнать убегающего: не обгонять, а если он остался сзади и идёт следом, подождать
func _chase(red: Object, dt: float) -> void:
	var car: Object = game.sys("enter").car_of_player()
	if car == null:
		_release()
		return
	var rel: Vector3 = car.global_transform.affine_inverse() * red.global_position / U.STUD
	var away := Vector2(rel.x, rel.z).length()
	var theirs: float = red.linear_velocity.dot(-car.global_basis.z) / U.STUD # его скорость в мою сторону
	# отстал: робот не водитель, переставляем такси за красную; таранит он по-настоящему
	_far = _far + dt if away > 100.0 else 0.0
	if _far > 6.0:
		_far = 0.0
		var way: Vector3 = -red.global_basis.z
		way = Vector3(way.x, 0, way.z).normalized()
		car.global_transform = Transform3D(Basis(Vector3.UP, atan2(-way.x, -way.z)), red.global_position - way * 40.0 * U.STUD + Vector3.UP * 0.2)
		car.linear_velocity = red.linear_velocity + way * 20.0 * U.STUD
		car.angular_velocity = Vector3.ZERO
		car.reset_physics_interpolation()
		return
	# после удара отъезжаем и бьём снова
	_ram += dt
	if away < 18.0 and _ram > 1.5:
		_ram = -1.0
	if _ram < 0:
		_press("move_forward", 0.0)
		_press("move_back", 1.0)
		_press("handbrake", 0.0)
		return
	if rel.z > 0 and theirs > 20 and away < 200: # позади и едет туда же
		_press("move_forward", 0.0)
		_press("move_back", 1.0 if car.speed / U.STUD > theirs * 0.5 else 0.0)
		_press("move_right", 0.0)
		_press("move_left", 0.0)
		_press("handbrake", 0.0)
		return
	var lead: Vector3 = red.global_position + red.linear_velocity * clampf(away / 150.0, 0.0, 1.0)
	_drive(lead / U.STUD, dt, false, 110.0 if away > 60 else clampf(red.linear_velocity.length() / U.STUD + 35.0, 45.0, 110.0))


## робот заблудился (20 с не становится ближе): ставим такси на 60 studs перед целью
func _drive_stuck(place: Dictionary, dt: float) -> void:
	var car: Object = game.sys("enter").car_of_player()
	if car == null:
		return
	var away: float = Vector2(place.pos.x - car.global_position.x / U.STUD, place.pos.z - car.global_position.z / U.STUD).length()
	if away < _best - 40.0:
		_best = away
		_lost = 0.0
	_lost += dt
	if _lost < 20.0 or away < 80.0:
		return
	_lost = 0.0
	_best = INF
	var at: Dictionary = story._run.places.offset(place, 0, 60)
	car.global_transform = Transform3D(Basis(Vector3.UP, at.yaw), at.pos * U.STUD + Vector3(0, car.height, 0))
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.reset_physics_interpolation()
	_route.points = []
	_log("робот заблудился, такси поставлено перед целью")


func _fight(stage: Dictionary, dt: float) -> void:
	var people: Node = game.sys("people")
	var player: Node3D = game.sys("player")
	_hit -= dt
	if _hit > 0 or story._run.crew == null:
		return
	_hit = 0.6
	for e: Dictionary in stage.enemies:
		var id: int = story._run.crew.npc_id(e.who)
		var npc: Variant = people.get_npc(id) if id else null
		if npc == null or npc.state == "Down":
			continue
		var from: Vector3 = npc.pos + Vector3(0, 0, 3.0 * U.STUD)
		player.teleport(from + Vector3(0, 0.3, 0), 0.0) # лицом на -Z, к врагу
		game.sys("combat").press()
		game.sys("combat").release()
		return

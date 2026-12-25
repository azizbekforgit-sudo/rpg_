extends SceneTree
## Робот-игрок плана 4: проходит главу или миссию ТОЛЬКО действиями управления. Без телепортов и подмены здоровья.
## python tools/plan4_run.py plan4_play 600 <глава> [этап, с которого начать] [этап, после которого стоп] [--shots имя] [--slow]
## <глава> = all: все пять миссий подряд одним заходом, между ними робот едет на своей машине в кружок.
## С этапа из середины начинает сама игра (как аргумент --stage), это для отладки; отчёт только по проходу с начала.

const Logic := preload("res://scripts/game/drive_logic.gd")
const Graph := preload("res://scripts/cars/road_graph.gd")
const Pilot := preload("res://scripts/game/pilot.gd")
const AIM_FROM := 30.0 ## м: ближе из машины уже льёт воду (пушка достаёт на 34)
const MOVES := ["move_forward", "move_back", "move_left", "move_right", "handbrake", "block", "sprint"]

var game: Game
var story: Node
var shots := ""
var speed_up := 3.0
var real_limit := 85000 ## мс настоящего времени, --long: 10 минут
var clock := 0.0 ## с игры
var _route := {points = [], age = 0.0}
var _stuck := Logic.new_state()
var _tour := 0
var _tap_at := {}
var _side := 0.0
var _still := 0.0
var _ram := 9.0
var _shot_n := 0
var _last_at := Vector3.ZERO
var _last_time := 0.0
var _slow_at := 0.0
var _trace_at := 0.0
var _cargo_at := 0.0
var _cut := -1
var _asked := {}
var _answer := 0
var target_car: Object = null ## кого таранит, того не объезжает


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var chapter: String = args[0] if args.size() else "chapter_one"
	var from := args[1] if args.size() > 1 and not args[1].begins_with("-") else ""
	var until := args[2] if args.size() > 2 and not args[2].begins_with("-") else ""
	if args.has("--shots"):
		shots = args[args.find("--shots") + 1]
	if args.has("--long"):
		real_limit = 600000
	if args.has("--short"):
		real_limit = 25000
	if args.has("--slow"):
		speed_up = 1.0
	for dir: String in ["res://scripts/game/", "res://scripts/game/stages/"]: # ошибка разбора: сразу стоп
		for file in DirAccess.get_files_at(dir):
			if file.ends_with(".gd") and not (load(dir + file) as GDScript).can_instantiate():
				say("НЕ ГРУЗИТСЯ ", file)
				quit(1)
				return
	Game.testing = true
	Game.quality = "pc"
	game = load("res://scenes/navoi.tscn").instantiate()
	root.add_child(game)
	if not game.is_ready:
		await game.started
	for act in InputMap.get_actions():
		InputMap.action_erase_events(act) # настоящая клавиатура не мешает
	story = game.sys("story")
	Engine.time_scale = speed_up
	Engine.physics_ticks_per_second = int(60 * speed_up)
	Engine.max_physics_steps_per_frame = 32
	await create_timer(2.0).timeout
	if chapter == "all":
		await _play_chain()
		quit()
		return
	if chapter != "chapter_one" and not story.passed("chapter_one"):
		for id: String in story.chapters: # миссия открыта после предыдущих
			if id == chapter:
				break
			game.sys("economy").chapter(id, 0)
		story._unstand()
		story._stand_up()
		await create_timer(1.0).timeout
	if from != "":
		story.begin(chapter)
		story.stage_id = from
	elif not await _start(chapter):
		quit()
		return
	var money: int = game.sys("economy").money
	await _play_all(until)
	_release()
	await create_timer(1.5).timeout
	say("КОНЕЦ %s: этап %s, идёт %s, награда +%d, всего %d с, память МБ %d видео %d" % [chapter, story.stage_id, story.busy(),
		game.sys("economy").money - money, int(clock), OS.get_static_memory_usage() / 1048576, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576])
	await _shot("end")
	quit()


func _play_chain() -> void:
	for id: String in story.chapters:
		var money: int = game.sys("economy").money
		if not await _start(id):
			return
		await _play_all("")
		_release()
		await create_timer(1.5).timeout
		say("== МИССИЯ %s: %s, награда +%d, всего %d с" % [id, "пройдена" if story.passed(id) else "НЕ ПРОЙДЕНА", game.sys("economy").money - money, int(clock)])
		if not story.passed(id):
			return
	say("ВСЕ МИССИИ ПОДРЯД ПРОЙДЕНЫ")


## подойти к началу главы: пешком, а далеко - как игрок, на своей машине из гаража города нельзя, поэтому бегом
func _start(chapter: String) -> bool:
	for s: Object in story._stands:
		if s._data.id != chapter:
			continue
		var at: Vector3 = s.spot()
		if story.own_car() and at.distance_to(game.focus().global_position) > 10.0: # на своей машине в кружок
			say("еду в кружок: %d м" % game.focus().global_position.distance_to(at))
			var spent := 0.0
			while spent < 400.0 and not story.busy():
				var dt := await _frame()
				spent += dt
				if game.sys("enter").car_of_player() == null:
					_board(story.own_car())
				else:
					_drive(at / U.STUD, dt, true, 95.0)
			_release()
			say("начал за %d с: %s" % [int(spent), story.busy()])
			return story.busy()
		say("иду к началу: %d м" % game.focus().global_position.distance_to(at))
		var t := 0.0
		while t < 400.0 and story.ask(game.focus().global_position).is_empty():
			t += await _frame()
			_walk(at, 1.0)
		_release()
		await _shot("start")
		_tap("interact")
		await create_timer(0.6).timeout
		if story.busy():
			say("начал за %d с" % int(t))
			return true
		say("НЕ НАЧАЛАСЬ: ask=%s" % story.ask(game.focus().global_position))
		return false
	say("НЕТ МЕТКИ ", chapter)
	return false


func _play_all(until: String) -> void:
	var stage := ""
	var try_n := 1
	var spent := 0.0
	var told := 0.0
	while story.busy():
		if story.stage_id != stage or story._run.try != try_n and not story._attempt.is_empty():
			if stage != "":
				say("  == %s: %d с%s" % [stage, int(spent), "" if story.stage_id != stage else " ПРОВАЛ, попытка %d" % story._run.try])
			if until != "" and stage == until and story.stage_id != stage:
				return
			stage = story.stage_id
			try_n = story._run.try
			spent = 0.0
			told = 0.0
			_tour = 1 if stage == "police" else 0 # от полиции вперёд, а не разворотом в неё
			_route.points = []
			if try_n > 6:
				say("СТОП: 6 провалов на %s" % stage)
				return
			var data: Dictionary = story._by_id[stage]
			if data.type not in story.SHOWS:
				var from := Time.get_ticks_msec()
				while story._attempt.get("ctx") == null:
					await process_frame
					if _guard("этап", from):
						return
					if not story.busy():
						return
				await _frame()
				say("этап %s: %s" % [stage, _where()])
				await _shot(stage)
			elif shots != "" and data.type == "scene":
				pass
		var dt := await _frame()
		spent += dt
		told += dt
		if told > 15.0:
			told = 0.0
			say("    %3d с %s" % [int(spent), _where()])
		var here := game.focus().global_position
		if here.distance_to(_last_at) > 3.0:
			_last_at = here
			_last_time = clock
		if clock - _last_time > 5.0 and clock > _slow_at and game.sys("enter").car_of_player():
			_slow_at = clock + 12.0
			say("      застрял: %s, упоров %d, поворот %.1f, точек %d" % [_where(), _stuck.jams, _stuck.turn, _route.points.size()])
			await _shot("slow")
		if clock - _last_time > 45.0 and not _may_stand():
			say("СТОИТ 45 с на %s: %s" % [stage, _where()])
			await _shot("stuck")
			return
		if Time.get_ticks_msec() > real_limit:
			say("ВРЕМЯ РОБОТА ВЫШЛО: %s" % _where())
			await _shot("timeout")
			return
		if spent > 460.0:
			say("НЕ ПРОХОДИТСЯ %s за 420 с: %s" % [stage, _where()])
			return
		_step(dt)


## где игроку положено стоять: ролик, разговор, двор
func _may_stand() -> bool:
	return data_type() in ["video", "scene", "talk", "choice", "police", "firefight", "fight", "pickup"]


var _file: FileAccess
func say(a: Variant, b: Variant = "") -> void:
	if _file == null:
		_file = FileAccess.open("res://.agents/play.txt", FileAccess.WRITE)
	_file.store_line(str(a) + str(b))
	_file.flush()
	print(a, b)


## сторож: стоит в ожидании этапа дольше 20 настоящих секунд
func _guard(note: String, from: int) -> bool:
	if Time.get_ticks_msec() - from < 20000:
		return false
	say("ЖДЁТ %s: этап %s, запуск %s, пауза %s" % [note, story.stage_id, story._attempt, paused])
	quit()
	return true


func data_type() -> String:
	return story._by_id[story.stage_id].type


func _where() -> String:
	var out := ""
	var run: Dictionary = story._run
	if run.is_empty():
		return "-"
	var taxi: Object = run.cars.get_car("taxi")
	if taxi:
		out += "такси %d км/ч hp %d" % [taxi.linear_velocity.length() * 3.6, run.cars.health("taxi")]
		for n: String in run.cars.cars:
			var c: Object = run.cars.get_car(n)
			if n != "taxi" and c:
				var rel: Vector3 = taxi.global_transform.affine_inverse() * c.global_position
				out += " | %s %d м (%s) %d км/ч hp %d" % [n, rel.length(), "спереди" if rel.z < 0 else "сзади", c.linear_velocity.length() * 3.6, run.cars.health(n)]
	var p: Node3D = game.focus()
	out += " | поз %d,%d hp %d звёзд %d цель «%s»" % [p.global_position.x, p.global_position.z, game.sys("player").hp, game.sys("wanted").stars, game.sys("hud").get("_goal")]
	return out


func _shot(name_: String) -> void:
	if shots == "" or DisplayServer.get_name() == "headless":
		return
	_shot_n += 1
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("res://docs/proof/plan5/%s_%02d_%s.jpg" % [shots, _shot_n, name_], 0.85)


func _frame() -> float:
	await process_frame
	var dt := root.get_process_delta_time() # время игры, а не компьютера: иначе секунды зависят от его загрузки
	clock += dt
	return dt


func _release() -> void:
	for a: String in MOVES:
		Input.action_release(a)


func _press(action: String, strength: float) -> void:
	if strength > 0.01:
		Input.action_press(action, minf(strength, 1.0))
	else:
		Input.action_release(action)


func _tap(action: String, every := 0.0) -> void:
	if clock < _tap_at.get(action, -1.0):
		return
	_tap_at[action] = clock + every
	for down: bool in [true, false]:
		var e := InputEventAction.new()
		e.action = action
		e.pressed = down
		if down:
			Input.parse_input_event(e)
		else:
			create_timer(0.12).timeout.connect(Input.parse_input_event.bind(e))


func _click(at: Vector2) -> void:
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = root.get_screen_transform() * at
		e.global_position = e.position
		Input.parse_input_event(e)


func _step(dt: float) -> void:
	var module: Object = story._attempt.get("module")
	if module == null or story._attempt.closed or paused and data_type() not in ["video", "scene", "choice"]:
		_release()
		return
	var stage: Dictionary = story._by_id[story.stage_id]
	var places: Object = story._run.places
	match stage.type:
		"video", "scene":
			_release()
			if OS.get_cmdline_user_args().has("--watch") and stage.type == "scene": # смотрим сценку: снимок на каждый кадр
				if module._at != _cut and module._time > 1.0:
					_cut = module._at
					_shot("cut%d" % _cut)
			elif speed_up > 1.0:
				_tap("skip", 1.0)
		"choice":
			_release()
			if stage != _asked: # мышью по кнопке, верный ответ
				_asked = stage
				_shot("choice")
				for i: int in stage.options.size():
					if stage.options[i].get("right", false) or i == 0:
						_answer = i
				create_timer(1.5).timeout.connect(func() -> void: _click(module._buttons[_answer].get_global_rect().get_center()))
		"drive_to":
			_drive(places.get_place(stage.place).pos, dt, stage.has("stop_within"), 48.0 if stage.has("cargo") else 95.0)
			if clock > _cargo_at:
				_cargo_at = clock + 5.0
				for e: Object in module._extras:
					if "lost" in e and not e.lost.is_empty():
						say("      плов %d %%: %s" % [e._left, e.lost])
		"escape":
			_tour_drive(places, dt, 125.0)
		"chase":
			var red: Object = story._run.cars.get_car(stage.target.car)
			if red:
				_chase(red, dt)
		"police":
			if module._elapsed < 80.0:
				_tour_drive(places, dt, 125.0)
			else:
				var yard: Vector3 = module._yard(game.focus())
				_drive(yard / U.STUD, dt, true, 110.0)
		"race":
			var lola: Object = story._run.cars.get_car("lola_car")
			if lola and module._event and OS.get_cmdline_user_args().has("--help-lola"): # вторая концовка
				var near_: bool = lola.global_position.distance_to(game.focus().global_position) < 5.0
				_drive((lola.global_position + lola.global_basis.z * 5.0) / U.STUD, dt, true, 20.0 if near_ else 95.0)
			else:
				_ring(module, dt)
		"fight":
			_fight(stage, dt)
		"pickup":
			_walk(module._at * U.STUD, 0.5)
		_:
			if module.has_method("bot"): # этап сам знает, куда идти роботу; нажимает всё равно робот
				_order(module.bot(), dt)


## [что, куда (м), ...] от этапа
func _order(o: Array, dt: float) -> void:
	if o.is_empty():
		_release()
		return
	match o[0]:
		"walk":
			_walk(o[1], o[2])
		"drive":
			_drive(o[1] / U.STUD, dt, o[2], o[3])
		"tap":
			_release()
			_tap(o[1], o[2])
		"aim": # встать лицом к точке и держать кнопку; из машины: подъехать, затормозить и держать
			var car: Object = game.sys("enter").car_of_player()
			if car and car.global_position.distance_to(o[1]) > AIM_FROM:
				_press(o[2], 0.0)
				_drive(o[1] / U.STUD, dt, true, 40.0)
				return
			_release()
			if car == null:
				_face(o[1])
			elif car.linear_velocity.length() > 1.0:
				_press("handbrake", 1.0)
			_press(o[2], 1.0)


## круги по городу, чтобы было где уходить
func _tour_drive(places: Object, dt: float, top: float) -> void:
	var list: Array = [places.get_place("start").pos, places.get_place("library").pos, places.get_place("taxi").pos, places.get_place("ambush").pos]
	var to: Vector3 = list[_tour % list.size()]
	var car: Object = game.sys("enter").car_of_player()
	if car and Vector2(to.x - car.global_position.x / U.STUD, to.z - car.global_position.z / U.STUD).length() < 90.0:
		_tour += 1
	_drive(to, dt, false, top)


## гонка: едет по кольцу и тормозит перед поворотом, как человек
func _ring(m: Object, dt: float) -> void:
	if not m._go:
		return
	var car: Object = game.sys("enter").car_of_player()
	if car == null:
		_board()
		return
	var pos: Vector3 = car.global_position / U.STUD
	var s: float = m._mine(car)
	var v: float = maxf(0.0, car.speed) / U.STUD
	var top := 118.0
	for k in 24:
		var d := 10.0 * k
		var turn: float = absf((m._point(s + d - 25.0)[1] as Vector2).angle_to(m._point(s + d + 25.0)[1]))
		if turn > 0.4: # поворот впереди: к нему уже 45 studs/с
			top = minf(top, sqrt(45.0 * 45.0 + 2.0 * 22.0 * maxf(0.0, d - 25.0)))
	var a: Array = m._point(s + clampf(v * 0.55, 22.0, 60.0))
	_drive(Vector3(a[0].x, pos.y, a[0].y), dt, false, top, true)


## видно по прямой, без стен и деревьев: тогда просто туда, как человек
func _open_way(car: Object, to: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(car.global_position + Vector3.UP * 0.6, to * U.STUD + Vector3.UP * 0.6, 1)
	q.exclude = [(car as CollisionObject3D).get_rid()]
	var hit: Dictionary = car.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty() or hit.collider is Car


func _drive(to: Vector3, dt: float, stop: bool, top := 95.0, direct := false) -> void:
	var car: Object = game.sys("enter").car_of_player()
	if car == null:
		_board()
		return
	var pos: Vector3 = car.global_position / U.STUD
	var look: Vector3 = -car.global_basis.z
	var away := Vector2(to.x - pos.x, to.z - pos.z).length()
	var goal := to
	if away > Logic.NEAR and not direct:
		_route.age -= dt
		if _route.age <= 0 or _route.points.is_empty():
			_route = {points = Logic.route(Graph, pos, look, to), age = 2.0}
		while _route.points.size() > 1 and Logic.passed(pos, look, _route.points[0]):
			_route.points.pop_front()
		goal = _route.points[0]
	else:
		_route.points = []
	var back: Variant = Pilot.detour(car, Graph, goal)
	if back != null:
		goal = back
	var rel: Vector3 = car.global_transform.affine_inverse() * (goal * U.STUD) / U.STUD
	var here: Dictionary = Graph.nearest_link(pos)
	var speed: float = Pilot.corner(pos, _route.points, top)
	if not here.is_empty() and Logic.narrow(Graph, here.link): # во дворе не гоняет
		speed = minf(speed, 45.0)
	if stop:
		speed = minf(speed, sqrt(2.0 * (14.0 if car.kind == "fire" else 40.0) * maxf(0.0, away - 14.0)) + 4.0) # грузовик тормозит долго
	var forward: float = car.speed / U.STUD
	var side_ := 0.0
	var out: Array = [-1.0 if forward > 3.0 else 0.0, 0.0]
	if not (stop and away < 22.0):
		var side: float = Pilot.dodge(car, game.sys("cars").all, target_car if is_instance_valid(target_car) else null, forward, _stuck.jams) if rel.z < -14.0 else 0.0
		side_ = side
		if side != 0.0:
			rel = Vector3(side, 0, -maxf(20.0, absf(forward) * 0.5))
		var was: int = _stuck.jams
		out = Logic.maneuver(_stuck, rel.x, rel.z, forward, speed, car.linear_velocity.length() / U.STUD, dt)
		if _stuck.jams > was:
			_route.points = []
	if OS.get_cmdline_user_args().has("--trace") and clock > _trace_at:
		_trace_at = clock + 0.7
		say("  t%.1f поз %.0f,%.0f v%.0f цель %.0f,%.0f rel %.0f,%.0f объезд %.1f жму %.1f,%.1f %s" % [clock, pos.x * U.STUD, pos.z * U.STUD, forward, goal.x * U.STUD, goal.z * U.STUD, rel.x, rel.z, side_, out[0], out[1], _stuck])
		if real_limit < 60000 and absf(forward) < 5.0:
			_shot("trace")
	if car.global_basis.y.y < 0.4:
		_tap("flip", 1.0)
	_press("move_forward", out[0])
	_press("move_back", -out[0])
	_press("move_right", out[1])
	_press("move_left", -out[1])
	_press("handbrake", 1.0 if stop and away < 22.0 and absf(forward) < 8.0 else 0.0)


func _board(car: Object = null) -> void:
	var taxi: Object = car if car else story._run.cars.get_car("taxi")
	if taxi == null:
		_release()
		return
	if game.focus().global_position.distance_to(taxi.global_position) > 2.6:
		_walk(taxi.seat_position(taxi.driver_seat()), 1.0)
	else:
		_release()
		_tap("interact", 3.0)


func _chase(red: Object, dt: float) -> void:
	var car: Object = game.sys("enter").car_of_player()
	if car == null:
		_board()
		return
	target_car = red
	var away: float = red.global_position.distance_to(car.global_position) / U.STUD
	var rel: Vector3 = car.global_transform.affine_inverse() * red.global_position / U.STUD
	_ram += dt
	if away < 18.0 and _ram > 2.4 and car.linear_velocity.distance_to(red.linear_velocity) < 3.0:
		_ram = 0.0
	if _ram < (0.7 if clock - _last_time < 6.0 else 1.6): # отъехать для разгона
		_press("move_forward", 0.0)
		_press("move_back", 1.0)
		return
	var lead: Vector3 = red.global_position + red.linear_velocity * clampf(away / 160.0, 0.0, 0.8)
	var theirs: float = red.linear_velocity.length() / U.STUD
	if rel.z > 0.0 and away > 40.0 and theirs > 15.0 and red.linear_velocity.dot(-car.global_basis.z) > 0: # уже сзади и догоняет сама
		_drive(red.global_position / U.STUD - red.global_basis.z * 200.0, dt, false, 20.0)
		return
	_drive(lead / U.STUD, dt, false, clampf(theirs + clampf(away * 0.5, 40.0, 90.0), 50.0, 135.0), away < 260.0 and _open_way(car, lead / U.STUD))


func _face(to: Vector3) -> float:
	var cam := root.get_camera_3d()
	var player: Node3D = game.sys("player")
	var d := to - player.global_position
	var f := -cam.global_basis.z
	var turn := wrapf(atan2(-d.x, -d.z) - atan2(-f.x, -f.z), -PI, PI)
	var camera: Node = game.sys("camera")
	camera._foot_yaw += clampf(turn, -0.12, 0.12) # как мышь
	return turn


## идти пешком нажатиями к точке (метры); true = дошёл
func _walk(to: Vector3, near: float) -> bool:
	var player: Node3D = game.sys("player")
	var d := to - player.global_position
	d.y = 0
	if d.length() <= near:
		_release()
		return true
	var f := -root.get_camera_3d().global_basis.z
	f = Vector3(f.x, 0, f.z).normalized()
	var dir := d.normalized()
	var v: Vector3 = player.velocity
	_still = _still + 1.0 if Vector2(v.x, v.z).length() < 0.6 else 0.0
	if _still > 25.0:
		_still = 0.0
		_side = clock + 1.2
	if clock < _side: # обойти препятствие боком
		dir = dir.rotated(Vector3.UP, 1.75 if int(clock / 7.0) % 2 else -1.75)
		if player.is_on_floor():
			_tap("jump", 1.0)
	var x := dir.dot(f.cross(Vector3.UP))
	var y := dir.dot(f)
	_press("move_right", x)
	_press("move_left", -x)
	_press("move_forward", y)
	_press("move_back", -y)
	_press("sprint", 1.0 if d.length() > 6.0 else 0.0)
	return false


## дерётся как игрок: подходит к ближнему, бьёт сериями, под ударом закрывается блоком
func _fight(stage: Dictionary, _dt: float) -> void:
	var people: Node = game.sys("people")
	var player: Node3D = game.sys("player")
	var best: Variant = null
	for e: Dictionary in stage.enemies:
		var id: int = story._run.crew.npc_id(e.who)
		var npc: Variant = people.get_npc(id) if id else null
		if npc == null or npc.state == "Down":
			continue
		if best == null or npc.pos.distance_to(player.global_position) < best.pos.distance_to(player.global_position):
			best = npc
	if best == null:
		_release()
		return
	if _walk(best.pos, 1.15):
		var beat := fmod(clock, 2.4)
		_press("block", 1.0 if beat > 1.5 else 0.0)
		if beat < 1.4:
			_walk(best.pos, 0.7)
			_tap("attack", 0.35)

extends SceneTree
## Робот-игрок: проходит одну рабочую задачу в настоящей игре без окна ОДНИМИ НАЖАТИЯМИ, как человек.
##   python tools/godot.py bot fire:drill:yard          три прогона
##   python tools/godot.py bot fire:drill:yard runs=1 crime memo=house_0=5
## Знает только то, что видно на экране: метку цели, строку шага, подсказку, линию маршрута, стены и машины вокруг.
## Переносить героя, звать функции задачи и менять числа ему нельзя. Данные до запуска (звание, ступень дома) кладутся в сохранение.
## Журнал: docs/fix/robot/<задача>_<вариант>.txt. Печатает BOT_OK или BOT_BAD причина.

const WorkS := preload("res://scripts/work/work.gd")

var game: Game
var hands: Node


func _initialize() -> void:
	var dir := OS.get_user_data_dir().replace("\\", "/")
	if not dir.contains("/bot_user/"): # чужое сохранение не трогаем
		print("BOT_BAD папка данных настоящая (%s): запускай через python tools/godot.py bot" % dir)
		quit(2)
		return
	var what: PackedStringArray = []
	var opt := {}
	for a in OS.get_cmdline_user_args():
		if a.count(":") == 2:
			what = a.split(":")
		elif a.begins_with("memo="):
			var pair := a.trim_prefix("memo=").split("=")
			opt.get_or_add("memo", {})[pair[0]] = str_to_var(pair[1])
		elif "=" in a:
			opt[a.get_slice("=", 0)] = a.get_slice("=", 1)
		else:
			opt[a] = true
	var jobs := WorkS.read_jobs()
	if what.size() != 3 or not jobs.has(what[0]):
		print("BOT_BAD нет такой задачи: ", what)
		quit(2)
		return
	seed(int(opt.get("seed", 1)))
	var tasks: Array = jobs[what[0]].tasks
	var done := {}
	for t: Dictionary in tasks:
		done[t.id] = ceili(18.0 / tasks.size()) # третье звание: открыто всё
	var file := FileAccess.open("user://save.json", FileAccess.WRITE)
	file.store_string(JSON.stringify({v = 2, cash = 100000, settings = {lang = "ru", volume = 0.0, mouse = 2},
		work = {count = {what[0]: done}, bags = {}, last = {}, memo = opt.get("memo", {}), hired = {}}}))
	file.close()
	var place: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/work/%s/place.json" % what[0]))
	var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(float(place.get("yaw", 0.0)))), Vector3(place.x, float(place.get("y", 0.0)), place.z))
	var boss: Dictionary = jobs[what[0]].boss
	var at := Vector3(boss.at[0], boss.at[1], boss.at[2]) + Basis(Vector3.UP, deg_to_rad(float(boss.get("yaw", 180.0)))) * Vector3(0, 0, -1.9)
	Game.spawn_override = xf * at + Vector3.UP * 0.4
	Game.quality = "pc"
	Engine.max_physics_steps_per_frame = 8
	game = load("res://scenes/navoi.tscn").instantiate()
	root.add_child(game)
	if not game.is_ready:
		await game.started
	game.sys("menu").play() # кнопка «Играть»
	game.sys("work").asked = PackedStringArray([what[1], what[2]])
	hands = Hands.new()
	hands.game = game
	hands.what = what
	hands.opt = opt
	hands.over.connect(_done)
	root.add_child(hands)


func _done(bad: String) -> void:
	print("BOT_OK" if bad == "" else "BOT_BAD " + bad)
	quit(0 if bad == "" else 1)


## глаза и руки
class Hands extends Node:
	signal over(bad: String)

	const Pilot := preload("res://scripts/game/pilot.gd")
	const Logic := preload("res://scripts/game/drive_logic.gd")
	const OUT := "res://docs/fix/robot"
	const S := U.STUD
	# ===== что можно крутить =====
	const STEP_MAX := 150.0 ## с игры: шаг не сменился и герой не приблизился к цели
	const GAIN := 8.0 ## м: на столько надо приблизиться, чтобы это считалось делом
	const REAL_MAX := 240.0 ## с настоящих
	const STUCK := 3.0 ## с
	const CELL := 0.4 ## м: сетка пути пешком
	const SEE := 32.0 ## м: докуда видно дорогу пешком
	const MANY := 4500 ## клеток за один поиск
	const FAR := 70.0 ## м: дальше едем на машине
	const TOWN := 62.0 ## studs/с: 62 км/ч
	const NEAR := 0.45 ## м
	# ==============================

	var game: Game
	var what: PackedStringArray
	var opt := {}
	var time := 0.0
	var _log: Array[String] = []
	var _want := {} ## действие -> сила в этот шаг
	var _down := {}
	var _tap := {} ## действие -> сколько шагов ещё держать
	var _rest := 0.0 ## с до следующего E
	var _hired := false
	var _result: Variant = null
	var _money := 0
	var _real := 0
	var _sign := ""
	var _sign_at := 0.0
	var _least := INF
	var _goal_was := Vector3.INF
	var _prompt := ""
	var _said := {} ## шаг -> последняя записанная подсказка
	var _presses := {} ## шаг|подсказка -> сколько раз нажали
	var _wrong := 0.0
	var _finished := false
	# пешком
	var _way: Array[Vector3] = []
	var _way_to := Vector3.INF
	var _way_age := INF
	var _reached := false ## путь доходит до цели
	var _still := 0.0
	var _still_at := Vector3.ZERO
	var _side_left := 0.0
	var _side := 1.0
	var _jams := 0
	var _legs: Array = []
	var _legs_to := Vector3.INF
	# за рулём
	var _pilot: Node
	var _d := {}
	var _halt := 0.0 ## с стоит у цели
	var _slow_at := Vector3.ZERO
	var _slow_t := 0.0
	var _flip := 0.0
	var _on_foot := false ## к этой цели дальше пешком
	var _back := 0.0
	var _halt_back := 0.0
	var _blocked := 0.0
	var _hit_done := false


	func _ready() -> void:
		process_physics_priority = -100 # нажимаем раньше, чем игра читает кнопки
		_real = Time.get_ticks_msec()
		_pilot = Pilot.new()
		_pilot.game = game
		_pilot.cars = NoTaxi.new()
		_pilot._add("bot", "police", TOWN)
		_d = _pilot.drivers.bot
		game.sys("work").task_ended.connect(_ended)
		_money = game.sys("economy").money
		_say("старт %s, герой у %s" % [":".join(what), _v(game.focus().global_position)])


	class NoTaxi extends RefCounted:
		func get_car(_n: String) -> Object:
			return null


	func _exit_tree() -> void:
		if _pilot:
			_pilot.free()


	static func _v(p: Vector3) -> String:
		return "(%.1f, %.1f, %.1f)" % [p.x, p.y, p.z]


	func _say(text: String) -> void:
		_log.append("%6.1f  %s" % [time, text])


	func _ended(_job: String, id: String, ok: bool) -> void:
		if _result == null:
			_result = [id, ok]


	func _stop(bad: String) -> void:
		if _finished:
			return
		_finished = true
		for a: String in _down:
			_send(a, 0.0)
		var real := (Time.get_ticks_msec() - _real) / 1000.0
		_say(("ПРОШЁЛ" if bad == "" else "ПРОВАЛ: " + bad) + ". Игровых %.0f с, настоящих %.0f с, память %d МБ" % [time, real, roundi(OS.get_static_memory_usage() / 1e6)])
		if bad != "":
			_tell_where()
		DirAccess.make_dir_recursive_absolute(OUT)
		var path := OUT + "/%s_%s%s.txt" % [what[1], what[2], "_crime" if opt.has("crime") else ""]
		var n := str(opt.get("run", "1"))
		var old := FileAccess.get_file_as_string(path) if n != "1" and FileAccess.file_exists(path) else ""
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(old + "=== прогон %s ===\n%s\n\n" % [n, "\n".join(_log)])
		f.close()
		over.emit(bad)


	func _tell_where() -> void:
		var work: Work = game.sys("work")
		var me := game.focus().global_position
		var goal: Variant = work.goal_at()
		_say("место %s, цель %s, до неё %s" % [_v(me), _v(goal) if goal != null else "нет", "%.1f м, по высоте %.1f" % [_flat(me, goal), goal.y - me.y] if goal != null else "?"])
		_say("на экране: строка «%s», подсказка «%s», розыск %d" % [work.ui.text(), game.sys("hud")._prompt, game.sys("wanted").stars])
		_say("вплотную: %s" % [_touching(me)])
		if goal != null and not _way.is_empty():
			_say("путь пешком %s, последняя точка пути %s, рядом с целью: %s" % ["доходит" if _reached else "НЕ доходит", _v(_way[-1]), _touching(goal)])


	func _touching(at: Vector3) -> Array:
		var q := PhysicsShapeQueryParameters3D.new()
		var ball := SphereShape3D.new()
		ball.radius = 0.7
		q.shape = ball
		q.transform = Transform3D(Basis(), at + Vector3.UP * 0.95)
		q.exclude = [game.sys("player").get_rid()]
		var out := []
		for r: Dictionary in game.get_world_3d().direct_space_state.intersect_shape(q, 5):
			var body := r.collider as Node
			if body:
				var node := body if not String(body.name).begins_with("@") else body.get_parent()
				out.append(String(node.name))
		return out


	static func _flat(a: Vector3, b: Vector3) -> float:
		return Vector2(a.x - b.x, a.z - b.z).length()


	# ---------- шаг ----------

	func _physics_process(dt: float) -> void:
		if _finished:
			return
		time += dt
		_rest -= dt
		_want = {}
		_think(dt)
		for a: String in _tap.keys():
			_want[a] = 1.0
			_tap[a] -= 1
			if _tap[a] <= 0:
				_tap.erase(a)
		for a: String in _down.keys():
			if not _want.has(a):
				_send(a, 0.0)
				_down.erase(a)
		for a: String in _want:
			if not _down.has(a) or absf(_down[a] - _want[a]) > 0.02:
				_send(a, _want[a])
				_down[a] = _want[a]


	## как кнопка на экране (touch.gd): и состояние, и событие, иначе удар и вода его не услышат
	func _send(a: String, k: float) -> void:
		var e := InputEventAction.new()
		e.action = a
		e.pressed = k > 0.0
		e.strength = k
		Input.parse_input_event(e)


	func _press(a: String, k := 1.0) -> void:
		if k > 0.02:
			_want[a] = clampf(k, 0.0, 1.0)


	## коротко нажал E
	func _e(why: String) -> void:
		if _rest > 0.0:
			return
		_rest = 0.8
		_tap["interact"] = 6
		_say("E: " + why)


	func _digit(i: int) -> void:
		for down: bool in [true, false]:
			var key := InputEventKey.new()
			key.physical_keycode = KEY_1 + i
			key.pressed = down
			Input.parse_input_event(key)


	func _think(dt: float) -> void:
		var work: Work = game.sys("work")
		var hud := game.sys("hud")
		var player := game.sys("player")
		var enter := game.sys("enter")
		if _result != null:
			_check_end(hud)
			return
		if player.hp <= 0:
			return _stop("герой погиб")
		if game.focus().global_position.y < -5.0:
			return _stop("герой упал под карту")
		if (Time.get_ticks_msec() - _real) / 1000.0 > REAL_MAX:
			return _stop("прогон дольше %d с настоящего времени" % REAL_MAX)
		if _hired and work.job == "":
			return _stop("смена кончилась сама")
		_watch(work, hud)
		if _finished or enter.busy(): # садится или вылезает: ход отменил бы
			return
		if hud.picking():
			if _rest <= 0.0:
				_rest = 1.0
				var list: Array = hud._pick.list
				var i := list.size() - 1 # «хватит», последний цвет
				for k in list.size():
					if list[k] == work.W.t("Начать смену"):
						i = k
				_say("ответ %d: %s" % [i + 1, list[i]])
				_digit(i)
			return
		if work.job == "":
			_hire(work, dt)
			return
		_hired = true
		if not work.busy():
			if time - _sign_at > 40.0: # речь начальника короче
				_stop("начальник не дал задачу за 40 с")
			return
		_play(work, enter, hud, dt)


	func _check_end(hud: Node) -> void:
		var paid: int = game.sys("economy").money - _money
		if not _result[1]:
			return _stop("задача провалена")
		if str(hud._title[1]) != "" and hud._title[1] == game.sys("work").text_of("Время вышло, заплатили за сделанное"):
			return _stop("задачу кончил сторож: время вышло")
		if opt.has("crime") and not _hit_done:
			return _stop("проверка милиции пустая: прохожего ударить не вышло")
		_say("задача сделана, деньги %+d" % paid)
		_stop("")


	## сменился ли шаг, приблизился ли герой; пишет журнал
	func _watch(work: Work, hud: Node) -> void:
		var line: String = work.ui.text()
		if hud._prompt != _prompt:
			_prompt = hud._prompt
			if _prompt != "" and _said.get(_sign, "") != _prompt:
				_said[_sign] = _prompt
				_say("подсказка: " + _prompt)
		var now := line + "|" + (work.task.stage_name if work.task else "")
		var goal: Variant = work.goal_at()
		var me := game.focus().global_position
		if now != _sign:
			_sign = now
			_sign_at = time
			_least = INF
			_on_foot = false
			_halt = 0.0
			_say("ШАГ %s   цель %s, герой %s" % [line, _v(goal) if goal != null else "нет", _v(me)])
		if goal != null:
			if _goal_was == Vector3.INF or _goal_was.distance_to(goal) > 3.0:
				_goal_was = goal
				_on_foot = false
				_least = INF
			var left := maxf(_flat(me, goal), hud._guide.left)
			if left < _least - GAIN:
				_least = left
				_sign_at = time
		if work.task and work.task.hiding: # прячется: время шага стоит
			_sign_at = maxf(_sign_at, time - STEP_MAX * 0.5)
		if time - _sign_at > STEP_MAX:
			_stop("шаг «%s» не сменился за %d с" % [line, STEP_MAX])


	# ---------- начальник ----------

	func _hire(work: Work, dt: float) -> void:
		if time - _sign_at > 60.0:
			return _stop("не нанялся за 60 с")
		var best: Dictionary = game.sys("enter")._best
		if work.boss.npc != 0 and best.get("text", "") in [work.W.t("Устроиться"), work.W.t("Поговорить с начальником")]:
			_e(best.text)
			return
		_walk_to(work.ground(work.boss.spot(what[0])), dt, 1.6)


	# ---------- задача ----------

	func _play(work: Work, enter: Node, hud: Node, dt: float) -> void:
		var task := work.task
		var goal: Variant = work.goal_at()
		var car: Car = enter.car_of_player()
		var me := game.focus().global_position
		if task and task.ring_k >= 0.0: # бежит кольцо: держит
			_press("interact")
			return
		if opt.has("crime") and task and not _hit_done and car == null:
			if _crime(dt):
				return
		if task and task.hiding:
			_hide(car, dt)
			return
		if work.buttons().has("water") and (goal == null or _flat(me, goal) < 34.0):
			_press("attack")
		if car != null:
			_in_car(work, car, goal, hud, dt)
			return
		_d.stuck = Logic.new_state()
		var best: Dictionary = enter._best
		var mine: bool = best.get("task", false)
		if mine and not best.get("wait", false):
			_wrong = 0.0
			var key := _sign + str(best.text)
			var close: bool = goal == null or _flat(me, goal) < 3.5 or not _reached and _way_age < INF or _flat(best.get("at", me), goal) < 3.5
			if task and task.ground_zone.get("kind") == "walk" and not task.in_circle() and _flat(best.get("at", me), goal) > 2.0:
				close = false # подсказка не у круга: сперва в круг
			if close and _presses.get(key, 0) < 6:
				if _rest <= 0.0:
					_presses[key] = _presses.get(key, 0) + 1
					_e(best.text)
				if _tap.has("interact") or best.get("hold", false):
					_press("interact")
				return
		elif task and not best.is_empty() and goal != null and _flat(me, goal) < 2.5: # П2: на месте задачи горит чужая подсказка
			var hers := task.ask(game.sys("player").global_position)
			_wrong = _wrong + dt if not hers.is_empty() and not hers.get("wait", false) else 0.0
			if _wrong > 1.5:
				return _stop("ждал подсказку задачи «%s», а на экране «%s»" % [hers.text, best.text])
		if _fight(work, dt):
			return
		if goal == null:
			return
		var own := work.car()
		var to_car: bool = own != null and own.global_position.distance_to(goal) < 1.0 and not work.waiting.is_empty()
		var ride: bool = own != null and (to_car or task != null and task.ground_zone.get("kind") == "park" and task.parking_car() == own and not task.parked() \
			or not _on_foot and _flat(me, goal) > FAR and _flat(me, own.global_position) < _flat(me, goal))
		if ride:
			if str(best.get("text", "")).begins_with("Сесть за руль") and _flat(me, own.global_position) < own.half.z + 2.5:
				_e(best.text)
				return
			_walk_to(own.to_global(Vector3(-own.half.x - 0.9, -own.height, own.seats[own.driver_seat()].pos.z)), dt, 0.7)
			return
		_walk_to(goal, dt)


	## лежачих и дерущихся видно: бьёт того, кто нападает
	func _fight(work: Work, dt: float) -> bool:
		if work.task == null:
			return false
		var people := game.sys("people")
		var player: Node3D = game.sys("player")
		var foe: Variant = null
		for n: Variant in people.near(player.global_position, 14.0):
			if n.hp > 0 and n.state in ["Fight", "Chase", "Attack"] and work.is_mine(n.id) and (foe == null or n.pos.distance_to(player.global_position) < foe.pos.distance_to(player.global_position)):
				foe = n
		if foe == null:
			return false
		if _flat(foe.pos, player.global_position) > 1.3:
			_steer(foe.pos - player.global_position)
		else:
			_steer((foe.pos - player.global_position) * 0.2)
			if fmod(time, 0.5) < 0.1:
				_press("attack")
		return true


	## проверка милиции: посреди задачи один раз бьёт прохожего
	func _crime(dt: float) -> bool:
		var player: Node3D = game.sys("player")
		var work: Work = game.sys("work")
		for n: Variant in game.sys("people").near(player.global_position, 150.0):
			if n.hp <= 0 or n.ride != null or n.stat == "cop" or work.is_mine(n.id) or n.id == work.boss.npc:
				continue
			if _flat(n.pos, player.global_position) > 1.2:
				_walk_to(n.pos, dt, 1.0)
			else:
				_steer((n.pos - player.global_position) * 0.2)
				if fmod(time, 0.6) < 0.1:
					_press("attack")
			if game.sys("wanted").stars > 0:
				_hit_done = true
				_say("ударил прохожего, розыск %d" % game.sys("wanted").stars)
			return true
		return false


	## ищет милиция: стоит и ждёт штрафа, дальше должен продолжить задачу
	func _hide(car: Car, _dt: float) -> void:
		if car != null and car.linear_velocity.length() > 1.0:
			_press("handbrake")


	# ---------- пешком ----------

	## жмёт стрелки в сторону dir, как видит камера
	func _steer(dir: Vector3, run := false) -> void:
		dir.y = 0.0
		if dir.length() < 0.01:
			return
		var k := minf(1.0, dir.length() * 3.0)
		dir = dir.normalized()
		var f := -get_viewport().get_camera_3d().global_basis.z
		f = Vector3(f.x, 0, f.z).normalized()
		var right := f.cross(Vector3.UP)
		_press("move_right", dir.dot(right) * k)
		_press("move_left", -dir.dot(right) * k)
		_press("move_forward", dir.dot(f) * k)
		_press("move_back", -dir.dot(f) * k)
		if run:
			_press("sprint")


	func _walk_to(to: Vector3, dt: float, enough := NEAR) -> void:
		var player: Node3D = game.sys("player")
		var me := player.global_position
		if _flat(me, to) <= enough and absf(me.y - to.y) < 1.2:
			return
		var next := _leg(me, to)
		_way_age += dt
		if _way_age > (1.5 if not _reached else 4.0) or _way_to.distance_to(next) > 1.0:
			_way = _find(me, next)
			_way_to = next
			_way_age = 0.0
		while _way.size() > 1 and _flat(me, _way[0]) < 0.35:
			_way.pop_front()
		if _still_at.distance_to(me) > 0.5:
			_still_at = me
			_still = 0.0
		_still += dt
		if _still > STUCK: # шаг вбок, прыжок, новый путь
			_still = 0.0
			_side = -_side
			_side_left = 0.8
			_way_age = INF
			_jams += 1
			_tap["jump"] = 4
			if _jams % 4 == 1:
				_say("застрял у %s, мешает %s" % [_v(me), _touching(me)])
		var aim: Vector3 = _way[0] if not _way.is_empty() else next
		var dir := aim - me
		dir.y = 0.0
		if _way.size() <= 1 and dir.length() < 0.2:
			dir = to - me # дальше сетка не видит: последние шаги прямо
		if _side_left > 0.0:
			_side_left -= dt
			dir = dir.rotated(Vector3.UP, 1.5 * _side)
		_steer(dir.normalized() * maxf(dir.length(), 0.3), _flat(me, to) > 9.0)


	## далеко: идём по тротуарам, отдаёт ближайшую точку пути
	func _leg(me: Vector3, to: Vector3) -> Vector3:
		if _flat(me, to) < SEE * 0.8:
			_legs.clear()
			return to
		if _legs_to.distance_to(to) > 6.0 or _legs.is_empty():
			_legs_to = to
			_legs.clear()
			FootGraph.ensure()
			for id: int in FootGraph.path(FootGraph.nearest(me), FootGraph.nearest(to)):
				_legs.append(FootGraph.pos[id])
			_legs.append(to)
		while _legs.size() > 1 and (_flat(me, _legs[0]) < 2.0 or _flat(me, _legs[1]) < _flat(_legs[0], _legs[1])):
			_legs.pop_front()
		var next: Vector3 = _legs[0]
		return me + (next - me).limit_length(SEE * 0.8)


	## путь глазами: сетка 0,4 м, капсула героя, ступеньки до 0,35 м. Не доходит: до ближней к цели клетки
	func _find(from: Vector3, to: Vector3) -> Array[Vector3]:
		var space := game.get_world_3d().direct_space_state
		var player: CollisionObject3D = game.sys("player")
		var body := CapsuleShape3D.new()
		body.radius = 0.31
		body.height = 1.24
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = body
		q.exclude = [player.get_rid()]
		q.collision_mask = Layers.SOLID_MASK
		var ray := PhysicsRayQueryParameters3D.new()
		ray.collision_mask = Layers.SOLID_MASK
		ray.exclude = q.exclude
		var ys := {Vector2i.ZERO: from.y}
		var came := {}
		var cost := {Vector2i.ZERO: 0.0}
		var shut := {}
		var heap: Array = []
		var goal := Vector2(to.x - from.x, to.z - from.z) / CELL
		FootGraph._push(heap, goal.length(), 0)
		var cells: Array[Vector2i] = [Vector2i.ZERO]
		var best := Vector2i.ZERO
		var best_d := INF
		var n := 0
		_reached = false
		while not heap.is_empty() and n < MANY:
			var c := cells[FootGraph._pop(heap)]
			if shut.has(c):
				continue
			shut[c] = true
			n += 1
			var d := Vector2(c).distance_to(goal) + absf(ys[c] - to.y) * (2.0 if Vector2(c).distance_to(goal) < 12.0 else 0.0)
			if d < best_d:
				best_d = d
				best = c
			if d < 1.2:
				_reached = true
				break
			for i in 8:
				var s: Vector2i = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)][i]
				var next := c + s
				if shut.has(next) or Vector2(next).length() * CELL > SEE + 4.0:
					continue
				var p := Vector3(from.x + next.x * CELL, ys[c], from.z + next.y * CELL)
				if not ys.has(next):
					ray.from = p + Vector3.UP * 0.9
					ray.to = p + Vector3.DOWN * 1.2
					var hit := space.intersect_ray(ray)
					if not hit or hit.position.y - ys[c] > 0.36:
						continue
					q.transform = Transform3D(Basis(), hit.position + Vector3.UP * 0.99)
					if not space.intersect_shape(q, 1).is_empty():
						ys[next] = INF
						continue
					ys[next] = hit.position.y
				if ys[next] == INF or ys[next] - ys[c] > 0.36 or ys[c] - ys[next] > 1.2:
					continue
				var far: float = cost[c] + Vector2(s).length()
				if not cost.has(next) or far < cost[next]:
					cost[next] = far
					came[next] = c
					cells.append(next)
					FootGraph._push(heap, far + Vector2(next).distance_to(goal), cells.size() - 1)
		var out: Array[Vector3] = []
		var c := best
		while came.has(c):
			out.push_front(Vector3(from.x + c.x * CELL, ys[c], from.z + c.y * CELL))
			c = came[c]
		if _reached:
			out.append(to)
		return out


	# ---------- за рулём ----------

	func _in_car(work: Work, car: Car, goal: Variant, hud: Node, dt: float) -> void:
		var zone: Dictionary = work.task.ground_zone if work.task else {}
		if goal == null or zone.get("done", false):
			_brake(car)
			return
		var me := car.global_position
		if zone.get("kind") == "park":
			_park(car, zone, hud, dt)
			return
		var left := _flat(me, goal)
		var moving: bool = work._aim is Car and work._aim != car
		if left < (6.0 if not moving else 0.0) or _on_foot:
			_brake(car)
			_halt = _halt + dt if car.linear_velocity.length() < 0.5 else 0.0
			if _halt > 2.5: # приехал, а шаг прежний: выходит и идёт пешком
				_halt = 0.0
				_on_foot = true
				_e("выйти из машины")
			return
		if left < 45.0 and _slow_t > 14.0: # машиной ближе не подъехать
			_say("машиной ближе не подъехать, %.0f м пешком" % left)
			_slow_t = 0.0
			_on_foot = true
			return
		_drive(car, _road(car, goal, hud), TOWN if left > 40.0 or moving else 26.0, dt)


	func _brake(car: Car) -> void:
		_d.stuck = Logic.new_state()
		if car.linear_velocity.length() > 0.4:
			_press("handbrake")


	## фиолетовая линия маршрута с экрана, в конце сама цель; studs
	func _road(car: Car, goal: Vector3, hud: Node) -> Array:
		var out := []
		if not hud._guide.direct:
			for p: Vector2 in hud._guide.path.slice(1, 9):
				out.append(Vector3(p.x, car.global_position.y, p.y) / S)
		if out.size() < 8:
			out.append(goal / S)
		var pos := car.global_position / S
		var look := -car.global_basis.z
		while out.size() > 1 and Logic.passed(pos, look, out[0]):
			out.pop_front()
		return out


	## заезд в прямоугольник: сначала на прямую перед ним, потом по ней до середины; промахнулся: назад и ещё раз
	func _park(car: Car, z: Dictionary, hud: Node, dt: float) -> void:
		var yaw: float = z.yaw
		var fwd := Basis(Vector3.UP, yaw) * Vector3.FORWARD
		var me := car.global_position
		var to: Vector3 = z.pos
		if z.any_side: # издали: с какой стороны едет; рядом: куда уже смотрит нос, разворот не нужен
			if (me - to).dot(fwd) > 0.0 if _flat(me, to) > 20.0 else (-car.global_basis.z).dot(fwd) < 0.0:
				fwd = -fwd
		if _flat(me, to) > 26.0:
			_drive(car, _road(car, to, hud), TOWN, dt)
			return
		var along := (me - to).dot(fwd) ## минус: ещё не доехал
		var off := (me - to).dot(fwd.cross(Vector3.UP))
		var nose := (-car.global_basis.z).dot(fwd)
		if _back > 0.0: # сдаёт назад и выравнивается по прямой: носом чуть в сторону, куда уехал вбок
			_back -= dt
			if along < -13.0 or Pilot.room_ahead(car, PI, 4.0, [car.get_rid()]) < 1.0:
				_back = 0.0
			var right := fwd.cross(Vector3.UP)
			var nosed := atan2((-car.global_basis.z).dot(right), nose)
			var turn := (clampf(off * 0.15, -0.5, 0.5) - nosed) * 2.0
			_press("move_back", 0.7)
			_press("move_left" if turn > 0.0 else "move_right", absf(turn))
			return
		if absf(off) < 0.9 and nose > 0.93 and absf(along) < 0.8:
			_brake(car)
			_halt += dt
			if _halt > 4.0:
				_halt = 0.0
				_back = 3.0
				_say("стоит в прямоугольнике, а он не зелёный: вбок %.1f, вдоль %.1f, поворот %.0f°, скорость %.2f, служебная: %s" % [off, along, rad_to_deg(acos(clampf(nose, -1.0, 1.0))), car.linear_velocity.length(), game.sys("work").car() == car])
			return
		_halt = 0.0
		var ready: bool = nose > 0.75 and absf(off) < 1.0 - along * 0.35 and along < 0.0
		if not ready and nose > 0.5 and along > -11.0 and absf(off) < 9.0 and _halt_back <= 0.0: # рядом, но не на прямой
			_back = 6.0
			_halt_back = 9.0 # не вышло: следующий раз пробует вперёд
			_say("сдаёт назад: вбок %.1f, вдоль %.1f" % [off, along])
			return
		_halt_back -= dt
		var aim := to + fwd * minf(along + 5.0, 1.0) if ready else to - fwd * 13.0
		if not ready and _flat(me, aim) < 5.0:
			aim = to
		_drive(car, [aim / S], clampf(_flat(me, to) * 2.2, 7.0, 30.0) if ready else 22.0, dt)


	## руль и газ из pilot.gd, подаём нажатиями
	func _drive(car: Car, points: Array, speed: float, dt: float) -> void:
		var pos := car.global_position / S
		if _slow_at.distance_to(car.global_position) > 5.0:
			_slow_at = car.global_position
			_slow_t = 0.0
		_slow_t += dt
		if _flip > 0.0 or _slow_t > 22.0 or car.global_basis.y.y < 0.3 and _slow_t > 3.0: # «Застрял? Держи»
			if _flip <= 0.0:
				_flip = 2.0
				_slow_t = 0.0
				_say("застрял в машине у %s, держит «на дорогу»" % _v(car.global_position))
			_flip -= dt
			_press("flip")
			return
		var pace := car.linear_velocity.length() / S
		var goal := Pilot.along(pos, points, clampf(pace * 0.45, 16.0, 48.0))
		speed = minf(speed, Pilot.corner(pos, points, speed))
		var rel: Vector3 = car.global_transform.affine_inverse() * (goal * S) / S
		var want := atan2(rel.x, -rel.z)
		_pilot._watch(_d, car, want, Vector2(rel.x, rel.z).length() * S - 3.0, dt)
		if absf(want) < 1.9 and (_d.free < INF or absf(angle_difference(want, _d.turn)) > 0.05):
			var far := maxf(14.0, Vector2(rel.x, rel.z).length())
			rel = Vector3(sin(_d.turn) * far, 0, -cos(_d.turn) * far)
			if _d.free < INF:
				speed = minf(speed, maxf(9.0, sqrt(2.0 * Pilot.STOPS * maxf(0.0, _d.free - 1.5)) / S))
		speed = minf(speed, _people_ahead(car, dt))
		var was: int = _d.stuck.jams
		_pilot._unstick(_d, car, want, dt)
		var out := Logic.maneuver(_d.stuck, rel.x, rel.z, car.speed / S, speed, pace, dt, Pilot.PATIENCE_WALL if _d.wall < 1.2 else Pilot.PATIENCE, _d.wall)
		if _d.stuck.jams > was:
			_d.look = 0.0
			_d.stuck.side = -signf(_d.turn) if absf(_d.turn) > 0.05 else _d.stuck.side
		if speed <= 0.0:
			_brake(car)
			return
		_press("move_forward", out[0])
		_press("move_back", -out[0])
		_press("move_right", out[1])
		_press("move_left", -out[1])


	## человек перед машиной: тормозит, как водитель. Стоит и не уходит: через 5 с объезжает
	func _people_ahead(car: Car, dt: float) -> float:
		var out := INF
		var inv := car.global_transform.affine_inverse()
		for n: Variant in game.sys("people").near(car.global_position - car.global_basis.z * 14.0, 17.0):
			if n.seat >= 0:
				continue
			var p: Vector3 = inv * n.pos
			var ahead := -p.z - car.half.z
			if ahead > -0.5 and ahead < 28.0 and absf(p.x) < car.half.x + 0.9:
				out = minf(out, sqrt(2.0 * 6.0 * maxf(0.0, ahead - 2.5)) / S)
		if out < 3.0:
			_blocked += dt
			if _blocked > 5.0:
				return 9.0
			return 0.0
		_blocked = maxf(0.0, _blocked - dt * 0.5)
		return out

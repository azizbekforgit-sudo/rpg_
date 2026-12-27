extends RefCounted
## Сценка прямо в игре: те же люди, машина, улица и время суток. Чёрные полосы, крупные планы, имя жёлтым, слова белым,
## узбекский голос, «Пропустить». Кадры строятся сами по репликам: общий, через плечо, крупный, двое, и посадка в машину.
## Готовый ролик важнее сценки: film = "start" и файл assets/story/<миссия>_start.ogv есть, показываем его (video.gd).
## Кадры идут не дольше LIMIT. Остальные реплики звучат уже в игре: с посадкой в машину в следующем этапе,
## без посадки прямо здесь, игрок свободен и может уйти.
## Данные этапа: place, actors {кто: [x, z]} studs от оси дороги, enter {кто: откуда прибегает}, board [кто садится], cars, props, lines, lines_if, lines_end.

const Props := preload("res://scripts/game/mission_props.gd")
const Video := preload("res://scripts/game/stages/video.gd")
const HEAD := 1.62 ## м, взрослый
const LIMIT := 45.0 ## с: вся сценка с посадкой: все реплики звучат в кадре, ничего не обрывается
const OPEN := 2.8 ## общий план, если реплик нет
const CLOSE := 2.4 ## посадка в машину
const LAST := 1.6 ## последний общий план
const LEFT := 15.0 ## м: игрок ушёл, договаривать некому
const GAP := 0.35
const SKIP_AFTER := 0.8
const RUN := 4.2 ## м/с
const STEP := 1.5

var _ctx: Object
var _zero := {}
var _marks := {} ## кто -> метры
var _shots: Array = []
var _at := -1
var _time := 0.0
var _all := 0.0
var _cam: Camera3D
var _layer: CanvasLayer
var _name: Label
var _text: Label
var _skip: Button
var _voice: AudioStreamPlayer
var _skipped := false
var _skip_was := true
var _props: Array = []
var _over := false
var _film: RefCounted ## идёт готовый ролик вместо сценки
var _rest: Array = [] ## реплики, которые не поместились в LIMIT
var _shown := false ## камера и люди сценки стоят
var _talking := false ## кадры кончились, люди договаривают
var _left := 0.0 ## с: сколько ещё говорят


static func lines_of(stage: Dictionary, facts: Dictionary) -> Array:
	var out: Array = stage.get("lines", []).duplicate()
	for rule: Dictionary in stage.get("lines_if", []):
		if holds(rule.when, facts):
			out.append_array(rule.lines)
	out.append_array(stage.get("lines_end", []))
	return out


## условия из story.lua: чем кончились прошлые этапы
static func holds(what: String, facts: Dictionary) -> bool:
	var right: int = facts.get("right", 0)
	match what:
		"on_time": return facts.get("on_time", true)
		"late": return not facts.get("on_time", true)
		"right_3": return right == 3
		"right_1_2": return right == 1 or right == 2
		"right_0": return right == 0
		"cargo_over_85": return facts.get("cargo", 100.0) > 85.0
		"cargo_under_85": return facts.get("cargo", 100.0) <= 85.0
	push_warning("[scene] не знаю условия " + what)
	return false


func run(ctx: Object) -> void:
	_ctx = ctx
	var stage: Dictionary = ctx.stage
	var story: Object = ctx.story
	_zero = _find_zero()
	var traffic: Node = ctx.game.sys("traffic")
	if traffic:
		traffic.quiet(_zero.pos * U.STUD, 260.0 * U.STUD, 60.0)
	_put_cars()
	var film := _film_name()
	story.opened_show(stage)
	_shown = true
	var player: Node3D = ctx.game.sys("player")
	var enter: Node = ctx.game.sys("enter")
	ctx.game.sys("state").hold("scene", "SHOW")
	if enter.car_of_player():
		enter.eject()
	for who: String in stage.actors:
		var at: Array = stage.actors[who]
		_marks[who] = _ground(ctx.places.offset(_zero, at[0], at[1]).pos * U.STUD)
	for who: String in stage.actors:
		var from: Vector3 = _marks[who]
		var enters: Dictionary = stage.get("enter", {})
		if enters.has(who) and film == "":
			from = _ground(ctx.places.offset(_zero, enters[who][0], enters[who][1]).pos * U.STUD)
		ctx.crew.put(who, from / U.STUD, _middle(who) / U.STUD)
		if enters.has(who) and film == "":
			ctx.game.sys("people").move_to(ctx.crew.npc_id(who), [_marks[who]], RUN if from.distance_to(_marks[who]) > 5.0 else 1.6)
	if player:
		player.teleport(_marks.get("hero", _zero.pos * U.STUD) + Vector3(0, 0.15, 0), 0.0)
		player.visible = false
	for p: Array in stage.get("props", []):
		_prop(p)
	if film != "": # люди и машины уже стоят так, как их увидят после ролика
		_film = Video.new()
		_film.run(ctx, film)
		return
	_screen()
	var all := lines_of(stage, story.facts)
	var many := fits(all.map(func(id: String) -> float: return story.line_time(id) + GAP), LIMIT - (CLOSE if stage.has("board") else LAST))
	_rest = all.slice(many)
	_plan(all.slice(0, many))
	var hud: Node = ctx.game.sys("hud")
	if hud:
		hud.hush()
	_cam = Camera3D.new()
	_cam.far = 1500.0
	story.add_child(_cam)
	ctx.game.sys("camera").take(_cam)
	_next()


## готовый ролик этой сценки; "": его нет, играем сценку
func _film_name() -> String:
	if not _ctx.stage.has("film"):
		return ""
	var name_ := "%s_%s" % [_ctx.data.id, _ctx.stage.film]
	if ResourceLoader.exists(Video.path_of(name_)):
		return name_
	var check: Node = _ctx.game.sys("check")
	if check:
		check.missing("ролик", "%s, этап %s: inbox/story/%s/film_%s.mp4" % [_ctx.data.id, _ctx.stage.id, _ctx.data.id, _ctx.stage.film])
	return ""


## сколько первых реплик помещается в limit секунд; одна звучит всегда
static func fits(times: Array, limit: float) -> int:
	var sum := 0.0
	for i in times.size():
		sum += times[i]
		if sum > limit and i > 0:
			return i
	return times.size()


## here: сценка там, где сейчас стоит такси (Лола заглохла на дороге)
func _find_zero() -> Dictionary:
	if _ctx.stage.get("here", false):
		var taxi: Object = _ctx.cars.get_car("taxi")
		if taxi:
			var yaw: float = taxi.global_rotation.y
			var pos: Vector3 = taxi.global_position - Vector3.UP * taxi.height
			return {pos = pos / U.STUD - Basis(Vector3.UP, yaw) * Vector3(6.2, 0, 0), yaw = yaw}
	return _ctx.places.get_place(_ctx.stage.place)


func _put_cars() -> void:
	var stage: Dictionary = _ctx.stage
	var list: Dictionary = stage.get("cars", {})
	if not stage.get("here", false) and not list.has("taxi"):
		list = list.duplicate()
		list.taxi = [_ctx.story.lane_of(stage.place), 0.0]
	for name_: String in list:
		var at: Dictionary = _ctx.places.offset(_zero, list[name_][0], list[name_][1])
		_ctx.cars.put(name_, at)
		_ctx.cars.hold(name_, true)
	if stage.has("smoke"):
		_ctx.cars.burn(stage.smoke, "smoke")


## земля под точкой: тротуар выше дороги
func _ground(at: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.2, at + Vector3.DOWN * 3.0, Layers.CITY)
	var hit: Dictionary = _ctx.game.sys("player").get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position if not hit.is_empty() and hit.normal.y > 0.7 else at


func _middle(but := "") -> Vector3:
	var sum := Vector3.ZERO
	var n := 0
	for who: String in _marks:
		if who != but:
			sum += _marks[who]
			n += 1
	return sum / maxi(1, n)


func _prop(p: Array) -> void:
	var node := Props.build(p[0])
	_ctx.story.add_child(node)
	_props.append(node)
	if p[1] is String: # в руках у человека
		var other := _middle(p[1])
		var way: Vector3 = (other - _marks[p[1]]).normalized()
		node.global_position = _marks[p[1]] + way * 0.42 + Vector3.UP * 1.1
	else:
		var at: Vector3 = _ground(_ctx.places.offset(_zero, p[1], p[2]).pos * U.STUD)
		node.global_position = at
		node.rotation.y = _zero.yaw + PI / 2


# ---------- кадры ----------

func _speaker(id: String) -> String:
	var who: String = _ctx.data.lines[id].who
	return "hero" if who == "player" else who


## кадр: {len, line, who, a, b (откуда-куда едет камера), look_a, look_b, fov}
func _plan(ids: Array) -> void:
	var stage: Dictionary = _ctx.stage
	var mid := _middle()
	var right := Basis(Vector3.UP, _zero.yaw).x
	var fwd := -Basis(Vector3.UP, _zero.yaw).z
	var up := Vector3.UP
	if ids.is_empty():
		_shots.append({len = OPEN, line = "", a = _clear(mid + up, mid - right * 9.0 - fwd * 6.0 + up * 3.4), b = _clear(mid + up, mid - right * 6.5 - fwd * 4.0 + up * 2.2), look_a = mid + up, look_b = mid + up * 1.2, fov = 50.0})
	var closes := 0
	for i in ids.size():
		var who := _speaker(ids[i])
		var len_: float = _ctx.story.line_time(ids[i]) + GAP
		var shot := {len = len_, line = ids[i], who = who, fov = 40.0}
		var face: Vector3 = _marks.get(who, mid) + up * HEAD
		var other := _listener(who, ids, i)
		var to: Vector3 = _marks.get(other, mid) + up * HEAD if other != "" else mid - right * 3.0 + up * HEAD
		var way := Vector3(to.x - face.x, 0, to.z - face.z).normalized()
		var side := way.cross(up)
		var turn := 1.0 if closes % 2 == 0 else -1.0
		shot.i = i
		if i == 0 and stage.has("enter"): # кто-то прибегает: общий план
			shot.a = _clear(mid + up, mid - right * 9.0 - fwd * 6.0 + up * 3.4)
			shot.b = _clear(mid + up, mid - right * 6.5 - fwd * 4.0 + up * 2.2)
			shot.look_a = mid + up
			shot.look_b = mid + up * 1.2
			shot.fov = 50.0
		elif not _marks.has(who): # голос по рации: общий план
			shot.a = _clear(mid + up, mid - right * 8.0 + up * 3.0)
			shot.b = shot.a - right * 0.6
			shot.look_a = mid + up
			shot.look_b = shot.look_a
		else:
			match i % 4:
				1: # через плечо собеседника
					shot.a = _clear(face, to - way * -1.0 + side * turn * 0.55 + up * 0.18)
					shot.b = shot.a - way * 0.35
					shot.fov = 38.0
				3: # двое сбоку
					var c := (face + to) / 2.0
					shot.a = _clear(c, c + side * turn * 3.6 + up * 0.15)
					shot.b = shot.a - side * turn * 0.5
					shot.look_a = c
					shot.look_b = c
				_: # крупно лицо
					shot.a = _clear(face, face + (way + side * turn * 0.5).normalized() * 1.5 + up * 0.04)
					shot.b = shot.a.lerp(face, 0.14)
					shot.fov = 36.0
					closes += 1
			if not shot.has("look_a"):
				shot.look_a = face - up * 0.08
				shot.look_b = shot.look_a
		_shots.append(shot)
	var car: Object = _ctx.cars.get_car("taxi")
	if stage.has("board") and car:
		var c: Vector3 = car.global_position + up * 0.6
		_shots.append({len = CLOSE, line = "", board = true, a = _clear(c, c + fwd * 5.4 - right * 3.4 + up * 0.9), b = _clear(c, c + fwd * 4.4 - right * 4.2 + up * 0.6), look_a = c, look_b = c, fov = 48.0})
	elif not ids.is_empty():
		_shots.append({len = LAST, line = "", a = _clear(mid + up, mid - right * 5.0 + fwd * 3.0 + up * 1.8), b = _clear(mid + up, mid - right * 8.0 + fwd * 5.0 + up * 3.6), look_a = mid + up, look_b = mid + up, fov = 46.0, cheer = true})


## кому говорят: тот, кто говорил до или после; иначе ближайший
func _listener(who: String, ids: Array, i: int) -> String:
	for k: int in [i - 1, i + 1, i - 2, i + 2]:
		if k >= 0 and k < ids.size():
			var other := _speaker(ids[k])
			if other != who and _marks.has(other):
				return other
	for other: String in _marks:
		if other != who:
			return other
	return ""


## камера не в стене и не за деревом: иначе ближе к лицу
func _clear(from: Vector3, to: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(from, to, Layers.CITY | Layers.CARS)
	var skip: Array[RID] = []
	var own: Object = _ctx.cars.get_car("taxi") # чужие машины камеру загораживают, своя в кадре
	if own is CollisionObject3D:
		skip.append(own.get_rid())
	skip.append((_ctx.game.sys("player") as CollisionObject3D).get_rid())
	q.exclude = skip
	var hit: Dictionary = _ctx.game.sys("player").get_world_3d().direct_space_state.intersect_ray(q)
	return to if hit.is_empty() else from.lerp(hit.position, 0.85)


func _next() -> void:
	_at += 1
	_time = 0.0
	if _at >= _shots.size():
		_finish()
		return
	var shot: Dictionary = _shots[_at]
	var people: Node = _ctx.game.sys("people")
	for who: String in _marks:
		var id: int = _ctx.crew.npc_id(who)
		if id == 0:
			continue
		if _at > 0 and not shot.has("board"): # кто не добежал, уже стоит на месте
			people.place(id, _marks[who], people.get_npc(id).yaw)
			var other := _listener(who, _ids(), shot.get("i", 0))
			people.face(id, _marks[other] if other != "" else _middle(who))
		people.set_state(id, "Talk" if shot.get("who", "") == who else "Idle")
		if shot.has("cheer"):
			people.play(id, "clap" if who in _ctx.stage.get("cheer", []) else "wave")
	if shot.has("board"):
		var car: Object = _ctx.cars.get_car("taxi")
		for i in _ctx.stage.board.size():
			var who: String = _ctx.stage.board[i]
			var x := -1.0 if who == "hero" else 1.0
			var door: Vector3 = car.global_position + car.global_basis * Vector3(x * (car.half.x + 0.5), 0, 0.2 if who == "hero" else 0.8)
			people.move_to(_ctx.crew.npc_id(who), [_ground(door)], 3.0)
	var line: String = shot.line
	_name.text = ""
	_text.text = ""
	_voice.stop()
	if line != "":
		var entry: Dictionary = _ctx.data.lines[line]
		var lang: String = _ctx.story.lang()
		var who_: Dictionary = _ctx.data.cast.get("hero" if entry.who == "player" else entry.who, {})
		_name.text = preload("res://scripts/game/words.gd").t(str(who_.get("uz" if lang == "uz" and who_.has("uz") else "name", "")))
		_text.text = entry.get("uz" if lang == "uz" else "text", entry.text)
		_voice.stream = _ctx.story.voice_of(line)
		if _voice.stream:
			_voice.play()
	_move_camera(0.0)


func _ids() -> Array:
	return _shots.filter(func(s: Dictionary) -> bool: return s.line != "").map(func(s: Dictionary) -> String: return s.line)


func _move_camera(k: float) -> void:
	var s: Dictionary = _shots[_at]
	var e := k * k * (3.0 - 2.0 * k)
	var from: Vector3 = s.a.lerp(s.b, e)
	var to: Vector3 = s.look_a.lerp(s.look_b, e)
	if from.distance_to(to) > 0.05:
		_cam.look_at_from_position(from, to)
	_cam.fov = s.fov


# ---------- экран ----------

func _screen() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 29
	_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	_ctx.story.add_child(_layer)
	for top: bool in [true, false]:
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.anchor_right = 1.0
		bar.anchor_top = 0.0 if top else 0.83
		bar.anchor_bottom = 0.09 if top else 1.0
		_layer.add_child(bar)
	var k := maxf(1.0, _ctx.story.get_viewport().get_visible_rect().size.y / 720.0)
	_name = _label(0.84, int(24 * k), Color.html("#ffc42e"))
	_text = _label(0.89, int(28 * k), Color.WHITE)
	_voice = AudioStreamPlayer.new()
	_layer.add_child(_voice)
	_skip = Button.new()
	_skip.text = preload("res://scripts/game/words.gd").t("Пропустить")
	_skip.custom_minimum_size = Vector2(150, 48) * k
	_skip.add_theme_font_size_override("font_size", int(18 * k))
	_skip.focus_mode = Control.FOCUS_NONE
	_skip.pressed.connect(func() -> void: _skipped = true)
	_skip.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 10)
	_skip.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_layer.add_child(_skip)


func _label(top: float, size: int, color: Color) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.anchor_left = 0.08
	l.anchor_right = 0.92
	l.anchor_top = top
	l.anchor_bottom = top + 0.06
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_layer.add_child(l)
	return l


func hold(on: bool) -> void:
	if _film:
		_film.hold(on)
	elif _shown:
		_layer.visible = not on
		_voice.stream_paused = on


func step(dt: float) -> void:
	if _film:
		_film.step(dt)
		return
	if _talking:
		_left -= dt
		var far: float = _ctx.game.focus().global_position.distance_to(_middle())
		if _left <= 0.0 or far > LEFT:
			_talking = false
			_ctx.done()
		return
	if _over:
		return
	hold(false)
	_time += dt
	_all += dt
	var down := Input.is_action_pressed("skip")
	if down and not _skip_was and _all > SKIP_AFTER:
		_skipped = true
	_skip_was = down
	if _skipped:
		_finish()
		return
	var shot: Dictionary = _shots[_at]
	_move_camera(clampf(_time / shot.len, 0.0, 1.0))
	if _time >= shot.len:
		_next()


func _finish() -> void:
	if _over:
		return
	_over = true
	_ctx.story.closed_show(_ctx.stage)
	if _skipped or _rest.is_empty():
		_ctx.done()
		return
	if _ctx.stage.has("board"): # поехали: договаривают в дороге
		_ctx.say(_rest)
		_ctx.done()
		return
	_give_back()
	_ctx.say(_rest)
	for id: String in _rest:
		_left += _ctx.story.line_time(id)
	_talking = true


func cleanup() -> void:
	if _film:
		_film.cleanup()
	_give_back()
	for node: Node in _props: # пока договаривают, вещи ещё лежат
		node.queue_free()
	_ctx.story.after_scene()


## кадры кончились: камера, управление и герой снова у игрока, люди сценки стоят на местах
func _give_back() -> void:
	if not _shown:
		return
	_shown = false
	var game: Game = _ctx.game
	var player: Node3D = game.sys("player")
	if _cam: # у готового ролика своей камеры и полос нет
		_layer.queue_free()
		_cam.queue_free()
		game.sys("camera").give_back()
	_ctx.crew.remove("hero")
	for who: String in _marks:
		var id: int = _ctx.crew.npc_id(who)
		if id:
			game.sys("people").set_state(id, "Idle")
	if player:
		player.visible = true
		if _marks.has("hero"):
			var look := _middle("hero") - _marks.hero as Vector3
			player.teleport(_marks.hero + Vector3(0, 0.15, 0), atan2(-look.x, -look.z))
	for name_: String in _ctx.stage.get("cars", {taxi = 0}):
		_ctx.cars.hold(name_, false)
	game.sys("state").release("scene")
	game.sys("camera").snap()

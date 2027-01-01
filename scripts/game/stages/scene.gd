extends RefCounted
## Сценка прямо в игре: те же люди, машина, улица и время суток. Чёрные полосы, крупные планы, имя жёлтым, слова белым,
## узбекский голос, «Пропустить». Кадры строятся сами по репликам: общий, через плечо, крупный, двое, и посадка в машину.
## Готовый ролик важнее сценки: film = "start" и файл assets/story/<миссия>_start.ogv есть, показываем его (video.gd).
## Кадры идут не дольше LIMIT. Остальные реплики звучат уже в игре: с посадкой в машину в следующем этапе,
## без посадки прямо здесь, игрок свободен и может уйти.
## Говорящий всю реплику стоит в позе разговора, остальные смотрят на него. У реплики бывает gesture: клип из Pose (wave, clap, phone...).
## phone: [кто]: этот человек говорит по телефону, его самого в сценке нет.
## Данные этапа: place, actors {кто: [x, z]} studs от оси дороги, enter {кто: откуда прибегает}, board [кто садится], cars, props, lines, lines_if, lines_end,
## load: вещь из props, которую перед посадкой двое ставят в машину.

const Props := preload("res://scripts/game/mission_props.gd")
const Video := preload("res://scripts/game/stages/video.gd")
const Drive := preload("res://scripts/game/stages/drive_to.gd")
const Words := preload("res://scripts/game/words.gd")
const HEAD := 1.62 ## м, взрослый
const LIMIT := 45.0 ## с: вся сценка с посадкой: все реплики звучат в кадре, ничего не обрывается
const OPEN := 2.8 ## общий план, если реплик нет
const CLOSE := 3.6 ## посадка в машину
const LOAD := 3.2 ## двое ставят вещь в машину
const WIDE := 0.8 ## лица не дальше этой доли полукадра от середины: от краёв остаётся 10 %
const TALL := 0.62 ## то же по высоте: сверху и снизу чёрные полосы
const FOV_MOST := 72.0
const GESTURE := 1.8 ## с: жест, дальше снова поза разговора
const BACK := 2.0 ## м: откуда идёт к двери
const TEXT_TOP := 0.855 ## доля высоты: отсюда слова
const LAST := 1.6 ## последний общий план
const LEFT := 15.0 ## м: игрок ушёл, договаривать некому
const GAP := 0.35
const SKIP_AFTER := 1.5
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
var _speaks := "" ## чья реплика идёт
var _started := false ## он уже встал в позу разговора (кто прибежал, сначала добегает)
var _gesture := 0.0 ## с: сколько ещё длится жест
var _boarding: Array = [] ## [{who, id, car, seat, side, door, sat}]
var _cargo: Node3D ## вещь из load
var _trunk := {} ## дверь, куда её ставят: как запись _boarding
var _items := {} ## вещь сценки -> узел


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
	var many := fits(all.map(func(id: String) -> float: return story.line_time(id) + GAP), LIMIT - ((CLOSE if stage.has("board") else LAST) + (LOAD if stage.has("load") else 0.0)))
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
	var film := Video.film_of(_ctx.data.id, _ctx.stage)
	if film != "":
		return film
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
	if n == 0: # он один: смотрит на дорогу
		return _marks.get(but, _zero.pos * U.STUD) - Basis(Vector3.UP, _zero.yaw).x * 3.0
	return sum / n


## [вещь, кто]: в руке; [вещь, "taxi"]: на капоте; [вещь, x, z]: на земле.
## Последним словом бывает этап выбора: вещь такая, какую игрок там выбрал
func _prop(p: Array) -> void:
	if p[0] == "bouquet" and p[1] is String: # в кисти, а не в воздухе: вешает npc_view
		var who: Variant = _ctx.game.sys("people").get_npc(_ctx.crew.npc_id(p[1]))
		if who:
			who.life = {item = "flowers"}
		return
	var pick := str(int(_ctx.story.facts.get("picked", {}).get(p[-1], 0))) if p[-1] is String else ""
	var node := Props.build(p[0], "", pick)
	_ctx.story.add_child(node)
	_props.append(node)
	_items[p[0]] = node
	if p[1] is String:
		var car: Object = _ctx.cars.get_car("taxi")
		if car == null:
			node.visible = false
			return
		var at: Vector3 = car.to_global(Vector3(-0.35 if _props.size() % 2 else 0.35, 2.5, -car.half.z * 0.72))
		var q := PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 3.0, Layers.CARS)
		var hit: Dictionary = car.get_world_3d().direct_space_state.intersect_ray(q)
		node.global_position = hit.position if not hit.is_empty() else at + Vector3.DOWN * 1.6
		node.rotation.y = car.global_rotation.y
	else:
		var at: Vector3 = _ground(_ctx.places.offset(_zero, p[1], p[2]).pos * U.STUD)
		node.global_position = at
		node.rotation.y = _zero.yaw + PI / 2


# ---------- кадры ----------

func _speaker(id: String) -> String:
	var who: String = _ctx.data.lines[id].who
	return "hero" if who == "player" else who


## кадр: {len, line, who, a, b (откуда-куда едет камера), look_a, look_b, fov, pts: лица, которые должны быть в кадре}
func _plan(ids: Array) -> void:
	var stage: Dictionary = _ctx.stage
	var mid := _middle()
	var right := Basis(Vector3.UP, _zero.yaw).x
	var fwd := -Basis(Vector3.UP, _zero.yaw).z
	var up := Vector3.UP
	var all := _marks.values().map(func(at: Vector3) -> Vector3: return at + up * HEAD)
	if ids.is_empty():
		_wide(OPEN, "", all, all)
	var closes := 0
	for i in ids.size():
		var who := _speaker(ids[i])
		var len_: float = _ctx.story.line_time(ids[i]) + GAP
		if i == 0 and stage.has("enter"): # кто-то прибегает: общий план, и бегущий тоже в нём
			var from := all.duplicate()
			for name_: String in stage.enter:
				from.append(_ground(_ctx.places.offset(_zero, stage.enter[name_][0], stage.enter[name_][1]).pos * U.STUD) + up * HEAD)
			_wide(len_, ids[i], from, all)
			_shots[-1].merge({who = who, i = i})
			continue
		if not _marks.has(who): # голос по рации или по телефону: общий план
			_wide(len_, ids[i], all, all)
			_shots[-1].merge({who = who, i = i})
			continue
		var shot := {len = len_, line = ids[i], who = who, fov = 40.0, i = i}
		var face: Vector3 = _marks[who] + up * HEAD
		var other := _listener(who, ids, i)
		var to: Vector3 = _marks[other] + up * HEAD if other != "" else mid - right * 3.0 + up * HEAD
		var way := Vector3(to.x - face.x, 0, to.z - face.z).normalized()
		var side := way.cross(up) * (1.0 if closes % 2 == 0 else -1.0)
		shot.pts = [face]
		match i % 4 if other != "" else 0:
			1: # через плечо собеседника
				shot.a = _best(face, [to + way * 1.0 + side * 0.55 + up * 0.18, to + way * 1.0 - side * 0.55 + up * 0.18])
				shot.b = shot.a - way * 0.35
				shot.fov = 38.0
			3: # двое сбоку: так далеко, чтобы оба лица были внутри кадра
				var c := (face + to) / 2.0
				shot.pts = [face, to]
				shot.b = _best(c, [_frame(c, side + up * 0.05, shot.pts, 40.0), _frame(c, up * 0.05 - side, shot.pts, 40.0)])
				shot.a = _clear(c, shot.b + (shot.b - c).normalized() * 0.5)
				shot.look_a = c
				shot.look_b = c
			_: # крупно лицо
				shot.a = _best(face, [face + (way + side * 0.5).normalized() * 1.5 + up * 0.04, face + (way - side * 0.5).normalized() * 1.5 + up * 0.04])
				shot.b = shot.a.lerp(face, 0.14)
				shot.fov = 36.0
				closes += 1
		if not shot.has("look_a"):
			shot.look_a = face - up * 0.08
			shot.look_b = shot.look_a
		_shots.append(shot)
	if stage.has("board") and _ctx.cars.get_car("taxi"):
		_plan_board()
	elif not ids.is_empty():
		_wide(LAST, "", all, all, 1.0)
		if not stage.has("acts"): # сцена из ролика: на прощание никто не машет
			_shots[-1].cheer = true
		_shots[-1].a = _clear(mid + up, mid.lerp(_shots[-1].b, 0.8))
	for shot: Dictionary in _shots: # стена или дерево подвинули камеру: лица всё равно в кадре
		shot.fov = clampf(maxf(shot.fov, maxf(_need(shot.a, shot.look_a, shot.pts), _need(shot.b, shot.look_b, shot.get("pts_b", shot.pts)))), 30.0, FOV_MOST)


## общий план с дороги: в начале видно from, в конце to
func _wide(len_: float, line: String, from: Array, to: Array, ahead := -1.0) -> void:
	var right := Basis(Vector3.UP, _zero.yaw).x
	var fwd := -Basis(Vector3.UP, _zero.yaw).z
	var ends := []
	for pts: Array in [from, to]:
		var c: Vector3 = pts.reduce(func(sum: Vector3, p: Vector3) -> Vector3: return sum + p, Vector3.ZERO) / maxi(1, pts.size()) + Vector3.DOWN * 0.5
		var spots := []
		for turn: float in [1.0, -1.0]:
			spots.append(_frame(c, -right * 0.8 + fwd * ahead * turn * 0.6 + Vector3.UP * 0.26, pts, 48.0, 5.0))
		ends.append([_best(c, spots), c])
	_shots.append({len = len_, line = line, a = ends[0][0], b = ends[1][0], look_a = ends[0][1], look_b = ends[1][1], fov = 46.0, pts = from, pts_b = to})


## какой угол обзора нужен, чтобы все точки были внутри кадра; INF: точка сзади
func _need(at: Vector3, look: Vector3, pts: Array) -> float:
	if at.distance_to(look) < 0.05:
		return FOV_MOST
	var box: Vector2 = _ctx.story.get_viewport().get_visible_rect().size
	var turn := Basis.looking_at(look - at).inverse()
	var most := 0.0
	for p: Vector3 in pts:
		var v := turn * (p - at)
		if v.z > -0.2:
			return INF
		most = maxf(most, maxf(absf(v.x / v.z) / (WIDE * box.x / box.y), absf(v.y / v.z) / TALL))
	return rad_to_deg(2.0 * atan(most))


## место камеры в стороне dir от c: ближайшее, откуда видно все точки
func _frame(c: Vector3, dir: Vector3, pts: Array, fov: float, least := 2.2) -> Vector3:
	dir = dir.normalized()
	var d := least
	while d < 16.0 and _need(c + dir * d, c, pts) > fov:
		d += 0.4
	return c + dir * d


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


## из нескольких мест то, откуда ничего не мешает; всем мешает: где камера дальше всего от помехи
func _best(from: Vector3, spots: Array) -> Vector3:
	var best: Vector3 = from
	for at: Vector3 in spots:
		var free := _clear(from, at)
		if free.is_equal_approx(at):
			return at
		if free.distance_to(from) > best.distance_to(from):
			best = free
	return best


## камера не в стене и не за деревом: иначе ближе к лицу
func _clear(from: Vector3, to: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(from, to, Layers.SOLID_MASK)
	var skip: Array[RID] = []
	var own: Object = _ctx.cars.get_car("taxi") # чужие машины камеру загораживают, своя в кадре
	if own is CollisionObject3D:
		skip.append(own.get_rid())
	for b: Dictionary in _boarding:
		skip.append((b.car as CollisionObject3D).get_rid())
	skip.append((_ctx.game.sys("player") as CollisionObject3D).get_rid())
	q.exclude = skip
	var hit: Dictionary = _ctx.game.sys("player").get_world_3d().direct_space_state.intersect_ray(q)
	return to if hit.is_empty() else from.lerp(hit.position, 0.85)


# ---------- посадка ----------

## кто в какую машину и на какое место: герой за руль, у кого своя машина (lola и lola_car), тот в неё
func _plan_board() -> void:
	var taxi: Object = _ctx.cars.get_car("taxi")
	var up := Vector3.UP
	var taken := []
	for who: String in _ctx.stage.board:
		var id: int = _ctx.crew.npc_id(who)
		var mine: Object = _ctx.cars.get_car(who + "_car")
		var car: Object = mine if mine and not _ctx.cars.broken(who + "_car") and not _ctx.stage.has("smoke") else taxi
		if id == 0:
			continue
		var seat: int = car.driver_seat() if who == "hero" or car != taxi else Drive.seat_of(car, _ctx.stage.get("front", false), taken)
		if seat < 0:
			continue
		taken.append(seat)
		var side := -1.0 if car.seats[seat].pos.x < 0.0 else 1.0
		var door: Vector3 = _ground(car.to_global(Vector3(side * (car.half.x + 0.45), 0, car.seats[seat].pos.z)))
		var from: Vector3 = _ground(door + car.global_basis * Vector3(side * 0.6, 0, -BACK if who == "hero" else BACK * 0.8))
		_boarding.append({who = who, id = id, car = car, seat = seat, side = side, door = door, from = from, sat = 0.0})
	if _boarding.is_empty():
		_wide(LAST, "", _marks.values(), _marks.values())
		return
	var fwd: Vector3 = -taxi.global_basis.z
	var right: Vector3 = taxi.global_basis.x
	if _ctx.stage.has("load") and _items.has(_ctx.stage.load):
		_cargo = _items[_ctx.stage.load]
		var rear := Drive.seat_of(taxi)
		var out := -1.0 if taxi.seats[rear].pos.x < 0.0 else 1.0
		_trunk = {car = taxi, seat = rear, side = out}
		var c: Vector3 = _ground(taxi.to_global(Vector3(out * (taxi.half.x + 1.0), 0, taxi.seats[rear].pos.z))) + up * 0.9
		var pts := [c + fwd * 1.0 + up * 0.7, c - fwd * 1.0 + up * 0.7]
		var at := _best(c, [_frame(c, right * out - fwd * 0.5 + up * 0.25, pts, 46.0, 3.5), _frame(c, right * out + fwd * 0.5 + up * 0.25, pts, 46.0, 3.5)])
		_shots.append({len = LOAD, line = "", load = c, a = at, b = at.lerp(c, 0.08), look_a = c, look_b = c, fov = 44.0, pts = pts})
	var heads := []
	var mid := Vector3.ZERO
	for b: Dictionary in _boarding:
		heads.append_array([b.door + up * HEAD, b.from + up * HEAD])
		mid += b.door / _boarding.size()
	mid += up * 1.0
	var cam := _best(mid, [_frame(mid, fwd - right * 0.7 + up * 0.35, heads, 48.0, 5.0), _frame(mid, fwd + right * 0.7 + up * 0.35, heads, 48.0, 5.0), _frame(mid, right + up * 0.3, heads, 48.0, 5.0)])
	_shots.append({len = CLOSE, line = "", board = true, a = cam, b = cam.lerp(mid, 0.1), look_a = mid, look_b = mid, fov = 46.0, pts = heads})


## двое с двух сторон поднимают вещь и ставят в машину. k: 0..1
func _load_step(shot: Dictionary, k: float) -> void:
	var car: Object = _trunk.car
	var seat: Vector3 = car.seats[car.seats.size() - 1].pos
	var ground: Vector3 = shot.load + Vector3.DOWN * 0.9
	var inside: Vector3 = car.to_global(Vector3(0, seat.y - 0.1, seat.z)) # там же её держит cargo.gd
	var lifted: Vector3 = Vector3(ground.x, maxf(inside.y, ground.y + 0.6), ground.z)
	var rise := smoothstep(0.15, 0.5, k)
	var slide := smoothstep(0.5, 0.9, k)
	_cargo.global_position = ground.lerp(lifted, rise).lerp(inside, slide)
	_cargo.scale = Vector3.ONE * lerpf(1.0, 0.55, maxf(rise * 0.6, slide))
	if k > 0.92 and not _trunk.has("shut"):
		_trunk.shut = true
		_door(_trunk, false)


func _load_start(shot: Dictionary) -> void:
	var people: Node = _ctx.game.sys("people")
	var fwd: Vector3 = -_trunk.car.global_basis.z
	var n := 0
	for who: String in _marks:
		var id: int = _ctx.crew.npc_id(who)
		if id == 0 or n == 2:
			continue
		var at := _ground(shot.load + Vector3.DOWN * 0.9 + fwd * (0.85 if n == 0 else -0.85))
		_calm(id)
		people.place(id, at, 0.0)
		people.face(id, shot.load)
		people.play(id, "pull")
		n += 1
	_door(_trunk, true)


func _board_start() -> void:
	var people: Node = _ctx.game.sys("people")
	for b: Dictionary in _boarding:
		_calm(b.id)
		people.place(b.id, b.from, 0.0)
		people.move_to(b.id, [b.door], 1.9)


func _board_step() -> void:
	var people: Node = _ctx.game.sys("people")
	for b: Dictionary in _boarding:
		if b.sat < 0.0 or people.get_npc(b.id) == null:
			continue
		if people.moving(b.id) and _time < CLOSE - 1.6:
			continue
		if b.sat == 0.0:
			b.sat = _time
			people.face(b.id, b.car.to_global(b.car.seats[b.seat].pos))
			_door(b, true)
		elif _time - b.sat > 0.4:
			b.sat = -1.0
			people.ride(b.id, b.car, b.seat)
			_ctx.story.get_tree().create_timer(0.35).timeout.connect(_door.bind(b, false))


func _door(b: Dictionary, open: bool) -> void:
	if not is_instance_valid(b.car):
		return
	var front: bool = b.car.seats[b.seat].pos.z < b.car.seats[b.car.driver_seat()].pos.z + 0.4
	b.car.door(("" if front else "2") + ("L" if b.side < 0.0 else "R"), open)


# ---------- люди ----------

## стоит и ждёт, жесты держатся: «Walk» у человека главы это покой (crew.gd держит его)
func _calm(id: int) -> void:
	var brain: Node = _ctx.game.sys("brain")
	if brain:
		brain.force(id, "Walk")
	else:
		_ctx.game.sys("people").set_state(id, "Idle")
	_ctx.game.sys("people").play(id, "")


## поза разговора на всю реплику. Собеседник в данных он сам: иначе мозг сразу кончает разговор, а повороты ставим здесь.
## turn: своих случайных фраз он не говорит
func _talk(id: int) -> void:
	var brain: Node = _ctx.game.sys("brain")
	if brain:
		var talk := {partner = {kind = "npc", id = id}, turn = 1000, lines = 9}
		brain.force(id, "Talk", talk)
		talk.erase("kerb") # прохожий сошёл бы с дороги, человек сценки стоит на метке
		_ctx.game.sys("people").stop(id)
	else:
		_ctx.game.sys("people").set_state(id, "Talk")


func _holds(id: int) -> bool:
	var npc: Variant = _ctx.game.sys("people").get_npc(id)
	return npc != null and npc.life.has("item")


func _pose_people(shot: Dictionary) -> void:
	var people: Node = _ctx.game.sys("people")
	var who: String = shot.get("who", "")
	var heard := _listener(who, _ids(), shot.get("i", 0)) if _marks.has(who) else ""
	_speaks = who if _marks.has(who) else ""
	_started = false
	_gesture = 0.0
	for name_: String in _marks:
		var id: int = _ctx.crew.npc_id(name_)
		if id == 0:
			continue
		if _at > 0: # кто не добежал, на смене кадра уже стоит на месте
			var npc: Variant = people.get_npc(id)
			if npc.pos.distance_to(_marks[name_]) > 0.3:
				people.place(id, _marks[name_], npc.yaw)
		elif people.moving(id):
			continue
		_calm(id)
		# все смотрят на говорящего, он на того, кому говорит
		var to: String = heard if name_ == who else _speaks
		var at: Vector3 = _marks[to] if to != "" else _middle(name_)
		people.face(id, at)
		people.look_at_point(id, at)
		if name_ == "hero" and who in _ctx.stage.get("phone", []):
			people.play(id, "phone")
		elif shot.has("cheer") and not _holds(id):
			people.play(id, "clap" if name_ in _ctx.stage.get("cheer", []) else "wave")


## говорящий: сначала дошёл, потом поза и жест
func _pose_step(dt: float) -> void:
	if _speaks == "":
		return
	var people: Node = _ctx.game.sys("people")
	var id: int = _ctx.crew.npc_id(_speaks)
	if id == 0 or people.moving(id):
		return
	if not _started:
		_started = true
		_talk(id)
		var gesture: String = _ctx.data.lines[_shots[_at].line].get("gesture", "")
		if gesture != "" and not _holds(id):
			people.play(id, gesture)
			_gesture = INF if gesture == "phone" else GESTURE
	elif _gesture > 0.0:
		_gesture -= dt
		if _gesture <= 0.0:
			people.play(id, "")


func _next() -> void:
	_at += 1
	_time = 0.0
	if _at >= _shots.size():
		_finish()
		return
	var shot: Dictionary = _shots[_at]
	_speaks = ""
	if shot.has("load"):
		_load_start(shot)
	elif shot.has("board"):
		_board_start()
	else:
		_pose_people(shot)
	var line: String = shot.line
	_name.text = ""
	_text.text = ""
	_voice.stop()
	if line != "":
		var entry: Dictionary = _ctx.data.lines[line]
		var lang: String = _ctx.story.lang()
		var who_: Dictionary = _ctx.data.cast.get("hero" if entry.who == "player" and _ctx.data.cast.has("hero") else entry.who, {})
		_name.text = Words.t(str(who_.get("uz" if lang == "uz" and who_.has("uz") else "name", "")))
		if _name.text == "" and entry.who == "player":
			_name.text = Words.t("Вы")
		if entry.who in _ctx.stage.get("phone", []):
			_name.text += Words.t(" (по телефону)")
		_write(entry.get("uz" if lang == "uz" else "text", entry.text))
		_voice.stream = _ctx.story.voice_of(line)
		if _voice.stream:
			_voice.play()
	_move_camera(0.0)


## длинная реплика мельче: под нижний край не уходит
func _write(text: String) -> void:
	_text.text = text
	var box: Vector2 = _ctx.story.get_viewport().get_visible_rect().size
	var font := _text.get_theme_font("font")
	var size := int(28 * maxf(1.0, box.y / 720.0))
	while size > 14 and font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, box.x * 0.84, size).y * 1.1 > box.y * (1.0 - TEXT_TOP - 0.01):
		size -= 1
	_text.add_theme_font_size_override("font_size", size)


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
		bar.anchor_top = 0.0 if top else 0.8
		bar.anchor_bottom = 0.09 if top else 1.0
		_layer.add_child(bar)
	var k := maxf(1.0, _ctx.story.get_viewport().get_visible_rect().size.y / 720.0)
	_name = _label(0.805, int(22 * k), Color.html("#ffc42e"))
	_text = _label(TEXT_TOP, int(28 * k), Color.WHITE)
	_voice = AudioStreamPlayer.new()
	_layer.add_child(_voice)
	_skip = Button.new()
	_skip.text = Words.t("Пропустить")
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
	if shot.has("load"):
		_load_step(shot, _time / shot.len)
	elif shot.has("board"):
		_board_step()
	else:
		_pose_step(dt)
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
	_ctx.story.keep_props(_props) # лежат, пока договаривают и пока игрок выбирает; потом их уберёт story.gd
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
			game.sys("people").look_at_point(id)
			if game.sys("people").get_npc(id).seat < 0:
				_calm(id)
	if player:
		player.visible = true
		if _marks.has("hero"):
			var look := _middle("hero") - _marks.hero as Vector3
			player.teleport(_marks.hero + Vector3(0, 0.15, 0), atan2(-look.x, -look.z))
	for name_: String in _ctx.stage.get("cars", {taxi = 0}):
		_ctx.cars.hold(name_, false)
	game.sys("state").release("scene")
	game.sys("camera").snap()

extends RefCounted
## Кирпичики случаев про машины и дорогу (план 20, задача 4). Двигатель: case_run.gd. Договор:
## setup(run) раз на случай; start(step), потом tick(dt) каждый шаг физики: "" идёт, "ok", "fail" или имя ветки;
## always(dt) весь случай, даже в чужих шагах; stop() убрать своё.
##
## push {who, metres 12, with [люди]}: игрок пешком упирается или толкает бампером до 10 км/ч
## tow {who, far [250, 500]}: встать перед машиной, трос цепляется сам, довезти до точки. fail: бросил
## give_ride {who имя или список, drop [кто выходит], to "home"|"door"|"stop"|"convoy", far [300, 700], lines [в пути]}. fail: бросил
## drive_off {who машина, driver человек, with [пассажиры]}: садятся и уезжают в поток
## convoy {cars 6}: свадебная колонна поехала (дальше едет сама). follow_convoy {cheer, overtake: реплики, quiet: без подсказок}: до двора, fail: отстал. feast: праздник
## herd {who хозяин}: вещь sheep бегает. "ok": у хозяина или пойман. fail: долго
## stop_here {who, passed 45}: ждёт, пока игрок встанет рядом. fail: видел инспектора впереди, был ближе 25 м и уехал
## wet {who машина | "mine" | человек, sec 4, wait false: течёт дальше}, shine {who "mine", min 10}, car_gift {what "melon", min 10}
## kick {who мяч, kid человек, gate [вправо, вперёд]}: ворота поперёк дороги; ветки "goal" и "pass", fail: ушёл
## tip {who вещь, deg 80}: опрокинута на бок
## В самом случае: "over": {"r": 2.4, "goto": ветка}: проехал по месту машиной, пока не ответил
## Вещи make_prop: sheep, melon
## star {}: одна звезда розыска

const DOES := ["push", "tow", "give_ride", "drive_off", "convoy", "follow_convoy", "feast", "herd", "stop_here", "wet", "shine",
	"car_gift", "kick", "tip", "star"]

const Convoy := preload("res://scripts/life/convoy.gd")
const Passengers := preload("res://scripts/game/passengers.gd")
const Words := preload("res://scripts/game/words.gd")
const S := U.STUD
# ===== что можно крутить =====
const PUSH_WALK := 1.5 ## м/с: столько катится, когда толкает один
const PUSH_HELP := 0.35 ## м/с прибавляет каждый помощник
const PUSH_CAR := 10.0 / 3.6 ## м/с: бампером быстрее нельзя
const PUSH_LAST := 3.0 ## с упёрлась в стену: хватит
const HOOK := 9.0 ## м между серединами: трос достаёт
const ROPE := 4.0 ## м
const ROPE_LOST := 16.0 ## м: порвался
const NEAR_GOAL := 14.0 ## м
const WALK_IN := 7.0 ## с: не дошёл до двери, садится сразу
const BOARD_FAR := 20.0 ## м
const PACE := 2.4 ## м/с
const LEFT_CAR := 60.0 ## м: игрок ушёл от машины с пассажиром
const PATIENCE := 420.0 ## с на поездку
const CHAT := 14.0 ## с между репликами в пути
const SHEEP_WALK := 1.6 ## м/с
const SHEEP_RUN := 5.5
const SHEEP_SCARED := [13.0, 4.5] ## м: боится машины, пешего
const SHEEP_REACH := 45.0 ## м от места: дальше не убегает
const SHEEP_CATCH := 1.4 ## м: пеший поймал
const SHEEP_HOME := 4.0 ## м до хозяина
const SHEEP_TIME := 150.0 ## с
const BALL := 9.0 ## м/с
const GATE := 1.3 ## м в обе стороны от середины ворот
const COP_SEES := 60.0 ## м: инспектора видно
const COP_NEAR := 25.0 ## м: ближе этого игрок точно его видел
const COP_AHEAD := 2.0 ## с: столько инспектор был впереди по ходу
const COP_ROAD := 14.0 ## м вбок: дальше это уже другая улица
# ==============================

var run: Variant
var game: Game
var convoy: Convoy = null

var _step := {}
var _time := 0.0 ## с с начала шага
var _own: Array = [] ## узлы этого случая
var _way_on := false
var _info_on := false
# push
var _done := 0.0
var _still := 0.0
# tow, give_ride
var _goal := Vector3.INF
var _hooked := false
var _rope: MeshInstance3D
var _taxi: Car = null ## машина, в которой везут
var _doors := {} ## человек -> место у двери
var _board := 0.0
var _seated := false
var _carried := false ## вещи уже в руках
var _away := 0.0
var _talk := 0.0
var _line := 0
var _dropping := false
# drive_off
var _walk := 0.0
# herd
var _sheep: Node3D
var _way := Vector3.FORWARD
var _turn := 0.0
var _call := 0.0
# stop_here, kick
var _was_near := false
var _stood := 0.0
var _ahead := 0.0 ## с, сколько инспектор был впереди
var _vel := Vector3.ZERO
var _kicked := false
var _back := false ## мяч катится обратно после промаха
var _party := false


func setup(case_run: Variant) -> void:
	run = case_run
	game = run.game


func start(step: Dictionary) -> void:
	_step = step
	_time = 0.0
	_done = 0.0
	_still = 0.0
	_stood = 0.0
	_ahead = 0.0
	_was_near = false
	_kicked = false
	_back = false
	_vel = Vector3.ZERO
	_walk = 0.0
	_away = 0.0
	_talk = CHAT * 0.5
	_line = 0
	_hooked = false
	_dropping = false
	_seated = false
	_carried = false
	_doors = {}
	_board = 0.0
	_goal = Vector3.INF


func tick(dt: float) -> String:
	_time += dt
	var out := ""
	match str(_step.get("do", "")):
		"push": out = _push(dt)
		"tow": out = _tow(dt)
		"give_ride": out = _give_ride(dt)
		"drive_off": out = _drive_off(dt)
		"convoy": out = _start_convoy()
		"follow_convoy": out = _follow()
		"feast": out = _feast(dt)
		"herd": out = _herd(dt)
		"stop_here": out = _stop_here(dt)
		"wet": out = _wet()
		"shine": out = _shine()
		"car_gift": out = _gift()
		"kick": out = _kick(dt)
		"tip": out = _tip()
		"star": out = _star()
		_: out = "ok"
	if out != "":
		_tidy()
	return out


func always(dt: float) -> void:
	var mine := _mine()
	var over: Dictionary = run.book.get("over", {})
	if mine and run.asked and not run.answered and not over.is_empty() and mine.linear_velocity.length() > 1.0 and under(mine, run.spot, float(over.get("r", 2.0))):
		run.answered = true
		run.go(str(over.goto))
	if convoy and not _party:
		if not run.answered: # стоят у обочины и ждут опоздавшего, пока игрок решает
			convoy.wait_for = true
		convoy.move(dt)


func stop() -> void:
	_tidy()
	if convoy:
		convoy.stop()
		convoy = null
	for n: Variant in _own:
		if is_instance_valid(n):
			n.queue_free()
	_own.clear()


## после шага: подсказка, точка на карте и трос не нужны
func _tidy() -> void:
	_info("", "")
	_drop_way()
	if is_instance_valid(_rope):
		_rope.queue_free()
	_rope = null


# ===== общее =====

## цель случая: строка слева вверху, как у любого дела
func _info(ru: String, uz: String) -> void:
	var hud := game.sys("hud")
	if hud and (ru != "" or _info_on):
		hud.goal(uz if Words.uz else ru, "case")
		_info_on = ru != ""


## столб света и стрелка на то, к чему идти. Своя точка игрока ждёт и остаётся
func _show_way(at: Vector3) -> void:
	var hud := game.sys("hud")
	if hud:
		_way_on = true
		hud.marker(at, "case")


func _drop_way() -> void:
	var hud := game.sys("hud")
	if _way_on and hud:
		_way_on = false
		hud.marker(null, "case")


func _toast(ru: String, uz: String) -> void:
	var hud := game.sys("hud")
	if hud:
		hud.toast(uz if Words.uz else ru, 3.0)


func _mine() -> Car:
	return run.driven() as Car


func _own_car() -> Car:
	return run.own_car()


func _me() -> Vector3:
	return game.focus().global_position


func _on_foot() -> bool:
	var enter := game.sys("enter")
	return enter != null and enter.car_of_player() == null and enter.bike_of_player() == null and not enter.busy()


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _names(value: Variant) -> Array:
	return value if value is Array else [value]


func _sound(name_: String, at: Vector3, volume := 1.0) -> void:
	var sounds := game.sys("sounds")
	if sounds:
		sounds.play(name_, at, volume)


## место у дороги, где остановиться. INF: ничего подходящего
func _place(kind: String, far: Array) -> Vector3:
	var from := _me()
	var list: Array = Poi.find(kind, from, far[1]).filter(func(p: Dictionary) -> bool: return _flat(p.pos, from) >= far[0])
	if list.is_empty() and kind != "home":
		return _place("home", far)
	return Vector3.INF if list.is_empty() else Passengers.roadside(list.pick_random().pos).stop


# ===== толкнуть =====

## упёрся ли игрок в машину сзади: с какой скоростью её толкает, 0 нет
static func bumper(car: Transform3D, half: Vector3, other: Transform3D, other_half: Vector3, speed: float) -> float:
	var at := car.affine_inverse() * other.origin
	var gap := at.z - half.z - other_half.z
	if gap < -0.6 or gap > 0.7 or absf(at.x) > half.x + 0.3 or car.basis.z.dot(other.basis.z) < 0.7:
		return 0.0
	return speed + 0.15 if speed > 0.2 and speed <= PUSH_CAR else 0.0


func _push(dt: float) -> String:
	var car: Car = run.car(_step.get("who", "car"))
	if car == null:
		return "fail"
	var metres := float(_step.get("metres", 12))
	var want := 0.0
	var mine := _mine()
	if mine:
		want = bumper(car.global_transform, car.half, mine.global_transform, mine.half, mine.speed)
		_info("Подъедь сзади и толкай бампером потихоньку", "Orqasidan kelib, bamper bilan sekin itaring")
	elif _on_foot():
		var player := game.sys("player") as Node3D
		var at := car.to_local(player.global_position)
		var pressing := Input.get_vector("move_left", "move_right", "move_forward", "move_back").length() > 0.2
		if pressing and at.z > car.half.z - 0.2 and at.z < car.half.z + 1.1 and absf(at.x) < car.half.x + 0.3 and player.global_basis.z.dot(car.global_basis.z) > 0.5:
			want = PUSH_WALK
		_info("Встань сзади и толкай: иди вперёд", "Orqasiga o'tib itaring: oldinga yuring")
	if want > 0.0:
		want = minf(want + PUSH_HELP * _names(_step.get("with", [])).size(), PUSH_CAR)
		Convoy.pull(car, -car.global_basis.z * want, -car.global_basis.z, 9.0)
		_done += maxf(0.0, car.speed) * dt
		_still = _still + dt if car.speed < 0.15 else 0.0
		_info("Толкаем: %d из %d м" % [_done, metres], "Itaryapmiz: %d / %d m" % [_done, metres])
	_show_way(car.to_global(Vector3(0, -car.height, car.half.z + 0.6))) # место сзади, откуда толкать
	_helpers(car, want > 0.0)
	if _done < metres and _still < PUSH_LAST:
		return ""
	car.ask_smoke(0)
	_sound("start_petrol", car.global_position)
	return "ok"


## помощники идут следом, руки на багажнике
func _helpers(car: Car, moving: bool) -> void:
	var people := game.sys("people")
	var list := _names(_step.get("with", []))
	for i in list.size():
		var id: int = run.person(list[i])
		var n: Variant = people.get_npc(id) if people and id else null
		if n == null or n.seat >= 0:
			continue
		var spot := car.to_global(Vector3((i - (list.size() - 1) / 2.0) * 0.65, -car.height, car.half.z + 0.5 + (0.0 if i % 2 else 0.1)))
		if _flat(n.pos, spot) > 1.2:
			if not people.moving(id):
				people.move_to(id, [spot], PACE)
		elif moving:
			people.place(id, Vector3(spot.x, n.pos.y, spot.z), car.global_rotation.y)
			people.play(id, "pull")


# ===== трос =====

func _tow(dt: float) -> String:
	var car: Car = run.car(_step.get("who", "car"))
	if car == null or _time > PATIENCE:
		return "fail"
	var mine := _mine()
	var hook := mine.to_global(Vector3(0, -mine.half.y * 0.3, mine.half.z)) if mine else Vector3.INF
	var nose := car.to_global(Vector3(0, -car.half.y * 0.3, -car.half.z))
	if not _hooked:
		_show_way(car.to_global(Vector3(0, -car.height, -car.half.z - 3.5))) # сюда встать
		if mine == null:
			_info("Сядь в машину и встань перед ней", "Mashinangizga o'tirib, uning oldiga turing")
			return _left(car.global_position, dt)
		_info("Встань впереди: трос прицепится", "Oldiga o'tib to'xtang: arqon ulanadi")
		if mine.global_position.distance_to(car.global_position) < HOOK + 1.0 and hook.distance_to(nose) < HOOK and car.to_local(mine.global_position).z < -car.half.z and mine.linear_velocity.length() < 0.8:
			_hooked = true
			_rope = _make_rope()
			_sound("door_close", hook, 0.6)
			if _goal == Vector3.INF:
				_goal = _place("home", _step.get("far", [250.0, 500.0]))
			if _goal == Vector3.INF:
				return "ok" # везти некуда: завелась от рывка
			_show_way(_goal)
		return _left(car.global_position, dt)
	if mine == null or hook.distance_to(nose) > ROPE_LOST:
		_hooked = false
		if mine: # рывок порвал трос: говорим, почему тянуть нечем
			_toast("Трос порвался. Встань впереди ещё раз", "Arqon uzildi. Yana oldiga turing")
		if is_instance_valid(_rope):
			_rope.queue_free()
		_rope = null
		return ""
	run.spot = car.global_position
	_info("Тяни до точки и остановись. Не гони: трос порвётся", "Nuqtagacha torting va to'xtang. Sekin: arqon uziladi")
	pull_rope(car, hook, nose, mine.linear_velocity)
	if is_instance_valid(_rope):
		var a := hook
		var b := nose
		_rope.global_transform = Transform3D(Basis.looking_at(b - a, Vector3.UP).scaled_local(Vector3(1, 1, a.distance_to(b))), (a + b) / 2.0)
	if _flat(mine.global_position, _goal) < NEAR_GOAL and mine.linear_velocity.length() < 1.0:
		car.ask_smoke(0)
		return "ok"
	return ""


## машина на тросе: провис, катится сама; натянут, едет за крюком
static func pull_rope(car: Car, hook: Vector3, nose: Vector3, speed: Vector3) -> void:
	var to := hook - nose
	to.y = 0.0
	var tight := to.length() - ROPE
	var look := to.normalized() if to.length() > 0.5 else -car.global_basis.z
	var want := maxf(0.0, maxf(0.0, speed.dot(look)) + clampf(tight * 1.5, -3.0, 5.0))
	if tight < -1.5:
		want = 0.0 # водитель придерживает тормозом, чтобы не догнать
	Convoy.pull(car, -car.global_basis.z * want, look if want > 0.3 else -car.global_basis.z, 12.0)


func _make_rope() -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = Vector3(0.05, 0.05, 1.0)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.85, 0.55, 0.15)
	box.material = m
	var out := MeshInstance3D.new()
	out.mesh = box
	run.life.add_child(out)
	_own.append(out)
	return out


## игрок ушёл далеко и надолго: "fail"
func _left(from: Vector3, dt: float) -> String:
	_away = _away + dt if _flat(_me(), from) > LEFT_CAR else 0.0
	return "fail" if _away > 6.0 else ""


# ===== подвезти =====

## человек садится в машину игрока или уже едет
func carrying() -> bool:
	if not is_instance_valid(_taxi):
		return false
	var people := game.sys("people")
	for who: String in run.book.get("cast", {}):
		var n: Variant = people.get_npc(run.person(who))
		if n != null and n.seat >= 0 and n.ride == _taxi:
			return true
	return str(_step.get("do", "")) == "give_ride" and not _seated and not _doors.is_empty()


## вещи пассажира: несёт в руках, в машине лежат в багажнике. bags: [имена вещей]
func _bags(who: String, seen: bool) -> void:
	var things := game.sys("things")
	var list: Array = _step.get("bags", [])
	for i in list.size():
		var bag: Node3D = run.prop(list[i])
		if bag == null or things == null:
			continue
		bag.visible = seen
		if seen:
			things.hands.follow(bag, run.person(who), Vector3(0.42 if i % 2 == 0 else -0.42, 0.05, 0.25))
		else:
			things.hands.unfollow(bag)



func _give_ride(dt: float) -> String:
	var people := game.sys("people")
	var who := _names(_step.get("who", "guest")).filter(func(w: String) -> bool: return people.get_npc(run.person(w)) != null)
	if people == null or who.is_empty() or _time > PATIENCE:
		return "fail"
	if not _seated:
		if not _carried:
			_carried = true
			_bags(who[0], true)
		var got := _sit_all(who, dt)
		if convoy:
			convoy.wait_for = got == ""
		if got != "ok":
			return got
		_seated = true
		_bags(who[0], false)
		_goal = convoy.goal if convoy and _step.get("to") == "convoy" else _place(_step.get("to", "home"), _step.get("far", [300.0, 700.0]))
		if _goal == Vector3.INF:
			return "ok"
		_show_way(_goal)
	if not is_instance_valid(_taxi):
		return "fail"
	run.spot = _taxi.global_position
	var gone := _left(_taxi.global_position, dt)
	if gone != "":
		_out_all(who)
		return gone
	if _dropping:
		_board -= dt
		return "ok" if _board <= 0.0 else ""
	_info("Довези и остановись у точки", "Manzilga yetkazib, to'xtang")
	var lines: Array = _step.get("lines", [])
	if _line < lines.size() and _taxi.linear_velocity.length() > 3.0:
		_talk += dt
		if _talk > CHAT:
			_talk = 0.0
			run.say(who[_line % who.size()], lines[_line])
			_line += 1
	var there := _flat(_taxi.global_position, _goal) < NEAR_GOAL
	if convoy and _step.get("to") == "convoy": # к двору приехали всей колонной, у точки стоит её голова
		if convoy.broken:
			_goal = _taxi.global_position
		there = convoy.arrived and _flat(_taxi.global_position, convoy.middle()) < 45.0 or convoy.broken
	if there and _taxi.linear_velocity.length() < 1.0:
		_out_all(_names(_step.get("drop", who)))
		_dropping = true
		_board = 1.2
	return ""


## все дошли до дверей и сели. "ok", "" ещё идут, "fail" некуда
func _sit_all(who: Array, dt: float) -> String:
	var people := game.sys("people")
	var enter := game.sys("enter")
	var wait: Array = who.filter(func(w: String) -> bool:
		var n: Variant = people.get_npc(run.person(w))
		return n.seat < 0 or n.ride != _taxi)
	if wait.is_empty():
		return "ok"
	var first: Variant = people.get_npc(run.person(wait[0]))
	var mine := _mine()
	if mine == null or mine.linear_velocity.length() > 1.0 or _flat(mine.global_position, first.pos) > BOARD_FAR:
		_info("Остановись рядом на машине: пассажир сядет сам" if mine else "Приезжай сюда на машине", "Mashinada yoniga kelib to'xtang: o'zi o'tiradi" if mine else "Bu yerga mashinada keling")
		_show_way(first.pos)
		_doors = {}
		return _left(first.pos, dt)
	_taxi = mine
	if _doors.is_empty():
		var free := range(mine.seats.size()).filter(func(i: int) -> bool: return not mine.seats[i].driver and not people.seat_taken(mine, i))
		if free.size() < wait.size():
			_info("Мало мест: пересядь в машину побольше", "Joy kam: kattaroq mashinaga o'ting")
			return _left(first.pos, dt)
		free.sort_custom(func(a: int, b: int) -> bool: return mine.seats[a].pos.z > mine.seats[b].pos.z) # сначала назад
		_board = WALK_IN
		for i in wait.size():
			var id: int = run.person(wait[i])
			var n: Variant = people.get_npc(id)
			var at := mine.to_local(n.pos)
			var side := -1.0 if at.x < 0.0 else 1.0
			var door: Variant = enter.door_spot(mine, free[i], side)
			if door == null:
				door = mine.to_global(Vector3(side * (mine.half.x + 0.4), -mine.height, mine.seats[free[i]].pos.z))
			_doors[wait[i]] = [free[i], door]
			var there := mine.to_local(door)
			var points: Array = enter.path(Vector2(at.x, at.z) / S, Vector2(there.x, there.z) / S, mine.half.x / S, mine.half.z / S)
			people.move_to(id, points.map(func(p: Vector2) -> Vector3:
				var w := mine.to_global(Vector3(p.x * S, 0, p.y * S))
				return Vector3(w.x, door.y, w.z)), PACE)
	_info("Подожди, садятся", "Kuting, o'tirishyapti")
	_board -= dt
	for w: String in wait:
		if not _doors.has(w):
			continue
		var id: int = run.person(w)
		if _flat(people.get_npc(id).pos, _doors[w][1]) < 0.8 or _board <= 0.0:
			_sound("door_close", _doors[w][1])
			people.ride(id, mine, _doors[w][0])
	return ""


func _out_all(who: Array) -> void:
	var people := game.sys("people")
	var enter := game.sys("enter")
	var side := -1.0 if _taxi.to_local(Passengers.roadside(_taxi.global_position).pos).x < 0.0 else 1.0
	for w: String in who:
		var id: int = run.person(w)
		var n: Variant = people.get_npc(id)
		if n == null or n.seat < 0:
			continue
		var at: Variant = enter.door_spot(_taxi, n.seat, side)
		if at == null:
			at = _taxi.to_global(Vector3(side * (_taxi.half.x + 0.4), -_taxi.height, _taxi.seats[n.seat].pos.z))
		people.unseat(id, at)
		if w == who[0]:
			_bags(w, true)
		n.keep = true # уберёт двигатель вместе со случаем
		_sound("door_close", at)
		people.move_to(id, [Passengers.roadside(at).pos], 1.4)


# ===== уехал сам =====

## в салоне маршрутки мест больше, чем у модели: лишним ставим лавку за водителем, только этой машине
func _add_seats(car: Car, who: Array) -> void:
	var people := game.sys("people")
	var free := range(car.seats.size()).filter(func(i: int) -> bool: return not car.seats[i].driver and not people.seat_taken(car, i)).size()
	var front: Vector3 = car.seats[car.driver_seat()].pos
	for i in who.size() - free:
		car.seats.append({driver = false, pos = Vector3(front.x if i % 2 == 0 else -front.x, front.y, front.z + 0.85 * (1 + i / 2))})



## водитель садится, машина уходит в поток: дальше её ведёт traffic.gd, как после аварии
func _drive_off(dt: float) -> String:
	var name_: String = _step.get("who", "car")
	var car: Car = run.car(name_)
	var people := game.sys("people")
	var traffic := game.sys("traffic")
	var driver: String = _step.get("driver", "driver")
	var id: int = run.person(driver)
	var n: Variant = people.get_npc(id) if people else null
	if car == null or n == null or traffic == null:
		return "ok"
	var door := car.to_global(Vector3(-car.half.x - 0.4, -car.height, car.seats[car.driver_seat()].pos.z))
	if _walk <= 0.0:
		_add_seats(car, _names(_step.get("with", [])).filter(func(w: String) -> bool: return run.person(w) != 0))
		var from := car.to_local(n.pos)
		var to := car.to_local(door)
		var points: Array = game.sys("enter").path(Vector2(from.x, from.z) / S, Vector2(to.x, to.z) / S, car.half.x / S, car.half.z / S)
		people.move_to(id, points.map(func(p: Vector2) -> Vector3:
			var w := car.to_global(Vector3(p.x * S, 0, p.y * S))
			return Vector3(w.x, n.pos.y, w.z)), PACE)
	_walk += dt
	if _flat(n.pos, door) > 0.8 and _walk < WALK_IN:
		return ""
	for w: String in _names(_step.get("with", [])):
		var rider: int = run.person(w)
		var free := range(car.seats.size()).filter(func(i: int) -> bool: return not car.seats[i].driver and not people.seat_taken(car, i))
		if rider == 0 or free.is_empty():
			continue
		people.ride(rider, car, free[0])
		people.get_npc(rider).story = false
		people.get_npc(rider).keep = true
		run.release(w)
	people.ride(id, car, car.driver_seat())
	car.driver = str(id)
	car.repair()
	car.ask_smoke(0)
	car.remove_meta("story_locked")
	car.wake()
	_sound("door_close", door)
	n.story = false
	n.keep = true
	n.safe = false
	if game.sys("brain"):
		game.sys("brain").release(id)
	# та же запись, что у задетой машины потока: пришёл в себя, выезжает на полосу и снова едет
	traffic._shaken[car] = {id = car.get_instance_id(), calm = 0.0, stuck = 0.0, back = 0.0, since = 0.0, around = 0.0, side = 0.0, flee = false, mood = null}
	traffic._promoted[car] = 0.0
	run.release(name_)
	run.release(driver)
	return "ok"


# ===== свадьба =====

func _start_convoy() -> String:
	convoy = Convoy.new()
	convoy.setup(run)
	if convoy.begin(_step):
		return "ok"
	convoy.stop()
	convoy = null
	return "fail"


func _follow() -> String:
	if convoy == null or convoy.broken or convoy.lost():
		return "fail"
	if convoy.arrived:
		return "ok"
	if _step.get("quiet", false): # игрок не с ними: колонна просто едет дальше
		return ""
	_show_way(convoy.goal)
	if convoy.joined:
		_info("Гуди вместе со всеми!", "Hamma bilan birga signal chaling!")
		if InputMap.has_action("horn") and Input.is_action_just_pressed("horn"):
			convoy.honk_all()
			if _step.has("cheer") and not _kicked:
				_kicked = true
				run.say("convoy_%d_driver" % (convoy.cars.size() - 1), _step.cheer)
	else:
		_info("Держись за колонной", "Karvon ortidan yuring")
	if convoy.overtaken and not _was_near and _step.has("overtake"):
		_was_near = true
		run.say("convoy_0_driver", _step.overtake)
	return ""


func _feast(dt: float) -> String:
	if convoy == null or not convoy.alive():
		return "ok"
	if not _party:
		_party = true
		convoy.party_start()
	return "ok" if convoy.party(dt) else ""


# ===== баран =====

func _herd(dt: float) -> String:
	var people := game.sys("people")
	var id: int = run.person(_step.get("who", "owner"))
	var n: Variant = people.get_npc(id) if people else null
	if n == null or _time > SHEEP_TIME:
		return "fail"
	if not is_instance_valid(_sheep):
		_sheep = run.prop("sheep") # put_prop {who sheep}: уберёт двигатель, после случая баран ещё стоит у хозяина
		if _sheep == null:
			return "fail"
		_way = Vector3(-sin(run.yaw), 0, -cos(run.yaw))
	var at := _sheep.global_position
	_info("Гони барана к хозяину или поймай его пешком", "Qo'yni egasiga haydang yoki piyoda tuting")
	_show_way(at)
	if _flat(at, n.pos) < SHEEP_HOME or _on_foot() and _flat(at, _me()) < SHEEP_CATCH:
		people.stop(id)
		people.face(id, at)
		return "ok"
	var mine := _mine()
	var scare := _me()
	var far := _flat(at, scare)
	var speed := SHEEP_WALK
	if far < SHEEP_SCARED[0 if mine else 1]:
		_way = flee(at, scare, run.spot, SHEEP_REACH)
		speed = SHEEP_RUN
		_turn = 0.6
	else:
		_turn -= dt
		if _turn <= 0.0:
			_turn = randf_range(1.5, 3.5)
			_way = _way.rotated(Vector3.UP, randf_range(-0.9, 0.9))
			if _flat(at, run.spot) > SHEEP_REACH * 0.7:
				_way = (run.spot - at).normalized()
	_way.y = 0.0
	_way = _way.normalized()
	for turn: float in [0.0, 0.7, -0.7, 1.4, -1.4, 2.4]: # стена впереди: в сторону
		var dir := _way.rotated(Vector3.UP, turn)
		if _free(at, dir):
			_way = dir
			_step_sheep(dir, speed, dt)
			break
	_call -= dt
	if _call <= 0.0: # хозяин бежит следом, но медленнее
		_call = 1.2
		people.move_to(id, [_sheep.global_position], 2.6)
	return ""


## от кого бежит: прочь, а у края своего места обратно к середине
static func flee(at: Vector3, from: Vector3, home: Vector3, reach: float) -> Vector3:
	var away := Vector3(at.x - from.x, 0, at.z - from.z)
	away = away.normalized() if away.length() > 0.05 else Vector3.FORWARD
	var back := Vector3(home.x - at.x, 0, home.z - at.z)
	if back.length() > reach:
		away = (away * 0.4 + back.normalized()).normalized()
	return away


func _free(at: Vector3, dir: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.5, at + Vector3.UP * 0.5 + dir * 1.3, Layers.SOLID_MASK)
	return _sheep.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _step_sheep(dir: Vector3, speed: float, dt: float) -> void:
	var at := _sheep.global_position + dir * speed * dt
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.5, at + Vector3.DOWN * 3.0, Layers.CITY)
	var hit := _sheep.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		at.y = hit.position.y
	var bob := absf(sin(_time * speed * 3.0)) * 0.05 * speed / SHEEP_WALK
	_sheep.global_transform = Transform3D(Basis(Vector3.UP, lerp_angle(_sheep.global_rotation.y, atan2(-dir.x, -dir.z), minf(1.0, dt * 10.0))), at)
	(_sheep.get_child(0) as Node3D).position.y = bob


## блочный баран с курдюком, начало у ног, перёд -Z
static func make_sheep() -> Node3D:
	var root := Node3D.new()
	var body := Node3D.new()
	root.add_child(body)
	var wool := Color(0.93, 0.9, 0.82)
	var dark := Color(0.25, 0.2, 0.18)
	for part: Array in [[Vector3(0.5, 0.48, 0.85), Vector3(0, 0.62, 0), wool], [Vector3(0.42, 0.32, 0.2), Vector3(0, 0.6, 0.5), wool],
			[Vector3(0.24, 0.28, 0.34), Vector3(0, 0.95, -0.52), dark], [Vector3(0.3, 0.12, 0.2), Vector3(0, 1.12, -0.44), wool],
			[Vector3(0.12, 0.1, 0.16), Vector3(-0.2, 1.05, -0.45), Color(0.7, 0.6, 0.45)], [Vector3(0.12, 0.1, 0.16), Vector3(0.2, 1.05, -0.45), Color(0.7, 0.6, 0.45)],
			[Vector3(0.1, 0.4, 0.1), Vector3(-0.16, 0.2, -0.28), dark], [Vector3(0.1, 0.4, 0.1), Vector3(0.16, 0.2, -0.28), dark],
			[Vector3(0.1, 0.4, 0.1), Vector3(-0.16, 0.2, 0.28), dark], [Vector3(0.1, 0.4, 0.1), Vector3(0.16, 0.2, 0.28), dark]]:
		var box := BoxMesh.new()
		box.size = part[0]
		Convoy._add(body, box, part[2], part[1])
	return root


# ===== остановиться =====

func _stop_here(dt: float) -> String:
	var people := game.sys("people")
	var id: int = run.person(_step.get("who", "cop"))
	var n: Variant = people.get_npc(id) if people else null
	if n == null:
		return "fail"
	var mine := _mine()
	var far := _flat(_me(), n.pos)
	people.face(id, _me())
	# та же улица и то же направление: сзади от поста, едет к нему или уже проехал. Соседняя и встречная не считаются
	var at: Vector3 = Basis(Vector3.UP, -run.yaw) * (_me() - run.spot) if mine else Vector3.ZERO
	var same: bool = mine != null and absf(at.x) < COP_ROAD and (-mine.global_basis.z).dot(Vector3(-sin(run.yaw), 0, -cos(run.yaw))) > 0.6
	if mine == null or far > COP_SEES: # пешего не останавливает
		_was_near = false
		_ahead = 0.0
		_info("", "")
		return ""
	if same and at.z > 0.0:
		_ahead += dt
		_call -= dt
		if _call <= 0.0:
			_call = 2.5
			people.play(id, "wave")
		_info("Остановись рядом с инспектором", "Inspektor yonida to'xtang")
		if far < COP_NEAR and not _was_near:
			_sound("block", n.pos)
			_was_near = true
	_stood = _stood + dt if far < 16.0 and mine.linear_velocity.length() < 0.8 else 0.0
	if _stood > 0.8:
		return "ok"
	if at.z < 0.0 and far > float(_step.get("passed", 45)):
		var seen := _was_near and _ahead >= COP_AHEAD
		_was_near = false
		_ahead = 0.0
		_info("", "")
		return "fail" if seen else "" # не успел увидеть: это не побег
	return ""


# ===== вода и блеск =====

func _wet() -> String:
	if _time < 0.05:
		var who: String = _step.get("who", "mine")
		var car: Car = _own_car() if who == "mine" else run.car(who)
		if who == "mine" and car == null:
			return "fail"
		var at := car.global_position if car else run.point(who, [0, 0]) as Vector3
		var drops := CPUParticles3D.new()
		drops.amount = 60
		drops.lifetime = 0.7
		drops.one_shot = false
		drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		drops.emission_box_extents = Vector3(car.half.x, 0.1, car.half.z) if car else Vector3(0.4, 0.1, 0.4)
		drops.direction = Vector3.UP
		drops.spread = 60.0
		drops.initial_velocity_min = 1.0
		drops.initial_velocity_max = 2.6
		var bit := BoxMesh.new()
		bit.size = Vector3(0.04, 0.04, 0.04)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.75, 0.9, 1.0)
		bit.material = m
		drops.mesh = bit
		run.life.add_child(drops)
		drops.global_position = at + Vector3.UP * 0.8
		drops.set_meta("wet", true)
		_own.append(drops)
		_puddle(Vector3(at.x, run.spot.y if is_nan(run.ground(at)) else run.ground(at), at.z))
		_sound("land", at, 0.7)
		if _step.get("wait") == false:
			return "ok"
	if _time < float(_step.get("sec", 4)):
		return ""
	for n: Variant in _own:
		if is_instance_valid(n) and n is CPUParticles3D and n.has_meta("wet"):
			n.emitting = false
	return "ok"


func _puddle(at: Vector3) -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = 1.3
	disc.bottom_radius = 1.3
	disc.height = 0.012
	disc.radial_segments = 9
	var out := Convoy._add(run.life, disc, Color(0.22, 0.3, 0.38, 0.45), at + Vector3.UP * 0.02)
	var m := disc.material as StandardMaterial3D
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.1
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_own.append(out)


## чистая краска: зеркальнее на min минут, даже когда случай кончился
func _shine() -> String:
	var who: String = _step.get("who", "mine")
	var car: Car = _own_car() if who == "mine" else run.car(who)
	if car == null:
		return "ok"
	for mi: MeshInstance3D in car.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.get_active_material(i) as BaseMaterial3D
			if m and m.resource_name == "Paint":
				m = m.duplicate()
				m.roughness = 0.08
				m.metallic = 0.35
				mi.set_surface_override_material(i, m)
	var id := car.get_instance_id()
	game.get_tree().create_timer(float(_step.get("min", 10)) * 60.0, false).timeout.connect(func() -> void:
		var same := instance_from_id(id) as Car
		if same:
			same.paint(same.tint))
	return "ok"


## дыня едет на заднем сиденье
func _gift() -> String:
	var car := _own_car()
	if car == null: # машины рядом нет: съел на месте
		_toast("Вы съели сладкую дыню", "Shirin qovunni yedingiz")
		return "ok"
	_toast("Дыня едет с вами", "Qovun siz bilan ketyapti")
	var seat := car.driver_seat()
	for i in car.seats.size():
		if not car.seats[i].driver and car.seats[i].pos.z >= car.seats[seat].pos.z:
			seat = i
	var old := car.model.get_node_or_null("Gift")
	if old:
		old.free()
	var melon := _melon(car.model, car.seats[seat].pos + Vector3(0, 0.3, 0))
	melon.name = "Gift"
	game.get_tree().create_timer(float(_step.get("min", 10)) * 60.0, false).timeout.connect(melon.queue_free)
	return "ok"


# ===== мяч =====

## игрок бежит на мяч и бьёт. gate: середина ворот [вправо, вперёд] от места
func _kick(dt: float) -> String:
	var ball: Node3D = run.prop(_step.get("who", "ball"))
	var people := game.sys("people")
	var kid: Variant = people.get_npc(run.person(_step.get("kid", "kid"))) if people else null
	if ball == null or kid == null or _time > 90.0:
		return "fail"
	var at := ball.global_position
	var gate: Vector3 = run.point("spot", _step.get("gate", [0, 9]))
	if _mine():
		_info("Выйди из машины и беги к мячу", "Mashinadan tushib, to'pga yuguring")
	else:
		_info("Разбегись и ударь по мячу: в ворота или детям", "Yugurib to'pni teping: darvozaga yoki bolalarga")
	_show_way(at)
	if _on_foot() and not _back and _vel.length() < 2.0 and _flat(at, _me()) < 0.9:
		var player := game.sys("player") as CharacterBody3D
		var dir := Vector3(player.velocity.x, 0, player.velocity.z)
		if dir.length() > 0.8:
			_vel = dir.normalized() * BALL * clampf(dir.length() / 4.0, 0.7, 1.5)
			_kicked = true
			_sound("hit", at, 0.5)
	if _vel.length() > 0.1:
		var next := at + _vel * dt
		var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.15, next + Vector3.UP * 0.15 + _vel.normalized() * 0.15, Layers.CITY)
		var hit := ball.get_world_3d().direct_space_state.intersect_ray(q)
		if not _back and not hit.is_empty() and absf(hit.normal.y) < 0.6:
			_vel = _vel.bounce(hit.normal) * 0.5
			_vel.y = 0.0
			next = at
		ball.global_position = next
		ball.rotate_y(_vel.length() * dt * 2.0) # начало мяча внизу: катить вокруг него нельзя
		if _kicked and crossed(at, next, gate, run.yaw):
			return "goal"
		_vel = _vel.move_toward(Vector3.ZERO, 3.0 * dt)
	if _kicked and _flat(ball.global_position, kid.pos) < 2.0:
		return "pass"
	if _vel.length() > 0.1:
		var y: float = run.ground(ball.global_position)
		if not is_nan(y):
			ball.global_position.y = y
	var home: Vector3 = run.point("spot", [0, 0])
	if _kicked and _vel.length() < 0.3 or _flat(ball.global_position, run.spot) > 30.0: # мимо: мяч катят обратно, бей снова
		_kicked = false
		_back = _flat(ball.global_position, home) > 1.5
		_toast("Мимо! Ещё раз!", "O'tib ketdi! Yana bir marta!")
	if _back:
		_vel = (home - ball.global_position) * Vector3(1, 0, 1)
		_vel = _vel.normalized() * minf(7.0, 1.0 + _vel.length() * 1.5)
		if _flat(ball.global_position, home) < 0.7:
			_back = false
			_vel = Vector3.ZERO
	return _left(run.spot, dt)


## мяч пересёк линию ворот (они поперёк дороги) между сумками
static func crossed(a: Vector3, b: Vector3, gate: Vector3, yaw: float) -> bool:
	var turn := Basis(Vector3.UP, -yaw)
	var p := turn * (a - gate)
	var q := turn * (b - gate)
	return p.z > 0.0 and q.z <= 0.0 and absf(q.x) < GATE


# ===== остальное =====

## машина стоит или едет над местом; r: радиус места
static func under(car: Car, at: Vector3, r: float) -> bool:
	var p := car.to_local(at)
	return absf(p.x) < car.half.x + r * 0.5 and absf(p.z) < car.half.z + r * 0.5


func _tip() -> String:
	var node: Node3D = run.prop(_step.get("who", ""))
	if node:
		node.rotate_object_local(Vector3.BACK, deg_to_rad(float(_step.get("deg", 80))))
	return "ok"


## вещь для put_prop, carry и collect; не наша: null
static func make_prop(model: String) -> Node3D:
	match model:
		"sheep": return make_sheep()
		"melon":
			var root := Node3D.new()
			_melon(root, Vector3(0, 0.14, 0))
			return root
	return null


static func _melon(on: Node3D, at: Vector3) -> MeshInstance3D:
	var ball := SphereMesh.new()
	ball.radius = 0.14
	ball.height = 0.4
	ball.radial_segments = 10
	ball.rings = 5
	var out := Convoy._add(on, ball, Color(0.93, 0.75, 0.2), at)
	out.rotation.z = PI / 2.0
	return out


## ровно одна звезда: 20 очков, сколько стоит первая
func _star() -> String:
	var wanted := game.sys("wanted")
	if wanted and wanted.stars == 0:
		wanted.report("carjack", _me(), "life_%s_%d" % [run.id, Time.get_ticks_msec()])
	return "ok"

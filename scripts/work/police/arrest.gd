class_name PoliceArrest
extends Node
## Задержание, общее для всех задач: наручники, вести, посадить в служебную, вывести, сдать дежурному, фургон подмоги.
## Задержанных ставит шаг за шагом сам (people.place): мозг и светофоры в этом не участвуют, значит застрять негде.
## Задача: watch(житель), yields(житель) когда сдался, каждый шаг step(dt), подсказка ask(pos).

signal cuffed(npc: int)
signal seated(npc: int)
signal delivered(npc: int)
signal all_taken ## фургон забрал всех

const Enter := preload("res://scripts/cars/enter.gd")
const Convoy := preload("res://scripts/life/convoy.gd")
const S := U.STUD
# ===== что можно крутить =====
const REACH := 2.0 ## м: наручники, взять под руку
const CUFF_TIME := 1.2 ## с
const LEFT := 0.62 ## м: идёт слева от героя
const AHEAD := 0.12
const LAG := 3.0 ## м: отстал, подтянуть
const PULL_UP := 7.5 ## м/с
const LOSE := 14.0 ## м: герой уехал один, задержанный ждёт на месте
const DOOR_REACH := 5.2 ## м от кузова: дальше, чем «сесть за руль» (enter.gd FIND), значит с задержанным E всегда сажает его
const PACE := 2.4 ## м/с: сам идёт к двери и к стойке
const BOARD_MOST := 5.0 ## с: не дошёл, садится сразу
const STILL := 1.2 ## м/с: медленнее машина стоит
const STATION := 32.0 ## м от крыльца: тут выводим из машины
const DESK := 4.0 ## м до стойки: весь жёлтый круг перед ней
const VAN := "van"
const VAN_FAR := [70.0, 120.0] ## м: откуда едет фургон
const VAN_SPEED := 13.0 ## м/с
const VAN_MOST := 22.0 ## с в пути, потом ставим рядом
const VAN_STOP := 9.0 ## м до задержанных: встал
const LOAD_TIME := 10.0 ## с: столько грузят всех
const HANDS_BACK := {LeftShoulder = Vector3(-34, 0, 15), RightShoulder = Vector3(-34, 0, -15), LeftElbow = Vector3(30, 0, 12), RightElbow = Vector3(30, 0, -12)}
const HANDS_UP := {LeftShoulder = Vector3(160, 0, -8), RightShoulder = Vector3(160, 0, 8), LeftElbow = Vector3(18, 0, 0), RightElbow = Vector3(18, 0, 0)}
const KID_HAND := {RightShoulder = Vector3(70, 0, 22), RightElbow = Vector3(20, 0, 0)}
const HERO_LEADS := {LeftShoulder = Vector3(26, 0, -20), LeftElbow = Vector3(46, 0, 0)}
const HERO_CUFFS := {LeftShoulder = Vector3(48, 0, 8), RightShoulder = Vector3(48, 0, -8), LeftElbow = Vector3(34, 0, 0), RightElbow = Vector3(34, 0, 0)}
# ==============================

var task: WorkTask
var work: Work
var game: Game
var held := {} ## житель -> {state, time, car, seat, side, way}
var hurt := {} ## кого герой уложил ударом
var home := false ## у участка: обратно в машину не сажаем
var led := 0 ## кого ведёт герой
var van := {} ## {car, rail, state, time, cops, spot}
var _cuffs := {} ## житель -> BoneAttachment3D


func _init() -> void:
	process_priority = 100 # руки за спиной кладём после показа людей


func setup(t: WorkTask) -> void:
	task = t
	work = t.work
	game = t.game


# ---------- что зовёт задача ----------

func watch(npc: int, gives_up := false) -> void:
	if npc != 0:
		held[npc] = {state = "free", yields = gives_up, time = 0.0}


## поднял руки: можно подходить. quiet: согласился сам, руки не поднимает
func yields(npc: int, on := true, quiet := false) -> void:
	if held.has(npc):
		held[npc].yields = on
		held[npc].quiet = quiet


## ведём за руку без наручников: ребёнок
func take_hand(npc: int) -> void:
	held[npc] = {state = "stand", yields = false, time = 0.0, soft = true}
	lead(npc)


func state(npc: int) -> String:
	return held.get(npc, {}).get("state", "")


func in_hand(npc: int) -> bool:
	return state(npc) not in ["", "free", "cuffing"]


func can_cuff(npc: int) -> bool:
	var n: Variant = _npc(npc)
	return n != null and state(npc) == "free" and (held[npc].yields or n.state == "Down" or n.hp <= 0)


func all_cuffed() -> bool:
	return not held.is_empty() and held.keys().all(in_hand)


func ask(pos: Vector3) -> Dictionary:
	var best := {}
	if held.values().any(func(h: Dictionary) -> bool: return h.state == "cuffing"):
		return best
	if led != 0:
		if _at_desk(pos) and not held[led].has("soft"):
			return _row(pos, _npc(led).pos, "e_give", _give.bind(led))
		var door: Variant = null if home else _door(pos)
		return {} if door == null else _row(pos, door.at, "e_seat", _seat.bind(led, door))
	for npc: int in held:
		var n: Variant = _npc(npc)
		if n == null:
			continue
		var a := {}
		var far := _flat(n.pos, pos)
		if can_cuff(npc) and far < REACH:
			a = _row(pos, n.pos, "e_cuff", _cuff.bind(npc))
		elif state(npc) == "stand" and far < REACH and van.is_empty():
			a = _row(pos, n.pos, "e_hand" if held[npc].has("soft") else "e_lead", lead.bind(npc))
		elif state(npc) == "seated" and _can_unload(npc, pos):
			a = _row(pos, n.pos, "e_out", _unload.bind(npc))
			a.dist = minf(a.dist, 1.5)
		if not a.is_empty() and (best.is_empty() or a.dist < best.dist):
			best = a
	return best


func _row(pos: Vector3, at: Vector3, line: String, call: Callable) -> Dictionary:
	return {dist = _flat(pos, at), at = at, text = work.text_of(line, "police"), call = call}


func lead(npc: int) -> void:
	if state(npc) != "stand" or led != 0:
		return
	led = npc
	held[npc].state = "led"
	_hero_arms(HERO_LEADS)


## отпустить на месте: стоит в наручниках и ждёт
func let_stand() -> void:
	if led != 0 and held.has(led):
		held[led].state = "stand"
	led = 0
	_hero_arms({})


func step(dt: float) -> void:
	for npc: int in held.keys():
		var n: Variant = _npc(npc)
		if n == null:
			continue
		var h: Dictionary = held[npc]
		h.time += dt
		match h.state:
			"cuffing": _cuffing(npc, n, h)
			"led": _leading(n, dt)
			"boarding": _boarding(npc, n, h, dt)
			"seated":
				if not is_instance_valid(n.ride): # машину разбили: стоит рядом
					_stand(npc, n.pos)
			"desk": _to_inner(npc, n, h, dt)
			"van": _to_van(npc, n, h, dt)
	if not van.is_empty():
		_step_van(dt)


## убрать всё своё. Зовёт задача в end()
func close() -> void:
	_hero_arms({})
	for npc: int in _cuffs.keys():
		_uncuff(npc)
	led = 0
	if not van.is_empty():
		_send_van()
	held.clear()


# ---------- наручники ----------

func _cuff(npc: int) -> void:
	if not can_cuff(npc):
		return
	var n: Variant = _npc(npc)
	hurt[npc] = n.state == "Down" or n.hp <= 0
	held[npc].state = "cuffing"
	held[npc].time = 0.0
	_calm(npc)
	_face_hero(n.pos)
	_hero_arms(HERO_CUFFS)
	var player := game.sys("player")
	if player and not hurt[npc]: # поворачивается спиной
		n.yaw = _yaw(n.pos - player.global_position)


func _cuffing(npc: int, n: Variant, h: Dictionary) -> void:
	var player := game.sys("player")
	if player and _flat(player.global_position, n.pos) > REACH + 1.5: # отошёл
		h.state = "free"
		h.yields = true
		_hero_arms({})
		return
	if h.time < CUFF_TIME:
		return
	_hero_arms({})
	h.state = "stand"
	cuffed.emit(npc)
	if led == 0 and van.is_empty() and state(npc) == "stand" and held.size() == 1:
		lead(npc)


## поднять, забрать у мозга, дальше ходит только за нами
func _calm(npc: int) -> void:
	var people := game.sys("people")
	var brain := game.sys("brain")
	var n: Variant = _npc(npc)
	if n == null:
		return
	if n.hp <= 0 or n.state == "Down":
		n.hp = 50.0
	n.story = true
	n.safe = true
	if brain:
		brain.hold(npc)
		brain.force(npc, "Walk")
	else:
		people.set_state(npc, "Walk")
	people.stop(npc)
	n.anim = ""
	n.look = null


# ---------- вести ----------

func _leading(n: Variant, dt: float) -> void:
	var player := game.sys("player") as Node3D
	if player == null:
		return
	if player.seated() or _flat(player.global_position, n.pos) > LOSE:
		let_stand()
		return
	var yaw: float = player.yaw
	var turn := Basis(Vector3.UP, yaw)
	var to: Vector3 = player.global_position - turn.x * LEFT - turn.z * AHEAD
	var far := _flat(to, n.pos)
	var pace := PULL_UP if far > LAG else maxf(1.0, far * 6.0)
	_go(n, to, pace, dt)
	n.yaw = lerp_angle(n.yaw, yaw, 1.0 - exp(-8.0 * dt))


## шаг к точке без тротуаров и светофоров. true: дошёл
func _go(n: Variant, to: Vector3, pace: float, dt: float) -> bool:
	var way := Vector3(to.x - n.base.x, 0, to.z - n.base.z)
	var far := way.length()
	var step_ := minf(far, pace * dt)
	if far > 0.01:
		n.base += way / far * step_
		n.yaw = _yaw(way) if far > 0.3 else n.yaw
	n.base.y = move_toward(n.base.y, to.y, 3.0 * dt)
	n.side = 0.0
	n.pos = n.base
	return far <= maxf(0.12, step_)


# ---------- служебная машина ----------

## задняя дверь служебной рядом с героем: {car, seat, side, at} или null
func _door(pos: Vector3) -> Variant:
	var car := work.car()
	if car == null or not car.is_inside_tree() or car.linear_velocity.length() > STILL or Enter.hull_distance(car.global_transform, car.half, pos) > DOOR_REACH:
		return null
	var people := game.sys("people")
	var side := -1.0 if car.to_local(pos).x < 0.0 else 1.0
	var best: Variant = null
	for i in car.seats.size():
		if car.seats[i].driver or people.seat_taken(car, i) or car.seats[i].pos.z < 0.0:
			continue
		var at := car.to_global(Vector3(side * (car.half.x + 0.45), -car.height, car.seats[i].pos.z))
		var better: bool = best == null or car.seats[i].pos.x * side > car.seats[best.seat].pos.x * side
		if better:
			best = {car = car, seat = i, side = side, at = at}
	return best


func _seat(npc: int, door: Dictionary) -> void:
	if state(npc) != "led" or not is_instance_valid(door.car):
		return
	led = 0
	_hero_arms({})
	held[npc].merge({state = "boarding", time = 0.0, car = door.car, seat = door.seat, side = door.side}, true)
	_swing_door(door.car, door.seat, door.side)


func _boarding(npc: int, n: Variant, h: Dictionary, dt: float) -> void:
	if not is_instance_valid(h.car) or h.car.linear_velocity.length() > STILL * 2.0:
		_stand(npc, n.pos)
		return
	var car: Car = h.car
	var at := car.to_global(Vector3(h.side * (car.half.x + 0.4), -car.height, car.seats[h.seat].pos.z))
	if not _go(n, at, PACE, dt) and h.time < BOARD_MOST:
		return
	game.sys("people").ride(npc, car, h.seat)
	h.state = "seated"
	_uncuff(npc)
	seated.emit(npc)


func _can_unload(npc: int, pos: Vector3) -> bool:
	var car: Variant = _npc(npc).ride
	if not is_instance_valid(car) or car.linear_velocity.length() > STILL:
		return false
	var home: Vector3 = task.station("steps")
	return _flat(car.global_position, home) < STATION and _flat(car.global_position, pos) < car.half.z + 2.0


func _unload(npc: int) -> void:
	var n: Variant = _npc(npc)
	if n == null or not is_instance_valid(n.ride):
		return
	var car: Car = n.ride
	var player := game.sys("player") as Node3D
	var side := -1.0 if car.to_local(player.global_position).x < 0.0 else 1.0
	_swing_door(car, n.seat, side)
	_stand(npc, car.to_global(Vector3(side * (car.half.x + 0.7), -car.height, car.seats[n.seat].pos.z)))
	lead(npc)


func _stand(npc: int, at: Vector3) -> void:
	var people := game.sys("people")
	var n: Variant = _npc(npc)
	if n.seat >= 0:
		people.unseat(npc, work.ground(at))
	n.keep = true
	held[npc].state = "stand"
	held[npc].time = 0.0
	if led == npc:
		led = 0


func _swing_door(car: Car, seat: int, side: float) -> void:
	var front: bool = car.seats[seat].pos.z < car.seats[car.driver_seat()].pos.z + 0.4
	var tag := ("" if front else "2") + ("L" if side < 0.0 else "R")
	if not car.doors.has(tag) or not is_inside_tree():
		return
	car.door(tag, true)
	var id := car.get_instance_id()
	get_tree().create_timer(1.4, false).timeout.connect(func() -> void:
		var same := instance_from_id(id) as Car
		if same:
			same.door(tag, false))


# ---------- сдать дежурному ----------

func _at_desk(pos: Vector3) -> bool:
	return _flat(pos, task.station("desk")) < DESK


func _give(npc: int) -> void:
	if state(npc) != "led":
		return
	led = 0
	_hero_arms({})
	held[npc].merge({state = "desk", time = 0.0}, true)
	if game.testing: # проверки не ждут, пока дежурный уведёт
		delivered.emit(npc)


## дежурный уводит за внутреннюю дверь в наручниках; задача кончается, когда увели
func _to_inner(npc: int, n: Variant, h: Dictionary, dt: float) -> void:
	if _go(n, task.station("inner"), PACE, dt) or h.time > 8.0:
		_gone(npc)
		if not game.testing:
			delivered.emit(npc)


func _gone(npc: int) -> void:
	held[npc].state = "gone"
	_uncuff(npc)
	task.free_npc(npc)
	game.sys("people").despawn(npc)


# ---------- фургон подмоги ----------

## забрать всех, кто в наручниках. Второй вызов не страшен
func call_van() -> void:
	if not van.is_empty():
		return
	let_stand()
	var at := _middle()
	van = {car = null, state = "wait", time = 0.0, cops = [], spot = at, rail = null}
	var cars := game.sys("cars")
	if cars == null:
		return
	var way := _van_way(at)
	var car: Car = null
	if way.is_empty():
		var road: Dictionary = cars.road_under(at)
		if road.is_empty():
			return
		car = cars.spawn(VAN, road.pos, road.yaw, {color = Color.WHITE})
	else:
		var p: Vector3 = way.path[0]
		var u: Vector3 = way.path[1] - p
		car = cars.spawn(VAN, p, _yaw(u), {color = Color.WHITE})
		van.rail = PoliceRail.new()
		van.rail.setup(game, car, way.path, VAN_SPEED)
	car.set_meta("story_locked", true)
	PoliceSite.stripe(car)
	if car.extras and car.extras.has_siren(VAN):
		car.extras.set_siren(true)
	van.car = car
	van.state = "drive"
	var people := game.sys("people")
	var models: Array = people.service_models("police")
	for i in 2:
		var id: int = people.seat(models[i % models.size()] if not models.is_empty() else 42, car, i)
		if id:
			van.cops.append(id)


## дорога фургона к точке: {path, sums}; {} не нашлась
func _van_way(at: Vector3) -> Dictionary:
	var player := game.sys("player") as Node3D
	var ahead := Vector3(-sin(player.yaw), 0, -cos(player.yaw)) if player else Vector3.FORWARD
	var best := {}
	var best_score := INF
	for i in 12:
		var out := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 12.0)
		for r: float in VAN_FAR:
			var from := at + out * r
			var links: Array = Convoy.plan(from / S, -out, at / S)
			if links.is_empty() or links.size() > 40:
				continue
			var path := Convoy.line(links, from / S, at / S)
			if path.size() < 4:
				continue
			var sums := Convoy.lengths(path)
			var score: float = sums[-1] + (120.0 if (path[0] - at).normalized().dot(ahead) > 0.3 else 0.0) # лучше из-за спины
			if sums[-1] > 25.0 and sums[-1] < 320.0 and score < best_score and _free(path[0]):
				best = {path = path, sums = sums}
				best_score = score
	return best


func _free(at: Vector3) -> bool:
	var registry := game.sys("registry")
	return registry == null or registry.near(at, 7.0).is_empty()


func _step_van(dt: float) -> void:
	van.time += dt
	var car: Variant = van.car
	if car != null and not is_instance_valid(car):
		car = null
		van.car = null
	match van.state:
		"wait": # машине негде встать: люди приходят пешком, забирают так же
			if van.time > 3.0:
				_load()
		"drive":
			if car == null:
				_load()
				return
			_drive_van(car, dt)
		"load":
			_cops_walk(dt)
			if van.time >= LOAD_TIME:
				for npc: int in held.keys():
					if state(npc) == "van":
						_into_van(npc)
			if held.values().all(func(h: Dictionary) -> bool: return h.state == "gone"):
				van.state = "done"
				_seat_cops()
				all_taken.emit()


func _drive_van(car: Car, dt: float) -> void:
	var there := _flat(car.global_position, van.spot) < VAN_STOP
	var rail: PoliceRail = van.get("rail")
	if rail:
		rail.step(dt, minf(VAN_SPEED, sqrt(maxf(0.0, rail.left()) * 6.0)))
		there = there or rail.left() < 1.5
	else:
		there = true
	if van.time > VAN_MOST and not there:
		var road: Dictionary = game.sys("cars").road_under(van.spot)
		if not road.is_empty():
			car.place(Transform3D(Basis(Vector3.UP, road.yaw), road.pos + Vector3(0, car.height, 0)))
		there = true
	if there:
		car.halt()
		_load()


func _load() -> void:
	van.state = "load"
	van.time = 0.0
	var people := game.sys("people")
	var i := 0
	for id: int in van.cops:
		if people.get_npc(id) != null and van.car != null:
			var side := -1.0 if i == 0 else 1.0
			_swing_door(van.car, i, side)
			people.unseat(id, work.ground(van.car.to_global(Vector3(side * (van.car.half.x + 0.6), -van.car.height, -0.4))))
			people.get_npc(id).keep = true
			var brain := game.sys("brain")
			if brain:
				brain.direct(id, true)
		i += 1
	i = 0
	for npc: int in held:
		if in_hand(npc) and state(npc) != "gone":
			if state(npc) == "seated":
				_stand(npc, _npc(npc).pos)
			held[npc].merge({state = "van", time = 0.0, wait = 1.2 + i * 0.9}, true)
			i += 1


func _cops_walk(dt: float) -> void:
	var people := game.sys("people")
	for i in van.cops.size():
		var n: Variant = people.get_npc(van.cops[i])
		if n == null or n.seat >= 0:
			continue
		var side := -1.0 if i == 0 else 1.0
		var to: Vector3 = van.spot + Vector3(side * 1.3, 0, 0.6)
		if van.car != null and van.time > LOAD_TIME * 0.55: # ведут последних к машине
			to = van.car.to_global(Vector3(side * 1.4, -van.car.height, van.car.half.z + 1.0))
		_go(n, to, 3.2, dt)


func _back_door() -> Vector3:
	var car: Car = van.car
	return car.to_global(Vector3(0, -car.height, car.half.z + 0.6)) if car != null else van.spot + Vector3(12, 0, 0)


func _to_van(npc: int, n: Variant, h: Dictionary, dt: float) -> void:
	if h.time < h.wait:
		return
	if _go(n, _back_door(), 2.6, dt):
		_into_van(npc)


## сел на свободное место; мест нет или машины нет: ушёл внутрь
func _into_van(npc: int) -> void:
	var people := game.sys("people")
	var car: Car = van.car
	held[npc].state = "gone"
	_uncuff(npc)
	task.free_npc(npc)
	if car != null and not game.testing:
		for i in range(2, car.seats.size()):
			if not people.seat_taken(car, i):
				var n: Variant = _npc(npc)
				n.story = false # уедет вместе с машиной
				people.ride(npc, car, i)
				return
	people.despawn(npc)


func _seat_cops() -> void:
	var people := game.sys("people")
	var brain := game.sys("brain")
	for i in van.cops.size():
		var id: int = van.cops[i]
		if brain:
			brain.release(id)
		if people.get_npc(id) == null:
			continue
		if van.car != null and not people.seat_taken(van.car, i, id):
			people.ride(id, van.car, i)
			if van.car.seats[i].driver:
				van.car.driver = str(id)
		else:
			people.despawn(id)


## дальше фургон ведёт участок: задача может уже кончиться
func _send_van() -> void:
	_seat_cops()
	var car: Variant = van.car
	var site: Node = work.worlds.get("police")
	if car != null and is_instance_valid(car):
		if site and not game.testing:
			site.send_off(car)
		else:
			for id: int in van.cops:
				game.sys("people").despawn(id)
			work.leave_car(car)
	van = {}


func _middle() -> Vector3:
	var sum := Vector3.ZERO
	var n := 0
	for npc: int in held:
		if in_hand(npc) and _npc(npc) != null:
			sum += _npc(npc).pos
			n += 1
	return sum / n if n else (game.focus().global_position if game.focus() else Vector3.ZERO)


# ---------- вид ----------

## руки за спиной поверх обычной ходьбы и браслеты на запястье
func _process(_dt: float) -> void:
	var people := game.sys("people") if game else null
	if people == null or people.view == null:
		return
	for npc: int in held:
		var up: bool = state(npc) == "free" and held[npc].yields and not held[npc].get("quiet", false)
		if not up and state(npc) not in ["stand", "led", "boarding", "desk", "van"] or _npc(npc) == null or _npc(npc).state in ["Down", "Fall"]:
			continue
		var s: Variant = people.view.shown(npc)
		if s == null or not s.root.visible:
			continue
		if held[npc].has("soft"):
			if state(npc) == "led":
				_bones(s.skeleton, KID_HAND)
			continue
		_bones(s.skeleton, HANDS_UP if up else HANDS_BACK)
		if not up:
			_put_cuffs(npc, s.skeleton)


static func _bones(sk: Skeleton3D, pose: Dictionary) -> void:
	for joint: String in pose:
		sk.set_bone_pose_rotation(sk.find_bone(joint), Quaternion(Basis.from_euler(pose[joint] * PI / 180.0, EULER_ORDER_XYZ)))


func _put_cuffs(npc: int, sk: Skeleton3D) -> void:
	var had: Variant = _cuffs.get(npc)
	if had != null and is_instance_valid(had) and had.get_parent() == sk:
		return
	_uncuff(npc)
	var site: Node = work.worlds.get("police")
	var mesh: MeshInstance3D = site.part("cuffs") if site else null
	if mesh == null:
		return
	var hand := BoneAttachment3D.new()
	hand.bone_name = "LeftWrist"
	sk.add_child(hand)
	hand.add_child(mesh)
	mesh.scale = Vector3.ONE / sk.scale.x
	_cuffs[npc] = hand


func _uncuff(npc: int) -> void:
	var had: Variant = _cuffs.get(npc)
	if had != null and is_instance_valid(had):
		had.queue_free()
	_cuffs.erase(npc)


func _hero_arms(pose: Dictionary) -> void:
	var things := game.sys("things") if game else null
	var hands: Node = things.get("hands") if things else null
	if hands and not (pose.is_empty() and is_instance_valid(hands.held)):
		hands.arms(pose)


func _face_hero(at: Vector3) -> void:
	var player := game.sys("player")
	if player and _flat(at, player.global_position) > 0.1:
		player.yaw = _yaw(at - player.global_position)


func _npc(npc: int) -> Variant:
	var people := game.sys("people")
	return people.get_npc(npc) if people else null


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


static func _yaw(d: Vector3) -> float:
	return atan2(-d.x, -d.z)

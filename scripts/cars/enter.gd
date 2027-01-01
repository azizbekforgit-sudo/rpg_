extends Node
## Посадка, выход, прыжок на ходу, угон и одна подсказка «нажми E» на всех.
## Старое: EnterMachine (чистые шаги), EnterService, EnterClient, FleetService (hip, двери).

signal entered(car: Car, seat: int)
signal left(car: Car)
signal stolen(car: Car, victim: int) ## GameEvents CarStolen
signal mounted(bike: Bike) ## сел на велик, скутер, самокат, скейт
signal dismounted(bike: Bike) ## слез или упал

const Words := preload("res://scripts/game/words.gd")
const S := U.STUD
## сколько длится состояние, с; approach: дольше к двери не идёт, садится сразу
const TIME := {approach = 2.0, align = 0.15, reach = 0.35, jack = 0.9, climb = 0.5, half = 0.55, drive = 0.35}
## без водителя внутри садится быстрее: от двери до руля 1 с
const QUICK := {approach = 2.0, align = 0.1, reach = 0.2, climb = 0.35, half = 0.35, drive = 0.35}
const PACE := 16.0 * U.STUD * 1.4 ## м/с: идёт к двери быстрым шагом, чтобы успеть за approach
const CAN_START := 10.0 ## studs/с
const CAN_JACK := 15.0
const BAIL_HOLD := 0.3
const OUT_TIME := 0.3 ## с: с сиденья на землю
## фигура крупнее салона: сидя уменьшаем, иначе локоть торчит сквозь дверь
const SLIDE_FROM := 1.0 ## м/с: медленнее (и без газа) пробел просто тормоз. До 25 км/ч это разворот на месте, быстрее занос
const SLIDE_HOLD := 0.3 ## больше нуля: занос идёт
const SIT_SCALE := 0.85
## Gentra уже и ниже остальных: фигура меньше, ниже и ближе к середине [рост, к середине, вниз] studs
const SIT_GENTRA := [0.72, 0.5, 0.35]
const FIND := 5.0 ## м от кузова: E за руль
const HIJACK := 2.5 ## м от кузова: «Угнать»
const ITEM_NEAR := 2.0 ## м: дверь или предмет ближе важнее своей машины, дальше решает расстояние
const FREE_HOLD := 1.5 ## с: держать R, чтобы вернуться на дорогу
const JAM := 2.0 ## с: столько жмёт газ и не едет: застрял
const SEAT_DIST := 10.0 ## studs: F пассажиром
const BIKE_FIND := 2.5 ## м: E у велика
const BIKE_TIME := 0.4 ## с: садится без двери
const BIKE_STEP_OFF := 12.0 ## км/ч: медленнее сходит, быстрее падает
const HELI_FIND := 3.5 ## м от кабины: E у вертолёта
const HELI_TIME := {walk = 2.0, open = 0.35, climb = 0.5, out = 0.35} ## с
const HELI_CABIN := Vector3(0, 0, -0.9) ## середина кабины в осях вертолёта
const HELI_WRECK := 30.0 ## урон пилоту, когда разбитый вертолёт сел
const HELI_HIGH := 25.0 ## м: выше с земли пилота не видно

const Night := preload("res://scripts/world/night.gd")

var game: Game
var locked := false ## во время видео из машины не выйти. Меняет только core/state.gd
var _car: Car
var _seat := -1
var _side := "L"
var _state := {} ## шаги посадки, пока не сел
var _spot := Vector3.ZERO
var _route: Array = []
var _from := Transform3D.IDENTITY ## откуда идёт плавное движение
var _goal := Transform3D.IDENTITY
var _move_time := 0.0
var _move_left := 0.0
var _out_left := 0.0 ## >0: вылезает, от _out_from к _out_to (мир)
var _out_from := Vector3.ZERO
var _out_to := Vector3.ZERO
var _out_at := Vector3.ZERO
var _grow: Tween
var _seated := false
var _exit_left := 0.0 ## >0: дверь открывается перед выходом
var _close_left := 0.0
var _close: Array = [] ## [car, side]
var _hold := -1.0 ## держат E на ходу
var _let_go := false ## после E отпустил ход: новое нажатие отменит посадку
var _now := 0.0
var _jam := 0.0 ## с: газ нажат, а машина стоит
var _lamps_off := false ## выключил фары руками: до утра сами не включаются
var _free_left := FREE_HOLD ## с: ещё держать R
var _best := {} ## подсказка этого кадра
var _second := {} ## место пассажира рядом: F
var _board := {} ## {car, then}: сесть и сразу начать (такси главы 1)
var _fleet := {}
var _slide := 0.0 ## с: занос на пробеле
var _scale := Vector3.ZERO ## рост фигуры до посадки
var _bike: Bike
var _bike_left := 0.0 ## >0: садится на велик
var _bike_from := Vector3.ZERO
var _heli: Heli
var _heli_step := "" ## walk, open, climb, fly, out; "": не в вертолёте
var _heli_left := 0.0 ## с: до конца шага


func start() -> void:
	_fleet = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/fleet.json")).Cars


# ===== чистые функции (EnterMachine) =====

static func _go(s: Dictionary, name: String, now: float, reason := "") -> Array:
	var door: bool = s.door
	var actions: Array = []
	if name == "cleanup":
		if door:
			actions.append("close_door")
			door = false
		actions.append("cleanup")
	else:
		actions = {approach = ["lock", "walk"], align = ["align"], reach = ["open_door"], jack = ["jack"], climb = ["climb"],
			half = ["sit_in"], drive = ["seat", "close_door"], done = ["finish"]}[name].duplicate()
		if name == "reach":
			door = true
		elif name == "drive":
			door = false
	return [{name = name, since = now, jack = s.jack, climb = s.climb, door = door, reason = reason}, actions]


## [состояние, действия]
static func machine_start(now: float, jack: bool, climb: bool) -> Array:
	return _go({jack = jack, climb = climb, door = false}, "approach", now)


static func finished(s: Dictionary) -> bool:
	return s.name == "done" or s.name == "cleanup"


## времена посадки: с водителем внутри (угон) прежние
static func times(jack: bool) -> Dictionary:
	return TIME if jack else QUICK


static func _after(s: Dictionary) -> String:
	match s.name:
		"align": return "reach"
		"reach": return "jack" if s.jack else ("climb" if s.climb else "half")
		"jack": return "climb" if s.climb else "half"
		"climb": return "half"
		"half": return "drive"
	return "done"


## event: "tick", "arrived", "rush" (сесть сразу), "input" (игрок сам двинулся), "fail"
static func machine_step(s: Dictionary, event: String, now: float, reason := "") -> Array:
	if finished(s):
		return [s, []]
	if event == "fail":
		return _go(s, "cleanup", now, reason if reason else "fail")
	if event == "input":
		return _go(s, "cleanup", now, "input") if s.name in ["approach", "reach"] else [s, []]
	if s.name == "approach":
		if event == "arrived":
			return _go(s, "align", now)
		if event == "rush" or now - s.since >= TIME.approach: # не дошёл или не пройти: сразу на место
			var got := _go(s, "drive", now, "rush")
			if s.jack:
				got[1].push_front("jack")
			return got
		return [s, []]
	if event == "tick" and now - s.since >= times(s.jack)[s.name]:
		return _go(s, _after(s), now)
	return [s, []]


## путь к двери в осях машины (Vector2: x вправо, y = z, перёд = минус), в обход капота или багажника
static func path(from: Vector2, door: Vector2, hx: float, hz: float, end_z := 0) -> Array:
	var m := 1.5
	var side := -1.0 if door.x < 0 else 1.0
	var points: Array = []
	if from.x * side >= hx:
		return [door]
	if absf(from.y) <= hz and from.x * -side >= hx:
		var z := (end_z if end_z != 0 else (-1 if from.y + door.y < 0 else 1)) * (hz + m)
		points = [Vector2(-side * (hx + m), z), Vector2(side * (hx + m), z)]
	else:
		var z := (end_z if end_z != 0 else (-1 if from.y < 0 else 1)) * (hz + m)
		if end_z != 0 and end_z * from.y < 0:
			points = [Vector2(-side * (hx + m), from.y), Vector2(-side * (hx + m), z)]
		points.append(Vector2(side * (hx + m), z))
	points.append(door)
	return points


## первый свободный маршрут: короткий, вокруг переда, вокруг зада; []: двери не достать
static func route(from: Vector2, door: Vector2, hx: float, hz: float, blocked: Callable) -> Array:
	for end_z: int in [0, -1, 1]:
		var points := path(from, door, hx, hz, end_z)
		var prev := from
		var clear := true
		for p: Vector2 in points:
			if blocked.call(prev, p):
				clear = false
				break
			prev = p
		if clear:
			return points
	return []


static func can_start(speed: float, jack: bool) -> bool:
	return speed <= (CAN_JACK if jack else CAN_START)


## сколько метров от точки до кузова; другой этаж: INF
static func hull_distance(xf: Transform3D, half: Vector3, pos: Vector3) -> float:
	var p := xf.affine_inverse() * pos
	if absf(p.y) > half.y + 2.5:
		return INF
	return Vector2(maxf(absf(p.x) - half.x, 0.0), maxf(absf(p.z) - half.z, 0.0)).length()


## урон при прыжке на ходу
static func bail_damage(kmh: float) -> float:
	return maxf(0.0, (kmh - 30.0) * 0.6)


# ===== что снаружи =====

func car_of_player() -> Car:
	return _car if _seated else null


## на чём едет игрок; null: ни на чём. Во время посадки (0,4 с) ещё null
func bike_of_player() -> Bike:
	return _bike if is_instance_valid(_bike) and _bike_left <= 0.0 else null


## вертолёт, в котором игрок сидит; null: ни в каком. Во время посадки ещё null
func heli_of_player() -> Heli:
	return _heli if _heli_step in ["fly", "out"] and is_instance_valid(_heli) else null


## летит так высоко, что с земли его не видно
func high() -> bool:
	var heli := heli_of_player()
	return heli != null and heli.height_above > HELI_HIGH


## идёт посадка или выход
func busy() -> bool:
	return _car != null and (not _seated or _exit_left > 0.0) or _bike_left > 0.0 or _heli_step not in ["", "fly"]


func title(car: Car) -> String:
	return _fleet.get(car.kind, {}).get("Title", Car.INFO[car.kind].get("title", "Gentra"))


func _player() -> Node:
	return game.sys("player")


func _fighting() -> bool:
	var combat := game.sys("combat")
	return combat != null and combat.has_method("busy") and combat.busy()


## на боку или на крыше: сначала перевернуть
func _upside_down(car: Node3D) -> bool:
	return car.global_basis.y.y < 0.5


func _speed(car: Car) -> float:
	return car.linear_velocity.length() / S


func _exclude(car: Car) -> Array[RID]:
	var out: Array[RID] = [car.get_rid()]
	var p := _player() as CollisionObject3D
	if p:
		out.append(p.get_rid())
	return out


func _ray(from: Vector3, to: Vector3, car: Car) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, Layers.SOLID_MASK)
	q.exclude = _exclude(car)
	return car.get_world_3d().direct_space_state.intersect_ray(q)


## точка у двери на стороне side (-1 слева): ноги на земле; null: стена или нет земли
func door_spot(car: Car, seat: int, side: float) -> Variant:
	var at := car.to_global(Vector3(side * (car.half.x + 1.5 * S), 2.0 * S, car.seats[seat].pos.z))
	var from := car.global_position + Vector3.UP * 2.0 * S
	if _ray(from, at, car):
		return null
	var ground := _ray(at + Vector3.UP * 2.0 * S, at + Vector3.DOWN * 40.0 * S, car)
	return ground.position if ground else null


func _walk_points(car: Car, from: Vector3, spot: Vector3) -> Array:
	var a := car.to_local(from)
	var b := car.to_local(spot)
	var world := func(p: Vector2) -> Vector3:
		var w := car.to_global(Vector3(p.x * S, a.y, p.y * S))
		return Vector3(w.x, from.y, w.z)
	var points := route(Vector2(a.x, a.z) / S, Vector2(b.x, b.z) / S, car.half.x / S, car.half.z / S,
		func(p: Vector2, q: Vector2) -> bool:
			return not _ray(world.call(p) + Vector3.UP * S * 2, world.call(q) + Vector3.UP * S * 2, car).is_empty())
	return points.map(world)


## что отдать player.sit: таз должен встать на 0.35 студа выше сиденья (FleetService.hip),
## а sit ставит ступни на 1.5k ниже точки, таз же у фигуры на 2.2k выше ступней
## [рост, к середине, вниз]: салон теперь меньше, фигура сидит в той же доле
static func sit_fit(car: Car) -> Array:
	if car.kind == "gentra":
		return [SIT_GENTRA[0] / PersonMesh.SIZE, SIT_GENTRA[1], SIT_GENTRA[2]]
	return [SIT_SCALE * Car.SIZE[car.kind] / PersonMesh.SIZE, 0.35, 0.0]


func seat_top(car: Car, seat: int) -> Vector3:
	var forward: float = Car.INFO[car.kind].get("hip", 0.0) if car.seats[seat].driver else 0.0
	var k := PersonMesh.TALL / PersonMesh.BASE_HEIGHT # рост таксиста в студах на единицу фигуры
	# 1.5k: ступни ниже точки sit, 2.2k: таз над ступнями
	# 0.35 студа к середине, чтобы локоть не выходил за дверь; руки остаются на руле
	var fit: Array = sit_fit(car)
	var inward: float = -signf(car.seats[seat].pos.x) * fit[1]
	return car.seats[seat].pos + Vector3(inward * S, (0.11 * Car.SCALE * Car.SIZE[car.kind] + 0.35 + (1.5 - 2.2 * fit[0]) * k - fit[2]) * S, -forward * S)


func enter(car: Car, seat := -1) -> void:
	var p := _player()
	if _car != null or _bike != null or _heli_step != "" or p == null or car == null or p.hp <= 0 or _fighting() or car.has_meta("story_locked") or _upside_down(car):
		return
	if seat < 0:
		seat = car.driver_seat()
	var jack: bool = car.seats[seat].driver and car.driver != "" and car.driver != "player"
	if not can_start(_speed(car), jack) or hull_distance(car.global_transform, car.half, p.global_position) > FIND + 1.5:
		return
	var side := -1.0 if car.seats[seat].pos.x < 0 else 1.0
	var spot: Variant = null
	var points: Array = []
	for s: float in [side, -side]: # своя сторона, а если там стена, то другая
		var at: Variant = door_spot(car, seat, s)
		if at != null:
			points = _walk_points(car, p.global_position, at)
			if not points.is_empty():
				spot = at
				side = s
				break
	_car = car
	_seat = seat
	_seated = false
	_side = "L" if side < 0 else "R"
	if not car.seats[seat].driver and car.seats[seat].pos.z > car.seats[car.driver_seat()].pos.z + S:
		_side = "2" + _side
	_spot = spot if spot != null else p.global_position
	_route = points
	_let_go = false
	game.sys("state").hold("enter", "PLAY")
	p.add_collision_exception_with(car)
	car.ignore = [(p as CollisionObject3D).get_rid()]
	var climb: bool = car.seat_position(seat).y - _spot.y > 1.5 * S
	if jack:
		car.handbrake = true # пока идём, водитель стоит
	_apply(machine_start(_now, jack, climb))
	if spot == null: # у дверей стены, пройти негде
		_apply(machine_step(_state, "rush", _now))


## сесть обычной посадкой в машину сюжета, потом then. Передумал по дороге: машина снова заперта
func board(car: Car, then: Callable) -> void:
	if car == null or not is_instance_valid(car):
		return
	var wanted := game.sys("wanted")
	if wanted and wanted.stars > 0: # миссия не начнётся и сама скажет почему
		then.call()
		return
	if _car != null:
		return
	car.set_meta("story_locked", null) # null: меты нет
	_board = {car = car, then = then} # до enter(): у стены он сажает сразу
	enter(car)
	if _car != car:
		_board = {}
		car.set_meta("story_locked", true)


## сразу за руль, без пути к двери (глава: после видео игрок уже сидит)
func put(car: Car) -> bool:
	var p := _player()
	if p == null or car == null or p.hp <= 0:
		return false
	if _car == car and _seated and car.seats[_seat].driver:
		return true
	if _bike != null:
		_bike_end()
	if _heli_step != "":
		_heli_end()
	if _car:
		_leave()
	_car = car
	_seat = car.driver_seat()
	_side = "L"
	p.add_collision_exception_with(car)
	car.ignore = [(p as CollisionObject3D).get_rid()]
	_sit()
	p.global_position = _ride_spot() # сразу на место: без полёта через карту
	p.reset_physics_interpolation()
	return true


## куда player._ride() поставит ступни
func _ride_spot() -> Vector3:
	return _car.to_global(seat_top(_car, _seat) - Vector3.UP * 1.5 * PersonMesh.TALL / PersonMesh.BASE_HEIGHT * S)


## рост фигуры меняется плавно, а не щелчком
func _scale_to(goal: Vector3, time: float) -> void:
	var person := _player().person as Node3D
	if _grow:
		_grow.kill()
	_grow = person.create_tween()
	_grow.tween_property(person, "scale", goal, time)


## движение в осях машины: она может ещё катиться
func _move_to(goal: Vector3, look: Vector3, time: float) -> void:
	var p := _player() as Node3D
	var dir := look - goal
	var inv := _car.global_transform.affine_inverse()
	_from = inv * p.global_transform
	_goal = inv * Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.z)), goal)
	_move_time = time
	_move_left = time


func _apply(result: Array) -> void:
	_state = result[0]
	var p := _player()
	var time := times(_state.jack)
	for action: String in result[1]:
		if _car == null:
			return
		match action:
			"align":
				_move_to(_spot, _car.seat_position(_seat), time.align)
			"open_door":
				p.show_pose("car_reach")
				_car.door(_side, true)
			"close_door":
				_car.door(_side, false)
			"jack":
				p.show_pose("car_jack")
				_pull()
			"climb":
				p.show_pose("car_climb")
				var seat := _car.seat_position(_seat)
				var mid := _spot.lerp(seat, 0.45) + Vector3(0, (seat.y - _spot.y) * 0.4, 0)
				_move_to(mid, seat, time.climb)
			"sit_in":
				p.show_pose("car_half")
				var inside := _ride_spot()
				_move_to(inside, inside - _car.global_basis.z, time.half)
				if _scale == Vector3.ZERO:
					_scale = p.person.scale
				_scale_to(_scale * sit_fit(_car)[0], time.half)
			"seat":
				_sit()
			"finish":
				_state = {}
			"cleanup":
				_leave()


func _sit() -> void:
	var p := _player()
	_seated = true
	_move_left = 0.0
	game.sys("state").release("enter")
	p.sit(_car, seat_top(_car, _seat))
	_pose()
	if _scale == Vector3.ZERO:
		_scale = p.person.scale
	if _grow:
		_grow.kill()
	p.person.scale = _scale * sit_fit(_car)[0]
	p.person.visible = not _car.kind in ["supercar", "coupe"] # HidePlayers: в низкой машине тело прячем
	if _car.seats[_seat].driver:
		_car.driver = "player"
		_car.wake()
		ReturnCar.remember(_car)
	game.set_focus(_car)
	entered.emit(_car, _seat)
	if not _board.is_empty():
		var then: Callable = _board.then
		_board = {}
		then.call_deferred()


func _pose() -> void:
	var p := _player()
	var driver: bool = _car.seats[_seat].driver
	p.show_pose("car_drive" if driver else "car_passenger",
		{car = _fleet.get(Car.BASE.get(_car.kind, _car.kind), {}).get("Model", "Gentra"), steer = _car.steer_now if driver else 0.0})


## вытащить водителя-жителя: тот же человек встаёт рядом
func _pull() -> void:
	var car := _car
	var victim := 0
	var people := game.sys("people")
	var at := car.to_global(Vector3(-6.0 * S, -car.height, 0))
	if people:
		if people.has_method("unseat") and car.driver.is_valid_int(): # тот же, кто сидел
			victim = int(car.driver)
			people.unseat(victim, at)
		else:
			victim = people.spawn(int(car.get_meta("driver_model", 0)), at, {ejected = true})
		if victim > 0 and people.has_signal("stimulus"):
			people.stimulus.emit("carjack", car.global_position, {source = {kind = "player"}, victim = {kind = "npc", id = victim}})
	car.driver = ""
	stolen.emit(car, victim)


## конец поездки или обрыв посадки
func _leave(at: Variant = null) -> void:
	if _car == null:
		return
	var car := _car
	var p := _player()
	var was_seated := _seated
	if not _board.is_empty() and is_instance_valid(car):
		car.set_meta("story_locked", true)
	_board = {}
	_car = null
	_seated = false
	_state = {}
	_move_left = 0.0
	_exit_left = 0.0
	_hold = -1.0
	if p:
		p.person.visible = true
		if _grow:
			_grow.kill()
		if _scale != Vector3.ZERO:
			p.person.scale = _scale
		if was_seated:
			var spot: Variant = at
			var side := -1.0 if _side.ends_with("L") else 1.0
			if is_instance_valid(car) and spot == null:
				spot = door_spot(car, _seat, side)
				if spot == null:
					spot = door_spot(car, _seat, -side)
				if spot == null:
					spot = car.global_position + Vector3.UP * 8.0 * S
			p.stand(spot if spot != null else p.global_position)
		else:
			p.stop_pose()
		game.sys("state").release("enter")
		if is_instance_valid(car):
			# исключение снимаем не сразу: иначе кузов вытолкнет игрока
			# по номеру: машину могут удалить раньше, лямбда с ней самой сыпала бы ошибку
			var id := car.get_instance_id()
			get_tree().create_timer(0.5).timeout.connect(func() -> void:
				var other := instance_from_id(id) as Car
				if is_instance_valid(p) and other and _car != other:
					p.remove_collision_exception_with(other)
					other.ignore = [])
	if is_instance_valid(car):
		if was_seated and car.driver == "player":
			ReturnCar.remember(car)
			car.driver = ""
			car.control(0, 0, false)
		game.set_focus(p)
		left.emit(car)
	elif p:
		game.set_focus(p)


func exit() -> void:
	if _bike != null and not locked and _bike_left <= 0.0:
		_get_off()
		return
	if _heli_step == "fly" and not locked:
		_heli_out()
		return
	if not _seated or _exit_left > 0.0 or locked or _speed(_car) > CAN_START:
		return
	if _upside_down(_car): # на боку или на крыше: вылезает сразу, без двери
		_leave()
		return
	_car.door(_side, true)
	_exit_left = 0.35


## прыжок на ходу: выкатился вбок, урон по скорости, машина катится дальше
func bail() -> void:
	if not _seated or locked or _speed(_car) <= CAN_START:
		return
	var car := _car
	var velocity := car.linear_velocity
	var side := -1.0 if _side.ends_with("L") else 1.0
	var p := _player()
	car.bailed = true
	var id := car.get_instance_id()
	get_tree().create_timer(4.0).timeout.connect(func() -> void:
		var other := instance_from_id(id) as Car
		if other:
			other.bailed = false)
	_leave()
	p.velocity = velocity * 0.6 + car.global_basis.x * side * 14.0 * S
	p.hurt(bail_damage(velocity.length() / S * 1.008), car)
	p.show_pose("Down")
	game.sys("state").hold("bail", "PLAY")
	get_tree().create_timer(1.0).timeout.connect(func() -> void:
		game.sys("state").release("bail")
		if is_instance_valid(p) and _car == null:
			p.stop_pose())


## сразу высадить без двери (глава, полиция)
func eject() -> void:
	if _bike != null:
		_bike_end()
	elif _heli_step != "":
		_heli_end()
	elif _car and _seated:
		_leave()
	elif _car:
		_apply(machine_step(_state, "fail", _now, "eject"))


# ===== кадр =====

func _physics_process(dt: float) -> void:
	if _lamps_off and not _dark():
		_lamps_off = false # утро: вечером включатся снова
	_now += dt
	if game == null or not game.is_ready:
		return
	var p := _player()
	if p == null:
		return
	if _close_left > 0.0:
		_close_left -= dt
		if _close_left <= 0.0 and is_instance_valid(_close[0]):
			_close[0].door(_close[1], false)
	if _car != null and not is_instance_valid(_car):
		_car = null
		_seated = false
		p.stand(p.global_position)
		game.sys("state").release("enter")
		game.set_focus(p)
	if game.sys("state").playing(): # нажал, пока вылезал или вставал: помним 0,25 с
		Keys.note("interact")
		Keys.note("passenger")
		Keys.note("accept")
		_accept(p)
	_prompts(p)
	if _out_left > 0.0:
		_step_out(p, dt)
	if _bike != null or _bike_left > 0.0:
		_step_bike(p, dt)
		return
	if _heli_step != "":
		_step_heli(p, dt)
		return
	if _car == null:
		return
	if p.hp <= 0:
		_leave()
		return
	if not _seated:
		_step_enter(p, dt)
		return
	if _exit_left > 0.0:
		_exit_left -= dt
		if _exit_left <= 0.0:
			var car := _car
			var side := _side
			var from: Vector3 = p.global_position
			var small: Vector3 = p.person.scale
			_leave()
			_start_out(p, from, small)
			_close = [car, side]
			_close_left = 0.6
		return
	_pose()
	if _car.seats[_seat].driver:
		_drive(p, dt)
	_leave_keys(dt)


## выход: игрок уже стоит у двери, но показываем его путь с сиденья
func _start_out(p: Node, from: Vector3, small: Vector3) -> void:
	if p.global_position.distance_to(from) > 4.0: # его уже забрали в другое место
		return
	_out_from = from
	_out_to = p.global_position
	_out_at = from
	_out_left = OUT_TIME
	p.global_position = from
	p.reset_physics_interpolation()
	p.person.scale = small
	_scale_to(_scale, OUT_TIME)


func _step_out(p: Node, dt: float) -> void:
	if _car != null or p.hp <= 0 or p.global_position.distance_to(_out_at) > 1.0: # снова сел, упал или перенесли
		_out_left = 0.0
		return
	_out_left = maxf(0.0, _out_left - dt)
	var k := smoothstep(0.0, 1.0, 1.0 - _out_left / OUT_TIME)
	_out_at = _out_from.lerp(_out_to, k) + Vector3.UP * sin(k * PI) * 0.12
	p.global_position = _out_at
	p.velocity = Vector3.ZERO


func _step_enter(p: Node, dt: float) -> void:
	if Input.get_vector("move_left", "move_right", "move_forward", "move_back").length() <= 0.3:
		_let_go = true
	elif _let_go: # на бегу нажал E и ещё держит ход: это не отмена
		_apply(machine_step(_state, "input", _now))
		if _car == null:
			return
	var early: bool = _state.name in ["approach", "align", "reach"]
	if early and not can_start(_speed(_car), _state.jack):
		_apply(machine_step(_state, "fail", _now, "speed"))
		return
	if _state.name == "approach":
		var target: Variant = _route[0] if not _route.is_empty() else null
		if target != null and Vector2(p.global_position.x - target.x, p.global_position.z - target.z).length() < 1.5 * S:
			_route.pop_front()
			target = _route[0] if not _route.is_empty() else null
		if target == null:
			p.velocity = Vector3.ZERO
			_apply(machine_step(_state, "arrived", _now))
		else:
			var to: Vector3 = target - p.global_position
			to.y = 0
			to = to.normalized()
			# player гасит скорость сам (ACCEL), поэтому даём с запасом: выйдет обычный шаг
			p.velocity.x = to.x * (PACE + 2.0)
			p.velocity.z = to.z * (PACE + 2.0)
			p.yaw = atan2(-to.x, -to.z)
			_apply(machine_step(_state, "tick", _now))
		return
	if _move_time > 0.0:
		_move_left = maxf(0.0, _move_left - dt)
		var k := 1.0 - _move_left / _move_time
		var t := _car.global_transform * _from.interpolate_with(_goal, smoothstep(0.0, 1.0, k))
		p.global_position = t.origin
		p.yaw = t.basis.get_euler().y
		p.rotation = Vector3(0, p.yaw, 0)
		p.velocity = Vector3.ZERO
	_apply(machine_step(_state, "tick", _now))


func _dark() -> bool:
	var night := game.sys("night")
	return night != null and Night.dark(night.hour) > 0.5


## пробел: едешь прямо, это резкий стоп; держишь ещё и A или D, это занос.
## Занос идёт (больше нуля), пока держат пробел: руль прямо уменьшает угол, а не обрывает его стопом
static func slide_time(left: float, hand: bool, turn: float, ms: float, _dt: float) -> float:
	if not hand or ms < SLIDE_FROM:
		return 0.0
	return SLIDE_HOLD if absf(turn) > CarPhysics.DRIFT_STEER or left > 0.0 else 0.0


func _drive(p: Node, dt: float) -> void:
	if not p.active or locked:
		_jam = 0.0
		_car.control(0.0, 0.0, true)
		return
	var gas := Input.get_action_strength("move_forward") - Input.get_action_strength("move_back")
	# газ и тормоз на R2/L2 читаем осями: эти кнопки заняты attack/block
	gas += maxf(0.0, Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT)) - maxf(0.0, Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT))
	var turn := Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
	var touch := game.sys("touch")
	if touch and touch.has_method("drive"):
		var t: Vector2 = touch.drive() # x руль, y газ
		turn += t.x
		gas += t.y
	var hand := Input.is_action_pressed("handbrake")
	# задом пробел только тормозит; в развороте на месте нос чуть пятится, это не в счёт
	var fast := _car.linear_velocity.length() if _car.speed > (-SLIDE_FROM if _slide > 0.0 else 0.0) else 0.0
	if gas > 0.3 and _car.speed > -SLIDE_FROM: # с места: газ крутит машину вокруг передка
		fast = maxf(fast, SLIDE_FROM)
	_slide = slide_time(_slide, hand, turn, fast, dt) if Car.INFO[_car.kind].get("drift", false) else 0.0
	_car.control(gas, turn, hand and _slide <= 0.0)
	_car.drift = _slide > 0.0 or Input.is_action_pressed("drift") and _car.linear_velocity.length() > CarPhysics.DRIFT_FROM * S
	_car.boosting_wanted = Input.is_action_pressed("boost")
	if absf(_car.speed) > 2.0 or _slide > 0.0: # крутится на месте: не застрял
		_jam = 0.0
	elif absf(gas) > 0.3:
		_jam += dt
	if Input.is_action_just_pressed("flip"):
		_car.flip()
		_free_left = FREE_HOLD
	elif Input.is_action_pressed("flip") and _free_left > 0.0 and _car.linear_velocity.length() < 3.0:
		_free_left -= dt
		if _free_left <= 0.0:
			_to_road()
	if Input.is_action_just_pressed("lights"):
		_lamps_off = _car.extras.lights
		_car.extras.set_lights(not _car.extras.lights)
	elif not _lamps_off and _dark():
		_car.extras.set_lights(true) # уже горят ближним: внутри ничего не делает
	if InputMap.has_action("horn") and Input.is_action_just_pressed("horn"): # звук даёт car_extras
		var traffic := game.sys("traffic")
		if traffic:
			traffic.honked(_car)
	if Input.is_action_just_pressed("siren"):
		_car.extras.set_siren(not _car.extras.siren)
	if Input.is_action_just_pressed("roof"):
		_car.extras.toggle_roof()
	if Input.is_action_just_pressed("hop"):
		_car.extras.hop()


## машина упёрлась и сама не выезжает: подсказка и кнопка на телефоне
func jammed() -> bool:
	return _car != null and _jam > JAM and can_free() == ""


## почему сейчас нельзя вернуться на дорогу; "" можно. От погони так не уходят
func can_free() -> String:
	var wanted := game.sys("wanted")
	var story := game.sys("story")
	if wanted and wanted.stars > 0 or story and story.has_method("stage_type") and story.stage_type() in ["chase", "escape", "police"]:
		return "Сначала уйди от погони"
	return ""


## застрял: на ближайшую дорогу, где нет другой машины
func _to_road() -> void:
	var why := can_free()
	var hud := game.sys("hud")
	if why != "":
		if hud:
			hud.toast(Words.t(why))
		return
	var road: Dictionary = game.sys("cars").road_under(_car.global_position)
	if road.is_empty():
		return
	var turn := Basis(Vector3.UP, road.yaw)
	var registry := game.sys("registry")
	for i in 9: # занято: чуть дальше по полосе
		var at: Vector3 = road.pos + turn * Vector3(0, 0, [0, 1, -1, 2, -2, 3, -3, 4, -4][i] * 6.0)
		if registry and registry.near(at, 5.0).any(func(e: Dictionary) -> bool: return e.car != _car):
			continue
		_car.halt()
		_car.place(Transform3D(turn, at + Vector3(0, _car.height, 0)))
		_car.wake() # halt заморозил: водитель внутри, ехать надо сразу
		_jam = 0.0
		return
	if hud:
		hud.toast(Words.t("Дорога занята, попробуй ещё раз"))


## согласие на миссию: одна кнопка пешком и за рулём. На экране заказ такси: кнопка его
func _accept(p: Node) -> void:
	var story := game.sys("story")
	var taxi := game.sys("taxi")
	if story == null or not story.has_method("invite") or story.invite() == "" or taxi and not taxi.offer.is_empty():
		return
	if p.hp > 0 and not busy() and Keys.take("accept"):
		story.accept()


func _leave_keys(dt: float) -> void:
	if _car == null or locked:
		return
	if Keys.take("interact"):
		if _speed(_car) <= CAN_START:
			exit()
		else:
			_hold = 0.0
	elif _hold >= 0.0:
		if not Input.is_action_pressed("interact"):
			_hold = -1.0
			_say(Words.t("Остановись, чтобы выйти"))
		else:
			_hold += dt
			if _hold >= BAIL_HOLD:
				_hold = -1.0
				bail()


# ===== велик, скутер, самокат, скейт (bike.gd) =====

## {dist, at, text, call, row}: свободный, или чужой велосипед и скутер со взрослым. Самокат и скейт у ребёнка просят (riders.gd)
func ask_bike(pos: Vector3) -> Dictionary:
	if not is_inside_tree():
		return {}
	var best := {}
	for b: Bike in get_tree().get_nodes_in_group(Bike.GROUP):
		var d := b.global_position - pos
		var far := Vector2(d.x, d.z).length()
		if far > BIKE_FIND or absf(d.y) > 2.0 or not b.is_visible_in_tree() or (not best.is_empty() and far >= best.dist):
			continue
		var taken := b.rider != null
		if taken and (b.kind not in ["bike", "moped"] or b.has_meta("child") or absf(b.speed) > CAN_JACK * S):
			continue
		if not taken and not b.can_ride():
			continue
		var what := "Угнать" if taken else "Сесть"
		best = {dist = far, at = b.global_position, row = 5 if taken else (2 if b.has_meta("mine") else 3), call = ride.bind(b), text = "%s · %s" % [Words.t(what), Words.t(Bike.NAMES[b.kind])]}
	return best


func ride(bike: Bike) -> void:
	var p := _player()
	if _car != null or _bike != null or _heli_step != "" or p == null or bike == null or p.hp <= 0 or _fighting():
		return
	if bike.rider != null:
		_drag_off(bike)
	_bike = bike
	_bike_left = BIKE_TIME
	_bike_from = p.global_position
	bike.speed = 0.0
	bike.puppet = false
	bike.lying = false
	bike.add_collision_exception_with(p)
	p.add_collision_exception_with(bike)
	p.show_pose("car_climb")
	game.sys("state").hold("enter", "PLAY")


## чужого стаскиваем: он встаёт рядом, ругается; свидетели видят это как удар, это слабее угона машины
func _drag_off(bike: Bike) -> void:
	var at := bike.global_position - bike.global_basis.x * 1.1
	var who := bike.dismount()
	bike.set_meta("victim", 0)
	bike.pulled.emit(who, at)
	var victim: int = bike.get_meta("victim", 0)
	var people := game.sys("people")
	if victim > 0 and people:
		people.say(victim, "carjack")
		people.stimulus.emit("hit", at, {source = {kind = "player"}, victim = {kind = "npc", id = victim}})


func _step_bike(p: Node, dt: float) -> void:
	if not is_instance_valid(_bike) or p.hp <= 0:
		_bike_end()
		return
	if _bike_left > 0.0:
		_bike_left -= dt
		var k := smoothstep(0.0, 1.0, 1.0 - maxf(_bike_left, 0.0) / BIKE_TIME)
		var side := _bike.global_position - _bike.global_basis.x * 0.45
		p.global_position = _bike_from.lerp(side, k)
		p.yaw = lerp_angle(p.yaw, _bike.global_rotation.y, k)
		p.rotation = Vector3(0, p.yaw, 0)
		p.velocity = Vector3.ZERO
		if _bike_left <= 0.0:
			game.sys("state").release("enter")
			_bike.mount(p)
			p.stop_pose()
			p.sit(_bike, _bike.seat)
			_bike_pose(p)
			ReturnCar.remember(_bike)
			mounted.emit(_bike)
		return
	if _bike.rider != p: # упал: bike.throw_rider уже поставил игрока на ноги
		var lost := _bike
		_bike = null
		ReturnCar.remember(lost)
		dismounted.emit(lost)
		return
	_bike_pose(p)
	p.velocity = -_bike.global_basis.z * _bike.speed # камере и свидетелям: игрок движется
	_drive_bike(p)
	if Keys.take("interact") and not locked:
		_get_off()


## позы даёт player.ride_pose (A2); пока её нет: на сиденье как в машине, на доске стоит
func _bike_pose(p: Node) -> void:
	if p.has_method("ride_pose"):
		p.ride_pose(_bike.kind, _bike.stride)
	elif _bike.kind in ["bike", "moped"]:
		p.show_pose("car_drive")
	else:
		p.stop_pose()


func _drive_bike(p: Node) -> void:
	if not p.active or locked:
		_bike.control(0.0, 0.0, true)
		return
	var gas := Input.get_action_strength("move_forward") - Input.get_action_strength("move_back")
	gas += maxf(0.0, Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT)) - maxf(0.0, Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT))
	var turn := Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
	var touch := game.sys("touch")
	if touch and touch.has_method("drive"):
		var t: Vector2 = touch.drive()
		turn += t.x
		gas += t.y
	_bike.control(gas, turn, Input.is_action_pressed("handbrake"))
	_bike.sprint = Input.is_action_pressed("sprint")
	if Input.is_action_just_pressed("handbrake"):
		_bike.jump() # только скейт
	if Input.is_action_just_pressed("lights"):
		_bike.set_lights(not _bike.lights)
	if InputMap.has_action("horn") and Input.is_action_just_pressed("horn"):
		_bike.ring()


## E: медленно сходит, на ходу падает
func _get_off() -> void:
	var kmh := absf(_bike.speed) * 3.6
	if kmh > BIKE_STEP_OFF:
		_bike.throw_rider(kmh) # дальше увидит _step_bike
	else:
		_bike_end()


## слез, прервал посадку, умер или высадили
func _bike_end() -> void:
	var bike := _bike
	var p := _player()
	var mounting := _bike_left > 0.0
	_bike = null
	_bike_left = 0.0
	if mounting:
		game.sys("state").release("enter")
	if p == null:
		return
	var seated: bool = is_instance_valid(bike) and bike.rider == p
	if seated:
		ReturnCar.remember(bike)
		bike.speed = 0.0
		bike.dismount()
	if p.seated():
		var at: Vector3 = _bike_spot(bike, p) if is_instance_valid(bike) else p.global_position
		p.stand(at)
	else:
		p.stop_pose()
	if is_instance_valid(bike):
		var id := bike.get_instance_id()
		get_tree().create_timer(0.5).timeout.connect(func() -> void:
			var body := instance_from_id(id) as PhysicsBody3D
			if body and _bike != body and is_instance_valid(p):
				p.remove_collision_exception_with(body))
		if seated:
			dismounted.emit(bike)


## где встать: слева, там стена: справа
func _bike_spot(bike: Bike, p: Node) -> Vector3:
	var space := bike.get_world_3d().direct_space_state
	for side: float in [-0.7, 0.7]:
		var at := bike.global_position + bike.global_basis.x * side
		var q := PhysicsRayQueryParameters3D.create(bike.global_position + Vector3.UP * 0.8, at + Vector3.UP * 0.8, Layers.CITY | Layers.CARS)
		q.exclude = [(p as CollisionObject3D).get_rid(), bike.get_rid()]
		if space.intersect_ray(q).is_empty():
			return at + Vector3.UP * 0.1
	return bike.global_position + Vector3.UP * 0.3


# ===== вертолёт (heli.gd, стоянка в helis.gd) =====

func ask_heli(pos: Vector3) -> Dictionary:
	var helis := game.sys("helis")
	var heli: Heli = helis.parked() if helis else null
	if heli == null or not heli.can_board() or absf(heli.global_position.y - pos.y) > 2.0:
		return {}
	var d := heli.to_global(HELI_CABIN) - pos
	var far := Vector2(d.x, d.z).length()
	if far > HELI_FIND:
		return {}
	var story := game.sys("story")
	var work := game.sys("work")
	if story and story.busy() or work and work.busy():
		var why: String = Words.t("Сначала закончи миссию")
		return {dist = far, at = pos + d, row = 2, wait = true, text = why, call = _say.bind(why)}
	return {dist = far, at = pos + d, row = 2, call = fly.bind(heli), text = "%s · %s" % [Words.t("Сесть"), Words.t("Вертолёт")]}


func _say(text: String) -> void:
	var hud := game.sys("hud")
	if hud:
		hud.toast(text)


func fly(heli: Heli) -> void:
	var p := _player()
	if _car != null or _bike != null or _heli_step != "" or p == null or heli == null or not heli.can_board() or p.hp <= 0 or _fighting():
		return
	_heli = heli
	_let_go = false
	game.sys("state").hold("enter", "PLAY")
	p.add_collision_exception_with(heli)
	heli.add_collision_exception_with(p)
	var spot: Variant = _heli_spot(Vector3(1.75, 0, -0.9))
	if spot == null: # у двери стена: сразу на место
		_heli_sit(p)
		return
	_spot = spot
	# в обход носа: винт выше головы, а хвост длинный
	var a := heli.to_local(p.global_position) / S
	var b := heli.to_local(_spot) / S
	_route = path(Vector2(a.x, a.z), Vector2(b.x, b.z), 1.15 / S, 3.2 / S, -1).map(func(q: Vector2) -> Vector3: return heli.to_global(Vector3(q.x * S, 0, q.y * S)))
	_heli_go("walk")


func _heli_go(step: String) -> void:
	_heli_step = step
	_heli_left = HELI_TIME.get(step, 0.0)


## место рядом (в осях вертолёта), где можно стоять; null: стена или нет земли
func _heli_spot(at: Vector3) -> Variant:
	var space := _heli.get_world_3d().direct_space_state
	var to := _heli.to_global(at + Vector3.UP)
	var skip: Array[RID] = [_heli.get_rid(), (_player() as CollisionObject3D).get_rid()]
	var wall := PhysicsRayQueryParameters3D.create(_heli.to_global(HELI_CABIN + Vector3.UP), to, Layers.SOLID_MASK)
	wall.exclude = skip
	if not space.intersect_ray(wall).is_empty():
		return null
	var down := PhysicsRayQueryParameters3D.create(to, to + Vector3.DOWN * 2.5, Layers.SOLID_MASK)
	down.exclude = skip
	var ground := space.intersect_ray(down)
	return ground.position if not ground.is_empty() else null


## ступни пилота в осях вертолёта (как player._ride)
func _heli_feet() -> Vector3:
	return _heli.to_local(_heli.seat.global_position) - Vector3.UP * 1.5 * PersonMesh.TALL / PersonMesh.BASE_HEIGHT * S


func _heli_sit(p: Node) -> void:
	_heli_go("fly")
	game.sys("state").release("enter")
	p.sit(_heli, _heli.seat)
	p.show_pose("car_drive")
	if _scale == Vector3.ZERO:
		_scale = p.person.scale
	if _grow:
		_grow.kill()
	p.person.scale = _scale * Heli.SIT
	_heli.door("R", false)
	_heli.board(p)
	game.set_focus(_heli)


func _step_heli(p: Node, dt: float) -> void:
	if not is_instance_valid(_heli) or p.hp <= 0:
		_heli_end()
		return
	_heli_left -= dt
	match _heli_step:
		"walk":
			_heli_walk(p)
		"open":
			p.velocity = Vector3.ZERO
			if _heli_left <= 0.0:
				p.show_pose("car_half")
				var inv := _heli.global_transform.affine_inverse()
				_from = inv * p.global_transform
				_goal = Transform3D(Basis(), _heli_feet())
				if _scale == Vector3.ZERO:
					_scale = p.person.scale
				_scale_to(_scale * Heli.SIT, HELI_TIME.climb)
				_heli_go("climb")
		"climb":
			var k := smoothstep(0.0, 1.0, 1.0 - maxf(_heli_left, 0.0) / HELI_TIME.climb)
			var t := _heli.global_transform * _from.interpolate_with(_goal, k)
			p.global_position = t.origin + Vector3.UP * sin(k * PI) * 0.15
			p.yaw = t.basis.get_euler().y
			p.rotation = Vector3(0, p.yaw, 0)
			p.velocity = Vector3.ZERO
			if _heli_left <= 0.0:
				_heli_sit(p)
		"fly":
			p.velocity = _heli.velocity # камере и свидетелям: игрок движется
			_drive_heli(p)
			if _heli.hp <= 0.0 and _heli.parked(): # дотянул до земли, но разбит
				var wreck := _heli
				_heli_end()
				p.hurt(HELI_WRECK, wreck)
			elif not locked and Keys.take("interact"):
				_heli_out()
		"out":
			p.velocity = Vector3.ZERO
			_heli.control(0.0, 0.0, 0.0)
			if _heli_left <= 0.0:
				var from: Vector3 = p.global_position
				var small: Vector3 = p.person.scale
				_close = [_heli, _side]
				_close_left = 0.6
				_heli_end()
				_start_out(p, from, small)


func _heli_walk(p: Node) -> void:
	if Input.get_vector("move_left", "move_right", "move_forward", "move_back").length() <= 0.3:
		_let_go = true
	elif _let_go: # передумал и пошёл
		_heli_end()
		return
	while not _route.is_empty() and Vector2(p.global_position.x - _route[0].x, p.global_position.z - _route[0].z).length() < 1.5 * S:
		_route.pop_front()
	if _route.is_empty():
		var to: Vector3 = _heli.global_position - p.global_position
		p.yaw = atan2(-to.x, -to.z)
		p.velocity = Vector3.ZERO
		p.show_pose("car_reach")
		_heli.door("R", true)
		_heli_go("open")
		return
	if _heli_left <= 0.0: # не дошёл: сразу на сиденье
		_heli_sit(p)
		return
	var way: Vector3 = _route[0] - p.global_position
	way.y = 0.0
	way = way.normalized()
	p.velocity.x = way.x * (PACE + 2.0)
	p.velocity.z = way.z * (PACE + 2.0)
	p.yaw = atan2(-way.x, -way.z)


func _drive_heli(p: Node) -> void:
	if not p.active or locked: # висит сам
		_heli.control(0.0, 0.0, 0.0)
		return
	var gas := Input.get_action_strength("move_forward") - Input.get_action_strength("move_back")
	var turn := Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
	var lift := Input.get_action_strength("handbrake") - Input.get_action_strength("sprint")
	lift += maxf(0.0, Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT)) - maxf(0.0, Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT))
	_heli.control(gas, turn, lift)
	if Input.is_action_just_pressed("lights"):
		_heli.set_lights(not _heli.lights)


## E: на земле выходит, в воздухе только подсказка
func _heli_out() -> void:
	if not _heli.parked():
		var touch := game.sys("touch")
		_say(Words.f("Сначала приземлись: держи %s", [Words.t("ВНИЗ") if touch and touch.on else Keys.label("sprint")]))
		return
	_side = "R" if _heli_spot(Vector3(1.75, 0, -0.9)) != null else "L"
	_heli.door(_side, true)
	_heli_go("out")


## вышел, прервал посадку, умер или высадили. В воздухе: игрок на земле под вертолётом, вертолёт дома
func _heli_end() -> void:
	var heli := _heli
	var p := _player()
	var inside := _heli_step in ["fly", "out"]
	var halfway := _heli_step == "climb" # уже внутри корпуса
	var whole := is_instance_valid(heli)
	var at := Vector3.INF
	var flying: bool = whole and inside and not heli.grounded
	if whole and inside:
		if flying:
			at = heli.under() + Vector3.UP * 0.1
		else: # своя дверь, другая, сзади, перед носом
			for side: Vector3 in [Vector3(1.75, 0, -0.9), Vector3(-1.75, 0, -0.9), Vector3(1.75, 0, 1.6), Vector3(-1.75, 0, 1.6), Vector3(0, 0, -4.2)]:
				var spot: Variant = _heli_spot(side)
				if spot != null:
					at = spot
					break
			if at == Vector3.INF:
				at = heli.to_global(Vector3(1.75, 0.1, -0.9))
	_heli = null
	_heli_step = ""
	_route = []
	game.sys("state").release("enter")
	if whole:
		if inside:
			heli.leave()
		else:
			heli.door("R", false)
	if p:
		if _grow:
			_grow.kill()
		if _scale != Vector3.ZERO:
			p.person.scale = _scale
		p.person.visible = true
		if p.seated():
			p.stand(at if at != Vector3.INF else p.global_position)
		else:
			p.stop_pose()
			if halfway:
				p.teleport(_spot + Vector3.UP * 0.1, p.yaw)
		game.set_focus(p)
	if whole:
		var id := heli.get_instance_id()
		get_tree().create_timer(0.5).timeout.connect(func() -> void:
			var body := instance_from_id(id) as Heli
			if body and is_instance_valid(p) and _heli != body:
				p.remove_collision_exception_with(body)
				body.remove_collision_exception_with(p))
	if flying and game.sys("helis"):
		game.sys("helis").go_home()


# ===== подсказка «нажми E», одна на всех =====

## {dist, text, call, row, id} машины из общего списка: поток, стоящие, полиция. Своя и служебная важнее чужой, угон последний
func ask_car(pos: Vector3) -> Dictionary:
	var registry := game.sys("registry")
	if registry == null:
		return {}
	var look := _look()
	var found := []
	for e: Dictionary in registry.near(pos, FIND + 10.0): # с запасом на длину автобуса
		if e.car.has_meta("story_locked") or e.driver == "player" or not can_start(e.vel.length() / S, e.driver != ""):
			continue
		var gap := hull_distance(e.car.global_transform, e.half, pos)
		if gap <= (FIND if e.driver == "" else HIJACK):
			var row := 5 if e.driver != "" else (2 if _is_mine(e.car) else 3)
			found.append([row * 100.0 + gap + Keys.aside(pos, e.pos, look), e, row])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for one: Array in found:
		var e: Dictionary = one[1]
		if not _in_sight(pos, e.pos):
			continue
		var out := {dist = e.car.seat_position(e.car.driver_seat()).distance_to(pos), at = e.pos, row = one[2], id = e.id}
		if _upside_down(e.car):
			out.merge({call = _upright.bind(e.id), text = Words.t("Перевернуть машину")})
		else:
			out.merge({call = _take.bind(e.id), text = "%s · %s" % ["Угнать" if e.driver != "" else "Сесть за руль", title(e.car)]})
		return out
	return {}


## своё такси или машина смены
func _is_mine(car: Object) -> bool:
	var story := game.sys("story")
	var work := game.sys("work")
	return story != null and car == story.own_car() or work != null and car == work.car()


func _upright(id: int) -> void:
	var car: Car = game.sys("registry").make_real(id)
	if car:
		car.flip()


## куда смотрит камера
func _look() -> Vector3:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	return -cam.global_basis.z if cam else Vector3.ZERO


## между игроком и машиной нет стены
func _in_sight(from: Vector3, to: Vector3) -> bool:
	var up := Vector3.UP * 1.2
	var q := PhysicsRayQueryParameters3D.create(from + up, to + up, Layers.SIGHT_MASK)
	return (_player() as Node3D).get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## копия потока сначала становится настоящей
func _take(id: int) -> void:
	var car: Car = game.sys("registry").make_real(id)
	if car:
		enter(car)


func _ask_seat(pos: Vector3) -> Dictionary:
	var best := {}
	var cars := game.sys("cars")
	if cars == null:
		return best
	for car: Car in cars.all:
		if car.global_position.distance_to(pos) > car.half.z + SEAT_DIST * S:
			continue
		if car.has_meta("story_locked") or _upside_down(car):
			continue
		for i in car.seats.size():
			var d := car.seat_position(i).distance_to(pos)
			if not car.seats[i].driver and d <= SEAT_DIST * S and (best.is_empty() or d < best.dist):
				best = {dist = d, id = car.get_instance_id(), call = enter.bind(car, i)}
	return best


## ряд ответа ask() другой системы (Keys.order)
static func row_of(system: String, found: Dictionary, busy_story: bool) -> int:
	if found.dist < 0.0: # «встать» с лавки
		return 0
	match system:
		"life":
			return 0
		"work":
			if found.get("task", false):
				return 0
		"story":
			return 0 if busy_story else 2 # кружок миссии и своя машина в нём: что ближе
		"things":
			return 2 # лавка у машины не мешает сесть в машину
		"jobs":
			return 4
	return 1 if found.dist <= ITEM_NEAR else 2


func _prompts(p: Node) -> void:
	_best = {}
	_second = {}
	var hud := game.sys("hud")
	if _car == null and _bike == null and _heli_step == "" and p.active and p.hp > 0 and not _fighting():
		var pos: Vector3 = p.global_position
		var look := _look()
		var story := game.sys("story")
		var busy_story: bool = story != null and story.busy()
		var all := [ask_car(pos), ask_bike(pos), ask_heli(pos)]
		for n: String in Game.SYSTEMS:
			var system := game.sys(n)
			if system == null or system == self or not system.has_method("ask"):
				continue
			var a: Dictionary = system.ask(pos)
			if not a.is_empty():
				# багажник в одном ряду со своей машиной: дверь или багажник, решает расстояние
				a.row = all[0].get("row", 3) if n == "cars" else row_of(n, a, busy_story)
				all.append(a)
		var least := INF
		for a: Dictionary in all:
			var k := Keys.order(a.get("row", 3), a, pos, look) if not a.is_empty() else INF
			if k < least:
				least = k
				_best = a
		_second = _ask_seat(pos)
	if hud:
		hud.prompt(_prompt_text())
	if not _best.is_empty() and Keys.take("interact"):
		_best.call.call()
	elif not _second.is_empty() and Keys.take("passenger"):
		_second.call.call()


func _prompt_text() -> String:
	if _car and _seated and _car.seats[_seat].driver:
		if _upside_down(_car):
			return Keys.ask({text = Words.t("Поставить машину на колёса")}, "flip")
		if jammed():
			return Keys.ask({text = Words.t("Застрял? Держи: вернёт на дорогу")}, "flip")
	var text := Keys.ask(_best)
	if can_ride() and _best.get("id", 0) == _second.id and Keys.buttons.is_empty():
		text = "%s · %s" % [Words.t(text), Keys.ask({text = Words.t("пассажиром")}, "passenger")]
	return text


## рядом есть свободное место пассажира: кнопка телефона
func can_ride() -> bool:
	return not _second.is_empty()


## показана строка, которую нажать нельзя: «Сначала закончи смену»
func waiting() -> bool:
	return _best.get("wait", false)

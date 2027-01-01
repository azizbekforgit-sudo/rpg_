extends RefCounted
## Этап drive_to: доехать до места. Чего нет в данных, того нет в этапе:
## launch {place, x, z, kmh}: откуда и с какой скоростью игра подхватывает ролик; passenger: кто сидит сзади;
## waits: кто ждёт на месте и машет; min_studs: раньше не кончается (и пока не сказаны реплики);
## stop_within: сколько studs до цели; arrive_kmh: медленнее этого уже приехал (нет: надо встать);
## hear: на месте дослушать реплики, в них подсказка к выбору;
## tail {car, who, behind, kmh, speed}: чужая машина едет следом и не нападает; cargo, dogs: груз и собаки (cargo.gd); clock: часы (clock.gd).

const Words := preload("res://scripts/game/words.gd")
const Logic := preload("res://scripts/game/drive_logic.gd")
const Pilot := preload("res://scripts/game/pilot.gd")
const EXTRAS := {cargo = "res://scripts/game/cargo.gd", clock = "res://scripts/game/clock.gd"}
const QUIET := 80.0 ## studs: без потока у старта, места встречи и библиотеки
const QUIET_FOR := 600.0

var _ctx: Object
var _elapsed := 0.0
var _driven := 0.0
var _talk := 0.0 ## с: сколько ещё говорят
var _since := 0.0
var _last: Variant = null
var _quieted: Array = []
var _extras: Array = []
var _pilot: Node ## ведёт машину из tail


## машина и пассажир там, где кончился ролик; общее для drive_to, escape и chase
static func splice(ctx: Object) -> Object:
	var at := {}
	if ctx.stage.has("launch"):
		var l: Dictionary = ctx.stage.launch
		var zero: Dictionary = ctx.places.get_place(l.place)
		if not zero.is_empty():
			at = ctx.places.offset(zero, l.get("x", 6.2), l.get("z", 0.0))
	var taxi: Object = ctx.cars.ready_taxi(ctx, at)
	if taxi and ctx.crew:
		if ctx.stage.has("passenger"):
			ctx.crew.seat(ctx.stage.passenger, taxi)
			if ctx.stage.get("front", false): # сзади едет груз
				ctx.game.sys("people").ride(ctx.crew.npc_id(ctx.stage.passenger), taxi, seat_of(taxi, true))
	return taxi


## место пассажира: сзади справа, front: рядом с водителем; -1: мест нет
static func seat_of(car: Object, front := false, taken := []) -> int:
	var best := -1
	var score := -INF
	for i in car.seats.size():
		var at: Vector3 = car.seats[i].pos
		var n := (-at.z if front else at.z) * 10.0 + at.x
		if not car.seats[i].driver and i not in taken and n > score:
			score = n
			best = i
	return best


static func go(ctx: Object) -> void:
	ctx.cars.repair("taxi")
	ctx.cars.remember(ctx)
	if ctx.stage.has("launch"):
		ctx.cars.launch("taxi", ctx.stage.launch.get("kmh", 0.0))
		var camera: Node = ctx.game.sys("camera")
		if camera:
			camera.snap()


func _wait_person(ctx: Object) -> void:
	if not ctx.stage.has("waits") or ctx.crew == null:
		return
	var target: Dictionary = ctx.places.get_place(ctx.stage.place)
	if not target.is_empty():
		ctx.crew.put(ctx.stage.waits, ctx.places.offset(target, ctx.stage.get("waits_x", 15.0), ctx.stage.get("waits_z", -4.0)).pos, ctx.places.offset(target, 0, 10).pos)


func prepare(ctx: Object) -> void:
	var taxi := splice(ctx)
	_wait_person(ctx)
	if taxi and ctx.stage.has("tail"):
		_put_tail(ctx, taxi)


## машина слежки стоит там, где была в последнем кадре ролика
func _put_tail(ctx: Object, taxi: Object) -> void:
	var tail: Dictionary = ctx.stage.tail
	var escape: GDScript = load("res://scripts/game/stages/escape.gd") # preload нельзя: escape сам грузит этот файл
	var pilot: Node = escape.make_pilot(ctx)
	var car: Object = ctx.cars.put(tail.car, escape.ahead_of(ctx, pilot, taxi, -tail.behind))
	pilot.free()
	if car == null:
		return
	ctx.cars.hold(tail.car, true)
	if ctx.crew and tail.has("who"):
		ctx.crew.seat(tail.who, car, true)


func _start_tail() -> void:
	var tail: Dictionary = _ctx.stage.tail
	if _ctx.cars.get_car(tail.car) == null:
		return
	_pilot = load("res://scripts/game/stages/escape.gd").make_pilot(_ctx)
	_ctx.story.add_child(_pilot)
	_ctx.cars.hold(tail.car, false)
	_pilot.hunt(tail.car, tail.speed)
	_pilot.tune(tail.car, tail.speed, tail.behind) # держится на расстоянии; такси встало, встаёт и она
	_ctx.cars.launch(tail.car, tail.kmh)


func run(ctx: Object) -> void:
	_ctx = ctx
	if ctx.cars.get_car("taxi") == null or ctx.stage.has("tail") and ctx.cars.get_car(ctx.stage.tail.car) == null:
		prepare(ctx)
	_wait_person(ctx)
	go(ctx)
	if ctx.stage.has("tail"):
		_start_tail()
	for key: String in ["place", "from"]:
		_quiet(ctx.places.get_place(ctx.stage.get(key, "")), QUIET_FOR)
	for key: String in EXTRAS:
		if ctx.stage.has(key):
			var extra: Object = load(EXTRAS[key]).new()
			extra.run(ctx)
			_extras.append(extra)
	ctx.goal(ctx.text("goal"), null)
	if ctx.stage.has("lines") and (ctx.try_n == 1 or ctx.stage.get("hear", false)): # на повторе ту же речь не слушаем, кроме подсказок радио
		ctx.say(ctx.stage.lines)
	_talk = maxf(0.0, ctx.story._speech_free - ctx.story._speech_now) # и то, что не договорили в сценке


func _quiet(place: Dictionary, seconds: float) -> void:
	var traffic: Node = _ctx.game.sys("traffic")
	if traffic and not place.is_empty():
		traffic.quiet(place.pos * U.STUD, QUIET * U.STUD, seconds)
		if seconds > 0:
			_quieted.append(place)


func step(dt: float) -> void:
	_talk -= dt
	_since += dt
	for extra: Object in _extras:
		extra.step(dt)
	if _since < 0.2:
		return
	_elapsed += _since
	_since = 0.0
	var taxi: Object = _ctx.cars.get_car("taxi")
	if taxi == null or _ctx.cars.health("taxi") <= 0:
		_ctx.fail("car_destroyed")
		return
	var pos: Vector3 = taxi.global_position
	var seated: bool = _ctx.cars.player_in_taxi()
	if seated and _last != null:
		_driven += Vector2(pos.x - _last.x, pos.z - _last.z).length() / U.STUD
	_last = pos
	if not seated:
		_ctx.goal(Words.t("Вернись в машину"), pos)
		return
	var target: Dictionary = _ctx.places.get_place(_ctx.stage.place)
	var at: Variant = null # метка в правой полосе, а не на осевой
	if not target.is_empty():
		at = _ctx.places.offset(target, _ctx.story.lane_of(_ctx.stage.place), 0.0).pos * U.STUD
	_ctx.goal(_ctx.text("goal"), at)
	if _ctx.stage.has("waits") and _ctx.crew and fmod(_elapsed, 3.2) < 0.2:
		_ctx.crew.play(_ctx.stage.waits, "wave")
	var done := false
	if _ctx.stage.has("min_studs"):
		done = _driven >= _ctx.stage.min_studs and _talk <= 0.0
	if _ctx.stage.has("stop_within") and at != null:
		var distance := Vector2(pos.x - at.x, pos.z - at.z).length() / U.STUD
		var speed: float = taxi.linear_velocity.length()
		var here: bool = Logic.arrived(_ctx.stage.stop_within, distance, speed / U.STUD)
		here = here or distance <= _ctx.stage.stop_within and speed * 3.6 < _ctx.stage.get("arrive_kmh", 0.0)
		done = done or here and not _ctx.stage.has("min_studs")
	if done and _ctx.stage.get("hear", false) and _talk > 0.0:
		_ctx.goal(Words.t("Дослушай радио"), at)
		return
	if done:
		if _ctx.stage.has("remember_place"): # следующий ролик снимается там, где сейчас такси
			_ctx.places.set_place(_ctx.stage.remember_place, _ctx.places.along(Pilot.load_graph(), pos / U.STUD, taxi.global_rotation.y))
		for extra: Object in _extras:
			if extra.has_method("arrived"):
				extra.arrived()
		_ctx.done()


func map_marks() -> Array:
	var out := []
	for extra: Object in _extras:
		if extra.has_method("map_marks"):
			out.append_array(extra.map_marks())
	return out


func cleanup() -> void:
	for place: Dictionary in _quieted:
		_quiet(place, 0.0)
	_quieted = []
	if _pilot:
		_pilot.clear()
		_pilot.queue_free()
		_pilot = null
	if _ctx and _ctx.stage.has("tail"):
		if _ctx.crew and _ctx.stage.tail.has("who"):
			_ctx.crew.remove(_ctx.stage.tail.who)
		_ctx.cars.remove(_ctx.stage.tail.car)
	for extra: Object in _extras:
		extra.cleanup()
	_extras = []

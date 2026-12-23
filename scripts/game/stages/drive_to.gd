extends RefCounted
## Этап drive_to: drive, drop, library. Старое: Stages/drive_to.

const Logic := preload("res://scripts/game/drive_logic.gd")
const Pilot := preload("res://scripts/game/pilot.gd")
const QUIET := 80.0 ## studs: без потока у старта, места встречи и библиотеки
const QUIET_FOR := 600.0

var _ctx: Object
var _elapsed := 0.0
var _driven := 0.0
var _since := 0.0
var _last: Variant = null
var _quieted: Array = []


func prepare(ctx: Object) -> void:
	var taxi: Object = ctx.cars.ready_taxi(ctx)
	# профессор едет сзади справа; к библиотеке игрок едет один
	if taxi and ctx.stage.id != "library" and ctx.crew:
		ctx.crew.seat("aziz", taxi)


func run(ctx: Object) -> void:
	_ctx = ctx
	if ctx.cars.get_car("taxi") == null:
		prepare(ctx)
	ctx.cars.repair("taxi")
	ctx.cars.remember(ctx)
	var target: Dictionary = ctx.places.get_place(ctx.stage.place)
	if ctx.stage.has("ends_when"):
		_quiet(ctx.places.get_place("start"), QUIET_FOR)
	_quiet(target, QUIET_FOR)
	# Карим-бобо ждёт у библиотеки; уборка его не трогает: он нужен после ролика
	if ctx.stage.id == "library" and not target.is_empty() and ctx.crew:
		ctx.crew.put("karim", ctx.places.offset(target, 17, 0).pos, ctx.places.offset(target, 6, 0).pos)
	if ctx.stage.has("lines"):
		ctx.say(ctx.stage.lines)


func _quiet(place: Dictionary, seconds: float) -> void:
	var traffic: Node = _ctx.game.sys("traffic")
	if traffic and not place.is_empty():
		traffic.quiet(place.pos * U.STUD, QUIET * U.STUD, seconds)
		if seconds > 0:
			_quieted.append(place)


func step(dt: float) -> void:
	_since += dt
	if _since < 0.2:
		return
	var passed := _since
	_since = 0.0
	_elapsed += passed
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
		_ctx.goal("Вернитесь в такси", pos)
		return
	var target: Dictionary = _ctx.places.get_place(_ctx.stage.place)
	var at: Variant = target.pos * U.STUD if not target.is_empty() else null
	_ctx.goal(_ctx.stage.goal, at)
	var done := false
	if _ctx.stage.has("ends_when"):
		done = Logic.ends_early(_ctx.stage.ends_when, _driven, _elapsed)
	if _ctx.stage.has("stop_within") and at != null:
		var distance := Vector2(pos.x - at.x, pos.z - at.z).length() / U.STUD
		done = Logic.arrived(_ctx.stage.stop_within, distance, taxi.linear_velocity.length() / U.STUD)
	if done:
		# следующий ролик (нападение) снимается там, где сейчас такси
		if _ctx.stage.has("ends_when"):
			_ctx.places.set_place("ambush", _ctx.places.along(Pilot.load_graph(), pos / U.STUD, taxi.global_rotation.y))
		_ctx.done()


func cleanup() -> void:
	for place: Dictionary in _quieted:
		_quiet(place, 0.0)
	_quieted = []

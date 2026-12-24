extends RefCounted
## Этап drive_to: доехать до места. Чего нет в данных, того нет в этапе:
## launch {place, x, z, kmh}: откуда и с какой скоростью игра подхватывает ролик; passenger: кто сидит сзади;
## waits: кто ждёт на месте и машет; min_studs: раньше не кончается (и пока не сказаны реплики);
## stop_within: остановиться у цели; cargo, dogs: груз и собаки (cargo.gd); clock: часы (clock.gd).

const Words := preload("res://scripts/game/words.gd")
const Logic := preload("res://scripts/game/drive_logic.gd")
const Pilot := preload("res://scripts/game/pilot.gd")
const Hud := preload("res://scripts/game/hud.gd")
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
	return taxi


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
		ctx.crew.put(ctx.stage.waits, ctx.places.offset(target, ctx.stage.get("waits_x", 15.0), -4).pos, ctx.places.offset(target, 0, 10).pos)


func prepare(ctx: Object) -> void:
	splice(ctx)
	_wait_person(ctx)


func run(ctx: Object) -> void:
	_ctx = ctx
	if ctx.cars.get_car("taxi") == null:
		prepare(ctx)
	_wait_person(ctx)
	go(ctx)
	for key: String in ["place", "from"]:
		_quiet(ctx.places.get_place(ctx.stage.get(key, "")), QUIET_FOR)
	for key: String in EXTRAS:
		if ctx.stage.has(key):
			var extra: Object = load(EXTRAS[key]).new()
			extra.run(ctx)
			_extras.append(extra)
	ctx.goal(ctx.text("goal"), null)
	if ctx.stage.has("lines"):
		ctx.say(ctx.stage.lines)
		for id: String in ctx.stage.lines:
			_talk += Hud.say_time(ctx.data.lines[id].text)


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
	var at: Variant = target.pos * U.STUD if not target.is_empty() else null
	_ctx.goal(_ctx.text("goal"), at)
	if _ctx.stage.has("waits") and _ctx.crew and fmod(_elapsed, 3.2) < 0.2:
		_ctx.crew.play(_ctx.stage.waits, "wave")
	var done := false
	if _ctx.stage.has("min_studs"):
		done = _driven >= _ctx.stage.min_studs and _talk <= 0.0
	if _ctx.stage.has("stop_within") and at != null:
		var distance := Vector2(pos.x - at.x, pos.z - at.z).length() / U.STUD
		done = done or (Logic.arrived(_ctx.stage.stop_within, distance, taxi.linear_velocity.length() / U.STUD)
			and not _ctx.stage.has("min_studs"))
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
	for extra: Object in _extras:
		extra.cleanup()
	_extras = []

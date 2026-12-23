extends RefCounted
## Этап chase: погоня за красной машиной; на половине здоровья приходит чёрная. Старое: Stages/chase.

const Logic := preload("res://scripts/game/drive_logic.gd")
const Escape := preload("res://scripts/game/stages/escape.gd")
const Pilot := preload("res://scripts/game/pilot.gd")
const PROF_LEAVES := 60.0 ## с: профессор у drop уходит

var _ctx: Object
var _pilot: Node
var _unhit := Callable()
var _elapsed := 0.0
var _since := 0.0
var _leave := PROF_LEAVES
var _won := false
var _halved := false


func prepare(ctx: Object) -> void:
	var drop: Dictionary = ctx.places.get_place("drop")
	var taxi: Object = ctx.cars.ready_taxi(ctx, ctx.places.offset(drop, 6, 0) if not drop.is_empty() else {})
	if taxi == null:
		return
	# профессор остаётся у тротуара лицом к дороге
	if not drop.is_empty() and ctx.crew:
		ctx.crew.put("aziz", ctx.places.offset(drop, 14, 3).pos, ctx.places.offset(drop, 0, 3).pos)
	var target: Dictionary = ctx.stage.target
	var pilot := Escape.make_pilot(ctx)
	var red: Object = ctx.cars.put(target.car, Escape.ahead_of(ctx, pilot, taxi, target.ahead))
	pilot.free()
	if red:
		ctx.cars.set_health(target.car, target.health)
		ctx.cars.hold(target.car, true)
		if ctx.crew:
			ctx.crew.seat(target.driver, red, true)


func run(ctx: Object) -> void:
	_ctx = ctx
	var target: Dictionary = ctx.stage.target
	if ctx.cars.get_car("taxi") == null or ctx.cars.get_car(target.car) == null or ctx.cars.broken(target.car):
		prepare(ctx)
	ctx.cars.repair("taxi")
	ctx.cars.remember(ctx)
	_pilot = Escape.make_pilot(ctx)
	ctx.story.add_child(_pilot)
	ctx.cars.hold(target.car, false)
	_pilot.flee(target.car, Logic.enemy_speed(target.speed, ctx.try_n))
	ctx.say(ctx.stage.lines)
	_unhit = ctx.cars.on_hit(_on_hit)


func _on_hit(name_: String, _amount: float) -> void:
	var target: Dictionary = _ctx.stage.target
	if _halved or name_ != target.car or _ctx.cars.health(name_) > target.health / 2.0:
		return
	_halved = true
	_ctx.say(_ctx.stage.at_half.lines)
	var taxi: Object = _ctx.cars.get_car("taxi")
	if taxi == null:
		return
	for e: Dictionary in _ctx.stage.at_half.enemies:
		if _ctx.cars.put(e.car, Escape.ahead_of(_ctx, _pilot, taxi, -e.behind)):
			_ctx.cars.set_health(e.car, e.health)
			_pilot.hunt(e.car, Logic.enemy_speed(e.speed, _ctx.try_n))


func step(dt: float) -> void:
	if _leave > 0:
		_leave -= dt
		if _leave <= 0 and _ctx.crew and not _ctx.crew.seated("aziz"): # уже снова в такси: не трогаем
			_ctx.crew.remove("aziz")
	_since += dt
	if _since < 0.2 or _won:
		return
	_elapsed += _since
	_since = 0.0
	var target: Dictionary = _ctx.stage.target
	if _ctx.cars.get_car("taxi") == null or _ctx.cars.health("taxi") <= 0:
		_ctx.fail("car_destroyed")
		return
	var red: Object = _ctx.cars.get_car(target.car)
	if red == null: # пропала не по вине игрока: этап заново
		_ctx.fail("time")
		return
	_ctx.goal(_ctx.stage.goal, red.global_position)
	if _ctx.cars.broken(target.car):
		_won = true
		# здесь будет ролик и драка
		_ctx.places.set_place("crash", _ctx.places.along(Pilot.load_graph(), red.global_position / U.STUD, red.global_rotation.y))
		_ctx.done()
	elif _elapsed >= _ctx.stage.time:
		_ctx.fail("time")


func cleanup() -> void:
	if _unhit.is_valid():
		_unhit.call()
	if _pilot:
		_pilot.clear()
		_pilot.queue_free()
		_pilot = null
	var target: Dictionary = _ctx.stage.target
	if _ctx.crew:
		_ctx.crew.remove(target.driver)
	for e: Dictionary in _ctx.stage.at_half.enemies:
		if not (_won and _ctx.cars.broken(e.car)):
			_ctx.cars.remove(e.car)
	if not _won:
		_ctx.cars.remove(target.car)

extends RefCounted
## Этап escape: нападение чёрных машин. Тарань или оторвись. Старое: Stages/escape.

const Logic := preload("res://scripts/game/drive_logic.gd")
const Pilot := preload("res://scripts/game/pilot.gd")

var _ctx: Object
var _pilot: Node
var _held := 0.0
var _since := 0.0
var _over := false


## место позади/впереди такси на дороге (studs); без графа дорог прямо по курсу
static func ahead_of(ctx: Object, pilot: Node, taxi: Object, studs: float) -> Dictionary:
	var look: Vector3 = -taxi.global_basis.z
	look = Vector3(look.x, 0, look.z).normalized()
	var spot: Vector3 = taxi.global_position / U.STUD + look * studs
	var found: Dictionary = pilot.on_road(spot, look)
	if found.is_empty():
		found = {pos = spot - Vector3(0, taxi.height / U.STUD, 0), yaw = atan2(-look.x, -look.z)}
	return found


static func make_pilot(ctx: Object) -> Node:
	var pilot: Node = Pilot.new()
	pilot.game = ctx.game
	pilot.cars = ctx.cars
	pilot.graph = Pilot.load_graph()
	return pilot


func prepare(ctx: Object) -> void:
	var taxi: Object = ctx.cars.ready_taxi(ctx)
	if taxi == null:
		return
	if ctx.crew:
		ctx.crew.seat("aziz", taxi)
	var pilot := make_pilot(ctx)
	for e: Dictionary in ctx.stage.enemies:
		if ctx.cars.put(e.car, ahead_of(ctx, pilot, taxi, -e.behind)):
			ctx.cars.set_health(e.car, e.health)
			ctx.cars.hold(e.car, true)
	pilot.free()


func run(ctx: Object) -> void:
	_ctx = ctx
	var ready: bool = ctx.cars.get_car("taxi") != null
	for e: Dictionary in ctx.stage.enemies:
		ready = ready and ctx.cars.get_car(e.car) != null and not ctx.cars.broken(e.car)
	if not ready:
		prepare(ctx)
	ctx.cars.repair("taxi")
	ctx.cars.remember(ctx)
	_pilot = make_pilot(ctx)
	ctx.story.add_child(_pilot)
	for e: Dictionary in ctx.stage.enemies:
		ctx.cars.hold(e.car, false)
		_pilot.hunt(e.car, Logic.enemy_speed(e.speed, ctx.try_n))
	ctx.say(ctx.stage.lines)


func step(dt: float) -> void:
	_since += dt
	if _since < 0.2 or _over:
		return
	var passed := _since
	_since = 0.0
	var taxi: Object = _ctx.cars.get_car("taxi")
	if taxi == null or _ctx.cars.health("taxi") <= 0:
		_over = true
		_ctx.fail("car_destroyed")
		return
	_ctx.goal(_ctx.stage.goal)
	var list := []
	var dead_count := 0
	for e: Dictionary in _ctx.stage.enemies:
		var car: Object = _ctx.cars.get_car(e.car)
		var dead: bool = car == null or _ctx.cars.broken(e.car)
		if dead:
			dead_count += 1
		list.append({broken = dead, distance = car.global_position.distance_to(taxi.global_position) / U.STUD if car else INF})
	_held = Logic.lost(_held, _ctx.stage.lost_when.studs, list, passed)
	if dead_count == list.size() or _held >= _ctx.stage.lost_when.seconds:
		_over = true
		_ctx.say(_ctx.stage.lines_end)
		_ctx.done()


func cleanup() -> void:
	if _pilot:
		_pilot.clear()
		_pilot.queue_free()
		_pilot = null
	for e: Dictionary in _ctx.stage.enemies:
		# разбитые после победы остаются стоять, остальные убираются
		if not (_over and _ctx.cars.broken(e.car)) or _ctx.cars.health("taxi") <= 0:
			_ctx.cars.remove(e.car)

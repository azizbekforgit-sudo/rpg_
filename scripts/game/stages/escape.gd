extends RefCounted
## Этап escape: чёрные машины таранят по очереди. Разбей обе или оторвись (но не раньше from_second).
## Длиной управляет сама погоня: до from_second отставшие догоняют, после ease_second едут медленнее.

const Logic := preload("res://scripts/game/drive_logic.gd")
const Pilot := preload("res://scripts/game/pilot.gd")
const Drive := preload("res://scripts/game/stages/drive_to.gd")
const TURN := 9.0 ## с: столько таранит одна, потом другая
const KEEP := 70.0 ## studs: вторая держится сзади
const EASE := 0.62

var _ctx: Object
var _pilot: Node
var _held := 0.0
var _since := 0.0
var _elapsed := 0.0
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


## полоски такси и врагов: одна строка для всех этапов
static func bars(ctx: Object, enemies: Array) -> void:
	var hud: Node = ctx.game.sys("hud")
	if hud == null:
		return
	var list := [{name = "Твоя машина", k = ctx.cars.health("taxi") / maxf(1.0, ctx.cars.top("taxi")), own = true}]
	for e: Array in enemies:
		if ctx.cars.get_car(e[0]) and ctx.cars.top(e[0]) > 0:
			list.append({name = e[1], k = ctx.cars.health(e[0]) / ctx.cars.top(e[0]), own = false})
	hud.bars(list)


static func no_bars(ctx: Object) -> void:
	var hud: Node = ctx.game.sys("hud")
	if hud:
		hud.bars([])


func prepare(ctx: Object) -> void:
	var taxi: Object = Drive.splice(ctx)
	if taxi == null:
		return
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
	Drive.go(ctx)
	_pilot = make_pilot(ctx)
	ctx.story.add_child(_pilot)
	for e: Dictionary in ctx.stage.enemies:
		ctx.cars.hold(e.car, false)
		_pilot.hunt(e.car, Logic.enemy_speed(e.speed, ctx.try_n))
		ctx.cars.launch(e.car, ctx.stage.get("launch", {}).get("kmh", 0.0) + 6.0)
	ctx.say(ctx.stage.lines)


func step(dt: float) -> void:
	_since += dt
	if _since < 0.2 or _over:
		return
	var passed := _since
	_since = 0.0
	_elapsed += passed
	var taxi: Object = _ctx.cars.get_car("taxi")
	if taxi == null or _ctx.cars.health("taxi") <= 0:
		_over = true
		_ctx.fail("car_destroyed")
		return
	var rule: Dictionary = _ctx.stage.lost_when
	var early: bool = _elapsed < rule.from_second
	var list := []
	var alive := []
	for e: Dictionary in _ctx.stage.enemies:
		var car: Object = _ctx.cars.get_car(e.car)
		var dead: bool = car == null or _ctx.cars.broken(e.car)
		if not dead:
			alive.append(e)
		list.append({broken = dead, distance = car.global_position.distance_to(taxi.global_position) / U.STUD if car else INF})
	for i in alive.size():
		var e: Dictionary = alive[i]
		var speed: float = Logic.enemy_speed(e.speed, _ctx.try_n) * (EASE if _elapsed > rule.ease_second else 1.0)
		var attacks: bool = alive.size() == 1 or int(_elapsed / TURN) % 2 == i
		_pilot.tune(e.car, speed, 0.0 if attacks else KEEP, early)
	var close: Variant = null # стрелка ведёт к ближней чёрной; потом надо уезжать, и вести некуда
	for e: Dictionary in alive:
		var at: Vector3 = _ctx.cars.get_car(e.car).global_position
		if close == null or at.distance_to(taxi.global_position) < close.distance_to(taxi.global_position):
			close = at
	_ctx.goal(_ctx.text("goal" if early else "goal_late"), close if early else null)
	bars(_ctx, [["black_1", "Чёрная 1"], ["black_2", "Чёрная 2"]])
	_held = Logic.lost(_held, rule.studs, list, passed) if not early else 0.0
	if alive.is_empty() or _held >= rule.seconds:
		_over = true
		_ctx.say(_ctx.stage.lines_end)
		_ctx.done()


func cleanup() -> void:
	no_bars(_ctx)
	if _pilot:
		_pilot.clear()
		_pilot.queue_free()
		_pilot = null
	for e: Dictionary in _ctx.stage.enemies:
		# разбитые после победы остаются стоять, остальные убираются
		if not (_over and _ctx.cars.broken(e.car)) or _ctx.cars.health("taxi") <= 0:
			_ctx.cars.remove(e.car)

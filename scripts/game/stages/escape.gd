extends RefCounted
## Этап escape: чёрные машины таранят по очереди. Разбей обе или оторвись (но не раньше from_second).
## Длиной управляет сама погоня: до from_second отставшие догоняют, после ease_second едут медленнее,
## под конец бросают погоню и тормозят. Дольше end_second (нет в данных: END) засада не идёт.

const Logic := preload("res://scripts/game/drive_logic.gd")
const Pilot := preload("res://scripts/game/pilot.gd")
const Drive := preload("res://scripts/game/stages/drive_to.gd")
const TURN := 9.0 ## с: столько таранит одна, потом другая
const KEEP := 70.0 ## studs: вторая держится сзади
const EASE := 0.62
const END := 58.0 ## с: засада кончается не позже
const GIVE_UP := 7.0 ## с до конца: чёрные бросают погоню и тормозят
const PASS_FAR := 200.0 ## studs: таранящая так отстала, а вторая ближе PASS_NEAR: очередь переходит к ней
const PASS_NEAR := 110.0
const RAM := 20.0 ## км/ч прибавки к тарану по чёрной. Больше: быстрее разбить

var _ctx: Object
var _pilot: Node
var _held := 0.0
var _since := 0.0
var _elapsed := 0.0
var _over := false
var _quit := false ## чёрные бросили погоню
var _attacker := ""
var _turn := 0.0 ## с: сколько ещё таранит она


## место позади/впереди такси на дороге (studs); без графа дорог прямо по курсу
static func ahead_of(ctx: Object, pilot: Node, taxi: Object, studs: float) -> Dictionary:
	var look: Vector3 = -taxi.global_basis.z
	look = Vector3(look.x, 0, look.z).normalized()
	var first := {}
	for shift: float in [0.0, 20.0, -20.0, 40.0, -40.0]: # занято машиной потока: чуть дальше или ближе
		var spot: Vector3 = taxi.global_position / U.STUD + look * (studs + shift)
		var found: Dictionary = pilot.on_road(spot, look)
		if found.is_empty():
			found = {pos = spot - Vector3(0, taxi.height / U.STUD, 0), yaw = atan2(-look.x, -look.z)}
		if pilot.vacant(found.pos):
			return found
		if first.is_empty():
			first = found
	return first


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
	var list := [{name = "Твоя машина", k = ctx.cars.health("taxi") / 100.0, own = true}]
	for e: Array in enemies:
		if ctx.cars.get_car(e[0]):
			list.append({name = e[1], k = ctx.cars.health(e[0]) / 100.0, own = false})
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
			ctx.cars.set_health(e.car, e.health, RAM)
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


## кто таранит сейчас: по очереди, но не та, что далеко отстала. near: имя -> studs до такси
static func next_attacker(now: String, near: Dictionary, turn_over: bool) -> String:
	if near.is_empty():
		return ""
	if not near.has(now):
		return near.keys().reduce(func(a: String, b: String) -> String: return b if near[b] < near[a] else a)
	for other: String in near:
		if other != now and near[other] < PASS_NEAR and (turn_over or near[now] > PASS_FAR):
			return other
	return now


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
	var end: float = rule.get("end_second", END)
	var list := []
	var alive := []
	var near := {}
	for e: Dictionary in _ctx.stage.enemies:
		var car: Object = _ctx.cars.get_car(e.car)
		var dead: bool = car == null or _ctx.cars.broken(e.car)
		var distance: float = car.global_position.distance_to(taxi.global_position) / U.STUD if car else INF
		if not dead:
			alive.append(e)
			near[e.car] = distance
		list.append({broken = dead, distance = distance})
	_turn -= passed
	var next := next_attacker(_attacker, near, _turn <= 0.0)
	if next != _attacker:
		_attacker = next
		_turn = TURN
	if _elapsed > end - GIVE_UP and not _quit:
		_quit = true
		for e: Dictionary in alive:
			_pilot.stop(e.car)
	if not _quit:
		var tired: bool = _elapsed > minf(rule.ease_second, end - GIVE_UP * 2.0)
		for e: Dictionary in alive:
			var speed: float = Logic.enemy_speed(e.speed, _ctx.try_n) * (EASE if tired else 1.0)
			_pilot.tune(e.car, speed, 0.0 if e.car == _attacker else KEEP, early)
	var close: Variant = null # стрелка ведёт к ближней чёрной; потом надо уезжать, и ведёт туда, куда ехали
	for e: Dictionary in alive:
		var at: Vector3 = _ctx.cars.get_car(e.car).global_position
		if close == null or at.distance_to(taxi.global_position) < close.distance_to(taxi.global_position):
			close = at
	var drop: Dictionary = _ctx.places.get_place("drop")
	var onward: Variant = drop.pos * U.STUD if not drop.is_empty() else null
	_ctx.goal(_ctx.text("goal" if early else "goal_late"), close if early else onward)
	bars(_ctx, [["black_1", "Чёрная 1"], ["black_2", "Чёрная 2"]])
	_held = Logic.lost(_held, rule.studs, list, passed) if not early else 0.0
	if alive.is_empty() or _held >= rule.seconds or _elapsed >= end:
		_over = true
		_ctx.say(_ctx.stage.lines_end)
		_ctx.done()


func cleanup() -> void:
	no_bars(_ctx)
	for e: Dictionary in _ctx.stage.enemies:
		var car: Object = _ctx.cars.get_car(e.car)
		# после победы разбитые и те, что на виду, остаются стоять: на глазах не пропадают. Остальные убираются
		var stays: bool = _over and car != null and _ctx.cars.health("taxi") > 0 \
			and (_ctx.cars.broken(e.car) or (_pilot != null and _pilot.seen(car.global_position / U.STUD)))
		if stays:
			car.driver = "" # ручник
		else:
			_ctx.cars.remove(e.car)
	if _pilot:
		_pilot.clear()
		_pilot.queue_free()
		_pilot = null

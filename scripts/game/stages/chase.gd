extends RefCounted
## Этап chase: погоня за красной. 50 %: белый дым, реплика и чёрная машина. 25 %: огонь, едет медленнее.
## После TIRED_FROM мотор красной сдаёт: едет тише, а рядом с такси теряет здоровье. Добить всё равно надо тараном.
## Последний удар: замедление, красная взлетает, белая вспышка, и сразу ролик, где она переворачивается.

const Logic := preload("res://scripts/game/drive_logic.gd")
const Escape := preload("res://scripts/game/stages/escape.gd")
const Drive := preload("res://scripts/game/stages/drive_to.gd")
const Video := preload("res://scripts/game/stages/video.gd")
const Pilot := preload("res://scripts/game/pilot.gd")
const PROF_LEAVES := 60.0 ## с: профессор у drop уходит
const NEAR := 90.0 ## studs: ближе красная едет в полную силу
const FULL := 1.02 ## доля speed из данных в полную силу
const RAM := 25.0 ## км/ч прибавки к тарану по красной. Больше: быстрее разбить
const HELP_RAM := 20.0 ## то же по чёрной
const TIRED_FROM := 55.0 ## с: дальше мотор красной сдаёт, чтобы погоня уложилась в 90 с
const TIRED_FOR := 30.0 ## с: за столько слабеет до TIRED_SLOW
const TIRED_SLOW := 0.55
const TIRED_NEAR := 35.0 ## м: теряет здоровье, только пока такси рядом
const TIRED_HURT := 3.0 ## % здоровья в секунду
const TIRED_LAST := 4.0 ## % остаётся на последний таран
const FAR := 240.0 ## дальше ждёт
const CRAWL := 0.24 ## и ждёт на ходу, чтобы не было видно
const SOON := 8.0 ## с от начала: такси ещё разгоняется, красная не тормозит сильнее SOON_SLOW
const SOON_SLOW := 0.6
const GONE := 250.0 ## м
const GONE_FOR := 10.0
const PIN_FOR := 6.0 ## с: красная зажата игроком и не движется
const PIN_AFTER := 20.0 ## с от начала погони: раньше зажать не считается
const PIN_HURT := 5.0 ## раз в 1.5 с, очки обычной машины (делятся на прочность)
const SLOW := 0.6 ## настоящих секунд замедления
const FLASH := 0.1

var _ctx: Object
var _pilot: Node
var _unhit := Callable()
var _elapsed := 0.0
var _since := 0.0
var _gone := 0.0
var _pin := 0.0
var _pin_at := Vector3.ZERO
var _leave := PROF_LEAVES
var _won := false
var _worn := false ## здоровье уходит само, а не от удара
var _level := 0 ## 0 цела, 1 половина, 2 горит
var _end_at := 0 ## мс: когда вспышка
var _was_scale := 1.0
var _cam: Camera3D
var _white: CanvasLayer


func prepare(ctx: Object) -> void:
	var drop: Dictionary = ctx.places.get_place("drop")
	var taxi: Object = Drive.splice(ctx)
	if taxi == null:
		return
	# профессор остаётся у тротуара лицом к дороге
	if not drop.is_empty() and ctx.crew:
		ctx.crew.put("aziz", ctx.places.offset(drop, 15, 3).pos, ctx.places.offset(drop, 0, 3).pos)
	var target: Dictionary = ctx.stage.target
	var pilot := Escape.make_pilot(ctx)
	var red: Object = ctx.cars.put(target.car, Escape.ahead_of(ctx, pilot, taxi, target.ahead))
	pilot.free()
	if red:
		ctx.cars.set_health(target.car, target.health, RAM)
		ctx.cars.hold(target.car, true)
		if ctx.crew:
			ctx.crew.seat(target.driver, red, true)


func run(ctx: Object) -> void:
	_ctx = ctx
	var target: Dictionary = ctx.stage.target
	if ctx.cars.get_car("taxi") == null or ctx.cars.get_car(target.car) == null or ctx.cars.broken(target.car):
		prepare(ctx)
	Drive.go(ctx)
	_pilot = Escape.make_pilot(ctx)
	ctx.story.add_child(_pilot)
	ctx.cars.hold(target.car, false)
	var line := func(list: Array) -> Array: return list.map(func(p: Array) -> Vector3: return Vector3(p[0], 0.66, p[1]))
	_pilot.track(target.car, target.speed, line.call(ctx.stage.track.lead), line.call(ctx.stage.track.loop))
	ctx.cars.launch(target.car, target.get("kmh", ctx.stage.launch.kmh + 8.0))
	ctx.say(ctx.stage.lines)
	_unhit = ctx.cars.on_hit(_on_hit)


func _on_hit(name_: String, _amount: float) -> void:
	var target: Dictionary = _ctx.stage.target
	if name_ != target.car or _won:
		return
	if not _worn:
		_ctx.cars.sparks(name_)
		_pilot.startle(name_)
	var k: float = _ctx.cars.health(name_) / 100.0
	if k <= 0.0:
		_finale()
		return
	if k <= 0.5 and _level < 1:
		_level = 1
		_ctx.say(_ctx.stage.at_half.lines)
		_help()
	if k <= 0.25 and _level < 2:
		_level = 2
		_ctx.cars.burn(name_, "fire")


func _help() -> void:
	var taxi: Object = _ctx.cars.get_car("taxi")
	if taxi == null:
		return
	for e: Dictionary in _ctx.stage.at_half.enemies:
		if _ctx.cars.put(e.car, Escape.ahead_of(_ctx, _pilot, taxi, -e.behind)):
			_ctx.cars.set_health(e.car, e.health, HELP_RAM)
			_pilot.hunt(e.car, Logic.enemy_speed(e.speed, _ctx.try_n))
			_ctx.cars.launch(e.car, 60.0)


## последний удар
func _finale() -> void:
	_won = true
	var red: Object = _ctx.cars.get_car(_ctx.stage.target.car)
	var taxi: Object = _ctx.cars.get_car("taxi")
	_was_scale = Engine.time_scale
	Engine.time_scale = _was_scale * 0.22
	_end_at = Time.get_ticks_msec() + int(SLOW * 1000)
	if red and not ResourceLoader.exists(Video.path_of("chapter_one")): # ролика нет: дальше всё там, где встала красная. С роликом место такое, как снято
		_ctx.places.set_place("crash", _ctx.places.along(Pilot.load_graph(), red.global_position / U.STUD, red.global_rotation.y))
	if red and taxi:
		var way: Vector3 = red.global_position - taxi.global_position
		way = Vector3(way.x, 0, way.z).normalized()
		var side := way.cross(Vector3.UP)
		red.toss(side * 5.0 + Vector3.UP * 7.5 - red.linear_velocity * 0.2, -red.global_basis.z * 5.0)
		_cam = Camera3D.new()
		_cam.far = 1500.0
		_cam.fov = 50.0
		_cam.process_mode = Node.PROCESS_MODE_ALWAYS
		_ctx.story.add_child(_cam)
		_cam.global_position = _free_spot(red, side, way)
		_cam.look_at(red.global_position + Vector3.UP * 0.8)
		var camera: Node = _ctx.game.sys("camera")
		if camera:
			camera.take(_cam)
		_cam.make_current()
	var hud: Node = _ctx.game.sys("hud")
	if hud:
		hud.hush()
		hud.visible_all(false)


## камера сбоку от красной, не в стене
func _free_spot(red: Node3D, side: Vector3, way: Vector3) -> Vector3:
	var from := red.global_position + Vector3.UP * 1.2
	for dir: Vector3 in [-side + way * 0.9, side + way * 0.9, -way + side * 0.3]:
		var to := from + dir.normalized() * 7.5 + Vector3.UP * 0.2
		var q := PhysicsRayQueryParameters3D.create(from, to, Layers.CAMERA_MASK)
		if red.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			return to
	return from + Vector3.UP * 5.0 - way * 5.0


func _finale_step() -> void:
	var now := Time.get_ticks_msec()
	var red: Object = _ctx.cars.get_car(_ctx.stage.target.car)
	if _cam and red:
		_cam.look_at(red.global_position + Vector3.UP * 0.4)
	if now < _end_at:
		return
	if _white == null:
		_white = CanvasLayer.new()
		_white.layer = 35 # выше ролика: он откроется под вспышкой
		_white.process_mode = Node.PROCESS_MODE_ALWAYS
		var rect := ColorRect.new()
		rect.color = Color.WHITE
		rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_white.add_child(rect)
		_ctx.story.add_child(_white)
		# ролик грузится под вспышкой; гаснет сама, даже если этап уже убран
		var tween := _white.create_tween().set_ignore_time_scale(true)
		tween.tween_interval(FLASH)
		tween.tween_property(rect, "color:a", 0.0, 0.25)
		tween.tween_callback(_white.queue_free)
	elif now >= _end_at + int(FLASH * 1000):
		_end_at = 1 << 60
		_ctx.done()


func step(dt: float) -> void:
	if _won:
		_finale_step()
		return
	if _leave > 0:
		_leave -= dt
		if _leave <= 0 and _ctx.crew and not _ctx.crew.seated("aziz"): # уже снова в такси: не трогаем
			_ctx.crew.remove("aziz")
	_since += dt
	if _since < 0.2:
		return
	var passed := _since
	_elapsed += passed
	_since = 0.0
	var target: Dictionary = _ctx.stage.target
	var taxi: Object = _ctx.cars.get_car("taxi")
	if taxi == null or _ctx.cars.health("taxi") <= 0:
		_ctx.fail("car_destroyed")
		return
	var red: Object = _ctx.cars.get_car(target.car)
	if red == null: # пропала не по вине игрока: этап заново
		_ctx.fail("time")
		return
	_ctx.goal(_ctx.text("goal"), red.global_position)
	Escape.bars(_ctx, [["red", "Красная машина"], ["black_1", "Чёрная машина"]])
	var away: float = red.global_position.distance_to(taxi.global_position)
	_pilot.tune(target.car, _speed(target.speed, away / U.STUD), 0.0, false)
	# зажал её и держит: мотор глохнет, здоровье уходит само. Иначе две машины толкаются в тупике без конца
	if away > 9.0 or red.global_position.distance_to(_pin_at) > 4.0:
		_pin = 0.0
		_pin_at = red.global_position
	_pin += passed
	if _pin > PIN_FOR and _elapsed > PIN_AFTER:
		_pin -= 1.5
		_ctx.cars.hurt(target.car, PIN_HURT)
		if _won:
			return
	if _elapsed > TIRED_FROM and away < TIRED_NEAR:
		var left: float = _ctx.cars.health(target.car) - TIRED_LAST
		if left > 0.0:
			_worn = true
			_ctx.cars.hurt(target.car, minf(TIRED_HURT * passed, left) * red.toughness)
			_worn = false
	_gone = _gone + passed if away > GONE else 0.0
	if _gone >= GONE_FOR:
		_ctx.fail("target_lost")
	elif _elapsed >= _ctx.stage.time:
		_ctx.fail("time")


## игрок рядом: в полную силу; отстал: ждёт; горит или устала: еле едет
func _speed(base: float, away: float) -> float:
	var k := clampf(remap(away, NEAR, FAR, FULL, 0.3), 0.3, FULL)
	if away > FAR: # совсем отстал: почти стоит, пока игрок не догонит
		k = CRAWL
	if _elapsed < SOON:
		k = maxf(k, SOON_SLOW)
	if _level >= 2:
		k *= 0.72
	k *= lerpf(1.0, TIRED_SLOW, clampf((_elapsed - TIRED_FROM) / TIRED_FOR, 0.0, 1.0))
	return Logic.enemy_speed(base, _ctx.try_n) * maxf(k, CRAWL)


func cleanup() -> void:
	if _end_at > 0:
		Engine.time_scale = _was_scale
		var camera: Node = _ctx.game.sys("camera")
		if camera:
			camera.give_back()
	if _cam:
		_cam.queue_free()
		_cam = null
	Escape.no_bars(_ctx)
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
		_ctx.cars.remove(e.car)
	_ctx.cars.remove(target.car) # после победы её заново ставит драка: на улице из ролика

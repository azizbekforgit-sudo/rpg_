extends Node
## Машины главы: такси игрока и чужие, здоровье и удары. Старое: server/Story/StoryCars.
## Чужие ведёт pilot.gd, сесть в них нельзя (мета story_locked). Здоровье своё: у Car только 0..100.

const Logic := preload("res://scripts/game/drive_logic.gd")
const Places := preload("res://scripts/game/places.gd")
const KINDS := {Taxi = "taxi", HillSUV = "hill_suv", CityCar = "city", SportsCoupe = "coupe", PoliceCar = "police", FireEngine = "fire"}
const PARK_BACK := 60.0 ## studs: на столько позади пожарной ждёт своё такси

var game: Game
var parked: Object = null ## своё такси игрока, пока миссия идёт на пожарной
var cars := {} ## name -> {car, health, top, hurt_at, bank, vel, was}

var _defs := {}
var _listeners: Array = []
var _pair_at := {}
var _clock := 0.0
var _since := 0.0
var _seat_left := 0.0
var _seat_wait := 0.0


func init(chapter: Dictionary) -> void:
	_defs = chapter.get("cars", {})


## ставит машину колёсами на place {pos (studs), yaw}; старая с тем же именем убирается
func put(name_: String, place: Dictionary) -> Object:
	var system := game.sys("cars")
	var def: Dictionary = _defs.get(name_, _defs.get(name_.get_slice("_", 0), {})) # police_2 -> police
	if system == null or def.is_empty() or place.is_empty():
		push_warning("[story_cars] не поставить " + name_)
		return null
	var same := get_car(name_)
	if name_ == "taxi" and same and (def.model == "Taxi" or same.kind == KINDS.get(def.model)):
		_shift(same, place)
		return same
	if name_ == "taxi" and same: # нужна другая машина: своя отъезжает назад к обочине и ждёт
		release("taxi")
		_leave_seat(same)
		parked = same
		_set(same, Places.offset(place, 0.0, PARK_BACK))
		same.wake()
	remove(name_)
	var opts := {}
	if def.has("color"):
		opts.color = Color8(int(def.color[0]), int(def.color[1]), int(def.color[2]))
	var car: Object = system.spawn(KINDS.get(def.model, "sedan"), place.pos * U.STUD, place.yaw, opts)
	if name_ != "taxi":
		car.set_meta("story_locked", true)
	_list(name_, car)
	return car


func _list(name_: String, car: Object) -> void:
	car.set_meta("story_car", name_)
	if not car.crashed.is_connected(_crash):
		car.crashed.connect(_crash)
	cars[name_] = {car = car, health = Logic.TAXI_HEALTH, top = Logic.TAXI_HEALTH, hurt_at = 0.0, bank = 0.0, vel = Vector3.ZERO, was = Vector3.ZERO}


## машина игрока становится машиной миссии, стоит где стояла
func adopt(name_: String, car: Object) -> void:
	if car.has_meta("story_locked"):
		car.remove_meta("story_locked")
	_list(name_, car)


func _leave_seat(car: Object) -> void:
	var enter := game.sys("enter")
	if enter and enter.car_of_player() == car:
		enter.eject()


func _set(car: Object, place: Dictionary) -> void:
	car.global_transform = Transform3D(Basis(Vector3.UP, place.yaw), place.pos * U.STUD + Vector3(0, car.height, 0))
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.reset_physics_interpolation()


## та же машина на новом месте, целая. Игрок выходит, как раньше при замене машины
func _shift(car: Object, place: Dictionary) -> void:
	_leave_seat(car)
	_set(car, place)
	_list("taxi", car)
	burn("taxi", "")
	repair("taxi")
	car.wake()


## своё такси игрока встаёт позади пожарной: миссия кончилась здесь
func bring_parked(near: Object) -> void:
	var yaw: float = near.global_rotation.y
	var at: Vector3 = near.global_position / U.STUD - Vector3(0, near.height / U.STUD, 0)
	_set(parked, Places.offset({pos = at, yaw = yaw}, 0.0, PARK_BACK))
	parked.wake()
	parked = null


func get_car(name_: String) -> Object:
	var c: Dictionary = cars.get(name_, {})
	return c.car if not c.is_empty() and is_instance_valid(c.car) else null


func health(name_: String) -> float:
	return cars.get(name_, {}).get("health", 0.0)


func top(name_: String) -> float:
	return cars.get(name_, {}).get("top", 0.0)


func broken(name_: String) -> bool:
	return cars.has(name_) and cars[name_].health <= 0


## здоровье из этапа (враги 90, 170, 70); такси остаётся 100
func set_health(name_: String, value: float) -> void:
	if cars.has(name_):
		cars[name_].top = value
		_apply(name_, value)


func repair(name_: String) -> void:
	if cars.has(name_):
		_apply(name_, cars[name_].top)
		var car := get_car(name_)
		if car and car.has_method("repair"):
			car.repair()


func wreck(name_: String) -> void:
	_apply(name_, 0.0)


## вернуть функцию отписки
func on_hit(fn: Callable) -> Callable:
	_listeners.append(fn)
	return func() -> void: _listeners.erase(fn)


## до run враги не двигаются
func hold(name_: String, on: bool) -> void:
	var car := get_car(name_)
	if car == null:
		return
	if on:
		car.driver = ""
		car.freeze = true
	else:
		car.wake()


## переставить ту же машину (здоровье остаётся). Только чужие
func move(name_: String, place: Dictionary) -> void:
	var car := get_car(name_)
	if car == null or name_ == "taxi" or place.is_empty():
		return
	_set(car, place)
	car.wake()


## склейка с роликом: машина уже едет. Звать, когда ролик кончился
func launch(name_: String, kmh: float) -> void:
	var car := get_car(name_)
	if car == null or broken(name_):
		return
	car.wake()
	car.linear_velocity = -car.global_basis.z * kmh / 3.6
	car.angular_velocity = Vector3.ZERO


## отдать машину городу: главе она больше не нужна
func release(name_: String) -> void:
	var car := get_car(name_)
	cars.erase(name_)
	if car:
		if car.has_meta("story_car"):
			car.remove_meta("story_car")
		for child: String in ["StorySmoke", "StoryFire"]:
			var node: Node = car.get_node_or_null(child)
			if node:
				node.queue_free()
		if car.crashed.is_connected(_crash):
			car.crashed.disconnect(_crash)


## вспышка искр из места удара
func sparks(name_: String) -> void:
	var car := get_car(name_)
	if not car is Node3D:
		return
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = 40
	p.lifetime = 0.7
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 8.0
	p.position = Vector3(0, 0.3, car.half.z if "half" in car else 2.0)
	var bit := BoxMesh.new()
	bit.size = Vector3(0.05, 0.05, 0.16)
	bit.material = _glow(Color(1.0, 0.75, 0.25))
	p.mesh = bit
	p.finished.connect(p.queue_free)
	car.add_child(p)
	p.restart()


## дым и огонь из капота: "" убрать, "smoke", "fire"
func burn(name_: String, what: String) -> void:
	var car := get_car(name_)
	if not car is Node3D:
		return
	var old: Node = car.get_node_or_null("StoryFire")
	if old:
		old.name = "Old"
		old.queue_free()
	if what == "":
		return
	var root := Node3D.new()
	root.name = "StoryFire"
	root.position = Vector3(0, 0.45, -(car.half.z if "half" in car else 2.0) * 0.72)
	car.add_child(root)
	root.add_child(_puffs(Color(0.12, 0.12, 0.13, 0.55), 22, 2.2, 0.55, 2.2, false))
	if what == "fire":
		root.add_child(_puffs(Color(1.0, 0.55, 0.12, 0.85), 26, 0.6, 0.34, 2.6, true))
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.6, 0.25)
		light.omni_range = 7.0
		light.light_energy = 2.0
		root.add_child(light)


static func _glow(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return mat


## клубы: дым или пламя из шариков. Берут и пожар, и казан
static func _puffs(color: Color, amount: int, life: float, size: float, rise: float, shrink: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.gravity = Vector3(0, rise, 0)
	p.direction = Vector3.UP
	p.spread = 25.0
	p.initial_velocity_min = 0.4
	p.initial_velocity_max = 1.4
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = size * 0.8
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.2
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1.0 if shrink else 0.4))
	curve.add_point(Vector2(1, 0.1 if shrink else 1.6))
	curve.max_value = 2.0
	p.scale_amount_curve = curve
	var ball := SphereMesh.new()
	ball.radius = size
	ball.height = size * 2.0
	ball.radial_segments = 8
	ball.rings = 4
	ball.material = _glow(color)
	p.mesh = ball
	return p


func player_in_taxi() -> bool:
	var enter := game.sys("enter")
	var taxi := get_car("taxi")
	return taxi != null and enter != null and enter.car_of_player() == taxi


## такси для этапа: на повторе с того же места, иначе как есть; нет машины: ставим у start.
## fixed: этап всегда ставит такси сюда. Игрок за рулём
func ready_taxi(ctx: Object, fixed := {}) -> Object:
	var key: String = "at_" + ctx.stage.id
	var saved: Dictionary = ctx.places.get_place(key)
	var at: Dictionary = saved if ctx.try_n > 1 and fixed.is_empty() else fixed # точное место из данных важнее запомненного
	if at.is_empty() and get_car("taxi") == null:
		var from: Dictionary = saved if not saved.is_empty() else ctx.places.get_place("start")
		at = ctx.places.offset(from, 5.5, 0.0)
	if not at.is_empty():
		put("taxi", at)
	if get_car("taxi") == null:
		return null
	repair("taxi")
	_seat_left = 5.0 # игрок может ещё не стоять на ногах
	_seat_wait = 0.0
	return get_car("taxi")


## место старта этапа запоминается с первой попытки
func remember(ctx: Object) -> void:
	var key: String = "at_" + ctx.stage.id
	var taxi := get_car("taxi")
	if taxi and ctx.places.get_place(key).is_empty():
		var yaw: float = taxi.global_rotation.y
		ctx.places.set_place(key, {pos = taxi.global_position / U.STUD - Vector3(0, taxi.height / U.STUD, 0), yaw = yaw})


func remove(name_: String) -> void:
	if not cars.has(name_):
		return
	var car := get_car(name_)
	cars.erase(name_)
	if car == null:
		return
	var enter := game.sys("enter")
	if enter and enter.car_of_player() == car:
		enter.eject() # сразу, без двери: машину сейчас уберут
	var system := game.sys("cars")
	if system:
		system.remove(car)


func clear() -> void:
	for name_: String in cars.keys():
		remove(name_)
	_listeners.clear()
	_seat_left = 0.0


func _apply(name_: String, value: float) -> void:
	if not cars.has(name_):
		return
	var c: Dictionary = cars[name_]
	c.health = clampf(value, 0.0, c.top)
	_smoke(c.car, c.health <= 0)
	if c.health <= 0 and is_instance_valid(c.car) and name_ != "taxi":
		c.car.driver = "" # встала на ручник


func _smoke(car: Object, on: bool) -> void:
	if not (car is Node3D) or not is_instance_valid(car):
		return
	var old: Node = car.get_node_or_null("StorySmoke")
	if not on:
		if old:
			old.queue_free()
		return
	if old:
		return
	var smoke := CPUParticles3D.new()
	smoke.name = "StorySmoke"
	smoke.amount = 16
	smoke.lifetime = 2.0
	smoke.gravity = Vector3(0, 1.5, 0)
	smoke.scale_amount_min = 0.5
	smoke.scale_amount_max = 1.2
	var ball := SphereMesh.new()
	ball.radius = 0.35
	ball.height = 0.7
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.16, 0.16, 0.16, 0.5)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ball.material = mat
	smoke.mesh = ball
	car.add_child(smoke)


func _damage(name_: String, amount: float) -> void:
	if health(name_) <= 0 or amount <= 0:
		return
	cars[name_].hurt_at = _clock
	cars[name_].bank = 0.0
	_apply(name_, health(name_) - amount)
	for fn: Callable in _listeners.duplicate():
		fn.call(name_, amount)


func _name_of(car: Variant) -> String:
	for name_: String in cars:
		if is_same(cars[name_].car, car):
			return name_
	return ""


## car.crashed(car, other, zone, dv): dv в м/с
func _crash(car: Object, other: Object, _zone: String, dv: float) -> void:
	var mine := _name_of(car)
	var theirs := _name_of(other)
	if mine == "" or (mine != "taxi" and theirs != "taxi") or not cars.has("taxi"):
		return # враги друг о друга и о город не бьются
	var enemy := theirs if mine == "taxi" else mine
	var key := enemy if enemy != "" else "world"
	if _clock - _pair_at.get(key, -INF) < Logic.HIT_WAIT:
		return
	_pair_at[key] = _clock
	var hard := dv / U.STUD
	if enemy == "":
		_damage("taxi", Logic.wall_damage(hard))
		return
	var taxi: Object = cars.taxi.car
	var way: Vector3 = cars[enemy].car.position - taxi.position
	way = way.normalized() if way.length() > 0.03 else Vector3.BACK
	var rammed := Logic.player_rammed(cars.taxi.was.dot(way), -cars[enemy].was.dot(way))
	var parts: Array = Logic.car_damage(rammed, hard)
	_damage(enemy, parts[0])
	_damage("taxi", parts[1])


func step(dt: float) -> void:
	_clock += dt
	_since += dt
	if _since >= 0.1: # скорость сейчас и ~0.1 с назад: после удара она уже другая
		_since = 0.0
		for name_: String in cars:
			var car := get_car(name_)
			if car:
				cars[name_].was = cars[name_].vel
				cars[name_].vel = car.linear_velocity
	if cars.has("taxi"):
		var c: Dictionary = cars.taxi
		var healed: Array = Logic.mend(c.health, c.top, _clock - c.hurt_at, c.bank, dt)
		c.bank = healed[1]
		if healed[0] != c.health:
			_apply("taxi", healed[0])
	if _seat_left > 0:
		_seat_left -= dt
		_seat_wait -= dt
		var enter := game.sys("enter")
		if player_in_taxi():
			_seat_left = 0.0
		elif enter and get_car("taxi") and _seat_wait <= 0:
			_seat_wait = 0.5
			enter.put(get_car("taxi"))


func _physics_process(dt: float) -> void:
	step(dt)

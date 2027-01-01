extends Node
## Машины главы: такси игрока и чужие: кто есть кто, где стоят, насколько крепкие. Старое: server/Story/StoryCars.
## Чужие ведёт pilot.gd, сесть в них нельзя (мета story_locked). Здоровье и дым у самой машины (car.gd).

const Places := preload("res://scripts/game/places.gd")
const KINDS := {Taxi = "taxi", HillSUV = "hill_suv", CityCar = "city", SportsCoupe = "coupe", PoliceCar = "police", FireEngine = "fire"}
const HERE := 3.0 ## м: машина уже стоит там, куда её ставят
const PARK_BACK := 60.0 ## studs: на столько позади пожарной ждёт своё такси

## враги в данных крепкие по-старому (120, 200, 420). Прочность машины: число / 100 * ENEMY_TOUGH
const ENEMY_TOUGH := 0.2 ## больше: дольше разбивать
const TAXI_TOUGH := 2.5 ## такси в миссии крепче обычной машины во столько раз

var game: Game
var parked: Object = null ## своё такси игрока, пока миссия идёт на пожарной
var cars := {} ## name -> {car, health: сколько было до удара}

var _defs := {}
var _listeners: Array = []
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
		_put(same, Places.offset(place, 0.0, PARK_BACK))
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
	if not car.health_changed.is_connected(_on_health):
		car.health_changed.connect(_on_health)
	car.toughness = TAXI_TOUGH if name_ == "taxi" else 1.0
	car.only_player = name_ != "taxi" # враги друг о друга и о город не бьются
	cars[name_] = {car = car, health = car.health}


## машина игрока становится машиной миссии, стоит где стояла
func adopt(name_: String, car: Object) -> void:
	if car.has_meta("story_locked"):
		car.remove_meta("story_locked")
	_list(name_, car)


func _leave_seat(car: Object) -> void:
	var enter := game.sys("enter")
	if enter and enter.car_of_player() == car:
		enter.eject()


func _put(car: Object, place: Dictionary) -> void:
	car.place(Transform3D(Basis(Vector3.UP, place.yaw), place.pos * U.STUD + Vector3(0, car.height, 0)))


## та же машина на новом месте, целая. Игрок выходит, как раньше при замене машины
func _shift(car: Object, place: Dictionary) -> void:
	var enter := game.sys("enter")
	if not (enter and enter.car_of_player() == car and car.global_position.distance_to(place.pos * U.STUD) < HERE): # уже сидит в ней на этом месте: не дёргаем
		_leave_seat(car)
		_put(car, place)
	_list("taxi", car)
	burn("taxi", "")
	repair("taxi")
	car.wake()


## своё такси игрока встаёт позади пожарной: миссия кончилась здесь
func bring_parked(near: Object) -> void:
	var yaw: float = near.global_rotation.y
	var at: Vector3 = near.global_position / U.STUD - Vector3(0, near.height / U.STUD, 0)
	_put(parked, Places.offset({pos = at, yaw = yaw}, 0.0, PARK_BACK))
	parked.wake()
	parked = null


func get_car(name_: String) -> Object:
	var c: Dictionary = cars.get(name_, {})
	return c.car if not c.is_empty() and is_instance_valid(c.car) else null


## 0..100, у всех машин одинаково; нет машины: 0
func health(name_: String) -> float:
	var car := get_car(name_)
	return car.health if car else 0.0


func broken(name_: String) -> bool:
	return cars.has(name_) and health(name_) <= 0.0


## крепость врага из этапа (120, 200, 420): машина целая, но урон делится на прочность.
## ram: сколько км/ч прибавить к каждому тарану игрока
func set_health(name_: String, value: float, ram := 0.0) -> void:
	var car := get_car(name_)
	if car:
		car.toughness = value / 100.0 * ENEMY_TOUGH
		car.ram = ram
		car.repair()


func repair(name_: String) -> void:
	var car := get_car(name_)
	if car:
		car.repair()


func wreck(name_: String) -> void:
	hurt(name_, INF)


## урон не от удара: amount в очках обычной машины, делится на прочность
func hurt(name_: String, amount: float) -> void:
	var car := get_car(name_)
	if car:
		car.hurt(amount)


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
		car.halt()
	else:
		car.wake()


## переставить ту же машину (здоровье остаётся). Только чужие
func move(name_: String, place: Dictionary) -> void:
	var car := get_car(name_)
	if car == null or name_ == "taxi" or place.is_empty():
		return
	_put(car, place)
	car.wake()


## склейка с роликом: машина уже едет. Звать, когда ролик кончился
func launch(name_: String, kmh: float) -> void:
	var car := get_car(name_)
	if car == null or broken(name_):
		return
	car.launch(kmh)


## отдать машину городу: главе она больше не нужна
func release(name_: String) -> void:
	var car := get_car(name_)
	cars.erase(name_)
	if car:
		if car.has_meta("story_car"):
			car.remove_meta("story_car")
		_douse(car)
		car.toughness = 1.0
		car.ram = 0.0
		car.only_player = false
		if car.health_changed.is_connected(_on_health):
			car.health_changed.disconnect(_on_health)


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
	bit.material = CarExtras.glow(Color(1.0, 0.75, 0.25))
	p.mesh = bit
	p.finished.connect(p.queue_free)
	car.add_child(p)
	p.restart()


func _douse(car: Object) -> void:
	car.ask_smoke(0)
	var old: Node = car.get_node_or_null("StoryFire")
	if old:
		old.name = "Old"
		old.queue_free()


## по сюжету, при любом здоровье: "" убрать, "smoke" чёрный дым самой машины, "fire" ещё и огонь
func burn(name_: String, what: String) -> void:
	var car := get_car(name_)
	if not car is Node3D:
		return
	_douse(car)
	if what == "":
		return
	car.ask_smoke(2)
	if what != "fire":
		return
	var root := Node3D.new()
	root.name = "StoryFire"
	root.position = Vector3(0, 0.45, -(car.half.z if "half" in car else 2.0) * 0.72)
	car.add_child(root)
	root.add_child(CarExtras.puffs(Color(1.0, 0.55, 0.12, 0.85), 26, 0.6, 0.34, 2.6, true))
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.25)
	light.omni_range = 7.0
	light.light_energy = 2.0
	root.add_child(light)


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


func _name_of(car: Variant) -> String:
	for name_: String in cars:
		if is_same(cars[name_].car, car):
			return name_
	return ""


## car.health_changed: сообщить этапу об уроне, разбитого врага остановить
func _on_health(car: Object, now: float) -> void:
	var name_ := _name_of(car)
	if name_ == "":
		return
	var lost: float = cars[name_].health - now
	cars[name_].health = now
	if now <= 0.0 and name_ != "taxi":
		car.driver = "" # встала на ручник
	if lost > 0.0:
		for fn: Callable in _listeners.duplicate():
			fn.call(name_, lost)


func step(dt: float) -> void:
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

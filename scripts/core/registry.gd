extends Node
## Единственный список машин: поток, стоящие, полиция, сюжет. Метры и м/с.
## Хозяева самих машин остаются прежними: копии ведёт traffic.gd, настоящие лежат в cars.gd. Здесь только общий вид на них.
## Запись: {id, real, car, pos, vel, look, half, driver, kind}. real = false: копия потока (car заморожена, её ведёт поток).
## Записи живут один шаг физики: не хранить, запоминать id и брать запись снова через get_one(id).

var game: Game
var _list: Array = []
var _made := -1 ## шаг физики, на котором собран список
var _cars_seen := -1
var _became := {} ## номер копии -> Car, которой она стала


func all() -> Array:
	var cars := game.sys("cars")
	var count: int = cars.all.size() if cars else 0
	var now := Engine.get_physics_frames()
	if now != _made or count != _cars_seen:
		_made = now
		_cars_seen = count
		_collect(cars)
	return _list


## ближе r метров от pos, по расстоянию до середины кузова
func near(pos: Vector3, r: float) -> Array:
	return all().filter(func(e: Dictionary) -> bool: return pos.distance_squared_to(e.pos) <= r * r)


## запись по номеру; {} если машины больше нет. Номер копии годится и после того, как она стала настоящей
func get_one(id: int) -> Dictionary:
	if _became.has(id):
		var now: Variant = _became[id]
		if not is_instance_valid(now):
			_became.erase(id)
			return {}
		id = (now as Car).get_instance_id()
	for e: Dictionary in all():
		if e.id == id:
			return e
	return {}


## копию потока делает настоящей машиной; настоящую отдаёт как есть; null: такой нет
func make_real(id: int) -> Car:
	var e := get_one(id)
	if e.is_empty():
		return null
	if e.real:
		return e.car
	return game.sys("traffic").promote(id)


## состав машин сменился посреди шага: traffic.gd зовёт сам
func changed() -> void:
	_made = -1


## копия id стала настоящей: traffic.gd зовёт сам
func became(id: int, car: Car) -> void:
	_became[id] = car
	_made = -1


## настоящая машина снова едет в потоке под номером id: traffic.gd зовёт сам
func returned(id: int) -> void:
	_became.erase(id)
	_made = -1


func _collect(cars: Node) -> void:
	_list = []
	if cars:
		for car: Variant in cars.all:
			if is_instance_valid(car) and car.is_inside_tree() and not car.is_queued_for_deletion():
				_list.append({id = car.get_instance_id(), real = true, car = car, pos = car.global_position,
					vel = Vector3.ZERO if car.freeze else car.linear_velocity, look = -car.global_basis.z,
					half = car.half, driver = car.driver, kind = car.kind})
	var traffic := game.sys("traffic")
	if traffic:
		_list.append_array(traffic.copies())
	for id: int in _became.keys():
		if not is_instance_valid(_became[id]):
			_became.erase(id)

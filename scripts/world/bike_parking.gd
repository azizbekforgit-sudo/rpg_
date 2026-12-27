extends Node3D
## Велики, скутеры, самокаты и скейты стоят по городу по assets/data/bike_spots.json (PLAN.md, пункт 50).
## Система "bike_parking". Взятый с места больше не наш: место пустое, новый
## появится, когда игрока не было рядом 5 минут. Брошенный далеко убираем, кроме своего (метка "mine", A3).

const DATA := "res://assets/data/bike_spots.json"
const SHOW := 90.0 ## м
const MOST := {pc = 14, phone = 6}
const REFILL := 300.0 ## с без игрока рядом
const MOVED := 1.5 ## м: уехал или отлетел от места
const DROP := 200.0 ## м: брошенный дальше этого убираем
const GROUNDED := 55.0 ## м: ближе земля точно есть, ставим по лучу
const ROAD := 0.17 ## м: высота, пока под великом ещё нет столкновений
const STEP := 0.5 ## с между проверками

var game: Game
var _spots: Array = [] ## {kind, x, z, yaw, color, node, empty, away, grounded}
var _loose: Array = [] ## взятые с мест
var _queue: Array = [] ## номера в _spots, ближние первыми
var _wait := 0.0


func start() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA)) if FileAccess.file_exists(DATA) else null
	if not data is Array:
		return
	for row: Array in data:
		var spot := {kind = str(row[0]), x = float(row[1]), z = float(row[2]), yaw = float(row[3]),
			color = 0, node = null, empty = false, away = 0.0, grounded = false}
		spot.color = _pick(spot)
		_spots.append(spot)
	var city: City = game.sys("city")
	if city and not game.is_ready: # модель велосипеда читаем на экране загрузки
		city.warm.append(func() -> void: load("res://assets/props/new/velosiped.glb"))


## номер цвета, которого меньше всего среди соседей того же вида
func _pick(spot: Dictionary) -> int:
	var count := BikeColors.palette(spot.kind).size()
	var used := []
	used.resize(count)
	used.fill(0.0)
	for other: Dictionary in _spots:
		if other.kind != spot.kind:
			continue
		var d := Vector2(spot.x - other.x, spot.z - other.z).length()
		if d < SHOW * 2.0:
			used[other.color] += 1.0 / maxf(d, 1.0)
	var best := _spots.size() % count
	for i in count:
		var c := (_spots.size() + i) % count
		if used[c] < used[best]:
			best = c
	return best


func _process(dt: float) -> void:
	if _spots.is_empty() or game.focus() == null:
		return
	_wait -= dt
	if _wait <= 0.0:
		_wait = STEP
		var at := game.focus().global_position
		_watch(at)
		_plan(at)
	if not _queue.is_empty(): # по одному за кадр
		var i: int = _queue.pop_front()
		if _spots[i].node == null and not _spots[i].empty:
			_make(i)


## взятые с мест, пустые места и брошенные далеко
func _watch(at: Vector3) -> void:
	var here := Vector2(at.x, at.z)
	for s: Dictionary in _spots:
		if s.node != null:
			if not is_instance_valid(s.node):
				_take(s)
			else:
				var bike: Bike = s.node
				var off := Vector2(bike.global_position.x - s.x, bike.global_position.z - s.z).length()
				if bike.rider != null or off > MOVED:
					_loose.append(bike)
					_take(s)
		if s.empty:
			s.away = 0.0 if here.distance_to(Vector2(s.x, s.z)) < SHOW else s.away + STEP
			if s.away >= REFILL:
				s.empty = false
	for i in range(_loose.size() - 1, -1, -1):
		if not is_instance_valid(_loose[i]):
			_loose.remove_at(i)
			continue
		var bike: Bike = _loose[i]
		if bike.rider == null and not bike.has_meta("mine") and bike != game.focus() \
				and bike.global_position.distance_to(at) > DROP:
			bike.queue_free()
			_loose.remove_at(i)


func _take(s: Dictionary) -> void:
	s.node = null
	s.empty = true
	s.away = 0.0


func _plan(at: Vector3) -> void:
	var here := Vector2(at.x, at.z)
	var near := []
	for i in _spots.size():
		var s: Dictionary = _spots[i]
		var d := here.distance_to(Vector2(s.x, s.z))
		if d < SHOW and not s.empty:
			near.append([d, i])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var want := {}
	for row: Array in near.slice(0, MOST[game.quality]):
		want[row[1]] = row[0]
	_queue = []
	for i in _spots.size():
		var s: Dictionary = _spots[i]
		if s.node != null and not want.has(i):
			s.node.queue_free()
			s.node = null
		elif s.node != null and not s.grounded and want[i] < GROUNDED:
			_ground(s)
	for row: Array in near.slice(0, MOST[game.quality]): # уже по расстоянию
		if _spots[row[1]].node == null:
			_queue.append(row[1])


func _make(i: int) -> void:
	var s: Dictionary = _spots[i]
	var color := BikeColors.of(s.kind, s.color)
	var bike := Bike.create(s.kind, color)
	bike.set_meta("color", color) # переживает сохранение
	bike.set_meta("deco", i) # узор скейта тоже
	BikeColors.decorate(bike, i)
	bike.position = Vector3(s.x, ROAD, s.z)
	bike.rotation.y = s.yaw
	for mesh: Node in bike.find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).visibility_range_end = SHOW + 10.0
	add_child(bike)
	s.node = bike
	_ground(s)


func _ground(s: Dictionary) -> void:
	var query := PhysicsRayQueryParameters3D.create(Vector3(s.x, 3.0, s.z), Vector3(s.x, -3.0, s.z), Layers.CITY)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	s.grounded = not hit.is_empty()
	(s.node as Bike).position.y = hit.position.y if s.grounded else ROAD

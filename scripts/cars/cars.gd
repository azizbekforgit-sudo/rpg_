extends Node3D
## Все машины игры. Стоянки у мест города и возврат брошенных: CarSpawnService.luau. Свою машину игрока ставит garage.gd.

const RoadGraph := preload("res://scripts/cars/road_graph.gd")
const GAP := 6.0 ## studs: зазор, чтобы открывались двери

## стоянки новых машин у мест из new_places.json
const LOTS := {"Вокзал": ["oila_sedani", "miniven"], "Центральный базар": ["furgoncha", "eski_sedan"],
	"Гостиница «Навои»": ["biznes_sedan", "elektro"], "Гостиница у озера": ["kupe_krossover", "sport_sedan"],
	"Горный университет": ["quticha", "kichik_xetchbek"], "Стадион": ["oila_jipi", "krossover"],
	"Детский театр": ["yumaloq_sedan", "universal"], "Управление комбината": ["xetchbek"]}
const Colors := preload("res://scripts/cars/car_colors.gd")
const LOT_NEAR := 55.0 ## м: ближе столкновения города уже есть (City.solid)
const SUNK := -15.0 ## м: ниже этого провалился под карту

var lots := {} ## место -> Vector3, пока машины не поставлены
var _look := 0.0
var game: Game
var all: Array[Car] = []
var _homes := {} ## Car -> {xform: Transform3D, idle: float}
var _tick := 0.0


func start() -> void:
	if not game.is_ready:
		await game.started
	await get_tree().physics_frame
	await get_tree().physics_frame
	var places: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/new_places.json"))
	for place: String in LOTS:
		lots[place] = Vector3(places[place].x, 1.0, places[place].z)


## pos: точка на дороге, yaw: 0 смотрит в -Z. opts.color: цвет кузова
func spawn(kind: String, pos: Vector3, yaw: float, opts := {}) -> Car:
	var car := Car.create(kind, opts.get("color"))
	car.transform = Transform3D(Basis(Vector3.UP, yaw), pos + Vector3(0, car.height, 0))
	add_child(car)
	all.append(car)
	return car


func remove(car: Car) -> void:
	all.erase(car)
	_homes.erase(car)
	car.queue_free()


## машину забирает поток: узел тот же, в списке её больше нет
func release(car: Car) -> void:
	all.erase(car)
	_homes.erase(car)
	remove_child(car)


## подсказка E: крышка, борт, ящик ближайшей машины
func ask(pos: Vector3) -> Dictionary:
	var best := {}
	for car in all:
		if car.global_position.distance_to(pos) < car.half.z + 2.0:
			var a := car.extras.ask(pos)
			if not a.is_empty() and (best.is_empty() or a.dist < best.dist):
				best = a
	return best


func nearest(pos: Vector3, r: float) -> Car:
	var best: Car = null
	for car in all:
		var d := car.global_position.distance_to(pos)
		if d < r:
			r = d
			best = car
	return best


## поставить машины на стоянки рядом с игроком
func fill_lots(pos: Vector3) -> void:
	for place: String in lots.keys():
		var base: Vector3 = lots[place]
		if Vector2(pos.x - base.x, pos.z - base.z).length() > LOT_NEAR:
			continue
		var spots := _find_lot(base, LOTS[place])
		for kind: String in spots:
			var colour: Variant = Colors.of(kind, hash(place + kind))
			var car := spawn(kind, spots[kind][0], spots[kind][1], {color = colour})
			_homes[car] = {xform = car.transform, idle = 0.0}
		if not spots.is_empty():
			lots.erase(place)


## свободное ровное место под открытым небом и не на дороге
func _find_lot(base: Vector3, row: Array) -> Dictionary:
	for distance in range(6, 33, 4):
		for step in 12:
			var a := deg_to_rad(step * 30.0)
			var away := Vector3(cos(a), 0, sin(a))
			var found := _try_row(row, base + away * distance, away)
			if not found.is_empty() and found.values().all(func(s: Array) -> bool: return _open(s[0])):
				return found
	return {}


func _open(at: Vector3) -> bool:
	var road := RoadGraph.nearest_link(at / U.STUD)
	if not road.is_empty() and road.dist < RoadGraph.links[road.link].w / 2.0 + 10.0:
		return false
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 30.0, at + Vector3.DOWN, Layers.SOLID_MASK)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return not hit.is_empty() and absf(hit.position.y - at.y) < 0.3


func _try_row(row: Array, front: Vector3, away: Vector3) -> Dictionary:
	var right := away.cross(Vector3.UP)
	var width := -GAP
	for k: String in row:
		width += Car.parts(k).chassis[0] + GAP
	var x := -width / 2.0
	var result := {}
	for k: String in row:
		var size := Car.vec(Car.parts(k).chassis) * U.STUD
		var mid := front + right * (x * U.STUD + size.x / 2) + away * (size.z / 2)
		x += size.x / U.STUD + GAP
		var low := INF
		var high := -INF
		for dx: float in [-0.45, 0.45]:
			for dz: float in [-0.45, 0.0, 0.45]:
				var y: Variant = _ground(mid + right * (size.x * dx) + away * (size.z * dz))
				if y == null:
					return {}
				low = minf(low, y)
				high = maxf(high, y)
		if high - low > 0.5 * U.STUD:
			return {}
		var dir := -away
		var yaw := atan2(-dir.x, -dir.z)
		var box := BoxShape3D.new()
		box.size = Vector3(size.x, 2.0, size.z)
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = box
		q.collision_mask = Layers.SOLID_MASK
		q.transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(mid.x, high + 0.3 + box.size.y / 2, mid.z))
		if not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
			return {}
		result[k] = [Vector3(mid.x, high, mid.z), yaw]
	return result


## свободное место у правого края дороги рядом с base (м): {pos, yaw} или {}. Сюда салон выкатывает машину
func road_spot(base: Vector3, kind: String) -> Dictionary:
	var near := RoadGraph.nearest_link(base / U.STUD)
	if near.is_empty():
		return {}
	var l: Dictionary = RoadGraph.links[near.link]
	var size := Car.vec(Car.parts(kind).chassis) * U.STUD
	var best := {}
	var best_d := INF
	for dir: int in [1, -1]:
		var lanes := RoadGraph.lane_count(near.link, dir)
		if lanes == 0:
			continue
		for i in range(-4, 5):
			var t := clampf((near.t if dir > 0 else 1.0 - near.t) + i * 24.0 / l.len, 0.02, 0.98)
			var lane: Array = RoadGraph.lane_point(near.link, dir * lanes, t)
			var at: Vector3 = lane[0] * U.STUD
			var y: Variant = _ground(at)
			var d := at.distance_to(base)
			if y == null or d >= best_d:
				continue
			at.y = y
			var yaw := atan2(-lane[1].x, -lane[1].z)
			if _free(at, yaw, size):
				best = {pos = at, yaw = yaw}
				best_d = d
	return best


func _free(at: Vector3, yaw: float, size: Vector3) -> bool:
	var registry := game.sys("registry")
	if registry and not registry.near(at, size.z / 2 + 3.0).is_empty():
		return false
	var box := BoxShape3D.new()
	box.size = Vector3(size.x, 1.4, size.z)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.collision_mask = Layers.SOLID_MASK
	q.transform = Transform3D(Basis(Vector3.UP, yaw), at + Vector3.UP * 1.1)
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _ground(at: Vector3) -> Variant:
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 12 * U.STUD, at + Vector3.DOWN * 28 * U.STUD, Layers.CITY)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position.y if hit else null


## брошенность раз в 10 с: уехала дальше 300 studs или лежит на боку пустая; 300 с и домой
static func idle_step(idle: float, lost: bool, used: bool, distance: float, up_y: float) -> Array:
	var next := idle + 10.0 if not lost and not used and (distance > 300.0 or up_y < 0.5) else 0.0
	return [next, lost or next > 300.0]


## ближайшее место на дороге у pos (м): {pos, yaw}; {} если дорог нет
static func road_under(pos: Vector3) -> Dictionary:
	var at := pos / U.STUD
	var near := RoadGraph.nearest_link(at)
	if near.is_empty(): # далеко за краем карты: ближайший узел из всех
		var best := 0
		for i in range(1, RoadGraph.nodes.size()):
			if not RoadGraph.nodes[i].links.is_empty() and (best == 0 or RoadGraph.nodes[i].pos.distance_squared_to(at) < RoadGraph.nodes[best].pos.distance_squared_to(at)):
				best = i
		if best == 0:
			return {}
		near = RoadGraph.nearest_link(RoadGraph.nodes[best].pos)
	var dir := 1 if RoadGraph.lane_count(near.link, 1) > 0 else -1
	var lane: Array = RoadGraph.lane_point(near.link, dir, clampf(near.t if dir > 0 else 1.0 - near.t, 0.05, 0.95))
	return {pos = lane[0] * U.STUD + Vector3.UP * 0.3, yaw = atan2(-lane[1].x, -lane[1].z)}


## провалились под карту (край, ещё не готовый район): машины и пешего игрока на ближайшую дорогу
func _rescue() -> void:
	for car in all:
		if car.global_position.y >= SUNK:
			continue
		if _homes.has(car) and car.driver == "":
			car.halt()
			car.place(_homes[car].xform)
			continue
		var road := road_under(car.global_position)
		if not road.is_empty():
			car.place(Transform3D(Basis(Vector3.UP, road.yaw), road.pos + Vector3(0, car.height, 0)))
	var player := game.sys("player") as Node3D
	var enter := game.sys("enter")
	if player == null or player.global_position.y >= SUNK or (enter and (enter.car_of_player() != null or enter.heli_of_player() != null)):
		return
	var spot := road_under(player.global_position)
	player.teleport(spot.pos + Vector3.UP if not spot.is_empty() else game.spawn_point(), spot.get("yaw", 0.0))


func _physics_process(dt: float) -> void:
	_rescue()
	_tick += dt
	_look += dt
	if _look > 1.0 and not lots.is_empty():
		_look = 0.0
		fill_lots(game.focus().global_position)
	if _tick < 10.0:
		return
	_tick = 0.0
	for car: Car in _homes:
		var home: Dictionary = _homes[car]
		var lost := car.global_position.y < -50.0
		var step := idle_step(home.idle, lost, car.driver != "",
			car.global_position.distance_to(home.xform.origin) / U.STUD, car.global_basis.y.y)
		home.idle = step[0]
		if step[1] and nearest(home.xform.origin, car.half.z) in [null, car]:
			car.halt()
			car.place(home.xform)
			car.repair()
			home.idle = 0.0

extends Node3D
## Все машины игры. Ряд у старта и возврат брошенных: CarSpawnService.luau.

const RoadGraph := preload("res://scripts/cars/road_graph.gd")
const GAP := 6.0 ## studs: зазор, чтобы открывались двери
const PER_ROW := 5
const AISLE := 14.0 ## проезд между рядами
## где стояла Gentra на старой карте (studs) и куда смотрела
const GENTRA_AT := Vector3(121.04, 0.9, 21.31)
const GENTRA_BACK := Vector2(0.32, 0.95)

## стоянки новых машин у мест из new_places.json
const LOTS := {"Вокзал": ["oila_sedani", "miniven"], "Центральный базар": ["furgoncha", "eski_sedan"],
	"Гостиница «Навои»": ["biznes_sedan", "elektro"], "Гостиница у озера": ["kupe_krossover", "sport_sedan"],
	"Горный университет": ["quticha", "kichik_xetchbek"], "Стадион": ["oila_jipi", "krossover"]}
const LOT_NEAR := 55.0 ## м: ближе столкновения города уже есть (City.solid)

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
	park_row(Game.SPAWN)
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
			var car := spawn(kind, spots[kind][0], spots[kind][1])
			_homes[car] = {xform = car.transform, idle = 0.0}
		if not spots.is_empty():
			lots.erase(place)


## свободное ровное место под открытым небом и не на дороге
func _find_lot(base: Vector3, row: Array) -> Dictionary:
	for distance in range(6, 33, 4):
		for step in 12:
			var a := deg_to_rad(step * 30.0)
			var away := Vector3(cos(a), 0, sin(a))
			var found := _try_row(row, base + away * distance, away, false)
			if not found.is_empty() and found.values().all(func(s: Array) -> bool: return _open(s[0])):
				return found
	return {}


func _open(at: Vector3) -> bool:
	var road := RoadGraph.nearest_link(at / U.STUD)
	if not road.is_empty() and road.dist < RoadGraph.links[road.link].w / 2.0 + 10.0:
		return false
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 30.0, at + Vector3.DOWN)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return not hit.is_empty() and absf(hit.position.y - at.y) < 0.3


## ровное свободное место рядом со спавном: по кругу всё дальше, как findPlace
func park_row(base: Vector3) -> void:
	var places := {}
	for distance in range(24, 81, 8):
		for step in 8:
			var a := deg_to_rad(step * 45.0)
			var away := Vector3(cos(a), 0, sin(a))
			places = _try_rows(base + away * (distance * U.STUD), away)
			if not places.is_empty():
				break
		if not places.is_empty():
			break
	if places.is_empty():
		push_warning("[cars] не нашлось ровного свободного места у спавна")
	for kind: String in places:
		var car := spawn(kind, places[kind][0], places[kind][1])
		_homes[car] = {xform = car.transform, idle = 0.0}
	var g := spawn("gentra", GENTRA_AT * U.STUD, atan2(GENTRA_BACK.x, GENTRA_BACK.y))
	var ground: Variant = _ground(g.position)
	if ground != null:
		g.position.y = ground + g.height
	_homes[g] = {xform = g.transform, idle = 0.0}


func _try_rows(front: Vector3, away: Vector3) -> Dictionary:
	var result := {}
	var depth := 0.0
	var order: Array = Car.OLD_KINDS.filter(func(k: String) -> bool: return k != "gentra")
	for first in range(0, order.size(), PER_ROW):
		var row: Array = order.slice(first, first + PER_ROW)
		# дальние ряды смотрят наружу, иначе упираются в первый
		var found := _try_row(row, front + away * depth, away, first > 0)
		if found.is_empty():
			return {}
		result.merge(found)
		var longest := 0.0
		for k: String in row:
			longest = maxf(longest, Car.parts(k).chassis[2])
		depth += (longest + AISLE) * U.STUD
	return result


func _try_row(row: Array, front: Vector3, away: Vector3, outward: bool) -> Dictionary:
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
		var dir := away if outward else -away
		var yaw := atan2(-dir.x, -dir.z)
		var box := BoxShape3D.new()
		box.size = Vector3(size.x, 2.0, size.z)
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = box
		q.transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(mid.x, high + 0.3 + box.size.y / 2, mid.z))
		if not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
			return {}
		result[k] = [Vector3(mid.x, high, mid.z), yaw]
	return result


func _ground(at: Vector3) -> Variant:
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 12 * U.STUD, at + Vector3.DOWN * 28 * U.STUD)
	var skip: Array[RID] = []
	for car in all:
		skip.append(car.get_rid())
	var player := game.sys("player") as CollisionObject3D
	if player:
		skip.append(player.get_rid())
	q.exclude = skip
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position.y if hit else null


## брошенность раз в 10 с: уехала дальше 300 studs или лежит на боку пустая; 300 с и домой
static func idle_step(idle: float, lost: bool, used: bool, distance: float, up_y: float) -> Array:
	var next := idle + 10.0 if not lost and not used and (distance > 300.0 or up_y < 0.5) else 0.0
	return [next, lost or next > 300.0]


func _physics_process(dt: float) -> void:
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
			car.freeze = true
			car.linear_velocity = Vector3.ZERO
			car.angular_velocity = Vector3.ZERO
			car.global_transform = home.xform
			car.repair()
			home.idle = 0.0

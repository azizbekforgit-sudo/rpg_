extends Node3D
## Где стоят вертолёт и суперкар у хокимията (docs/heli/PLAN.md, задача 2). Метры.

const RoadGraph := preload("res://scripts/cars/road_graph.gd")
const PAD := Vector3(24.5, 0, -2.5) ## двор хокимията
const PAD_YAW := -2.793
const CAR_AT := Vector3(26.5, 0, 25.5)
const CAR_YAW := -1.222
const NEAR := 80.0 ## м: ближе игрок, ставим
const LOOK := 0.5 ## с
const SURE := 3 ## столько раз подряд под точкой есть земля: рядом уже встали фонари и деревья
const SPREAD := 30.0 ## м: докуда искать другое место
const STEP := 2.0
const AWAY := 100.0 ## м от места: брошен
const UNSEEN := 60.0 ## м от игрока
const IDLE := 300.0 ## с
const REPAIR := 20.0 ## с: разбитый снова целый на месте
const SUNK := -15.0

var game: Game
var heli: Heli
var _home := Transform3D()
var _tick := 0.0
var _idle := 0.0
var _broken := 0.0
var _sure := {} ## что ставим -> сколько раз подряд земля на месте
var _car_done := false


func _physics_process(dt: float) -> void:
	if game == null or not game.is_ready:
		return
	_tick += dt
	if _tick < LOOK:
		return
	var passed := _tick
	_tick = 0.0
	if heli == null:
		_place_heli()
	else:
		_watch(passed)
	if not _car_done:
		_place_car()


## пустой, стоит: значок на карте; null: в нём летят или его ещё нет
func parked() -> Heli:
	return heli if heli and heli.driver == null else null


## где он на карте; null: в нём летят. Ещё не поставлен: будет во дворе
func mark() -> Variant:
	if heli == null:
		return PAD
	return heli.global_position if heli.driver == null else null


## домой сейчас же: целый и заглушенный
func go_home() -> void:
	if heli == null or heli.driver != null:
		return
	_idle = 0.0
	_broken = 0.0
	var spot := _find(_home.origin)
	heli.reset(Transform3D(_home.basis, spot) if spot != Vector3.INF else _home)


# ===== поставить =====

## земля под точкой, когда игрок рядом и столкновения уже есть; null: рано
func _ready_at(what: String, at: Vector3) -> Variant:
	var me := game.focus().global_position
	var y: Variant = _ground(at) if Vector2(me.x - at.x, me.z - at.z).length() < NEAR else null
	_sure[what] = _sure.get(what, 0) + 1 if y != null else 0
	return y if _sure[what] >= SURE else null


func _place_heli() -> void:
	var y: Variant = _ready_at("heli", PAD)
	if y == null:
		return
	_home = Transform3D(Basis(Vector3.UP, PAD_YAW), Vector3(PAD.x, y, PAD.z))
	var spot := _find(_home.origin)
	if spot == Vector3.INF:
		return # всё занято: спросим ещё раз
	_home.origin = spot
	heli = Heli.create()
	heli.game = game
	add_child(heli)
	heli.reset(_home)
	heli.bumped.connect(_on_bump)


func _place_car() -> void:
	var cars := game.sys("cars")
	var y: Variant = _ready_at("car", CAR_AT)
	if cars == null or y == null:
		return
	var size: Vector3 = Car.vec(Car.parts("supercar").chassis) * U.STUD
	for at: Vector3 in _around(Vector3(CAR_AT.x, y, CAR_AT.z)):
		var floor_: Variant = _ground(at)
		if floor_ == null:
			continue
		at.y = floor_
		if not cars._free(at, CAR_YAW, size) or at.distance_to(CAR_AT) > STEP and not cars._open(at):
			continue
		var car: Car = cars.spawn("supercar", at, CAR_YAW)
		cars._homes[car] = {xform = car.transform, idle = 0.0}
		_car_done = true
		return


## само место и круги вокруг него
func _around(base: Vector3) -> Array:
	var out := [base]
	var r := STEP
	while r <= SPREAD:
		var n := int(ceilf(TAU * r / (STEP * 2.0)))
		for i in n:
			out.append(base + Vector3(cos(TAU * i / n), 0, sin(TAU * i / n)) * r)
		r += STEP
	return out


## ближайшее свободное место с высотой земли; INF: нет
func _find(base: Vector3) -> Vector3:
	var cars := game.sys("cars")
	for at: Vector3 in _around(base):
		var y: Variant = _ground(at)
		if y == null:
			continue
		at.y = y
		var moved := Vector2(at.x - base.x, at.z - base.z).length() > 0.1
		if _clear(at) and (not moved or _even(at) and (cars == null or cars._open(at))):
			return at
	return Vector3.INF


func _ground(at: Vector3) -> Variant:
	var q := PhysicsRayQueryParameters3D.create(Vector3(at.x, 6.0, at.z), Vector3(at.x, -6.0, at.z), Layers.CITY)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return null if hit.is_empty() else hit.position.y


## под лыжами ровно
func _even(at: Vector3) -> bool:
	for d: Vector3 in [Vector3(1.5, 0, 1.5), Vector3(-1.5, 0, 1.5), Vector3(1.5, 0, -1.5), Vector3(-1.5, 0, -1.5)]:
		var y: Variant = _ground(at + d)
		if y == null or absf(y - at.y) > 0.12:
			return false
	return true


## круг винта и хвост свободны от стен, фонарей, деревьев, машин и самого игрока
func _clear(at: Vector3) -> bool:
	var disc := CylinderShape3D.new()
	disc.radius = 5.3
	disc.height = 3.5
	var tail := BoxShape3D.new()
	tail.size = Vector3(1.2, 2.5, 3.2)
	var turn := Basis(Vector3.UP, PAD_YAW)
	var skip: Array[RID] = []
	if heli:
		skip.append(heli.get_rid())
	var body := CapsuleShape3D.new() # герой прямо под корпусом
	body.radius = 2.2
	body.height = 4.6
	for part: Array in [[disc, Transform3D(Basis(), at + Vector3.UP * 2.25), Layers.SOLID_MASK],
			[tail, Transform3D(turn, at + turn * Vector3(0, 1.9, 6.4)), Layers.SOLID_MASK],
			[body, Transform3D(Basis(), at + Vector3.UP * 2.4), Layers.PLAYER | Layers.PEOPLE]]:
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = part[0]
		q.transform = part[1]
		q.collision_mask = part[2]
		q.exclude = skip
		if not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
			return false
	return true


# ===== брошен, разбит, провалился =====

func _watch(dt: float) -> void:
	if heli.driver != null:
		_idle = 0.0
		_broken = 0.0
		return
	if heli.global_position.y < SUNK:
		go_home()
		return
	if heli.hp <= 0.0:
		_broken += dt
		if _broken >= REPAIR:
			go_home()
		return
	var at := heli.global_position
	var me := game.focus().global_position
	var left: bool = at.distance_to(_home.origin) > AWAY and Vector2(at.x - me.x, at.z - me.z).length() > UNSEEN
	_idle = _idle + dt if left else 0.0
	if _idle >= IDLE:
		go_home()


## удар: тряска и звук. Слышат его и снаружи
func _on_bump(ms: float) -> void:
	var sounds := game.sys("sounds")
	if sounds:
		sounds.play("crash_heavy" if ms > 16.0 else ("crash_mid" if ms > 9.0 else "crash_light"), heli.global_position + Vector3.UP, clampf(0.5 + ms / 25.0, 0.5, 1.2), &"Cars")
	var camera := game.sys("camera")
	if camera and heli.driver != null:
		camera.shake(clampf(0.15 + ms / 30.0, 0.15, 0.8))

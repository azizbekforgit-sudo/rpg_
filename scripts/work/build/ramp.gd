class_name TruckRamp
extends Node3D
## Задний борт грузовика и доска-трап на время погрузки. Борт настоящий (TruckTailgate в car_extras.gd), доску рисуем сами.
## Пол кузова и доска твёрдые, пока машина стоит: по ним ходят и герой, и рабочие. Тронулась: всё убирается само.

# ===== что можно крутить =====
const FLOOR := 1.2 ## м: пол кузова над землёй
const BOARD := Vector2(0.7, 3.4) ## м: ширина и длина доски
const THICK := 0.05
const NEED := 4.2 ## м свободного места сзади
const EDGE := 3.9 ## м от середины машины: здесь доска лежит на полу кузова
const FRONT := -1.85 ## м: передний край кузова
const SIDE := 1.13 ## м: до бокового борта
const LIP := 0.09 ## м: доска лежит поверх петель борта
const MOVED := 0.25 ## м: машина тронулась
const STILL := 0.5 ## м/с
const WOOD := Color("a9824f")
const CLEAT := Color("7d5c34")
# ==============================

var game: Game
var truck: Car
var up := false

var _at := Vector3.ZERO ## где стояла машина
var _top := Vector3.ZERO
var _foot := Vector3.ZERO
var _parts: Array = []
var _bodies: Array = []


func _init() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


## сзади машины, если она встанет в xf, есть место для доски
static func room(car: Car, xf: Transform3D) -> bool:
	var back := (xf.basis.z * Vector3(1, 0, 1)).normalized()
	var box := BoxShape3D.new()
	box.size = Vector3(BOARD.x + 0.3, 1.2, NEED - 0.1)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.collision_mask = Layers.SOLID_MASK
	q.exclude = [car.get_rid()]
	var mid := xf.origin + back * (car.half.z + 0.1 + NEED / 2.0)
	mid.y = xf.origin.y - car.height + 0.35 + box.size.y / 2.0
	q.transform = Transform3D(Basis(Vector3.UP, atan2(back.x, back.z)), mid)
	return car.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## откинуть борт и положить доску; false: сзади мало места
func open(car: Car) -> bool:
	if up:
		return truck == car
	if not room(car, car.global_transform):
		return false
	truck = car
	up = true
	_at = car.global_position
	_top = inside(0.0, EDGE) + Vector3.UP * LIP
	_lay()
	_solid()
	car.extras.lid_open = true
	_sound("door_open")
	return true


func close() -> void:
	if not up:
		return
	up = false
	for one: Node in _parts:
		one.queue_free()
	_parts.clear()
	for body: StaticBody3D in _bodies:
		if is_instance_valid(truck):
			truck.remove_collision_exception_with(body)
			truck.ignore.erase(body.get_rid())
		body.queue_free()
	_bodies.clear()
	if is_instance_valid(truck):
		truck.extras.lid_open = false


func _exit_tree() -> void:
	close()


# ---------- точки ----------

## место в кузове по осям машины -> мир
func inside(x: float, z: float) -> Vector3:
	return truck.global_transform * Vector3(x, FLOOR - truck.height, z)


func top() -> Vector3:
	return _top


## низ доски
func foot() -> Vector3:
	return _foot


## точка на доске над осью z машины
func on_board(z: float) -> Vector3:
	var span := truck.to_local(_foot).z - EDGE
	return _top.lerp(_foot, clampf((z - EDGE) / span, 0.0, 1.0))


## точка на земле в осях машины
func beside(x: float, z: float) -> Vector3:
	var p := truck.global_transform * Vector3(x, 0, z)
	return Vector3(p.x, _foot.y, p.z)


func foot_z() -> float:
	return truck.to_local(_foot).z


## сама доска для обхода; у её низа проход свободен
func board_box() -> Dictionary:
	var a := truck.half.z
	var b := foot_z() - 0.5
	var xf := truck.global_transform
	xf.origin = truck.global_transform * Vector3(0, 0, (a + b) / 2.0)
	return BuildDetour.box(xf, Vector2(BOARD.x / 2.0, (b - a) / 2.0), 0.3, 0.55)


## герой на доске или в кузове: рабочий подождёт внизу
func hero_on() -> bool:
	var player := game.sys("player") if game else null
	if not up or player == null or player.seated():
		return false
	var l := truck.to_local(player.global_position)
	return absf(l.x) < SIDE + 0.1 and l.z > FRONT - 0.3 and l.z < foot_z() and l.y > 0.2 - truck.height


## герой стоит на полу кузова
func hero_inside() -> bool:
	return hero_on() and truck.to_local(game.sys("player").global_position).y > FLOOR - truck.height - 0.4


# ---------- что видно и твёрдо ----------

func _lay() -> void:
	var back := (truck.global_basis.z * Vector3(1, 0, 1)).normalized()
	var low := truck.global_position.y - truck.height
	for i in 2: # земля под низом доски бывает чуть выше или ниже
		var high := _top.y - low
		_foot = _top + back * sqrt(maxf(1.0, BOARD.y * BOARD.y - high * high))
		_foot.y = low
		var q := PhysicsRayQueryParameters3D.create(_foot + Vector3.UP * 0.8, _foot + Vector3.DOWN * 0.8, Layers.CITY)
		var hit := truck.get_world_3d().direct_space_state.intersect_ray(q)
		if hit:
			low = hit.position.y
			_foot.y = low
	var turn := Basis.looking_at(_foot - _top)
	var long := _top.distance_to(_foot)
	var mid := _top.lerp(_foot, 0.5) - turn.y * THICK / 2.0
	_box(Vector3(BOARD.x, THICK, long), Transform3D(turn, mid), WOOD)
	var n := int(long / 0.38)
	for i in range(1, n):
		var p := _top.lerp(_foot, float(i) / n)
		_box(Vector3(BOARD.x - 0.06, 0.03, 0.05), Transform3D(turn, p + turn.y * 0.012), CLEAT)


func _box(size: Vector3, xf: Transform3D, color: Color) -> void:
	var one := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	box.material = mat
	one.mesh = box
	add_child(one)
	one.global_transform = xf
	_parts.append(one)


func _solid() -> void:
	var turn := Basis.looking_at(_foot - _top)
	var floor_ := _body(Layers.CITY) # по слою города фигуры жителей находят пол
	_shape(floor_, Vector3(BOARD.x + 0.2, 0.06, _top.distance_to(_foot)), Transform3D(turn, _top.lerp(_foot, 0.5) - turn.y * 0.03))
	var at := truck.global_transform
	var y := FLOOR - truck.height
	var long := EDGE + 0.1 - FRONT
	var mid := (EDGE + 0.1 + FRONT) / 2.0
	_shape(floor_, Vector3(SIDE * 2.0, 0.08, long), at * Transform3D(Basis(), Vector3(0, y - 0.04, mid)))
	var walls := _body(Layers.PROPS) # борта держат героя, а камере не мешают
	for s: float in [-1.0, 1.0]:
		_shape(walls, Vector3(0.06, 0.7, long), at * Transform3D(Basis(), Vector3(s * (SIDE + 0.03), y + 0.35, mid)))


func _body(layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	add_child(body)
	body.global_transform = Transform3D.IDENTITY
	truck.add_collision_exception_with(body)
	_bodies.append(body)
	return body


func _shape(body: StaticBody3D, size: Vector3, xf: Transform3D) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	shape.transform = xf


## зовёт задача каждый шаг
func tick() -> void:
	if not up:
		return
	if not is_instance_valid(truck) or truck.global_position.distance_to(_at) > MOVED or truck.linear_velocity.length() > STILL:
		close()
		return
	truck.extras.lid_open = true # борт закрыли кнопкой: под доской он не закрывается
	for body: StaticBody3D in _bodies: # посадка в машину чистит этот список, а колёса не должны стоять на полу кузова
		if body.get_rid() not in truck.ignore:
			truck.ignore.append(body.get_rid())


func _sound(what: String) -> void:
	var sounds := game.sys("sounds") if game else null
	if sounds:
		sounds.play(what, _top, 0.8)
		sounds.play("prop_bin", _foot, 0.6)

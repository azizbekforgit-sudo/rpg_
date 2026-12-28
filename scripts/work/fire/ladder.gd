extends Node3D
## Лестница на крыше пожарной машины: E сзади, поворачивается к цели и выдвигается до 14 м за 4 с. По ней идут обычным шагом,
## упасть нельзя: героя держит линия «земля сзади, крыша, конец лестницы». Линия rail без машины это простая приставная лестница.

# ===== что можно крутить =====
const LONG := 14.0 ## м
const REST := 5.2 ## м: сложенная
const TIME := 4.0 ## с: поворот и выдвижение
const TURN_PART := 0.4 ## доля времени на поворот
const NEAR := 12.0 ## м: ближе этого ставим машину
const SHORT := 0.7 ## м: не доходит до цели, чтобы не воткнуться в стену
const REACH := 2.5 ## м: подсказка E
const WIDE := [0.84, 0.68, 0.54] ## м: ширина секций
const COLOR := [Color8(196, 200, 204), Color8(220, 222, 224), Color8(214, 52, 44)]
# ==============================

var game: Game
var work: Node
var car: Car
var target := Vector3.INF
var k := 0.0 ## 0 сложена, 1 выдвинута
var want := 0.0
var on := false ## герой на лестнице
var s := 0.0 ## м от земли по линии
var rail: Array[Vector3] = [] ## точки линии сейчас
var fixed := false ## приставная, без машины
var exit_to := Vector3.INF ## наверху герой сходит сюда
var _parts: Array[MeshInstance3D] = []


func _init() -> void:
	process_physics_priority = 5 # после шага героя


func _ready() -> void:
	for i in 3:
		var node := MeshInstance3D.new()
		node.mesh = section(REST, WIDE[i], COLOR[i])
		node.visible = false
		node.top_level = true
		add_child(node)
		_parts.append(node)


## секция вдоль -Z от нуля, ступени каждые 0,35 м
static func section(long: float, wide: float, color: Color) -> ArrayMesh:
	var d := preload("res://scripts/world/film_street.gd").Draw.new()
	for x: float in [-wide / 2, wide / 2]:
		d.box(Vector3(x, 0, -long / 2), Vector3(0.06, 0.1, long), color)
		d.box(Vector3(x, 0.22, -long / 2), Vector3(0.03, 0.03, long), color)
	for i in int(long / 0.35):
		d.box(Vector3(0, 0, -0.17 - i * 0.35), Vector3(wide, 0.035, 0.05), color.darkened(0.12))
	var mesh: ArrayMesh = d.st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.metallic = 0.3
	mat.roughness = 0.5
	mesh.surface_set_material(0, mat)
	return mesh


## приставная лестница: от земли до верха
func lean(foot: Vector3, top: Vector3) -> void:
	fixed = true
	rail = [foot, top]
	var long := foot.distance_to(top)
	_parts[0].mesh = section(long, 0.6, COLOR[0])
	_parts[0].visible = true
	_parts[0].global_transform = Transform3D(Basis.looking_at(top - foot, Vector3.UP), foot + Vector3.UP * 0.05)


func pivot() -> Vector3:
	return car.global_transform * Vector3(0, car.half.y + 0.1, car.half.z * 0.55)


func panel() -> Vector3:
	return car.global_transform * Vector3(0, -car.height + 0.1, car.half.z + 0.9)


func ready_car() -> bool:
	return is_instance_valid(car) and not car.is_queued_for_deletion()


func up() -> bool:
	return fixed or k >= 1.0


## хватает ли длины и близко ли машина
func reaches() -> bool:
	if not ready_car() or target == Vector3.INF:
		return false
	var p := pivot()
	return Vector2(target.x - car.global_position.x, target.z - car.global_position.z).length() <= NEAR and p.distance_to(target) - SHORT <= LONG


func ask(pos: Vector3) -> Dictionary:
	if on or target == Vector3.INF and not fixed:
		return {}
	var foot := rail[0] if fixed else (panel() if ready_car() else Vector3.INF)
	if fixed and exit_to.distance_to(pos) < REACH:
		return {dist = exit_to.distance_to(pos), at = exit_to, text = work.text_of("ask_down"), call = func() -> void:
			on = true
			s = length() - 0.3}
	var d := foot.distance_to(pos)
	if d > REACH:
		return {}
	if not fixed and want < 1.0:
		var ok := reaches() and car.linear_velocity.length() < 0.5
		return {dist = d, at = foot, text = work.text_of("ask_ladder" if ok else "ask_closer"), wait = not ok, call = func() -> void:
			if ok:
				want = 1.0}
	if not up():
		return {}
	return {dist = d, at = foot, text = work.text_of("ask_climb"), call = climb}


func climb() -> void:
	on = true
	s = 0.3


func length() -> float:
	var out := 0.0
	for i in rail.size() - 1:
		out += rail[i].distance_to(rail[i + 1])
	return out


func at(m: float) -> Vector3:
	for i in rail.size() - 1:
		var part := rail[i].distance_to(rail[i + 1])
		if m <= part or i == rail.size() - 2:
			return rail[i].lerp(rail[i + 1], clampf(m / maxf(part, 0.01), 0.0, 1.0))
		m -= part
	return rail[0]


func _physics_process(dt: float) -> void:
	if not fixed:
		_move(dt)
	if on:
		_walk(dt)


func _move(dt: float) -> void:
	if not ready_car():
		want = 0.0
		k = 0.0
		on = false
		for p in _parts:
			p.visible = false
		return
	var enter := game.sys("enter")
	if want > 0.0 and enter and enter.car_of_player() == car: # поехали: лестница складывается
		want = 0.0
	if on:
		want = 1.0
	var was := k
	k = move_toward(k, want, dt / TIME)
	if k <= 0.0 and was <= 0.0:
		return
	_show_own(k <= 0.0)
	_place()


## своя лестница модели прячется, пока выдвинута наша
func _show_own(yes: bool) -> void:
	for n: String in ["FireLadder", "FireLadderTop"]:
		var node := car.model.get_node_or_null(n) as Node3D if car.model else null
		if node:
			node.visible = yes
	for p in _parts:
		p.visible = not yes


func _place() -> void:
	var from := pivot()
	var to := target - from
	var long := clampf(to.length() - SHORT, REST, LONG)
	var ahead := -car.global_basis.z
	var flat := Vector3(to.x, 0, to.z)
	flat = ahead if flat.length() < 0.3 else flat.normalized()
	var turn := smoothstep(0.0, TURN_PART, k)
	var yaw := lerp_angle(atan2(-ahead.x, -ahead.z), atan2(-flat.x, -flat.z), turn)
	var pitch := lerpf(0.0, atan2(to.y, maxf(Vector2(to.x, to.z).length(), 0.3)), turn)
	var look := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	var now := lerpf(REST, long, smoothstep(TURN_PART, 1.0, k))
	for i in 3:
		_parts[i].global_transform = Transform3D(look, from + look * Vector3(0, 0.05 * i, -(now - REST) * i / 2.0))
	var edge := car.global_transform * Vector3(0, car.half.y + 0.15, car.half.z + 0.15)
	rail = [panel(), edge, from + Vector3.UP * 0.1, from + look * Vector3(0, 0.12, -now)]


## герой идёт обычным шагом: сторона, куда жмут, складывается с направлением лестницы
func _walk(dt: float) -> void:
	var player := game.sys("player")
	if player == null or player.hp <= 0 or player.seated() or rail.size() < 2:
		on = false
		return
	var here := at(s)
	var there := at(minf(s + 0.5, length()))
	if here.distance_to(there) < 0.05:
		here = at(s - 0.5)
		there = at(s)
	var way := Vector3(there.x - here.x, 0, there.z - here.z)
	if way.length() < 0.05: # почти отвесно
		way = rail[-1] - rail[0]
		way.y = 0
	way = way.normalized()
	var v: Vector3 = player.velocity
	var go := Vector3(v.x, 0, v.z)
	var side := go.dot(way)
	s += (signf(side) * go.length() if absf(side) > go.length() * 0.3 else 0.0) * dt
	if s <= 0.0: # внизу: снова на земле
		on = false
		player.teleport(rail[0] + Vector3.UP * 0.05, player.yaw)
		return
	if s >= length() and exit_to != Vector3.INF:
		on = false
		player.teleport(exit_to, player.yaw)
		return
	s = minf(s, length())
	player.global_position = at(s)
	player.velocity = Vector3(v.x, 0, v.z)


## зовёт задача в end(): герой на земле, крыша как была
func close() -> void:
	if on:
		on = false
		var player := game.sys("player")
		if player and not rail.is_empty():
			player.teleport(rail[0] + Vector3.UP * 0.05, player.yaw)
	if not fixed and ready_car():
		_show_own(true)
	want = 0.0
	k = 0.0

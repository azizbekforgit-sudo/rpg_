extends Node3D
## Лестница на крыше пожарной машины. Одно E в жёлтом круге у заднего борта: герой сам подходит, лестница поднимается 4 с,
## он сам лезет до верха. Наверху дело делает задача и зовёт down(): герой сам спускается к борту.
## Линия rail без машины это простая приставная лестница: наверху герой сходит в exit_to.

# ===== что можно крутить =====
const LONG := 17.0 ## м: 14 и запас на то, как встала машина
const REST := 5.2 ## м: сложенная
const TIME := 4.0 ## с: поворот и выдвижение
const TURN_PART := 0.4 ## доля времени на поворот
const NEAR := 15.0 ## м от машины до цели
const SHORT := 0.7 ## м: не доходит до цели, чтобы не воткнуться в стену
const CIRCLE := 1.8 ## м: круг у борта, подсказка E (рисуем 1,5)
const PACE := 2.0 ## м/с по лестнице
const LEAVE := 6.0 ## м: герой отошёл, лестница складывается
const ARMS := {LeftShoulder = Vector3(118, 0, 0), RightShoulder = Vector3(96, 0, 0), LeftElbow = Vector3(34, 0, 0), RightElbow = Vector3(52, 0, 0)}
const WIDE := [0.84, 0.68, 0.54] ## м: ширина секций
const COLOR := [Color8(196, 200, 204), Color8(220, 222, 224), Color8(214, 52, 44)]
# ==============================

var game: Game
var work: Node
var car: Car
var target := Vector3.INF
var k := 0.0 ## 0 сложена, 1 выдвинута
var want := 0.0
var phase := "" ## "" на земле, go идёт к лестнице и ждёт её, climb лезет, top наверху, back спускается
var on := false ## герой на лестнице
var idle := false ## дело сделано: подсказки больше нет
var s := 0.0 ## м от земли по линии
var rail: Array[Vector3] = [] ## точки линии сейчас
var fixed := false ## приставная, без машины
var exit_to := Vector3.INF ## наверху герой сходит сюда
var _parts: Array[MeshInstance3D] = []
var _locked := false ## это мы не даём сесть в машину
var _roof := -1.0
var _walk := Vector3.ZERO ## где герой, пока идёт к борту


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


## м от середины машины до крыши: лестница лежит на ней, а не внутри кузова
func roof() -> float:
	if _roof < 0.0:
		_roof = car.half.y
		for node in car.get_children():
			if node is CollisionShape3D and node.shape is BoxShape3D:
				_roof = maxf(_roof, node.position.y + node.shape.size.y / 2.0)
	return _roof


func pivot() -> Vector3:
	return car.global_transform * Vector3(0, roof() + 0.1, car.half.z * 0.55)


## жёлтый круг у заднего борта
func panel() -> Vector3:
	return car.global_transform * Vector3(0, -car.height + 0.1, car.half.z + 0.9)


func foot() -> Vector3:
	return rail[0] if fixed else (panel() if ready_car() else Vector3.INF)


func ready_car() -> bool:
	return is_instance_valid(car) and not car.is_queued_for_deletion()


func up() -> bool:
	return fixed or k >= 1.0


func top() -> bool:
	return phase == "top"


## хватает ли длины и близко ли машина
func reaches() -> bool:
	if not ready_car() or target == Vector3.INF:
		return false
	var p := pivot()
	return Vector2(target.x - car.global_position.x, target.z - car.global_position.z).length() <= NEAR and p.distance_to(target) - SHORT <= LONG


## out: герой наверху в окне и ему пора вниз
func ask(pos: Vector3, out := false) -> Dictionary:
	if phase != "" or idle or target == Vector3.INF and not fixed:
		return {}
	if out:
		return {} if pos.distance_to(exit_to) > CIRCLE else {dist = pos.distance_to(exit_to), at = exit_to, task = true, text = work.text_of("ask_down"), call = down}
	var at_ := foot()
	if at_ == Vector3.INF or Vector2(pos.x - at_.x, pos.z - at_.z).length() > CIRCLE or absf(pos.y - at_.y) > 1.5:
		return {}
	var ok := fixed or reaches() and car.linear_velocity.length() < 0.5
	return {dist = pos.distance_to(at_), at = at_, task = true, wait = not ok, text = work.text_of("ask_climb" if ok else "ask_park"),
		call = climb if ok else func() -> void: pass}


## дальше всё само: подойти, поднять, влезть
func climb() -> void:
	if phase == "":
		phase = "go"
		_walk = game.sys("player").global_position
		want = 1.0
		_busy(true)


## дело наверху сделано
func down() -> void:
	if phase in ["", "top"]:
		on = true
		s = length()
		phase = "back"
		_busy(true)


## шаг закончился: сложить, как только герой на земле
func fold() -> void:
	idle = true
	if phase == "":
		want = 0.0


## ноги героя заняты: управление у лестницы
func _busy(yes: bool) -> void:
	var state := game.sys("state")
	if state and yes:
		state.hold("ladder", "PLAY")
	elif state:
		state.release("ladder")
	var hands: Node = game.sys("things").get("hands") if game.sys("things") else null
	if hands and not is_instance_valid(hands.held):
		hands.arms(ARMS if yes and phase != "go" else {})


## пока лестница поднята, за руль и в кабину не сесть
func _lock(yes: bool) -> void:
	if yes == _locked or not ready_car():
		return
	if yes and car.has_meta("story_locked"): # закрыл кто-то другой: не наше
		return
	_locked = yes
	if yes:
		car.set_meta("story_locked", true)
	else:
		car.remove_meta("story_locked")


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
	if phase != "":
		_carry(dt)


func _move(dt: float) -> void:
	if not ready_car():
		_locked = false
		want = 0.0
		k = 0.0
		if phase != "":
			_land(game.sys("player"), work.ground(game.sys("player").global_position))
		for p in _parts:
			p.visible = false
		return
	var player := game.sys("player")
	if phase != "":
		want = 1.0
	elif want > 0.0 and player and (idle or player.global_position.distance_to(panel()) > LEAVE):
		want = 0.0
	_lock(phase != "" or want > 0.0 or k > 0.0)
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
	var edge := car.global_transform * Vector3(0, roof() + 0.15, car.half.z + 0.15)
	rail = [panel(), edge, from + Vector3.UP * 0.1, from + look * Vector3(0, 0.12, -now)]


## герой сам идёт к борту, вверх, стоит наверху или спускается
func _carry(dt: float) -> void:
	var player := game.sys("player")
	if player == null or player.hp <= 0 or player.seated():
		_drop()
		return
	if phase == "go":
		var way: Vector3 = foot() - _walk
		_walk = _walk.move_toward(foot(), PACE * dt)
		_step(player, _walk, way, way.length() > 0.12)
		if way.length() > 0.12:
			return
		if not up() or rail.size() < 2:
			return
		phase = "climb"
		on = true
		s = 0.0
		_busy(true)
	match phase:
		"climb":
			s = minf(s + PACE * dt, length())
		"back":
			s = maxf(0.0, s - PACE * dt)
	var ahead := at(minf(s + 0.5, length())) - at(maxf(s - 0.5, 0.0))
	if Vector2(ahead.x, ahead.z).length() < 0.2: # отвесно вдоль борта
		ahead = rail[-1] - rail[0]
	_step(player, at(s), ahead, phase != "top")
	if phase == "climb" and s >= length():
		if exit_to != Vector3.INF:
			_land(player, exit_to)
			return
		phase = "top"
		_busy(false) # наверху руки свободны: E и вода снова у игрока
	elif phase == "back" and s <= 0.0:
		_land(player, rail[0] + Vector3.UP * 0.05)


## ставим героя сами, а скорость даём, чтобы ноги шагали (player гасит её на 2 м/с за шаг)
func _step(player: Node3D, to: Vector3, look: Vector3, walk := true) -> void:
	look.y = 0.0
	player.global_position = to
	player.velocity = Vector3.ZERO
	if walk and look.length() > 0.05:
		look = look.normalized()
		player.velocity = look * (PACE + 2.0)
		player.yaw = atan2(-look.x, -look.z)


## сошёл с лестницы
func _land(player: Node3D, to: Vector3) -> void:
	phase = ""
	on = false
	_busy(false)
	player.teleport(to, player.yaw)


## упал или его забрали: лестница больше не держит
func _drop() -> void:
	phase = ""
	on = false
	_busy(false)


## зовёт задача в end(): герой на земле, крыша как была
func close() -> void:
	if phase != "":
		var player := game.sys("player")
		if player and on and not rail.is_empty():
			_land(player, rail[0] + Vector3.UP * 0.05)
		else:
			_drop()
	_lock(false)
	if not fixed and ready_car():
		_show_own(true)
	want = 0.0
	k = 0.0

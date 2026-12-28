extends Node3D
## Пожарная часть: здание из assets/work/fire, ворота, колокол, шест, доска рекорда, две машины в гараже.
## Модели пишет tools/work/fire/build.py. Узел создаёт work.gd, без work и game строится для снимка (show_all).

const Night := preload("res://scripts/world/night.gd")
const Words := preload("res://scripts/game/words.gd")
const DIR := "res://assets/work/fire/"
# ===== что можно крутить =====
const NEAR := 170.0 ## м: дальше виден только far.glb
const FAR := 900.0
const INSIDE := 60.0 ## м: ближе видно, что внутри гаража
const TRUCKS := 90.0 ## м: ближе в гараже стоят машины
const GATE_NEAR := 9.0 ## м: ворота открываются сами
const GATE_TIME := 1.6 ## с
const ALARM := 9.0 ## с: после тревоги ворота ещё открыты
const HEAR := 60.0 ## м: ближе слышен колокол
const SLIDE := 5.5 ## м/с по шесту
const REACH := 1.6
# ==============================
const PANELS := 6
const PANEL_H := 0.75

var work: Node
var game: Game
var data := {}
var xf := Transform3D.IDENTITY
var _room: Node3D
var _gates: Array = [] ## [{panels, shape, at, k, want}]
var _inside: MeshInstance3D
var _lamps: Array[OmniLight3D] = []
var _trucks: Array[Car] = []
var _board: Label3D
var _alarm := 0.0
var _was_busy := false
var _tick := 0.0
var _slide := false

static var _meshes := {} ## файл -> {имя: Mesh}
static var _mats := {}


func _init() -> void:
	process_physics_priority = 5 # после шага героя: шест ведёт его вниз


# ===== модели =====

static func material(n: String) -> StandardMaterial3D:
	if _mats.has(n):
		return _mats[n]
	var m := StandardMaterial3D.new()
	m.resource_name = n
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.82
	match n:
		"metal":
			m.metallic = 0.4
			m.roughness = 0.4
		"glow":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		"glass2":
			m.metallic = 0.3
			m.roughness = 1.0 if Game.quality == "phone" else 0.12
		"floor2":
			m.roughness = 0.35
	_mats[n] = m
	return m


static func meshes(file: String) -> Dictionary:
	if _meshes.has(file):
		return _meshes[file]
	var out := {}
	var scene := load(DIR + file) as PackedScene if ResourceLoader.exists(DIR + file) else null
	if scene:
		var top := scene.instantiate()
		for n: MeshInstance3D in top.find_children("*", "MeshInstance3D", true, false):
			for s in n.mesh.get_surface_count():
				var old := n.mesh.surface_get_material(s)
				n.mesh.surface_set_material(s, material(old.resource_name if old else "wall"))
			out[String(n.name)] = n.mesh
		top.free()
	_meshes[file] = out
	return out


## каска, кукла, рукав, колокол
static func part(n: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = meshes("parts.glb").get(n)
	return node


static func wav(n: String) -> AudioStream:
	return load(DIR + n + ".wav") if ResourceLoader.exists(DIR + n + ".wav") else null


# ===== стройка =====

func start() -> void:
	_read()
	if not data.is_empty():
		_build()


func _read() -> void:
	var file := DIR + "place.json"
	var got: Variant = JSON.parse_string(FileAccess.get_file_as_string(file)) if FileAccess.file_exists(file) else null
	if got is Dictionary:
		data = got
		xf = Transform3D(Basis(Vector3.UP, deg_to_rad(float(data.yaw))), Vector3(data.x, float(data.get("y", 0.0)), data.z))


func at(p: Array) -> Vector3:
	return xf * Vector3(p[0], p[1], p[2])


func _mesh(mesh: Mesh, from := 0.0, to := 0.0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.visibility_range_begin = from
	node.visibility_range_end = to
	_room.add_child(node)
	return node


func _build() -> void:
	_room = Node3D.new()
	_room.name = "FireStation"
	_room.transform = xf
	add_child(_room)
	_mesh(meshes("outside.glb").get("outside"), 0.0, NEAR)
	_mesh(meshes("far.glb").get("far"), NEAR, FAR)
	_inside = _mesh(meshes("inside.glb").get("inside"), 0.0, INSIDE)
	var bell := _mesh(meshes("parts.glb").get("bell"), 0.0, INSIDE)
	bell.position = _v(data.points.bell)
	_solids()
	for g: Array in data.points.gates:
		_gate(_v(g))
	for l: Array in data.points.lamps:
		var lamp := OmniLight3D.new()
		lamp.position = _v(l)
		lamp.light_color = Color(1.0, 0.86, 0.62)
		lamp.omni_range = 8.0
		lamp.light_energy = 1.3
		lamp.distance_fade_enabled = true
		lamp.distance_fade_begin = 60.0
		lamp.visible = false
		_room.add_child(lamp)
		_lamps.append(lamp)
	var in_lamp := OmniLight3D.new() # в гараже светло всегда
	in_lamp.position = Vector3(6, 5.6, -6)
	in_lamp.omni_range = 17.0
	in_lamp.light_energy = 1.1
	in_lamp.distance_fade_enabled = true
	in_lamp.distance_fade_begin = 45.0
	_room.add_child(in_lamp)
	_board = Label3D.new()
	_board.position = _v(data.points.record)
	_board.rotation.y = PI
	_board.pixel_size = 0.0022
	_board.font_size = 48
	_board.outline_size = 0
	_board.modulate = Color(0.1, 0.1, 0.14)
	_board.visibility_range_end = 30.0
	_room.add_child(_board)
	show_record()


static func _v(p: Array) -> Vector3:
	return Vector3(p[0], p[1], p[2])


## высокое, пол и плиты держат и камеру, мелочь только людей и машины
static func is_wall(s: Array) -> bool:
	return s[4] >= 2.5 or s[1] - s[4] / 2.0 >= 2.5 or s[1] + s[4] / 2.0 < 0.5


func _solids() -> void:
	var walls := StaticBody3D.new()
	walls.collision_layer = Layers.CITY
	walls.collision_mask = 0
	var things := StaticBody3D.new()
	things.collision_layer = Layers.PROPS
	things.collision_mask = 0
	_room.add_child(walls)
	_room.add_child(things)
	for s: Array in data.solid:
		var turn := Basis(Vector3.UP, deg_to_rad(s[6]))
		if s.size() > 7:
			turn *= Basis(Vector3.RIGHT, deg_to_rad(s[7]))
		_box(walls if is_wall(s) else things, _v(s), Vector3(s[3], s[4], s[5]), turn)


static func _box(body: StaticBody3D, pos: Vector3, size: Vector3, turn := Basis.IDENTITY) -> CollisionShape3D:
	var out := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	out.shape = box
	out.transform = Transform3D(turn, pos)
	body.add_child(out)
	return out


func _gate(pos: Vector3) -> void:
	var panels: Array = []
	for i in PANELS:
		var node := _mesh(meshes("parts.glb").get("panel_win" if i == 3 else "panel"), 0.0, NEAR)
		panels.append(node)
	var body := StaticBody3D.new()
	body.collision_layer = Layers.CITY
	body.collision_mask = 0
	_room.add_child(body)
	var shape := _box(body, pos + Vector3(0, 2.25, 0), Vector3(4, 4.5, 0.1))
	var g := {panels = panels, shape = shape, at = pos, k = 0.0, want = 0.0}
	_gates.append(g)
	_place_gate(g)


## полосы идут вверх, потом под потолок внутрь
func _place_gate(g: Dictionary) -> void:
	var high: float = data.points.gate_high
	for i in PANELS:
		var s := (i + 0.5) * PANEL_H + smoothstep(0.0, 1.0, g.k) * (high + 0.1)
		var node: Node3D = g.panels[i]
		var over := clampf((s - high) / PANEL_H, 0.0, 1.0) # поворот у верхнего угла
		node.rotation.x = -over * PI / 2
		node.position = g.at + Vector3(0, minf(s, high + 0.1), -maxf(0.0, s - high))
	(g.shape as CollisionShape3D).disabled = g.k > 0.35


## для снимка: всё на месте без игры
func show_all(open := 1) -> void:
	for i in open:
		_gates[i].k = 1.0
		_place_gate(_gates[i])
	_park(true)
	for l in _lamps:
		l.visible = true


# ===== жизнь =====

func _process(dt: float) -> void:
	if game == null or _room == null or not game.is_ready:
		return
	_tick -= dt
	if _tick <= 0.0:
		_tick = 0.25
		_look()
	for g: Dictionary in _gates:
		if g.k != g.want:
			if g.k in [0.0, 1.0]:
				play("gate", xf * (g.at + Vector3.UP * 3.0), 40.0)
			g.k = move_toward(g.k, g.want, dt / GATE_TIME)
			_place_gate(g)


func _look() -> void:
	var me := game.focus()
	if me == null:
		return
	var far := me.global_position.distance_to(xf.origin)
	_park(far < TRUCKS)
	var night := game.sys("night")
	var dark: bool = night != null and Night.dark(night.hour) > 0.5
	for l in _lamps:
		l.visible = dark
	_alarm = maxf(0.0, _alarm - 0.25)
	var mine: bool = work != null and work.job == "fire"
	var busy: bool = mine and work.busy()
	if busy and not _was_busy and far < HEAR and not (work.task and work.task.id == "drill"):
		alarm()
	_was_busy = busy
	var spots: Array[Vector3] = [me.global_position]
	var truck: Car = work.car() if mine else null
	if truck:
		spots.append(truck.global_position)
	for g: Dictionary in _gates:
		var p: Vector3 = xf * (g.at as Vector3)
		g.want = 1.0 if _alarm > 0.0 and far < NEAR or spots.any(func(s: Vector3) -> bool: return Vector2(s.x - p.x, s.z - p.z).length() < GATE_NEAR) else 0.0


## тревога: колокол, все ворота вверх
func alarm() -> void:
	_alarm = ALARM
	play("bell", at(data.points.bell), HEAR)
	var truck: Car = work.car() if work else null
	if truck:
		truck.extras.set_siren(true)


func play(n: String, pos: Vector3, reach: float) -> void:
	var sounds := game.sys("sounds") if game else null
	var stream := wav(n)
	if sounds and stream:
		sounds._shot(stream, pos, reach, 0.8, &"World", 1.0)


## две машины стоят в гараже, третье место занимает служебная
func _park(on: bool) -> void:
	if on == not _trucks.is_empty():
		return
	for c in _trucks:
		c.queue_free()
	_trucks.clear()
	if not on:
		return
	for d: Array in data.points.decor:
		var c := Car.create("fire")
		c.position = Vector3(d[0], float(d[1]) + c.height, d[2])
		c.rotation.y = deg_to_rad(d[3])
		c.set_meta("story_locked", true)
		_room.add_child(c)
		_trucks.append(c)


func show_record() -> void:
	var best: Variant = work.memo("drill_best") if work else null
	_board.text = "REKORD\n%s" % ("--:--" if best == null else "%d:%02d" % [int(best) / 60, int(best) % 60])


# ===== подсказки: шест и учения =====

func ask(pos: Vector3) -> Dictionary:
	if data.is_empty() or _slide:
		return {}
	var pole: Vector3 = xf * Vector3(data.points.pole[0], 3.6, data.points.pole[1])
	if absf(pos.y - pole.y) < 0.8 and Vector2(pos.x - pole.x, pos.z - pole.z).length() < REACH:
		return {dist = 0.5, at = pole, text = Words.t("Съехать по шесту"), call = func() -> void: _slide = true}
	var shield := at(data.points.record)
	if work and work.job == "fire" and not work.busy() and pos.distance_to(Vector3(shield.x, pos.y, shield.z)) < 2.5:
		return {dist = 1.0, at = shield, text = Words.t("Учения на время"), call = func() -> void: work.give("drill")}
	return {}


func _physics_process(dt: float) -> void:
	if not _slide:
		return
	var player := game.sys("player")
	var foot: Vector3 = xf * Vector3(data.points.pole[0], 0.16, data.points.pole[1])
	var high: float = player.global_position.y - SLIDE * dt
	_slide = high > foot.y and player.hp > 0
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(foot.x + 0.28, maxf(high, foot.y), foot.z)
	if not _slide:
		player.teleport(foot + xf.basis * Vector3(0.9, 0.05, 0), player.yaw)

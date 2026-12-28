class_name PoliceSite
extends Node3D
## Участок на улице Навои: дом, двор, дежурная часть, двери, шлагбаум, свет. Модели: tools/work/police/build.py.
## Место и точки: assets/work/police/place.json, всё в осях здания (+z к улице). Ставит work.gd: work, game, start().

const DIR := "res://assets/work/police/"
# ===== что можно крутить =====
const ROOM_ON := 70.0 ## м: ближе видно комнату внутри
const ROOM_OFF := 85.0
const FAR_FROM := 190.0 ## м: дальше простой вид
const FAR_END := 900.0
const DOOR_NEAR := 2.4 ## м
const DOOR_TIME := 0.45 ## с
const GATE_NEAR := 13.0 ## м: шлагбаум видит машину
const GATE_TIME := 1.1
const GATE_UP := 82.0 ## градусов
const BAND := [[0.045, 0.135, Color(0.05, 0.22, 0.62)], [-0.055, 0.035, Color(0.05, 0.5, 0.28)]] ## м от середины кузова: синяя и зелёная полосы
const AWAY := 11.0 ## м/с: фургон уезжает
const AWAY_FAR := 90.0 ## м от героя: исчез
const AWAY_MOST := 60.0 ## с
# ==============================

var work: Node
var game: Game
var data: Dictionary = {}
var xf := Transform3D.IDENTITY ## оси здания -> мир
var _mats := {}
var _files := {} ## файл -> {имя: Mesh}
var _root: Node3D
var _room: Node3D
var _doors: Array = [] ## [{node, shape, side}]
var _bar: Node3D
var _bar_shape: CollisionShape3D
var _door_k := 0.0
var _gate_k := 0.0
var _door_want := false
var _gate_want := false
var _lamps: Array[OmniLight3D] = []
var _wait := 0.0
var _dark := -1.0
var _leaving: Array = [] ## [{car, path, sums, at, speed, time}]

static var _stripes := {} ## вид машины + часть -> Mesh


func _init() -> void:
	var got: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + "place.json")) if FileAccess.file_exists(DIR + "place.json") else null
	data = got if got is Dictionary else {}
	if not data.is_empty():
		xf = Transform3D(Basis(Vector3.UP, deg_to_rad(data.yaw)), Vector3(data.x, data.get("y", 0.0), data.z))


func start() -> void:
	if data.is_empty() or _root:
		return
	_root = Node3D.new()
	_root.name = "House"
	_root.transform = xf
	add_child(_root)
	var near := _look("outside.glb")
	for m: MeshInstance3D in near:
		m.visibility_range_end = FAR_FROM
		_root.add_child(m)
	for m: MeshInstance3D in _look("far.glb"):
		m.visibility_range_begin = FAR_FROM
		m.visibility_range_end = FAR_END
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_root.add_child(m)
	_solids()
	_hang_doors()
	_hang_bar()
	for p: Array in data.night:
		var light := OmniLight3D.new()
		light.position = Vector3(p[0], p[1], p[2])
		light.light_color = Color(1.0, 0.86, 0.62)
		light.omni_range = 13.0
		light.light_energy = 1.6
		light.distance_fade_enabled = true
		light.distance_fade_begin = 60.0
		light.distance_fade_length = 20.0
		light.visible = false
		_root.add_child(light)
		_lamps.append(light)
	_night(0.0)


# ===== где что =====

## точка из place.json по имени -> мир
func spot(n: String) -> Vector3:
	var p: Array = data.get("points", {}).get(n, [0, 0, 0])
	return xf * Vector3(p[0], p[1], p[2])


## поворот человека или машины: градусы в осях здания -> мир. 180: лицом к улице
func yaw(deg := 0.0) -> float:
	return wrapf(xf.basis.get_euler().y + deg_to_rad(deg), -PI, PI)


## внутри дежурной части
func inside(pos: Vector3) -> bool:
	if data.is_empty():
		return false
	var p := xf.affine_inverse() * pos
	var r: Array = data.room
	return p.x > r[0] and p.x < r[2] and p.z > r[1] and p.z < r[3] and p.y > float(data.floor) - 0.6 and p.y < 4.2


## дорога пешком: от крыльца до стойки или обратно, точки мира
func way(names: Array) -> Array:
	return names.map(func(n: String) -> Vector3: return spot(n))


## модель из parts.glb: barrier, door, cap_police, baton, cuffs, wallet, radar, star
func part(id: String) -> MeshInstance3D:
	var mesh: Mesh = _file("parts.glb").get(id)
	if mesh == null:
		return null
	var out := MeshInstance3D.new()
	out.name = id
	out.mesh = mesh
	return out


# ===== служебные машины =====

const Convoy := preload("res://scripts/life/convoy.gd")


## work.gd зовёт для машины смены
func dress_car(car: Car) -> void:
	stripe(car)


## белый кузов и сине-зелёная полоса по бортам: полоса вырезана из самого кузова, поэтому лежит точно на нём
static func stripe(car: Car) -> void:
	car.paint(Color(0.95, 0.96, 0.97))
	for part_: Node in car.model.get_children():
		var mi := part_ as MeshInstance3D
		if mi == null or not (mi.name == "Body" or String(mi.name).begins_with("Door")) or mi.has_node("Stripe"):
			continue
		var key := car.kind + String(mi.name)
		if not _stripes.has(key):
			_stripes[key] = _band_mesh(mi.mesh, mi.position)
		if _stripes[key] != null:
			var out := MeshInstance3D.new()
			out.name = "Stripe"
			out.mesh = _stripes[key]
			out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.add_child(out)


static func _band_mesh(mesh: Mesh, at: Vector3) -> Mesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var any := false
	for s in mesh.get_surface_count():
		var old := mesh.surface_get_material(s)
		if old and old.resource_name in ["Glass", "Headlight", "Taillight"]:
			continue
		var a := mesh.surface_get_arrays(s)
		var points: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var list: Variant = a[Mesh.ARRAY_INDEX]
		var count: int = list.size() if list != null and not list.is_empty() else points.size()
		for i in range(0, count - 2, 3):
			var tri: Array = [0, 1, 2].map(func(k: int) -> Vector3: return points[list[i + k]] if count != points.size() or (list != null and not list.is_empty()) else points[i + k])
			var n: Vector3 = (tri[2] - tri[0]).cross(tri[1] - tri[0]).normalized()
			if absf(n.x) < 0.75 or signf(n.x) != signf(tri[0].x + at.x):
				continue
			for b: Array in BAND:
				var cut := _between(tri, b[0] - at.y, b[1] - at.y)
				for k in range(1, cut.size() - 1):
					for v: Vector3 in [cut[0], cut[k], cut[k + 1]]:
						tool.set_color(b[2])
						tool.set_normal(n)
						tool.add_vertex(v + n * 0.02)
					any = true
	if not any:
		return null
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = 0.35
	tool.set_material(paint)
	return tool.commit()


## часть треугольника между двумя высотами
static func _between(tri: Array, low: float, high: float) -> Array:
	for side: Array in [[low, 1.0], [high, -1.0]]:
		var out := []
		for i in tri.size():
			var p: Vector3 = tri[i]
			var q: Vector3 = tri[(i + 1) % tri.size()]
			var dp: float = (p.y - side[0]) * side[1]
			var dq: float = (q.y - side[0]) * side[1]
			if dp >= 0.0:
				out.append(p)
			if dp * dq < 0.0:
				out.append(p.lerp(q, dp / (dp - dq)))
		tri = out
	return tri


## фургон с задержанными уезжает сам: задача уже кончилась
func send_off(car: Car) -> void:
	car.wake()
	var look := -car.global_basis.z
	for far: float in [320.0, 200.0, 120.0]:
		var links: Array = Convoy.plan(car.global_position / U.STUD, look, (car.global_position + look * far) / U.STUD)
		if links.is_empty():
			continue
		var path := Convoy.line(links, car.global_position / U.STUD, (car.global_position + look * far) / U.STUD)
		if path.size() > 3:
			_leaving.append({car = car, path = path, sums = Convoy.lengths(path), at = 0.0, speed = 0.0, time = 0.0})
			return
	work.leave_car(car)


func _physics_process(dt: float) -> void:
	for l: Dictionary in _leaving.duplicate():
		if not is_instance_valid(l.car):
			_leaving.erase(l)
			continue
		var car: Car = l.car
		l.time += dt
		var end: bool = l.at >= l.sums[-1] - 1.0
		if end or l.time > AWAY_MOST or game.focus().global_position.distance_to(car.global_position) > AWAY_FAR:
			_leaving.erase(l)
			car.halt()
			work.leave_car(car)
			continue
		l.speed = move_toward(l.speed, AWAY, dt * 3.0)
		var p := Convoy.point(l.path, l.sums, l.at)
		var off: Vector3 = p[0] - car.global_position
		off.y = 0.0
		if off.length() < 8.0:
			l.at += l.speed * dt
		Convoy.pull(car, p[1] * l.speed + (off * 1.2).limit_length(4.0), p[1])


# ===== модели =====

func _look(file: String) -> Array:
	return _file(file).values().map(func(m: Mesh) -> MeshInstance3D:
		var out := MeshInstance3D.new()
		out.mesh = m
		return out)


func _file(file: String) -> Dictionary:
	if _files.has(file):
		return _files[file]
	var out := {}
	var scene: PackedScene = load(DIR + file) if ResourceLoader.exists(DIR + file) else null
	if scene:
		var top := scene.instantiate()
		for n: MeshInstance3D in top.find_children("*", "MeshInstance3D", true, false):
			for s in n.mesh.get_surface_count():
				var old := n.mesh.surface_get_material(s)
				n.mesh.surface_set_material(s, material(old.resource_name if old else "store"))
			out[String(n.name)] = n.mesh
		top.free()
	_files[file] = out
	return out


## store, metal, glass, glow, floor, window (тёмное окно), winlit (вечером горит), lamp, glowtext
func material(n: String) -> StandardMaterial3D:
	if _mats.has(n):
		return _mats[n]
	var phone := Game.quality == "phone"
	var m := StandardMaterial3D.new()
	m.resource_name = n
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.8
	if n in ["store", "floor"]:
		m.albedo_texture = _picture("floor.png" if n == "floor" else "atlas.png")
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if phone else BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	match n:
		"floor":
			m.roughness = 0.4
		"metal":
			m.metallic = 0.35
			m.roughness = 0.4
		"glow":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		"window", "winlit":
			m.roughness = 1.0 if phone else 0.15
			m.metallic_specular = 0.6
		"glass":
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color = Color(1, 1, 1, 0.28)
			m.roughness = 0.1
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			if phone:
				m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	if n in ["winlit", "lamp", "glowtext"]:
		m.emission_enabled = true
		m.emission = Color(1.0, 0.8, 0.5) if n != "glowtext" else Color(1, 1, 1)
		m.emission_energy_multiplier = 0.0
	_mats[n] = m
	return m


## картинки импортированы без мипмапов, вдали рябит
func _picture(file: String) -> Texture2D:
	var got := load(DIR + file) as Texture2D
	var image := got.get_image() if got else null
	if image == null or image.is_empty():
		return got
	if image.is_compressed():
		image.decompress()
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


# ===== стены, двери, шлагбаум =====

## выше 2,6 м, пол и ступени это город (камера и колёса их видят), низкое это предметы
static func is_wall(s: Array) -> bool:
	return s[4] >= 2.6 or s[1] - s[4] / 2.0 > 2.4 or s[1] + s[4] / 2.0 < 1.0 and minf(s[3], s[5]) > 1.5


func _solids() -> void:
	var walls := _body(Layers.CITY)
	var things := _body(Layers.PROPS)
	_root.add_child(walls)
	_root.add_child(things)
	for s: Array in data.solid:
		var turn := Basis(Vector3.UP, deg_to_rad(s[6]))
		if s.size() > 7:
			turn *= Basis(Vector3.RIGHT, deg_to_rad(s[7]))
		_box(walls if is_wall(s) else things, Vector3(s[0], s[1], s[2]), Vector3(s[3], s[4], s[5]), turn)


static func _body(layer: int) -> StaticBody3D:
	var out := StaticBody3D.new()
	out.collision_layer = layer
	out.collision_mask = 0
	return out


static func _box(body: Node, pos: Vector3, size: Vector3, turn := Basis.IDENTITY) -> CollisionShape3D:
	var out := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	out.shape = box
	out.transform = Transform3D(turn, pos)
	body.add_child(out)
	return out


func _hang_doors() -> void:
	var at: Array = data.points.door
	for side: float in [-1.0, 1.0]:
		var node := part("door")
		if node == null:
			return
		node.position = Vector3(at[0] + side * 1.2, at[1], at[2])
		node.rotation.y = 0.0 if side < 0.0 else PI
		var body := _body(Layers.CITY)
		node.add_child(body)
		_root.add_child(node, true)
		_doors.append({node = node, side = side, shape = _box(body, Vector3(0.6, 1.3, 0), Vector3(1.18, 2.6, 0.08))})


func _hang_bar() -> void:
	_bar = part("barrier")
	if _bar == null:
		return
	var at: Array = data.points.barrier
	_bar.position = Vector3(at[0], at[1], at[2])
	var body := _body(Layers.PROPS)
	_bar.add_child(body)
	_bar_shape = _box(body, Vector3(3.8, -0.3, 0), Vector3(7.4, 0.7, 0.12))
	_root.add_child(_bar)


func _process(dt: float) -> void:
	if _root == null or game == null:
		return
	_wait -= dt
	if _wait <= 0.0:
		_wait = 0.15
		_watch()
	if _door_k != (1.0 if _door_want else 0.0):
		_door_k = move_toward(_door_k, 1.0 if _door_want else 0.0, dt / DOOR_TIME)
		for d: Dictionary in _doors: # открываются внутрь
			var open: float = deg_to_rad(88.0) * smoothstep(0.0, 1.0, _door_k)
			d.node.rotation.y = open if d.side < 0.0 else PI - open
			(d.shape as CollisionShape3D).disabled = _door_k > 0.25
	if _bar and _gate_k != (1.0 if _gate_want else 0.0):
		_gate_k = move_toward(_gate_k, 1.0 if _gate_want else 0.0, dt / GATE_TIME)
		_bar.rotation.z = deg_to_rad(GATE_UP) * smoothstep(0.0, 1.0, _gate_k)
		_bar_shape.disabled = _gate_k > 0.3


func _watch() -> void:
	var focus := game.focus()
	if focus == null:
		return
	var far := focus.global_position.distance_to(xf.origin)
	_show_room(far)
	_night(_darkness())
	if far > 120.0:
		return
	var door := spot("door")
	_door_want = _near(focus.global_position, door)
	var people := game.sys("people")
	if people and not _door_want:
		for n: Object in people.near(door, DOOR_NEAR):
			_door_want = _door_want or n.get("seat") < 0
	var gate := xf * Vector3(data.points.gate[0], 0, data.points.barrier[2])
	_gate_want = false
	var registry := game.sys("registry")
	if registry:
		for e: Dictionary in registry.near(gate, GATE_NEAR):
			_gate_want = _gate_want or may_pass(e)


## служебные проходят всегда; любая машина может выехать со двора
func may_pass(e: Dictionary) -> bool:
	if e.kind == "police" or (e.car as Node).has_meta("work_car"):
		return true
	return e.driver == "player" and (xf.affine_inverse() * (e.pos as Vector3)).z < float(data.points.barrier[2]) + 0.5


static func _near(a: Vector3, b: Vector3) -> bool:
	return Vector2(a.x - b.x, a.z - b.z).length() < DOOR_NEAR and absf(a.y - b.y) < 2.0


func _show_room(far: float) -> void:
	if _room == null and far < ROOM_ON:
		_room = Node3D.new()
		_room.name = "Room"
		_root.add_child(_room)
		for m: MeshInstance3D in _look("inside.glb"):
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_room.add_child(m)
		var lights: Array = data.lights
		for p: Array in (lights.slice(0, 2) if Game.quality == "phone" else lights):
			var light := OmniLight3D.new()
			light.position = Vector3(p[0], p[1], p[2])
			light.light_color = Color(1.0, 0.97, 0.9)
			light.omni_range = 7.5
			light.light_energy = 0.55
			_room.add_child(light)
	elif _room and far > ROOM_OFF:
		_room.queue_free()
		_room = null


func _darkness() -> float:
	var night := game.sys("night")
	return preload("res://scripts/world/night.gd").dark(night.hour) if night else 0.0


## вечером горят окна, лампы и вывеска
func _night(k: float) -> void:
	if absf(k - _dark) < 0.02:
		return
	_dark = k
	material("winlit").emission_energy_multiplier = 1.1 * k
	material("lamp").emission_energy_multiplier = 0.15 + 2.2 * k
	material("glowtext").emission_energy_multiplier = 0.25 + 1.2 * k
	for light in _lamps:
		light.visible = k > 0.15
		light.light_energy = 1.6 * k

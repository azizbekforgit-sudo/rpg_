class_name City
extends Node3D
## Весь Навои из assets/map: куски 64 м грузятся вокруг target в фоне, дальние выгружаются.
## Координаты мира = координаты Roblox / 3.571, оси те же (X восток, Z юг, Y вверх).

signal ready_around ## всё рядом с target загружено, можно убирать экран загрузки

const DIR := "res://assets/map/"
## матовые классы рисуются одним материалом: в разы меньше вызовов отрисовки
const MERGE := ["plastic", "wood", "fabric", "stone", "asphalt", "ground", "grass"]
const LOOK := { # класс: шероховатость, металл, свечение, сила пятен, размер пятен (м)
	"plastic": [0.75, 0.0, 0.0, 0.05, 3.0], "neon": [0.6, 0.0, 0.25, 0.0, 1.0], "wood": [0.85, 0.0, 0.0, 0.35, 0.7],
	"metal": [0.4, 0.6, 0.0, 0.08, 1.5], "grass": [1.0, 0.0, 0.0, 0.55, 1.6], "fabric": [1.0, 0.0, 0.0, 0.15, 0.4],
	"asphalt": [0.95, 0.0, 0.0, 0.3, 1.2], "ground": [1.0, 0.0, 0.0, 0.4, 2.0], "glass": [0.08, 0.1, 0.0, 0.0, 1.0],
	"stone": [0.9, 0.0, 0.0, 0.18, 1.4],
}

@export var target: Node3D
@export var far := 450.0 ## м: крупное (дома, дороги)
@export var mid := 150.0 ## м: среднее (окна, кроны, столбы)
@export var near := 55.0 ## м: мелочь
@export var solid := 90.0 ## м: столкновения
@export var per_frame := 3 ## кусков за кадр

var signs: Signs
var chunk := 64.0
var classes: Array = []
var chunks := {} ## имя -> true
var _live := {} ## имя -> {node, solid: PackedFloat32Array, body: RID, shapes: [RID]}
var _busy := {} ## имя -> номер задачи
var _done: Array = []
var _lock := Mutex.new()
var _meshes: Array[Mesh] = []
var _mats: Array[Material] = []
var _told := false
var worst := {accept = 0.0, solid = 0.0, frame = 0.0} ## мс, самый долгий кусок работы (для замера)
var _shared: ShaderMaterial


func _ready() -> void:
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "index.json"))
	chunk = info.chunk
	classes = info.classes
	chunks = info.chunks
	_meshes = [_block(), _cylinder(), _ball(), _wedge()]
	var noise := NoiseTexture2D.new()
	noise.seamless = true
	noise.width = 256
	noise.height = 256
	noise.noise = FastNoiseLite.new()
	noise.noise.frequency = 0.05
	for c: String in classes:
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/part_glass.gdshader") if c == "glass" else preload("res://shaders/part.gdshader")
		var v: Array = LOOK[c]
		for i in 5:
			m.set_shader_parameter(["rough", "metal", "glow", "grain", "grain_size"][i], v[i])
		m.set_shader_parameter("noise_tex", noise)
		if c == "grass":
			m.set_shader_parameter("mute", 0.4) # трава тёплая, не кислотная
		_mats.append(m)
	var shared := ShaderMaterial.new()
	shared.shader = preload("res://shaders/part.gdshader")
	shared.set_shader_parameter("merged", true)
	shared.set_shader_parameter("noise_tex", noise)
	_shared = shared
	_accept("big", _read("big"))
	var trees := Trees.new() # старые деревья из карты убраны, ставим новые модели
	trees.city = self
	add_child(trees)
	var lamps := Lamps.new()
	lamps.name = "Lamps"
	lamps.city = self
	add_child(lamps)
	signs = Signs.new()
	add_child(signs)


func _exit_tree() -> void:
	for t: int in _busy.values():
		WorkerThreadPool.wait_for_task_completion(t)
	for n: String in _live.keys():
		_drop(n)


func _process(_dt: float) -> void:
	if target == null:
		return
	var at := target.global_position
	var began := Time.get_ticks_usec()
	_lock.lock()
	var got := _done.slice(0, per_frame)
	_done = _done.slice(per_frame)
	_lock.unlock()
	for i in got.size():
		var g: Array = got[i]
		if i > 0 and Time.get_ticks_usec() - began > 3000: # остальные в следующий кадр
			_lock.lock()
			_done = got.slice(i) + _done
			_lock.unlock()
			break
		WorkerThreadPool.wait_for_task_completion(_busy[g[0]])
		_busy.erase(g[0])
		var t := Time.get_ticks_usec()
		_accept(g[0], g[1])
		worst.accept = maxf(worst.accept, (Time.get_ticks_usec() - t) / 1000.0)
	var r := ceili(far / chunk)
	var cx := floori(at.x / chunk)
	var cz := floori(at.z / chunk)
	var want: Array = []
	for x in range(cx - r, cx + r + 1):
		for z in range(cz - r, cz + r + 1):
			var n := "%d_%d" % [x, z]
			if chunks.has(n) and not _live.has(n) and not _busy.has(n):
				var d := _dist(n, at)
				if d < far:
					want.append([d, n])
	want.sort()
	for w: Array in want.slice(0, 8 - _busy.size()):
		var n: String = w[1]
		_busy[n] = WorkerThreadPool.add_task(_load.bind(n))
	for n: String in _live.keys():
		if n == "big":
			continue
		var d := _dist(n, at)
		if d > far + chunk:
			_drop(n)
		else:
			var t := Time.get_ticks_usec()
			_solid(n, d < solid)
			worst.solid = maxf(worst.solid, (Time.get_ticks_usec() - t) / 1000.0)
	worst.frame = maxf(worst.frame, (Time.get_ticks_usec() - began) / 1000.0)
	if want.is_empty() and _busy.is_empty() and not _told:
		_told = true
		ready_around.emit()


## Мгновенный перенос (сюжет, больница): вызвать, поставить target, ждать ready_around
func jump() -> void:
	_told = false


func _dist(n: String, at: Vector3) -> float:
	var p := n.split("_")
	var a := Vector2(p[0].to_int(), p[1].to_int()) * chunk
	var q := Vector2(at.x, at.z)
	return q.distance_to(q.clamp(a, a + Vector2.ONE * chunk))


func _load(n: String) -> void:
	var data := _read(n)
	_lock.lock()
	_done.append([n, data])
	_lock.unlock()


func _read(n: String) -> Dictionary:
	var f := FileAccess.open(DIR + n + ".nvm", FileAccess.READ)
	f.get_32()
	var count := f.get_32()
	var solids := f.get_32()
	var groups: Array = []
	for i in count:
		var g := [f.get_32(), f.get_32(), f.get_32(), f.get_32()]
		g.append(f.get_buffer(g[3] * 64).to_float32_array())
		groups.append(g)
	return {groups = merge(groups, classes), solid = f.get_buffer(solids * 64).to_float32_array()}


## группы [форма, класс, даль, штук, буфер] матовых классов склеиваются в одну с классом -1;
## у каждой детали после 16 чисел ещё 4: шероховатость, пятна, их размер, приглушение травы
static func merge(groups: Array, class_names: Array) -> Array:
	var out: Array = []
	var joined := {} ## [форма, даль] -> [штук, буфер]
	for g: Array in groups:
		var title: String = class_names[g[1]]
		if not title in MERGE:
			out.append(g)
			continue
		var v: Array = LOOK[title]
		var extra := PackedFloat32Array([v[0], v[3], v[4], 0.4 if title == "grass" else 0.0])
		var key := [g[0], g[2]]
		if not joined.has(key):
			joined[key] = [0, PackedFloat32Array()]
		var buffer: PackedFloat32Array = joined[key][1]
		var source: PackedFloat32Array = g[4]
		for i in int(g[3]):
			buffer.append_array(source.slice(i * 16, i * 16 + 16))
			buffer.append_array(extra)
		joined[key] = [joined[key][0] + g[3], buffer]
	for key: Array in joined:
		out.append([key[0], -1, key[1], joined[key][0], joined[key][1]])
	return out


## яркость свечения класса (night.gd)
func set_glow(title: String, value: float) -> void:
	var i := classes.find(title)
	if i >= 0 and i < _mats.size():
		_mats[i].set_shader_parameter("glow", value)


## убрать с карты детали предмета (props.gd): mine(точка) говорит, его ли деталь. Возвращает, что вернуть.
func take(at: Vector3, reach: float, mine: Callable) -> Array:
	var out: Array = []
	for n: String in _live:
		if n == "big" or _dist(n, at) > reach:
			continue
		var c: Dictionary = _live[n]
		var origin: Vector3 = c.node.position
		for mi: MultiMeshInstance3D in c.node.get_children():
			var mm := mi.multimesh
			for i in mm.instance_count:
				var t := mm.get_instance_transform(i)
				var p := origin + t.origin
				if absf(p.x - at.x) > reach or absf(p.z - at.z) > reach:
					continue
				if not _loose_part(t.basis, p, at.y, reach) or not mine.call(p):
					continue
				var height := absf(t.basis.x.y) + absf(t.basis.y.y) + absf(t.basis.z.y)
				var material := mi.material_override
				out.append({chunk = n, node = c.node, mi = mi, index = i, local = t, mesh = mm.mesh, xform = Transform3D(t.basis, p),
					low = p.y - height / 2, color = mm.get_instance_color(i),
					glass = _mats.find(material) >= 0 and classes[_mats.find(material)] == "glass"})
				mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), t.origin))
		var keep := PackedFloat32Array()
		var removed := PackedFloat32Array()
		var s: PackedFloat32Array = c.solid
		for o in range(0, s.size(), 16):
			var p := origin + Vector3(s[o + 3], s[o + 7], s[o + 11])
			var b := Basis.from_scale(Vector3(s[o + 12], s[o + 13], s[o + 14]))
			if absf(p.x - at.x) <= reach and absf(p.z - at.z) <= reach and _loose_part(b, p, at.y, reach) and mine.call(p):
				removed.append_array(s.slice(o, o + 16))
			else:
				keep.append_array(s.slice(o, o + 16))
		if not removed.is_empty():
			c.solid = keep
			out.append({chunk = n, node = c.node, solid = removed})
			_rebuild_solid(n)
	return out


## не земля, не стена дома и не плитка под колёсами
func _loose_part(b: Basis, p: Vector3, ground: float, reach: float) -> bool:
	var size := Vector3(b.x.length(), b.y.length(), b.z.length())
	var height := absf(b.x.y) + absf(b.y.y) + absf(b.z.y)
	return maxf(size.x, maxf(size.y, size.z)) <= 26.0 * U.STUD and minf(size.x, size.z) <= reach * 2 and not (height < 0.35 * U.STUD and p.y < ground)


func give_back(taken: Array) -> void:
	for d: Dictionary in taken:
		if not _live.has(d.chunk) or _live[d.chunk].node != d.node:
			continue # кусок перезагружен и уже целый
		if d.has("solid"):
			var solids: PackedFloat32Array = _live[d.chunk].solid
			solids.append_array(d.solid)
			_live[d.chunk].solid = solids
			_rebuild_solid(d.chunk)
		else:
			(d.mi as MultiMeshInstance3D).multimesh.set_instance_transform(d.index, d.local)


func _rebuild_solid(n: String) -> void:
	if _live[n].body.is_valid():
		_free_body(_live[n])
		_solid(n, true)


func _accept(n: String, data: Dictionary) -> void:
	var node := Node3D.new()
	node.name = "c" + n
	if n != "big":
		var p := n.split("_")
		node.position = Vector3(p[0].to_int() * chunk, 0, p[1].to_int() * chunk)
	for g: Array in data.groups:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = g[1] < 0
		mm.mesh = _meshes[g[0]]
		mm.instance_count = g[3]
		mm.buffer = g[4]
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = _shared if g[1] < 0 else _mats[g[1]]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if g[2] == 2 or (g[2] == 1 and Game.quality == "phone") or (g[1] >= 0 and classes[g[1]] == "glass") else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if n != "big" and g[2] > 0:
			mi.visibility_range_end = (mid if g[2] == 1 else near) + chunk * 0.7
		node.add_child(mi)
	add_child(node)
	_live[n] = {node = node, solid = data.solid, body = RID(), shapes = []}
	if n == "big":
		_solid(n, true)


func _solid(n: String, on: bool) -> void:
	var c: Dictionary = _live[n]
	if on == c.body.is_valid():
		return
	if not on:
		_free_body(c)
		return
	var s: PackedFloat32Array = c.solid
	var body := PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
	PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_TRANSFORM, c.node.global_transform)
	for o in range(0, s.size(), 16):
		var size := Vector3(s[o + 12], s[o + 13], s[o + 14]).max(Vector3.ONE * 0.02)
		var t := Transform3D(Vector3(s[o], s[o + 4], s[o + 8]), Vector3(s[o + 1], s[o + 5], s[o + 9]), Vector3(s[o + 2], s[o + 6], s[o + 10]), Vector3(s[o + 3], s[o + 7], s[o + 11]))
		var shape: RID
		match int(s[o + 15]):
			1: # цилиндр Roblox лежит вдоль X
				shape = PhysicsServer3D.cylinder_shape_create()
				PhysicsServer3D.shape_set_data(shape, {radius = size.y / 2, height = size.x})
				t.basis = t.basis * Basis(Vector3.BACK, PI / 2)
			2:
				shape = PhysicsServer3D.sphere_shape_create()
				PhysicsServer3D.shape_set_data(shape, size.x / 2)
			3:
				shape = PhysicsServer3D.convex_polygon_shape_create()
				var pts := PackedVector3Array()
				for q: Vector3 in WEDGE:
					pts.append(q * size)
				PhysicsServer3D.shape_set_data(shape, pts)
			_:
				shape = PhysicsServer3D.box_shape_create()
				PhysicsServer3D.shape_set_data(shape, size / 2)
		PhysicsServer3D.shape_set_margin(shape, minf(0.02, minf(size.x, minf(size.y, size.z)) * 0.2))
		PhysicsServer3D.body_add_shape(body, shape, t)
		c.shapes.append(shape)
	PhysicsServer3D.body_attach_object_instance_id(body, get_instance_id())
	PhysicsServer3D.body_set_space(body, get_world_3d().space)
	c.body = body


func _free_body(c: Dictionary) -> void:
	if c.body.is_valid():
		PhysicsServer3D.free_rid(c.body)
	for s: RID in c.shapes:
		PhysicsServer3D.free_rid(s)
	c.body = RID()
	c.shapes = []


func _drop(n: String) -> void:
	_free_body(_live[n])
	_live[n].node.queue_free()
	_live.erase(n)


# ===== формы размером 1 =====
const WEDGE := [Vector3(-.5, -.5, -.5), Vector3(.5, -.5, -.5), Vector3(.5, -.5, .5), Vector3(-.5, -.5, .5), Vector3(-.5, .5, .5), Vector3(.5, .5, .5)]


func _block() -> Mesh:
	return BoxMesh.new()


func _ball() -> Mesh:
	var m := SphereMesh.new()
	m.radius = 0.5
	m.height = 1.0
	m.radial_segments = 10
	m.rings = 5
	return m


func _cylinder() -> Mesh:
	var m := CylinderMesh.new()
	m.top_radius = 0.5
	m.bottom_radius = 0.5
	m.height = 1.0
	m.radial_segments = 12
	m.rings = 0
	var st := SurfaceTool.new()
	st.append_from(m, 0, Transform3D(Basis(Vector3.BACK, PI / 2), Vector3.ZERO))
	return st.commit()


## клин Roblox: полная стенка сзади (+Z), скат смотрит вперёд и вверх
func _wedge() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face: Array in [[0, 3, 2, 1], [3, 4, 5, 2], [0, 1, 5, 4], [0, 4, 3], [1, 2, 5]]:
		var a: Vector3 = WEDGE[face[0]]
		for i in range(1, face.size() - 1):
			var b: Vector3 = WEDGE[face[i]]
			var c: Vector3 = WEDGE[face[i + 1]]
			var nrm := (c - a).cross(b - a).normalized()
			var out := nrm.dot(a + b + c - Vector3(0, -.5, .5)) > 0
			for v: Vector3 in ([a, b, c] if out else [a, c, b]):
				st.set_normal(nrm if out else -nrm)
				st.add_vertex(v)
	return st.commit()

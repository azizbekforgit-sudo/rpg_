class_name Lamps
extends Streamed
## Все фонари из assets/map/green.json: ближние целиком по кускам 64 м, дальние простые по клеткам 192 м.
## Свет ламп делает night.gd: места в chunks, яркость стекла set_glow().

const CHUNK := 64.0
const FAR_CELL := 128.0
const Roads := preload("res://scripts/cars/road_graph.gd")
const AVENUE_REACH := 16.0 ## м от края проспекта: двойной фонарь здесь кованый

var far_from := 120.0
var chunks := {} ## ключ куска -> Array записей [id, вид, x, y, z, yaw]
var material: ShaderMaterial
var hidden := {} ## id сбитых
var pools: LampPools ## пятна света под этими фонарями (night.gd)
var forged := {} ## id двойных фонарей на проспектах: другая модель, свет и физика те же
var _bodies := {}
var _full: Array[ArrayMesh] = []
var _simple: Array[ArrayMesh] = []


func _ready() -> void:
	if Game.quality == "phone":
		far_from = 90.0
	cell = FAR_CELL
	detail = far_from
	reach = city.far
	threaded = true
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Trees.FILE)).chunks
	material = ShaderMaterial.new()
	material.shader = preload("res://shaders/lamp.gdshader")
	for kind in LampMesh.HEADS.size():
		_full.append(LampMesh.build(kind, 0))
		_simple.append(LampMesh.build(kind, 1))
	for key: String in raw:
		var rows: Array = (raw[key].l as Array).filter(func(r: Array) -> bool: return not (Hide.point(r[2], r[4]) or Hide.on_road(r[2], r[4]) or Hide.in_work(r[2], r[4])))
		if rows.is_empty():
			continue
		chunks[key] = Trees.pack(rows)
		for r: Array in rows:
			if int(r[1]) == LampMesh.DOUBLE and _on_avenue(float(r[2]), float(r[4])):
				forged[int(r[0])] = true
		var p := key.split("_")
		Trees._push(_cells, Vector2i((Vector2(p[0].to_int(), p[1].to_int()) * CHUNK / FAR_CELL).floor()), key)


## ближайшая дорога это проспект (speed = 2 в графе); x, z в метрах, граф в studs
static func _on_avenue(x: float, z: float) -> bool:
	var found := Roads.nearest_link(Vector3(x, 0, z) / U.STUD)
	if found.is_empty():
		return false
	var road: Dictionary = Roads.links[found.link]
	var half: float = ((road.fwd + road.back) * road.w + road.median) / 2.0
	return road.speed == 2 and found.dist <= half + AVENUE_REACH / U.STUD


## вид модели записи фонаря
func _model(l: Variant) -> int:
	return LampMesh.FORGED if forged.has(int(l[0])) else int(l[1])


## в фоне: [вид -> буфер MultiMesh всей клетки, [[вид, угол куска, буфер]] по кускам, если близко]
func prepare(big: Vector2i, detailed: bool) -> Variant:
	var all := {}
	var close: Array = []
	for key: String in _cells[big]:
		var kinds := {}
		for l: PackedFloat64Array in chunks[key]:
			if not hidden.has(int(l[0])):
				Trees._push(kinds, _model(l), Transform3D(Basis(Vector3.UP, float(l[5])), Vector3(l[2], l[3], l[4])))
		var p := key.split("_")
		for kind: int in kinds:
			var rows := PackedFloat32Array()
			for at: Transform3D in kinds[kind]:
				put(rows, at)
			var sum: PackedFloat32Array = all.get(kind, PackedFloat32Array())
			sum.append_array(rows)
			all[kind] = sum
			if detailed:
				close.append([kind, Vector2(p[0].to_int(), p[1].to_int()) * CHUNK, rows])
	return [all, close]


## дальние фонари клетки по видам (до 5 вызовов), ближние по кускам
func place(big: Vector2i, detailed: bool, data: Variant) -> Array:
	var close: Array = []
	for one: Array in data[1]:
		close.append(_spawn(_full[one[0]], one[2], AABB(Vector3(one[1].x, 0, one[1].y), Vector3(CHUNK, 12, CHUNK))))
	var origin := Vector2(big) * FAR_CELL
	var box := AABB(Vector3(origin.x, 0, origin.y), Vector3(FAR_CELL, 12, FAR_CELL))
	var distant: Array = []
	for kind: int in data[0]:
		var mi := _spawn(_simple[kind], data[0][kind], box)
		mi.visibility_range_end = city.far
		if detailed:
			mi.visibility_range_begin = far_from
		distant.append(mi)
	if detailed: # пока дальняя модель скрыта (близко), видна подробная
		for mi: MultiMeshInstance3D in close:
			mi.visibility_parent = mi.get_path_to(distant[0])
	return [distant, close]


func _exit_tree() -> void:
	super()
	for key: String in _bodies.keys():
		_free(key)


func _process(dt: float) -> void:
	super(dt)
	if city == null or city.target == null:
		return
	var at := Vector2(city.target.global_position.x, city.target.global_position.z)
	var centre := Vector2i((at / CHUNK).floor())
	var r := ceili(city.solid / CHUNK)
	var want := {}
	for x in range(centre.x - r, centre.x + r + 1):
		for z in range(centre.y - r, centre.y + r + 1):
			var a := Vector2(x, z) * CHUNK
			var key := "%d_%d" % [x, z]
			if chunks.has(key) and at.distance_to(at.clamp(a, a + Vector2.ONE * CHUNK)) < city.solid:
				want[key] = true
	for key: String in _bodies.keys():
		if not want.has(key):
			_free(key)
	for key: String in want:
		if not _bodies.has(key):
			_solid(key)
			return


## копия одного фонаря в начале координат; сбитый гаснет
func piece(key: String, id: int) -> MeshInstance3D:
	for l: Array in chunks.get(key, []):
		if int(l[0]) == id:
			var mi := MeshInstance3D.new()
			mi.mesh = _full[_model(l)]
			var dead := material.duplicate() as ShaderMaterial
			dead.set_shader_parameter("glow", 0.0)
			mi.material_override = dead
			mi.basis = Basis(Vector3.UP, float(l[5]))
			return mi
	return null


func set_hidden(key: String, id: int, on: bool) -> void:
	_settle() # фоновый расчёт читает hidden
	if on:
		hidden[id] = true
	else:
		hidden.erase(id)
	var p := key.split("_")
	remake(Vector2i((Vector2(p[0].to_int(), p[1].to_int()) * CHUNK / cell).floor()))
	if pools:
		pools.remake(Vector2i((Vector2(p[0].to_int(), p[1].to_int()) * CHUNK / pools.cell).floor()))
	if _bodies.has(key):
		_free(key)
		_solid(key)


func set_glow(value: float) -> void:
	material.set_shader_parameter("glow", value)


func _spawn(mesh: Mesh, rows: PackedFloat32Array, box: AABB) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = rows.size() / 12
	mm.buffer = rows
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = material
	mi.custom_aabb = box
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _solid(key: String) -> void:
	var body := PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
	PhysicsServer3D.body_set_collision_layer(body, Layers.PROPS)
	var shapes: Array = []
	for l: PackedFloat64Array in chunks[key]:
		if hidden.has(int(l[0])):
			continue
		var shape := PhysicsServer3D.cylinder_shape_create()
		PhysicsServer3D.shape_set_data(shape, {radius = 0.12, height = 4.0})
		PhysicsServer3D.body_add_shape(body, shape, Transform3D(Basis.IDENTITY, Vector3(l[2], float(l[3]) + 2.0, l[4])))
		shapes.append(shape)
	PhysicsServer3D.body_attach_object_instance_id(body, city.get_instance_id())
	PhysicsServer3D.body_set_space(body, get_world_3d().space)
	_bodies[key] = {body = body, shapes = shapes}


func _free(key: String) -> void:
	PhysicsServer3D.free_rid(_bodies[key].body)
	for s: RID in _bodies[key].shapes:
		PhysicsServer3D.free_rid(s)
	_bodies.erase(key)

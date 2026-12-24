class_name Trees
extends Streamed
## Все деревья из assets/map/green.json. Ближе near модель целиком, дальше проще, совсем далеко одна на 192 м.
## Твёрдое только у ствола и только рядом с city.target.

const FILE := "res://assets/map/green.json"
const CHUNK := 64.0
const FAR_CELL := 192.0
const WIND := 0.09 ## м, размах кроны на ветру

var near := 80.0 ## м до середины куска: ближе 45 м у соседнего куска всегда целая модель
var far_from := 220.0
var chunks := {} ## ключ куска -> Array записей [id, x, y, z, yaw, ствол, вид]
var _bodies := {} ## ключ -> {body: RID, shapes: Array, ids: PackedInt32Array}
var _meshes := {}
var _material: ShaderMaterial
var _blob: Mesh
var hidden := {} ## id сбитого -> [[номер узла MultiMesh, место в нём, прежний Transform3D]]
var _phone := false


func _ready() -> void:
	_phone = Game.quality == "phone"
	if _phone:
		near = 45.0
		far_from = 150.0
	cell = FAR_CELL
	detail = far_from
	reach = city.far
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FILE)).chunks
	_material = ShaderMaterial.new()
	_material.shader = preload("res://shaders/tree.gdshader")
	_material.set_shader_parameter("wind", 0.0 if _phone else WIND)
	_blob = TreeMesh.build_far()
	for key: String in raw:
		if (raw[key].t as Array).is_empty():
			continue
		chunks[key] = pack(raw[key].t)
		var p := key.split("_")
		var big := Vector2i((Vector2(p[0].to_int(), p[1].to_int()) * CHUNK / FAR_CELL).floor())
		_push(_cells, big, key)


## записи green.json плотными массивами: обычные Array на десятки тысяч деревьев и фонарей лишние мегабайты
static func pack(rows: Array) -> Array:
	return rows.map(func(r: Array) -> PackedFloat64Array: return PackedFloat64Array(r))


## дальняя модель клетки и, если близко, ближние и средние по кускам
func build(big: Vector2i, detailed: bool) -> Array:
	var far: Array = [] ## [[Transform3D, Color]]
	var close: Array = []
	for key: String in _cells[big]:
		var p := key.split("_")
		var corner := Vector2(p[0].to_int(), p[1].to_int()) * CHUNK
		var groups := {} ## [порода, вариант] -> [[Transform3D, Color]]
		var simple := {} ## порода -> то же
		var street := street_trunk(chunks[key])
		for t: PackedFloat64Array in chunks[key]:
			var id := int(t[0])
			if hidden.has(id):
				continue
			var kind := TreeMesh.species(id, int(t[6]), street)
			var color := tint(id, kind)
			if detailed:
				var row := [_place(t, kind, false), color, id]
				_push(groups, [kind, id % 3], row)
				_push(simple, kind, row)
			far.append([_place(t, kind, true), color * (Color(0.6, 0.65, 0.8) if kind == TreeMesh.SPRUCE else Color.WHITE), id])
		var box := AABB(Vector3(corner.x, 0, corner.y), Vector3(CHUNK, 14, CHUNK))
		for g: Array in groups:
			var mi := _spawn(_mesh(g[0], g[1], 0), groups[g], box, true)
			mi.visibility_range_end = near
			_fade(mi, _phone)
			close.append(mi)
		for kind: int in simple:
			var mi := _spawn(_mesh(kind, 0, 1), simple[kind], box, false)
			mi.visibility_range_begin = near
			_fade(mi, _phone)
			close.append(mi)
	var origin := Vector2(big) * FAR_CELL
	var distant := _spawn(_blob, far, AABB(Vector3(origin.x, 0, origin.y), Vector3(FAR_CELL, 14, FAR_CELL)), false)
	distant.visibility_range_end = city.far
	if detailed:
		distant.visibility_range_begin = far_from
		for mi: MultiMeshInstance3D in close: # пока виден дальний, ближние этой клетки скрыты
			mi.visibility_parent = mi.get_path_to(distant)
	return [[distant], close]


## размер дерева 0..1: у самых толстых и высоких ближе к 1
static func size_of(id: int) -> float:
	return fmod(id * 0.618, 1.0)


## где стоит дерево: ближняя и средняя модели в метрах, дальняя вытянута из единичной
static func _place(t: PackedFloat64Array, kind: int, distant: bool) -> Transform3D:
	var scale := 0.85 + 0.35 * size_of(int(t[0]))
	var turn := Basis(Vector3.UP, t[4])
	var at := Vector3(t[1], t[2], t[3])
	if distant:
		return Transform3D(turn.scaled_local(Vector3(TreeMesh.WIDTH[kind], TreeMesh.HEIGHT[kind], TreeMesh.WIDTH[kind]) * scale), at)
	return Transform3D(turn.scaled(Vector3.ONE * scale), at)


func _exit_tree() -> void:
	for key: String in _bodies.keys():
		_free(key)


func _process(dt: float) -> void:
	super(dt)
	if city == null or city.target == null:
		return
	var at := city.target.global_position
	var centre := Vector2i(floori(at.x / CHUNK), floori(at.z / CHUNK))
	var want := {}
	var r := ceili(city.solid / CHUNK)
	for x in range(centre.x - r, centre.x + r + 1):
		for z in range(centre.y - r, centre.y + r + 1):
			var q := Vector2(at.x, at.z)
			var a := Vector2(x, z) * CHUNK
			var key := "%d_%d" % [x, z]
			if chunks.has(key) and q.distance_to(q.clamp(a, a + Vector2.ONE * CHUNK)) < city.solid:
				want[key] = true
	for key: String in _bodies.keys():
		if not want.has(key):
			_free(key)
	for key: String in want:
		if not _bodies.has(key):
			_solid(key)
			return # по куску за кадр


## копия одного дерева в начале координат (основание в нуле)
func piece(key: String, id: int) -> MultiMeshInstance3D:
	var street := street_trunk(chunks.get(key, []))
	for t: PackedFloat64Array in chunks.get(key, []):
		if int(t[0]) != id:
			continue
		var kind := TreeMesh.species(id, int(t[6]), street)
		var row := [Transform3D(_place(t, kind, false).basis, Vector3.ZERO), tint(id, kind), id]
		var mi := _spawn(_mesh(kind, id % 3, 0), [row], AABB(Vector3(-6, -6, -6), Vector3(12, 18, 12)), true)
		remove_child(mi)
		return mi
	return null


## убрать одно дерево или вернуть. Клетку не пересобираем: это сотни деревьев и рывок в миг удара
func set_hidden(key: String, id: int, on: bool) -> void:
	if on == hidden.has(id):
		return
	var p := key.split("_")
	var big := Vector2i((Vector2(p[0].to_int(), p[1].to_int()) * CHUNK / cell).floor())
	if on:
		var spots: Array = []
		if _built.has(big):
			for mi: MultiMeshInstance3D in _built[big].near + _built[big].far:
				var i: int = (mi.get_meta("ids") as PackedInt32Array).find(id)
				if i >= 0:
					var was := mi.multimesh.get_instance_transform(i)
					spots.append([mi.get_instance_id(), i, was])
					mi.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), was.origin))
		hidden[id] = spots
	else:
		var spots: Array = hidden[id]
		hidden.erase(id)
		if _built.has(big):
			if not spots.is_empty() and spots.all(func(s: Array) -> bool: return is_instance_id_valid(s[0]) and not (instance_from_id(s[0]) as Node).is_queued_for_deletion()):
				for s: Array in spots:
					(instance_from_id(s[0]) as MultiMeshInstance3D).multimesh.set_instance_transform(s[1], s[2])
			else: # пока лежало, клетку построили заново уже без него
				_make(big, _built[big].detail)
	if _bodies.has(key):
		var n: int = _bodies[key].ids.find(id)
		if n >= 0:
			PhysicsServer3D.body_set_shape_disabled(_bodies[key].body, n, on)


## самый частый ствол куска: по нему выбирается порода всей улицы
static func street_trunk(rows: Array) -> float:
	var count := {}
	var best := 1.2
	for t in rows:
		var thick := float(t[5])
		count[thick] = count.get(thick, 0) + 1
		if count[thick] > count.get(best, 0):
			best = thick
	return best


## оттенок листвы: разброс ±6 %, у 1 из 14 золотая осень
static func tint(id: int, kind: int) -> Color:
	var k := 0.94 + 0.12 * fmod(id * 0.7548, 1.0)
	if id % 14 == 9 and kind != TreeMesh.SPRUCE and kind != TreeMesh.BUSH:
		var gold := Color8(190, 140, 50).srgb_to_linear()
		var mid := TreeMesh.MID.srgb_to_linear()
		return Color(gold.r / mid.r, gold.g / mid.g, gold.b / mid.b) * k
	return Color(k, k, 2.0 - k)


static func _push(into: Dictionary, key: Variant, row: Variant) -> void:
	if not into.has(key):
		into[key] = []
	into[key].append(row)


func _mesh(kind: int, variant: int, lod: int) -> Mesh:
	var key := kind * 100 + variant * 10 + lod
	if not _meshes.has(key):
		_meshes[key] = TreeMesh.build(kind, variant, lod)
	return _meshes[key]


func _spawn(mesh: Mesh, rows: Array, box: AABB, shadow: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = rows.size()
	var ids := PackedInt32Array()
	for i in rows.size():
		mm.set_instance_transform(i, rows[i][0])
		mm.set_instance_custom_data(i, rows[i][1])
		ids.append(rows[i][2])
	var mi := MultiMeshInstance3D.new()
	mi.set_meta("ids", ids) # чьё место в сетке: по нему прячем сбитое
	mi.multimesh = mm
	mi.material_override = _material
	mi.custom_aabb = box # одна середина у ближней и средней модели: переключаются вместе
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _fade(mi: MultiMeshInstance3D, phone: bool) -> void:
	if phone:
		return
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	if mi.visibility_range_begin > 0:
		mi.visibility_range_begin_margin = 5.0
	else:
		mi.visibility_range_end_margin = 5.0


func _solid(key: String) -> void:
	var body := PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
	PhysicsServer3D.body_set_collision_layer(body, Layers.PROPS)
	var shapes: Array = []
	var ids := PackedInt32Array()
	var street := street_trunk(chunks[key])
	for t: PackedFloat64Array in chunks[key]:
		var kind := TreeMesh.species(int(t[0]), int(t[6]), street)
		if TreeMesh.TRUNK_R[kind] <= 0.0:
			continue
		var shape := PhysicsServer3D.cylinder_shape_create()
		PhysicsServer3D.shape_set_data(shape, {radius = TreeMesh.TRUNK_R[kind], height = 3.0})
		PhysicsServer3D.body_add_shape(body, shape, Transform3D(Basis.IDENTITY, Vector3(t[1], float(t[2]) + 1.5, t[3])), hidden.has(int(t[0])))
		shapes.append(shape)
		ids.append(int(t[0]))
	PhysicsServer3D.body_attach_object_instance_id(body, city.get_instance_id())
	PhysicsServer3D.body_set_space(body, get_world_3d().space)
	_bodies[key] = {body = body, shapes = shapes, ids = ids}


func _free(key: String) -> void:
	PhysicsServer3D.free_rid(_bodies[key].body)
	for s: RID in _bodies[key].shapes:
		PhysicsServer3D.free_rid(s)
	_bodies.erase(key)

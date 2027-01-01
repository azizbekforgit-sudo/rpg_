class_name Trees
extends Streamed
## Все деревья из assets/map/green.json. Ближе near модель целиком, дальше проще, совсем далеко одна на 192 м.
## Телефон и «низкая» (Quality.tree_cut): каждое дерево само, ближе cut целое, дальше карточки; решает шейдер.
## Твёрдое только у ствола и только рядом с city.target.

const FILE := "res://assets/map/green.json"
const FIX := "res://assets/data/green_fix.json" ## правки без пересборки карты: docs/plan22/TREES.md
const GROUND := 0.05
const CHUNK := 64.0
const FAR_CELL := 192.0
const WIND := 0.09 ## м, размах кроны на ветру
const ROW := 16 ## чисел на дерево в буфере MultiMesh
const NONE := Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO) ## сбитое дерево: нулевой размер

var near := 80.0 ## м до середины куска: ближе 45 м у соседнего куска всегда целая модель
var far_from := 220.0
var chunks := {} ## ключ куска -> Array записей [id, x, y, z, yaw, ствол, вид]
var _bodies := {} ## ключ -> {body: RID, shapes: Array, ids: PackedInt32Array}
var _meshes := {}
var _material: ShaderMaterial
var _close_material: ShaderMaterial ## копии с cut: целые деревья вблизи и карточки дальше
var _card_material: ShaderMaterial
var _cut := 0.0 ## м, Quality.tree_cut(), под который построены клетки
var _blob: Mesh
var hidden := {} ## id сбитого -> true. Фоновый расчёт сюда не смотрит: прячет place()
var _phone := false


func _ready() -> void:
	_phone = Game.quality == "phone"
	if _phone:
		far_from = 150.0
	cell = FAR_CELL
	detail = far_from
	reach = city.far
	threaded = true
	var raw := green()
	_material = ShaderMaterial.new()
	_material.shader = preload("res://shaders/tree.gdshader")
	_material.set_shader_parameter("wind", 0.0 if _phone else WIND)
	var picture := (load("res://assets/trees/leaves.png") as Texture2D).get_image()
	if picture.is_compressed():
		picture.decompress()
	picture.generate_mipmaps()
	_material.set_shader_parameter("leaves", ImageTexture.create_from_image(picture))
	var limit := Quality.TREE_CUT_PHONE if _phone else Quality.TREE_CUT_LOW
	_close_material = _material.duplicate()
	_close_material.set_shader_parameter("cut", limit)
	_card_material = _material.duplicate()
	_card_material.set_shader_parameter("cut", -limit)
	_cut = Quality.tree_cut()
	_blob = TreeModel.build_far()
	for key: String in raw:
		var rows: Array = (raw[key].t as Array).filter(func(r: Array) -> bool: return not Hide.in_work(r[1], r[3]))
		if rows.is_empty():
			continue
		chunks[key] = pack(rows)
		var p := key.split("_")
		var big := Vector2i((Vector2(p[0].to_int(), p[1].to_int()) * CHUNK / FAR_CELL).floor())
		_push(_cells, big, key)


## куски green.json с правками: деревья в домах и на дороге убраны, висящие деревья и фонари поставлены на землю
static func green() -> Dictionary:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FILE)).chunks
	var fix: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIX))
	var gone := {}
	for id: float in fix.trees:
		gone[int(id)] = true
	var low := {}
	for id: float in fix.lamps_low:
		low[int(id)] = true
	for key: String in raw:
		raw[key].t = (raw[key].t as Array).filter(func(r: Array) -> bool: return not gone.has(int(r[0])))
		for r: Array in raw[key].t:
			if r[2] > 1.0: # записаны в 1,3-1,5 м над землёй
				r[2] = GROUND
		for r: Array in raw[key].l:
			if low.has(int(r[0])): # записан под бордюр, а бордюра тут нет
				r[3] = GROUND
	return raw


## записи green.json плотными массивами: обычные Array на десятки тысяч деревьев и фонарей лишние мегабайты
static func pack(rows: Array) -> Array:
	return rows.map(func(r: Array) -> PackedFloat64Array: return PackedFloat64Array(r))


## в фоне: [дальние, [[порода, вариант, даль, угол куска, ближние]]]; модели: [буфер, номера деревьев]
func prepare(big: Vector2i, detailed: bool) -> Variant:
	var far := [PackedFloat32Array(), PackedInt32Array()]
	var close: Array = []
	for key: String in _cells[big]:
		var p := key.split("_")
		var corner := Vector2(p[0].to_int(), p[1].to_int()) * CHUNK
		var groups := {} ## [порода, вариант, даль] -> [буфер, номера]
		var street := street_trunk(chunks[key])
		for t: PackedFloat64Array in chunks[key]:
			var id := int(t[0])
			var kind := TreeModel.species(id, int(t[6]), street)
			var color := tint(id, kind)
			var distant := color * (Color(0.45, 0.6, 0.7) if kind == TreeModel.SPRUCE else Color.WHITE)
			distant.a = TreeModel.CELL[kind]
			_row(far, _place(t, kind, true), distant, id)
			if detailed: # [порода, вариант, даль]: даль 2 это карточки вместо средней модели
				for g: Array in [[kind, id % 3, 0], [-1, 0, 2] if _cut > 0.0 else [kind, 0, 1]]:
					if not groups.has(g):
						groups[g] = [PackedFloat32Array(), PackedInt32Array()]
					var card: bool = g[2] == 2
					_row(groups[g], _place(t, kind, card), distant if card else color, id)
		for g: Array in groups:
			close.append([g[0], g[1], g[2], corner, groups[g]])
	return [far, close]


## место и custom data: ROW чисел на дерево
static func _row(into: Array, t: Transform3D, c: Color, id: int) -> void:
	var rows: PackedFloat32Array = into[0]
	put(rows, t)
	rows.append_array(PackedFloat32Array([c.r, c.g, c.b, c.a]))
	into[0] = rows
	var ids: PackedInt32Array = into[1]
	ids.append(id)
	into[1] = ids


## дальняя модель клетки и, если близко, ближние и средние по кускам
func place(big: Vector2i, detailed: bool, data: Variant) -> Array:
	var close: Array = []
	for g: Array in data[1]:
		var box := AABB(Vector3(g[3].x, 0, g[3].y), Vector3(CHUNK, 14, CHUNK))
		var card: bool = g[2] == 2
		var mi := _spawn(_blob if card else _mesh(g[0], g[1], g[2]), g[4], box, g[2] == 0 and not _phone) # на телефоне листья без теней
		if card:
			mi.material_override = _card_material
			mi.set_meta("card", true)
		elif _cut > 0.0:
			mi.material_override = _close_material
			mi.visibility_range_end = _cut + CHUNK * 0.75 # дальше в куске не осталось целых деревьев
		else:
			if g[2] == 0:
				mi.visibility_range_end = near
			else:
				mi.visibility_range_begin = near
			_fade(mi, _phone)
		close.append(mi)
	var origin := Vector2(big) * FAR_CELL
	var distant := _spawn(_blob, data[0], AABB(Vector3(origin.x, 0, origin.y), Vector3(FAR_CELL, 14, FAR_CELL)), false)
	distant.visibility_range_end = city.far
	if detailed:
		distant.visibility_range_begin = far_from
		for mi: MultiMeshInstance3D in close: # пока виден дальний, ближние этой клетки скрыты
			mi.visibility_parent = mi.get_path_to(distant)
	for mi: MultiMeshInstance3D in [distant] + close:
		for id: int in hidden:
			_show(mi, id, NONE)
	return [[distant], close]


## размер дерева 0..1: у самых толстых и высоких ближе к 1
static func size_of(id: int) -> float:
	return fmod(id * 0.618, 1.0)


## где стоит дерево: ближняя и средняя модели в метрах, дальняя вытянута из единичной
static func _place(t: PackedFloat64Array, kind: int, distant: bool) -> Transform3D:
	var scale := (0.85 + 0.35 * size_of(int(t[0]))) * clampf(t[5], 0.5, 1.4)
	var turn := Basis(Vector3.UP, t[4])
	var at := Vector3(t[1], t[2], t[3])
	if distant:
		return Transform3D(turn.scaled_local(Vector3(TreeModel.WIDTH[kind] * (2.4 if kind == TreeModel.POPLAR else 1.12), TreeModel.HEIGHT[kind], TreeModel.WIDTH[kind] * (2.4 if kind == TreeModel.POPLAR else 1.12)) * scale), at)
	return Transform3D(turn.scaled(Vector3.ONE * scale), at)


func _exit_tree() -> void:
	super()
	for key: String in _bodies.keys():
		_free(key)


func _process(dt: float) -> void:
	if _cut != Quality.tree_cut(): # сменили уровень графики: клетки по очереди пересобираются, старые пока стоят
		_settle()
		_cut = Quality.tree_cut()
		for big: Vector2i in _built:
			remake(big)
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
		var kind := TreeModel.species(id, int(t[6]), street)
		var one := [PackedFloat32Array(), PackedInt32Array()]
		_row(one, Transform3D(_place(t, kind, false).basis, Vector3.ZERO), tint(id, kind), id)
		var mi := _spawn(_mesh(kind, id % 3, 0), one, AABB(Vector3(-10, -3, -10), Vector3(20, 22, 20)), true) # крупная чинара: крона до 14 м, высота до 17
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
		hidden[id] = true
	else:
		hidden.erase(id)
	if _built.has(big):
		var street := street_trunk(chunks[key])
		for t: PackedFloat64Array in chunks[key]:
			if int(t[0]) == id:
				var kind := TreeModel.species(id, int(t[6]), street)
				for mi: MultiMeshInstance3D in _built[big].near:
					_show(mi, id, NONE if on else _place(t, kind, mi.has_meta("card")).basis)
				for mi: MultiMeshInstance3D in _built[big].far:
					_show(mi, id, NONE if on else _place(t, kind, true).basis)
				break
	if _bodies.has(key):
		var n: int = _bodies[key].ids.find(id)
		if n >= 0:
			PhysicsServer3D.body_set_shape_disabled(_bodies[key].body, n, on)


## размер и поворот дерева id в сетке mi. Буфер меняем свой: читать его из видеокарты долго
static func _show(mi: MultiMeshInstance3D, id: int, b: Basis) -> void:
	var i := (mi.get_meta("ids") as PackedInt32Array).find(id)
	if i < 0:
		return
	var rows: PackedFloat32Array = mi.get_meta("rows")
	for k in 3:
		rows[i * ROW + k * 4] = b.x[k]
		rows[i * ROW + k * 4 + 1] = b.y[k]
		rows[i * ROW + k * 4 + 2] = b.z[k]
	mi.set_meta("rows", rows)
	mi.multimesh.buffer = rows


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
	if id % 14 == 9 and kind != TreeModel.SPRUCE and kind != TreeModel.BUSH:
		var gold := Color8(190, 140, 50).srgb_to_linear()
		var mid := TreeModel.MID.srgb_to_linear()
		return Color(gold.r / mid.r, gold.g / mid.g, gold.b / mid.b) * k
	return Color(k, k, 2.0 - k)


static func _push(into: Dictionary, key: Variant, row: Variant) -> void:
	if not into.has(key):
		into[key] = []
	into[key].append(row)


func _mesh(kind: int, variant: int, lod: int) -> Mesh:
	var key := kind * 100 + variant * 10 + lod
	if not _meshes.has(key):
		_meshes[key] = TreeModel.build(kind, variant, lod)
	return _meshes[key]


## data: [буфер, номера деревьев]
func _spawn(mesh: Mesh, data: Array, box: AABB, shadow: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = data[1].size()
	mm.buffer = data[0]
	var mi := MultiMeshInstance3D.new()
	mi.set_meta("rows", data[0])
	mi.set_meta("ids", data[1]) # чьё место в сетке: по нему прячем сбитое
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
		var kind := TreeModel.species(int(t[0]), int(t[6]), street)
		if TreeModel.TRUNK_R[kind] <= 0.0:
			continue
		var shape := PhysicsServer3D.cylinder_shape_create()
		PhysicsServer3D.shape_set_data(shape, {radius = TreeModel.TRUNK_R[kind], height = 3.0})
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

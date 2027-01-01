class_name Meadow
extends Node3D
## Земля рядом с камерой: неровный газон и пустырь сеткой, трава, цветы, кусты, опавшие листья.
## Где что лежит, берём из assets/map/cover.nvc (tools/port/cover.py). На дороге, плитке и под крышами не растёт.
## Только вид: столкновений нет, дорога и тротуар ровные. Клетки считаются в фоне, по одной за кадр ставятся.

const REACH := 28.0 ## м от камеры, до скольки видна трава
const TUFTS := 1 ## пучков травы на клетку 0,5 м
const LAWN_BUMP := 0.05 ## м, неровность газона
const SOIL_BUMP := 0.09 ## м, неровность пустыря
const FLOWERS := 0.1 ## доля клеток с цветком внутри цветущих пятен
const WEEDS := 0.08 ## сухая трава на пустыре, доля клеток
const BUSHES := 0.0012 ## кусты на газоне, доля клеток
const LEAVES := 14 ## опавших листьев у дерева
const WIND := 0.06 ## м

const FILE := "res://assets/map/cover"
const CELL := 16.0 ## м
const JOBS := 3
const LIP := 0.012 ## м над старой плоской землёй
enum { HARD, GRASS, SOIL, ASPHALT, WATER } ## как в cover.py

var city: City
var worst := 0.0 ## мс, самая долгая постановка клетки (замер)
var _index := {}
var _blob := PackedByteArray()
var _side := 128
var _palette: Array[Color] = []
var _built := {} ## Vector2i -> Node3D (null: пустая)
var _busy := {} ## Vector2i -> задача
var _done: Array = [] ## [клетка, данные]
var _lock := Mutex.new()
var _noise := FastNoiseLite.new()
var _spots := FastNoiseLite.new()
var _plants: ShaderMaterial
var _ground: Array[ShaderMaterial] = [] ## газон, земля
var _tuft: Mesh
var _flower: Mesh
var _bush: Mesh
var _leaf: Mesh
var _share := -1.0


func _ready() -> void:
	if Game.quality == "phone" or not (FileAccess.file_exists(FILE + ".json") and FileAccess.file_exists(FILE + ".nvc")):
		set_process(false)
		return
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FILE + ".json"))
	_index = info.chunks
	_side = int(info.side)
	_blob = FileAccess.get_file_as_bytes(FILE + ".nvc")
	for c: Array in info.palette:
		_palette.append(Color8(int(c[0]), int(c[1]), int(c[2])).srgb_to_linear())
	_noise.frequency = 0.35 # бугры около 3 м
	_spots.seed = 7
	_spots.frequency = 0.05 # пятна цветов и сухой травы около 20 м
	_plants = ShaderMaterial.new()
	_plants.shader = preload("res://shaders/grass.gdshader")
	_plants.set_shader_parameter("reach", REACH)
	_plants.set_shader_parameter("wind", WIND)
	for title: String in ["grass", "ground"]:
		_ground.append(city._mats[city.classes.find(title)] as ShaderMaterial)
	_tuft = _make_tuft()
	_flower = _make_flower()
	_bush = _make_bush()
	_leaf = _make_leaf()


func _exit_tree() -> void:
	for t: int in _busy.values():
		WorkerThreadPool.wait_for_task_completion(t)
	_busy.clear()


func _process(_dt: float) -> void:
	var share := Quality.value("grass")
	if share != _share:
		_share = share
		for key: Vector2i in _built.keys():
			_drop(key)
	_take_ready()
	var camera := get_viewport().get_camera_3d()
	if camera == null or share <= 0.0:
		return
	var at := Vector2(camera.global_position.x, camera.global_position.z)
	for key: Vector2i in _built.keys():
		if _gap(key, at) > REACH + CELL:
			_drop(key)
	if camera.global_position.y > REACH: # облёт сверху: травы не видно
		return
	var middle := Vector2i((at / CELL).floor())
	var r := ceili(REACH / CELL)
	var want: Array = []
	for x in range(middle.x - r, middle.x + r + 1):
		for z in range(middle.y - r, middle.y + r + 1):
			var key := Vector2i(x, z)
			if not _built.has(key) and not _busy.has(key):
				var d := _gap(key, at)
				if d < REACH:
					want.append([d, key])
	want.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for w: Array in want.slice(0, maxi(0, JOBS - _busy.size())):
		_busy[w[1]] = WorkerThreadPool.add_task(_work.bind(w[1], _trees_in(w[1])))


static func _gap(key: Vector2i, at: Vector2) -> float:
	var a := Vector2(key) * CELL
	return at.distance_to(at.clamp(a, a + Vector2.ONE * CELL))


func _drop(key: Vector2i) -> void:
	if _built[key] != null:
		(_built[key] as Node3D).queue_free()
	_built.erase(key)


## лиственные деревья клетки: под ними листья
func _trees_in(key: Vector2i) -> PackedVector3Array:
	var out := PackedVector3Array()
	var trees := city.get_node_or_null("Trees") as Trees
	if trees == null or WorldLook.winter():
		return out
	var per := int(city.chunk / CELL)
	var box := Rect2(Vector2(key) * CELL, Vector2.ONE * CELL)
	for t: PackedFloat64Array in trees.chunks.get("%d_%d" % [floori(float(key.x) / per), floori(float(key.y) / per)], []):
		if int(t[6]) >= 10 and box.has_point(Vector2(t[1], t[3])):
			out.append(Vector3(t[1], t[2], t[3]))
	return out


# ===== в фоновом потоке: только чтение полей =====

func _work(key: Vector2i, trees: PackedVector3Array) -> void:
	var made := _grow(key, trees)
	_lock.lock()
	_done.append([key, made])
	_lock.unlock()


## страница куска 64 м: три слоя по байту (что лежит + край, высота, краска)
func _page(pages: Dictionary, x: int, z: int) -> PackedByteArray:
	var n := "%d_%d" % [x, z]
	if not pages.has(n):
		var where: Array = _index.get(n, [])
		pages[n] = PackedByteArray() if where.is_empty() else _blob.slice(int(where[0]), int(where[0]) + int(where[1])).decompress(_side * _side * 3, FileAccess.COMPRESSION_DEFLATE)
	return pages[n]


## клетка 0,5 м с мировым номером: Vector4(что лежит, клеток до края, высота, краска)
func _look(pages: Dictionary, x: int, z: int) -> Vector4:
	var page := _page(pages, floori(float(x) / _side), floori(float(z) / _side))
	var step := city.chunk / _side
	if page.is_empty():
		return Vector4.ZERO
	if Hide.in_shop(x * step, z * step): # под супермаркетом (scripts/shop) пусто, над ним крыша
		return Vector4(HARD, 1, 0, 0)
	if Hide.in_work(x * step, z * step): # двор стройки, участка, пожарной части: травы нет, крыши тоже
		return Vector4(HARD, 0, 0, 0)
	var i := posmod(z, _side) * _side + posmod(x, _side)
	var area := _side * _side
	var street := page[area * 2 + i] >= 64 # улица: трава только на её газоне, в районах тоже
	if not street and Hide.point(x * step, z * step): # в новых районах своя земля, трава карты торчала бы
		return Vector4.ZERO
	return Vector4(page[i] & 7, page[i] >> 3, page[area + i] / 255.0 * 1.7 - 0.1, page[area * 2 + i] & 63)


## над точкой крыша или она в стене
func roof(at: Vector3) -> bool:
	if _index.is_empty():
		return false
	var step := city.chunk / _side
	var c := _look({}, floori(at.x / step), floori(at.z / step))
	return int(c.x) == HARD and c.y > 0.0


func _lift(what: int, edge: float, x: float, z: float) -> float:
	var high := LAWN_BUMP if what == GRASS else SOIL_BUMP
	return LIP + minf(edge / 4.0, 1.0) * high * (0.5 + 0.5 * _noise.get_noise_2d(x, z))


static func _soft(c: Vector4) -> bool:
	return (int(c.x) == GRASS or int(c.x) == SOIL) and c.y >= 1.0


func _grow(key: Vector2i, trees: PackedVector3Array) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var pages := {}
	var step := city.chunk / _side
	var n := roundi(CELL / step)
	var first := key * n
	var origin := Vector3(key.x * CELL, 0, key.y * CELL)
	var cells: Array[Vector4] = [] ## с полем в одну клетку вокруг
	var soft := false
	for z in range(-1, n + 1):
		for x in range(-1, n + 1):
			var c := _look(pages, first.x + x, first.y + z)
			cells.append(c)
			soft = soft or _soft(c)
	var out := {tufts = [PackedFloat32Array(), PackedFloat32Array()], flowers = PackedFloat32Array(), bushes = PackedFloat32Array(), leaves = PackedFloat32Array(), ground = []}
	if soft:
		out.ground = [_sheet(cells, n, step, origin, GRASS), _sheet(cells, n, step, origin, SOIL)]
		for turn in TUFTS:
			for z in n:
				for x in n:
					var c := cells[(z + 1) * (n + 2) + x + 1]
					if not _soft(c):
						continue
					var p := Vector3((x + rng.randf()) * step, 0, (z + rng.randf()) * step)
					var wx := origin.x + p.x
					var wz := origin.z + p.z
					p.y = c.z + _lift(int(c.x), c.y, wx, wz) - 0.02
					var spot := _spots.get_noise_2d(wx, wz)
					if int(c.x) == SOIL:
						if turn == 0 and rng.randf() < WEEDS * (1.6 if spot > 0.0 else 0.4):
							_put(out.tufts[0], p, rng, rng.randf_range(0.7, 1.5), Color(0.42, 0.36, 0.16) * rng.randf_range(0.8, 1.15))
						continue
					var base := _palette[mini(int(c.w), _palette.size() - 1)]
					var grey := base.r * 0.3 + base.g * 0.6 + base.b * 0.1
					base = base.lerp(Color(grey * 1.25, grey * 1.02, grey * 0.65), 0.4) # как трава карты (mute в city.gd)
					var tint := base * rng.randf_range(1.0, 1.45)
					tint = tint.lerp(Color(tint.r * 1.5, tint.g * 1.15, tint.b * 0.7), clampf(-spot * 1.5, 0.0, 0.7)) # сухие места
					_put(out.tufts[turn % 2], p, rng, rng.randf_range(0.65, 1.2), tint)
					if turn > 0:
						continue
					if spot > 0.22 and c.y >= 2.0 and rng.randf() < FLOWERS:
						_put(out.flowers, p, rng, rng.randf_range(0.8, 1.2), BLOOM[(rng.randi() % 5 + int(spot * 9.0)) % BLOOM.size()])
					elif c.y >= 5.0 and rng.randf() < BUSHES:
						_put(out.bushes, p, rng, rng.randf_range(0.7, 1.25), Color.WHITE * rng.randf_range(0.85, 1.1))
	for t in trees:
		for i in LEAVES:
			var a := rng.randf() * TAU
			var far := sqrt(rng.randf()) * 3.4
			var p := t + Vector3(cos(a) * far, 0, sin(a) * far)
			var c := _look(pages, floori(p.x / step), floori(p.z / step))
			if int(c.x) == ASPHALT or int(c.x) == WATER or int(c.x) == HARD and c.y > 0.0 or absf(c.z - t.y) > 0.35: # у HARD край 1: стена или крыша
				continue
			p.y = c.z + 0.02 + (_lift(int(c.x), c.y, p.x, p.z) if _soft(c) else 0.0)
			_put(out.leaves, p - origin, rng, rng.randf_range(0.7, 1.3), FALLEN[rng.randi() % FALLEN.size()])
	return out


const BLOOM := [Color(0.85, 0.1, 0.08), Color(0.95, 0.62, 0.06), Color(0.9, 0.88, 0.8), Color(0.55, 0.16, 0.6), Color(0.9, 0.3, 0.42)]
const FALLEN := [Color(0.5, 0.24, 0.05), Color(0.58, 0.36, 0.07), Color(0.32, 0.15, 0.05), Color(0.36, 0.33, 0.08)]


## строка MultiMesh: 12 чисел положения и цвет
static func _put(into: PackedFloat32Array, p: Vector3, rng: RandomNumberGenerator, size: float, color: Color) -> void:
	var a := rng.randf() * TAU
	var c := cos(a) * size
	var s := sin(a) * size
	var tall := size * rng.randf_range(0.8, 1.2)
	into.append_array(PackedFloat32Array([c, 0, s, p.x, 0, tall, 0, p.y, -s, 0, c, p.z, color.r, color.g, color.b, 1.0]))


## неровная сетка мягкой земли одного вида; у края покрытия спускается к старой плоскости
func _sheet(cells: Array[Vector4], n: int, step: float, origin: Vector3, what: int) -> Array:
	var spots := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var order := PackedInt32Array()
	var ids := {}
	var wide := n + 2
	for z in n:
		for x in n:
			var c := cells[(z + 1) * wide + x + 1]
			if int(c.x) != what or not _soft(c):
				continue
			var corner := PackedInt32Array()
			for q: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var vx := x + q.x
				var vz := z + q.y
				var id := vz * (n + 1) + vx
				if not ids.has(id):
					var edge := 99.0
					var high := -INF
					for i in 4: # четыре клетки вокруг вершины
						var other := cells[(vz + i / 2) * wide + vx + i % 2]
						if int(other.x) == what and other.y >= 1.0:
							high = maxf(high, other.z)
							edge = minf(edge, other.y)
						else:
							edge = 0.0
					var p := Vector3(vx * step, 0, vz * step)
					var wx := origin.x + p.x
					var wz := origin.z + p.z
					p.y = high + _lift(what, edge, wx, wz)
					var slope := Vector2(_lift(what, edge, wx + 0.2, wz) - _lift(what, edge, wx - 0.2, wz), _lift(what, edge, wx, wz + 0.2) - _lift(what, edge, wx, wz - 0.2)) / 0.4
					ids[id] = spots.size()
					spots.append(p)
					normals.append(Vector3(-slope.x, 1.0, -slope.y).normalized())
					colors.append(_palette[mini(int(c.w), _palette.size() - 1)])
				corner.append(ids[id])
			order.append_array(PackedInt32Array([corner[0], corner[1], corner[2], corner[0], corner[2], corner[3]])) # лицом вверх: по часовой
	if spots.is_empty():
		return []
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = spots
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = order
	return arrays


# ===== в главном потоке =====

func _take_ready() -> void:
	_lock.lock()
	var got: Variant = _done.pop_front()
	_lock.unlock()
	if got == null:
		return
	var began := Time.get_ticks_usec()
	var key: Vector2i = got[0]
	WorkerThreadPool.wait_for_task_completion(_busy[key])
	_busy.erase(key)
	_built[key] = _place(key, got[1]) if _share > 0.0 else null
	worst = maxf(worst, (Time.get_ticks_usec() - began) / 1000.0)


func _place(key: Vector2i, made: Dictionary) -> Node3D:
	var node := Node3D.new()
	node.position = Vector3(key.x * CELL, 0, key.y * CELL)
	var mesh := ArrayMesh.new()
	for i in (made.ground as Array).size():
		var arrays: Array = made.ground[i]
		if not arrays.is_empty():
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(mesh.get_surface_count() - 1, _ground[i])
	if mesh.get_surface_count() > 0:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(mi)
	_scatter(node, _tuft, made.tufts[0])
	if _share >= 1.0: # «обычная»: без цветов
		_scatter(node, _tuft, made.tufts[1]) # пусто, пока TUFTS = 1
		_scatter(node, _flower, made.flowers)
	_scatter(node, _bush, made.bushes)
	_scatter(node, _leaf, made.leaves)
	if node.get_child_count() == 0:
		node.free()
		return null
	add_child(node)
	return node


func _scatter(node: Node3D, mesh: Mesh, rows: PackedFloat32Array) -> void:
	if rows.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = rows.size() / 16
	mm.buffer = rows
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _plants
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mi)


# ===== формы растений =====

static func _corner(st: SurfaceTool, p: Vector3, color: Color, sway: float, own := 0.0, normal := Vector3.UP) -> void:
	st.set_color(color)
	st.set_uv(Vector2(sway, own))
	st.set_normal(normal)
	st.add_vertex(p)


## пучок из шести травинок, низ темнее
static func _make_tuft() -> Mesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 6:
		var a := TAU * i / 6.0 + rng.randf() * 0.6
		var out := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-out.z, 0, out.x) * 0.022
		var root := out * rng.randf_range(0.02, 0.14)
		var tip := root + out * rng.randf_range(0.03, 0.09) + Vector3.UP * rng.randf_range(0.13, 0.24)
		_corner(st, root - side, Color(0.5, 0.5, 0.5), 0.0)
		_corner(st, root + side, Color(0.5, 0.5, 0.5), 0.0)
		_corner(st, tip, Color(1.15, 1.12, 1.0), 1.0)
	return st.commit()


## стебель и чашечка из шести лепестков; стебель тоже красится цветом цветка, поэтому тонкий и тёмный
static func _make_flower() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Vector3(0, 0.27, 0)
	_corner(st, Vector3(-0.008, 0, 0), Color(0.08, 0.2, 0.08), 0.0)
	_corner(st, Vector3(0.008, 0, 0), Color(0.08, 0.2, 0.08), 0.0)
	_corner(st, top, Color(0.08, 0.2, 0.08), 0.8)
	for i in 6:
		var a := TAU * i / 6.0
		var b := TAU * (i + 0.85) / 6.0
		_corner(st, top, Color(0.75, 0.7, 0.4), 0.8)
		_corner(st, top + Vector3(cos(a) * 0.05, 0.02, sin(a) * 0.05), Color.WHITE, 0.8)
		_corner(st, top + Vector3(cos(b) * 0.05, 0.02, sin(b) * 0.05), Color.WHITE, 0.8)
	return st.commit()


## куст из моделей деревьев, со своими нормалями
static func _make_bush() -> Mesh:
	var arrays := TreeMesh.build(TreeMesh.BUSH, 0, 0).surface_get_arrays(0)
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var spots: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in uv.size():
		uv[i] = Vector2(clampf(spots[i].y * 0.3, 0.0, 0.3), 1.0)
	arrays[Mesh.ARRAY_TEX_UV] = uv
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


static func _make_leaf() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var a := Vector3(-0.055, 0, 0)
	var b := Vector3(0, 0.012, -0.032)
	var c := Vector3(0.055, 0.004, 0)
	var d := Vector3(0, 0.012, 0.032)
	for p: Vector3 in [a, b, c, a, c, d]:
		_corner(st, p, Color.WHITE, 0.0)
	return st.commit()

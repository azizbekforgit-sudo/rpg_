class_name Details
extends Streamed
## Мелочь города из assets/map/details.nvd (tools/port/details.py): кондиционеры, тарелки, балконы, трубы, антенны,
## люки, решётки, заплатки, провода. Только вид, без столкновений. Вывески магазинов из того же файла ставит Signs.

const FAR := 160.0 ## м, балконы, трубы, провода
const CLOSE := 85.0 ## м, мелкое: кондиционеры, люки, решётки, заплатки
const FAR_PHONE := 60.0
const PHONE_SHARE := 0.5 ## на телефоне половина

const FILE := "res://assets/map/details"
const ROW := 32 ## байт: вид, x, y, z, поворот, a, b, c
enum { AC, DISH, PIPE, ANTENNA, VENT, MANHOLE, GRATE, PATCH, BALCONY, WIRE } ## как в details.py
const SMALL := [AC, DISH, MANHOLE, GRATE, PATCH]
const IRON := Color8(72, 72, 76)
const PALE := Color8(226, 226, 220)
const RAILS := [Color(0.72, 0.68, 0.6), Color(0.3, 0.42, 0.5), Color(0.62, 0.44, 0.3), Color(0.42, 0.5, 0.4), Color(0.8, 0.8, 0.78)]

var _blob := PackedByteArray()
var _meshes: Array[Mesh] = []
var _paint := StandardMaterial3D.new()
var _asphalt: Material
var _share := -1.0
var _phone := false


func _ready() -> void:
	cell = city.chunk
	threaded = true
	detail = -1000.0 # подробность одна, перестраивать на подходе нечего
	_phone = Game.quality == "phone"
	reach = FAR_PHONE if _phone else FAR
	if not (FileAccess.file_exists(FILE + ".json") and FileAccess.file_exists(FILE + ".nvd")):
		set_process(false)
		return
	_blob = FileAccess.get_file_as_bytes(FILE + ".nvd")
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FILE + ".json"))
	for key: String in info.chunks:
		var p := key.split("_")
		_cells[Vector2i(p[0].to_int(), p[1].to_int())] = info.chunks[key] # [начало, строк]
	_paint.vertex_color_use_as_albedo = true
	_paint.roughness = 0.7
	_asphalt = city._mats[city.classes.find("asphalt")]
	for kind in 10:
		_meshes.append(shape(kind))


func _process(dt: float) -> void:
	var share := Quality.value("detail") * (PHONE_SHARE if _phone else 1.0)
	if share != _share:
		_settle() # фоновый расчёт читает _share
		_share = share
		for key: Vector2i in _built.keys():
			_drop(key)
	if share > 0.0:
		super(dt)


## в фоне: вид -> буфер MultiMesh (место и цвет)
func prepare(key: Vector2i, _detailed: bool) -> Variant:
	var where: Array = _cells[key]
	var rows := _blob.slice(int(where[0]), int(where[0]) + ceili(int(where[1]) * _share) * ROW).to_float32_array() # строки в файле перемешаны
	var origin := Vector3(key.x * cell, 0, key.y * cell)
	var kinds := {}
	for o in range(0, rows.size(), 8):
		if Hide.point(rows[o + 1], rows[o + 3]) or Hide.in_work(rows[o + 1], rows[o + 3]):
			continue
		var one := _row(rows.slice(o, o + 8), origin)
		var color: Color = one[1]
		var buffer: PackedFloat32Array = kinds.get(int(rows[o]), PackedFloat32Array())
		put(buffer, one[0])
		buffer.append_array(PackedFloat32Array([color.r, color.g, color.b, color.a]))
		kinds[int(rows[o])] = buffer
	return kinds


func place(key: Vector2i, _detailed: bool, kinds: Variant) -> Array:
	var made: Array = []
	for kind: int in kinds:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _meshes[kind]
		mm.instance_count = (kinds[kind] as PackedFloat32Array).size() / 16
		mm.buffer = kinds[kind]
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.position = Vector3(key.x * cell, 0, key.y * cell)
		mi.material_override = _asphalt if kind == PATCH else _paint
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if kind == BALCONY and not _phone else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = (minf(CLOSE, reach) if kind in SMALL else reach) + cell * 0.7
		if not _phone:
			mi.visibility_range_end_margin = 8.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		add_child(mi)
		made.append(mi)
	return [made, []]


## места деталей одного вида ближе r метров, от ближней к дальней
func near(kind: int, at: Vector3, r: float) -> Array:
	var found: Array = []
	var middle := Vector2i(floori(at.x / cell), floori(at.z / cell))
	for x in range(middle.x - 1, middle.x + 2):
		for z in range(middle.y - 1, middle.y + 2):
			var where: Array = _cells.get(Vector2i(x, z), [])
			if where.is_empty():
				continue
			var rows := _blob.slice(int(where[0]), int(where[0]) + int(where[1]) * ROW).to_float32_array()
			for o in range(0, rows.size(), 8):
				if int(rows[o]) == kind:
					var p := Vector3(rows[o + 1], rows[o + 2], rows[o + 3])
					if p.distance_to(at) < r and not Hide.point(p.x, p.z) and not Hide.in_work(p.x, p.z):
						found.append(p)
	found.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(at) < b.distance_squared_to(at))
	return found


## [место, цвет] одной строки файла
static func _row(r: PackedFloat32Array, origin: Vector3) -> Array:
	var turn := Basis(Vector3.UP, r[4])
	var at := Vector3(r[1], r[2], r[3]) - origin
	var k := 0.8 + 0.2 * r[7]
	var color := Color(k, k, k)
	match int(r[0]):
		PIPE:
			turn = turn * Basis.from_scale(Vector3(1, r[5], 1))
			color = Color(k, k, k * 0.96)
		PATCH:
			turn = turn * Basis.from_scale(Vector3(r[5], 1, r[6]))
			var grey := lerpf(0.018, 0.075, r[7]) # свежая заплатка тёмная, старая светлая
			color = Color(grey, grey, grey * 1.04)
			at.y += 0.012
		BALCONY:
			turn = turn * Basis.from_scale(Vector3(r[5], 1, 1))
			var rail: Color = RAILS[int(r[6] * 2.99) + (2 if r[7] > 0.7 else 0)] # у дома свой цвет, кто-то перекрасил
			color = rail * k
		WIRE:
			turn = Basis(turn.x * r[5] + Vector3(0, r[7], 0), Vector3(0, r[6], 0), turn.z)
			color = Color.WHITE
		DISH, ANTENNA, VENT:
			turn = turn * Basis.from_scale(Vector3.ONE * r[5])
	color.a = 1.0
	return [Transform3D(turn, at), color]


# ===== формы: лицом в -Z, основание у стены =====

static func shape(kind: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match kind:
		AC:
			LampMesh._box(st, PALE, Vector3(0, 0, -0.22), Vector3(0.82, 0.55, 0.3), 0.0)
			_disc(st, IRON, Vector3(-0.12, 0, -0.375), Vector3.FORWARD, 0.21, 10)
			_disc(st, PALE.darkened(0.25), Vector3(-0.12, 0, -0.38), Vector3.FORWARD, 0.06, 6)
			for x: float in [-0.3, 0.3]:
				LampMesh._box(st, IRON, Vector3(x, -0.3, -0.18), Vector3(0.04, 0.05, 0.36), 0.0)
			LampMesh._box(st, PALE.darkened(0.15), Vector3(0.36, -0.5, -0.03), Vector3(0.04, 0.5, 0.04), 0.0)
		DISH:
			var face := Vector3(0.1, 0.35, -1.0).normalized()
			_disc(st, PALE, Vector3(0, 0, -0.38), face, 0.36, 12)
			_disc(st, PALE.darkened(0.35), Vector3(0, 0, -0.36), -face, 0.36, 12)
			LampMesh._box(st, IRON, Vector3(0, -0.05, -0.18), Vector3(0.05, 0.05, 0.36), 0.0)
			LampMesh._box(st, IRON, Vector3(0.03, 0.06, -0.68), Vector3(0.06, 0.06, 0.1), 0.0)
		PIPE:
			TreeMesh._tube(st, PALE.darkened(0.2), Vector3.ZERO, Vector3(0, 1, 0), 0.055, 0.055, 6)
		ANTENNA:
			TreeMesh._tube(st, IRON, Vector3.ZERO, Vector3(0, 2.4, 0), 0.03, 0.02, 4)
			for i in 5:
				LampMesh._box(st, IRON.lightened(0.2), Vector3(0, 2.3, -0.5 + i * 0.22), Vector3(0.9 - i * 0.12, 0.02, 0.02), 0.0)
			LampMesh._box(st, IRON.lightened(0.2), Vector3(0, 2.3, -0.06), Vector3(0.025, 0.025, 1.0), 0.0)
		VENT:
			LampMesh._box(st, PALE.darkened(0.25), Vector3(0, 0.35, 0), Vector3(0.6, 0.7, 0.6), 0.0)
			LampMesh._box(st, IRON, Vector3(0, 0.78, 0), Vector3(0.8, 0.07, 0.8), 0.0)
		MANHOLE:
			TreeMesh._tube(st, IRON.darkened(0.3), Vector3.ZERO, Vector3(0, 0.012, 0), 0.36, 0.35, 14)
			_disc(st, IRON.darkened(0.3), Vector3(0, 0.012, 0), Vector3.UP, 0.35, 14)
			_disc(st, IRON, Vector3(0, 0.016, 0), Vector3.UP, 0.3, 14)
			for i in 4:
				LampMesh._box(st, IRON.darkened(0.35), Vector3(0, 0.014, -0.18 + i * 0.12), Vector3(0.4, 0.012, 0.03), 0.0)
		GRATE:
			LampMesh._box(st, IRON, Vector3(0, 0.006, 0), Vector3(0.6, 0.016, 0.34), 0.0)
			for i in 6:
				LampMesh._box(st, Color8(14, 14, 16), Vector3(-0.235 + i * 0.094, 0.009, 0), Vector3(0.045, 0.016, 0.26), 0.0)
		PATCH:
			for p: Array in [[Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.5), Vector3(0.5, 0, 0.5)], [Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, 0.5), Vector3(-0.5, 0, 0.5)]]:
				TreeMesh._tri(st, p[0], p[1], p[2], Vector3.UP, Color.WHITE, 0.0)
		BALCONY: # ширина 1, растягивается по окну
			LampMesh._box(st, Color8(190, 188, 182), Vector3(0, 0, -0.5), Vector3(1.0, 0.12, 1.0), 0.0)
			LampMesh._box(st, Color.WHITE, Vector3(0, 0.5, -0.97), Vector3(1.0, 0.72, 0.05), 0.0)
			LampMesh._box(st, Color8(200, 200, 196), Vector3(0, 0.92, -0.97), Vector3(1.02, 0.05, 0.09), 0.0)
			for x: float in [-0.485, 0.485]:
				LampMesh._box(st, Color8(232, 232, 228), Vector3(x, 0.5, -0.5), Vector3(0.025, 0.72, 0.94), 0.0)
		WIRE: # длина 1 вдоль X, провис 1
			var color := Color8(24, 24, 28)
			for i in 10:
				var a := i / 10.0
				var b := (i + 1) / 10.0
				var from := Vector3(a, -4.0 * a * (1.0 - a), 0)
				var to := Vector3(b, -4.0 * b * (1.0 - b), 0)
				var ring := [Vector3(0, 0.03, 0), Vector3(0, -0.015, 0.018), Vector3(0, -0.015, -0.018)]
				for j in 3:
					var u: Vector3 = ring[j]
					var v: Vector3 = ring[(j + 1) % 3]
					TreeMesh._tri(st, from + u, from + v, to + v, u + v, color, 0.0)
					TreeMesh._tri(st, from + u, to + v, to + u, u + v, color, 0.0)
	return st.commit()


static func _disc(st: SurfaceTool, color: Color, at: Vector3, normal: Vector3, r: float, sides: int) -> void:
	var x := normal.cross(Vector3.UP if absf(normal.y) < 0.9 else Vector3.RIGHT).normalized()
	var y := normal.cross(x)
	for i in sides:
		var a := TAU * i / sides
		var b := TAU * (i + 1) / sides
		TreeMesh._tri(st, at, at + (x * cos(a) + y * sin(a)) * r, at + (x * cos(b) + y * sin(b)) * r, normal, color, 0.0)

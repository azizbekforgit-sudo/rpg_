class_name SchoolFurniture
## Мебель школы (план 16, задача 22): каждая вещь строится один раз и рисуется через MultiMesh.
## Кабинет до 9 x 6 м, ноль в середине пола, доска на стене -X, ученики смотрят в -X. Дверь на стене +Z в 1,1 м
## от стены -X: там проход свободен. Размер и вид кабинета (SchoolKit: класс, столовая, гардероб, учительская,
## директор) приходят масштабом базиса, см. SchoolKit.rooms(). Холл (lobby): стенд на стене коридора.
## Для поворотов только кратные PI/2 и без отражения: иначе грани вывернутся.

const ROOM := Vector3(9.0, 3.3, 6.0)
const ROW_STEP := 1.4 ## между рядами парт от доски назад
const COLUMNS := [-1.9, 0.0, 1.9] ## три ряда поперёк

const TOP := Color8(196, 160, 108)
const METAL := Color8(92, 98, 104)
const SEAT := Color8(150, 108, 68)
const BOARD := Color8(34, 82, 60)
const WOOD := Color8(128, 88, 54)
const PAPER := Color8(234, 232, 224)
const DOORS := Color8(184, 140, 92)

static var _meshes := {} ## вид -> ArrayMesh


## вещи кабинетов и холла: вид -> Array[Transform3D] в осях дома
static func layout(rooms: Array, lobby: Array = []) -> Dictionary:
	var out := {}
	for room: Transform3D in rooms:
		var size := room.basis.get_scale()
		var w := size.x * ROOM.x
		var deep := size.z * ROOM.z
		var at := Transform3D(Basis.IDENTITY, room.origin)
		match roundi(size.y) - 1:
			SchoolKit.CANTEEN:
				_canteen(out, at, w, deep)
			SchoolKit.CLOAK:
				_cloak(out, at, w, deep)
			SchoolKit.TEACHERS:
				_teachers(out, at, w, deep)
			SchoolKit.DIRECTOR:
				_director(out, at, w)
			_:
				_class(out, at, w)
	for spot: Transform3D in lobby:
		_put(out, "stand", spot, Vector3(1.8, 0, 0.02), Basis(Vector3.UP, -PI / 2.0))
	return out


static func _class(out: Dictionary, room: Transform3D, w: float) -> void:
	var back := Basis(Vector3.UP, PI)
	var x := -w / 2.0 + 2.3
	while x <= w / 2.0 - 2.39: # ряды парт от доски назад
		for z: float in COLUMNS:
			_put(out, "desk", room, Vector3(x, 0, z))
			for seat: float in [-0.3, 0.3]:
				_put(out, "chair", room, Vector3(x + 0.42, 0, z + seat))
		x += ROW_STEP
	_put(out, "desk", room, Vector3(-w / 2.0 + 1.2, 0, 0)) # стол учителя
	_put(out, "chair", room, Vector3(-w / 2.0 + 0.7, 0, 0), back)
	_put(out, "board", room, Vector3(-w / 2.0 + 0.03, 0, 0))
	_put(out, "cupboard", room, Vector3(w / 2.0 - 0.25, 0, -1.8))
	_put(out, "stand", room, Vector3(w / 2.0 - 0.02, 0, 1.2), back)


static func _canteen(out: Dictionary, room: Transform3D, w: float, deep: float) -> void:
	var x := -w / 2.0 + 2.6
	while x <= w / 2.0 - 1.9:
		for z: float in [-deep / 4.0, deep / 4.0]:
			_put(out, "table", room, Vector3(x, 0, z))
			for seat: float in [-0.6, 0.6]:
				_put(out, "bench", room, Vector3(x + seat, 0, z))
		x += 2.0
	_put(out, "counter", room, Vector3(w / 2.0 - 0.35, 0, 0)) # раздача


static func _cloak(out: Dictionary, room: Transform3D, w: float, deep: float) -> void:
	var rows := [-deep / 2.0 + 0.3]
	if w >= 4.0:
		rows.append(0.0)
	for z: float in rows:
		var x := -w / 2.0 + 1.3
		while x <= w / 2.0 - 1.25:
			_put(out, "rack", room, Vector3(x, 0, z))
			x += 2.6


static func _teachers(out: Dictionary, room: Transform3D, w: float, deep: float) -> void:
	_put(out, "table", room, Vector3.ZERO)
	for z: float in [-0.5, 0.5]:
		_put(out, "chair", room, Vector3(0.6, 0, z))
		_put(out, "chair", room, Vector3(-0.6, 0, z), Basis(Vector3.UP, PI))
	_put(out, "cupboard", room, Vector3(w / 2.0 - 0.25, 0, -deep / 2.0 + 0.9))
	_put(out, "stand", room, Vector3(-w / 2.0 + 0.02, 0, -0.8))


static func _director(out: Dictionary, room: Transform3D, w: float) -> void:
	_put(out, "desk", room, Vector3(w / 2.0 - 1.1, 0, -0.8))
	_put(out, "chair", room, Vector3(w / 2.0 - 0.55, 0, -0.8))
	_put(out, "chair", room, Vector3(w / 2.0 - 1.7, 0, -0.8), Basis(Vector3.UP, PI))
	_put(out, "cupboard", room, Vector3(w / 2.0 - 0.25, 0, 1.2))
	_put(out, "stand", room, Vector3(-w / 2.0 + 0.02, 0, -0.8))


static func _put(out: Dictionary, kind: String, room: Transform3D, at: Vector3, turn := Basis.IDENTITY) -> void:
	if not out.has(kind):
		out[kind] = []
	out[kind].append(room * Transform3D(turn, at))


## узел с мебелью одного этажа (rooms с y этого этажа): по MultiMesh на вид вещи, без теней
static func node(rooms: Array, lobby: Array = []) -> Node3D:
	return node_of(layout(rooms, lobby))


## то же по готовому списку вещей: вид -> [Transform3D] (SchoolStd.things)
static func node_of(things: Dictionary) -> Node3D:
	var root := Node3D.new()
	for kind: String in things:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh(kind)
		mm.instance_count = things[kind].size()
		for i in things[kind].size():
			mm.set_instance_transform(i, things[kind][i])
		var view := MultiMeshInstance3D.new()
		view.multimesh = mm
		view.material_override = HouseKit.material()
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(view)
	return root


## коробки [середина, размер, 0] в осях дома: парты, столы, шкафы, вешалки, раздача. Стулья и лавки без столкновения, чтобы не застревать
static func solids(rooms: Array, lobby: Array = []) -> Array:
	return solids_of(layout(rooms, lobby))


static func solids_of(things: Dictionary) -> Array:
	var sizes := {desk = Vector3(0.5, 0.76, 1.2), table_t = Vector3(0.5, 0.76, 1.2), cupboard = Vector3(0.45, 1.9, 1.6), rack = Vector3(2.4, 1.7, 0.5),
		table = Vector3(0.8, 0.77, 1.8), counter = Vector3(0.6, 1.0, 3.0), shelf = Vector3(0.4, 2.0, 1.6), bed = Vector3(0.85, 0.55, 2.0),
		stall = Vector3(1.2, 2.0, 0.92), stage = Vector3(1.5, 0.3, 5.8)}
	var out := []
	for kind: String in sizes:
		for xf: Transform3D in things.get(kind, []):
			var size: Vector3 = sizes[kind]
			out.append([xf.origin + Vector3(0, size.y / 2.0, 0), (xf.basis * size).abs(), 0.0])
	return out


## desk (table_t: он же, стол учителя), chair, board, cupboard, stand, rack, table, bench, counter, shelf, bed, stall, stage: ноль на полу под серединой вещи (stand и board на стене)
static func mesh(kind: String) -> ArrayMesh:
	if not _meshes.has(kind):
		var b := HouseKit.Build.new()
		match kind:
			"desk", "table_t":
				_box(b, Vector3(0, 0.74, 0), Vector3(0.5, 0.04, 1.2), TOP)
				for z: float in [-0.55, 0.55]:
					_box(b, Vector3(0, 0.36, z), Vector3(0.42, 0.72, 0.04), METAL)
				_box(b, Vector3(-0.2, 0.55, 0), Vector3(0.02, 0.3, 1.06), TOP)
			"chair": # спинка со стороны +X
				_box(b, Vector3(0, 0.44, 0), Vector3(0.38, 0.04, 0.38), SEAT)
				_box(b, Vector3(0.18, 0.68, 0), Vector3(0.03, 0.34, 0.38), SEAT)
				for z: float in [-0.17, 0.17]:
					_box(b, Vector3(0, 0.21, z), Vector3(0.34, 0.42, 0.025), METAL)
			"board": # лицом в +X
				_box(b, Vector3(0, 1.5, 0), Vector3(0.03, 1.3, 3.1), WOOD)
				_box(b, Vector3(0.02, 1.5, 0), Vector3(0.02, 1.18, 2.98), BOARD)
				_box(b, Vector3(0.06, 0.87, 0), Vector3(0.1, 0.03, 3.1), WOOD)
			"cupboard": # дверцы в -X
				_box(b, Vector3(0, 0.95, 0), Vector3(0.45, 1.9, 1.6), WOOD)
				for z: float in [-0.39, 0.39]:
					_box(b, Vector3(-0.23, 0.95, z), Vector3(0.02, 1.75, 0.74), DOORS)
				for z: float in [-0.08, 0.08]:
					_box(b, Vector3(-0.25, 1.0, z), Vector3(0.02, 0.14, 0.03), METAL)
			"stand": # лицом в +X: рамка, шесть листов и красный заголовок
				_box(b, Vector3(0, 1.5, 0), Vector3(0.02, 1.05, 1.5), Color8(52, 108, 170))
				_box(b, Vector3(0.012, 1.9, 0), Vector3(0.01, 0.14, 1.1), Color8(178, 52, 44))
				for z: float in [-0.46, 0.0, 0.46]:
					for y: float in [1.22, 1.6]:
						_box(b, Vector3(0.012, y, z), Vector3(0.01, 0.3, 0.36), PAPER)
			"rack": # гардероб у стены (-Z): две стойки, полка с крючками и куртки
				for x: float in [-1.18, 1.18]:
					_box(b, Vector3(x, 0.85, 0), Vector3(0.05, 1.7, 0.45), METAL)
				_box(b, Vector3(0, 1.7, 0), Vector3(2.4, 0.04, 0.45), WOOD)
				_box(b, Vector3(0, 1.45, -0.18), Vector3(2.36, 0.08, 0.03), WOOD)
				_box(b, Vector3(0, 0.12, 0), Vector3(2.36, 0.04, 0.4), WOOD)
				var coats := [Color8(52, 66, 100), Color8(150, 46, 42), Color8(48, 48, 52), Color8(80, 112, 84), Color8(112, 86, 66)]
				for i in coats.size():
					_box(b, Vector3(-0.92 + i * 0.46, 1.08, -0.04), Vector3(0.34, 0.7, 0.18), coats[i])
			"table": # длинный стол вдоль Z
				_box(b, Vector3(0, 0.74, 0), Vector3(0.8, 0.05, 1.8), TOP)
				for x: float in [-0.33, 0.33]:
					for z: float in [-0.82, 0.82]:
						_box(b, Vector3(x, 0.36, z), Vector3(0.05, 0.72, 0.05), METAL)
			"shelf": # книжный шкаф лицом в -X
				_box(b, Vector3(0.16, 1.0, 0), Vector3(0.08, 2.0, 1.6), WOOD)
				for z: float in [-0.78, 0.0, 0.78]:
					_box(b, Vector3(0, 1.0, z), Vector3(0.4, 2.0, 0.04), WOOD)
				var books := [Color8(150, 46, 42), Color8(44, 82, 130), Color8(58, 110, 70), Color8(206, 170, 80), Color8(110, 70, 120)]
				for i in 5:
					_box(b, Vector3(0, 0.08 + i * 0.4, 0), Vector3(0.38, 0.04, 1.56), WOOD)
					for k in 6 if i < 4 else 0:
						_box(b, Vector3(0.02, 0.24 + i * 0.4, -0.64 + k * 0.255), Vector3(0.24, 0.28, 0.2), books[(i * 2 + k) % 5])
			"bed": # медпункт, вдоль Z
				_box(b, Vector3(0, 0.42, 0), Vector3(0.85, 0.16, 2.0), PAPER)
				_box(b, Vector3(0, 0.54, -0.75), Vector3(0.6, 0.1, 0.35), Color8(196, 214, 230))
				for x: float in [-0.36, 0.36]:
					for z: float in [-0.9, 0.9]:
						_box(b, Vector3(x, 0.17, z), Vector3(0.05, 0.34, 0.05), METAL)
			"stall": # кабинка туалета, дверца в +X
				_box(b, Vector3(0, 1.05, 0), Vector3(1.2, 1.9, 0.92), Color8(120, 168, 190))
				_box(b, Vector3(0.61, 1.0, 0), Vector3(0.02, 1.7, 0.7), PAPER)
				_box(b, Vector3(0.63, 1.0, 0.26), Vector3(0.03, 0.12, 0.03), METAL)
			"stage": # сцена актового зала: помост и занавес у стены -X
				_box(b, Vector3(0, 0.15, 0), Vector3(1.5, 0.3, 5.8), SEAT)
				_box(b, Vector3(-0.68, 1.6, 0), Vector3(0.08, 2.6, 5.6), Color8(140, 34, 40))
			"bench":
				_box(b, Vector3(0, 0.45, 0), Vector3(0.3, 0.05, 1.7), SEAT)
				for z: float in [-0.75, 0.75]:
					_box(b, Vector3(0, 0.21, z), Vector3(0.26, 0.42, 0.05), METAL)
			"counter": # раздача столовой, лицом в -X
				_box(b, Vector3(0, 0.48, 0), Vector3(0.55, 0.96, 3.0), DOORS)
				_box(b, Vector3(0, 0.98, 0), Vector3(0.6, 0.04, 3.0), METAL)
				for z: float in [-0.9, 0.0, 0.9]:
					_box(b, Vector3(0.05, 1.08, z), Vector3(0.34, 0.16, 0.5), PAPER)
		_meshes[kind] = b.commit()
	return _meshes[kind]


static func _box(b: HouseKit.Build, at: Vector3, size: Vector3, color: Color) -> void:
	b.box(at, size, color, HouseKit.INSIDE)

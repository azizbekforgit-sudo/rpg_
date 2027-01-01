class_name Blocks
extends Node3D
## Типовые дома из assets/blocks/places.json (пишет tools/port/blocks.py). План 16, задачи 4 и 5.
## Дом рисуется секциями через MultiMesh, по клетке 192 м. Модели и расстановку даёт HouseKit (school_kit.gd для школ),
## столкновения снаружи тоже он, внутри HouseStairs. Вблизи: двери подъездов, лестница, лампа с датчиком.
## Внутри рисуется только этаж игрока и соседние (план 16, задача 21).
## У K4, D8 входы в башнях на торцах, у длинных ещё посередине (GalleryKit), tower это 16-е поле строки.
## Тип "U" (высокие дома, план 21): дом стоит на карте со своим видом, здесь только его контур; подъезды в own_shafts.gd.
## Местные оси дома: ноль на земле в середине, X вдоль дома, +Z во двор.

static var file := "res://assets/blocks/places.json" ## check_doors.gd умеет подставить другой список
const SCHOOL := "res://scripts/world/school_kit.gd"
const FURNITURE := "res://scripts/world/school_furniture.gd"
# ===== что можно крутить =====
const NEAR := 60.0 ## м: подробный вид (телефон и «низкая»: NEAR_PHONE)
const NEAR_PHONE := 30.0
const MIDDLE := 180.0 ## м: дальше фасад только в шейдере
const KEEP := 8.0 ## м: запас, чтобы вид не дёргался на границе
const STEP := 6.0 ## м пути, после которых решаем заново
const INTERIOR := 18.0 ## м от двери: рисуем лестницу внутри (не больше INTERIORS сразу)
const INTERIORS := 2
const STAIR_SOLID := 25.0 ## м: столкновения лестницы
const DOOR_OPEN := 2.0 ## м: ближе дверь открывается сама
const DOOR_TIME := 0.5 ## с
const LAMP_TIME := 8.0 ## с горит после ухода
# ==============================
const BUDGET := 2000 ## мкс за кадр на столкновения и расстановку

var city: City
var houses: Array = [] ## {id, type, pos, yaw, length, width, floors, sections, color, seed, xf, cell, lod, body}
var _cells := {} ## Vector2i -> Array номеров домов
var _cell := 192.0
var _nodes := {} ## Vector2i -> Node3D с MultiMesh клетки
var _dirty: Array[Vector2i] = []
var _meshes := {} ## ключ "тип|этажи|вид|часть" -> Mesh или null
var _want_mesh := {} ## ключ -> [тип, этажи, вид, часть]
var _bodies: Array = [] ## номера домов, которым нужно тело
var _active := {} ## номер дома -> true: дома с телом или с подробным видом
var _near := {} ## "дом:секция" -> {house, section, root, stair, door: Vector3, open, shape, lamp, lamp_left, view}
var _at := Vector2.INF
var _school: GDScript
var _furniture: GDScript
var _inner := {} ## номер школы -> {view: Node3D, floors: {этаж -> Node3D}}
var _own := OwnShafts.new() ## подъезды домов "U"
var _phone := false
var _weak := false ## телефон или «низкая» (Quality.weak): бюджет телефона


func _ready() -> void:
	_phone = Game.quality == "phone"
	_own.city = city
	_own.meshes = _meshes
	add_child(_own)
	if not FileAccess.file_exists(file):
		set_process(false)
		return
	_school = load(SCHOOL) if ResourceLoader.exists(SCHOOL) else null
	_furniture = load(FURNITURE) if ResourceLoader.exists(FURNITURE) else null
	read(JSON.parse_string(FileAccess.get_file_as_string(file)))
	add_schools()
	if city and city.get_parent() is Game:
		var guard := SchoolGuard.new()
		guard.game = city.get_parent()
		add_child(guard)


## разбор places.json
func read(data: Dictionary) -> void:
	_cell = float(data.get("cell", 192))
	for key: String in data.cells:
		var p := key.split("_")
		var cell := Vector2i(p[0].to_int(), p[1].to_int())
		for r: Array in data.cells[key]:
			var turn := HouseKit.basis(float(r[5]), int(r[10]))
			var pos := Vector3(r[2], r[3], r[4])
			if not _cells.has(cell):
				_cells[cell] = []
			_cells[cell].append(houses.size())
			houses.append({id = str(r[0]), type = str(r[1]), pos = pos, length = float(r[6]), width = float(r[7]),
				floors = int(r[8]), sections = maxi(1, int(r[9])), color = Color8(int(r[11]), int(r[12]), int(r[13])),
				seed = int(r[14]), tower = int(r[15]) if r.size() > 15 else 0,
				front = float(r[16]) if r.size() > 16 else NAN, xf = Transform3D(turn, pos), cell = cell, lod = -1, body = null,
				leaves = [], occluder = null})


## единые школы (тип "T", SchoolStd) вместо старых корпусов типа S: места в assets/blocks/schools.json
func add_schools() -> void:
	var gone := {}
	for s: Dictionary in SchoolStd.all():
		for id: String in s.old:
			gone[id] = true
	for cell: Vector2i in _cells:
		_cells[cell] = _cells[cell].filter(func(i: int) -> bool: return not gone.has(houses[i].id))
	for s: Dictionary in SchoolStd.all():
		var pos: Vector3 = s.xf.origin
		var cell := Vector2i((Vector2(pos.x, pos.z) / _cell).floor())
		_cells.get_or_add(cell, []).append(houses.size())
		houses.append({id = s.id, type = "T", pos = pos, length = SchoolStd.length(s.kind), width = SchoolStd.WIDTH, floors = SchoolStd.FLOORS,
			sections = 1, color = Color.WHITE, seed = 0, tower = 0, front = NAN, xf = s.xf, cell = cell, lod = -1, body = null,
			leaves = [], occluder = null, std = s, sign = null})


# ===== что снаружи =====

## всё рядом с city.target построено: ждёт экран загрузки
func idle() -> bool:
	if not _own.idle():
		return false
	if houses.is_empty() or city == null or city.target == null:
		return true
	var p := city.target.global_position
	return _at.distance_to(Vector2(p.x, p.z)) <= STEP and _dirty.is_empty() and _want_mesh.is_empty() and _bodies.is_empty()


## точка внутри дома (там только подъезд: квартиры сплошные). Открытая галерея это улица, у "U" внутри только лестница
func inside(pos: Vector3) -> bool:
	var i := house_at(pos)
	return i >= 0 and houses[i].type != "U" and not _open_gallery(houses[i], pos) or _own.inside(pos)


## точка на открытой галерее K4 (у D8 это закрытый коридор)
func on_gallery(pos: Vector3) -> bool:
	var i := house_at(pos)
	return i >= 0 and _open_gallery(houses[i], pos)


static func _open_gallery(h: Dictionary, pos: Vector3) -> bool:
	if h.type != "K4":
		return false
	var at: Vector3 = h.xf.affine_inverse() * pos
	var body := GalleryKit.body(h.length, h.tower)
	var first := HouseKit.LOW + HouseKit.H
	return at.x > body.x and at.x < body.y and at.z > h.width / 2.0 - GalleryKit.depth(h.type) and at.y > first - 0.3


## [x0, x1] дома по местной X вместе с башней снаружи торца
static func span(h: Dictionary) -> Vector2:
	var out := Vector2(-h.length / 2.0, h.length / 2.0)
	if h.type in GalleryKit.TYPES:
		var ends := GalleryKit.ends(h.tower)
		if ends[0] == 1:
			out.x -= GalleryKit.TOWER_W
		if ends[1] == 1:
			out.y += GalleryKit.TOWER_W
	return out


## номер дома, в контуре которого точка, или -1
func house_at(pos: Vector3) -> int:
	var middle := Vector2i((Vector2(pos.x, pos.z) / _cell).floor())
	for x in range(middle.x - 1, middle.x + 2):
		for y in range(middle.y - 1, middle.y + 2):
			for i: int in _cells.get(Vector2i(x, y), []):
				var h: Dictionary = houses[i]
				var at: Vector3 = h.xf.affine_inverse() * pos
				var x2 := span(h) # за торцом только башня: она от дворовой стены на 5,7 м
				if at.x > x2.x and at.x < x2.y and absf(at.z) < h.width / 2.0 and at.y > -0.5 and at.y < _top(h) \
						and (absf(at.x) < h.length / 2.0 or at.z > h.width / 2.0 - GalleryKit.HALF + GalleryKit.TOWER_BACK):
					return i
				if h.type == "T" and SchoolStd.inside(h.std, pos): # спортзал
					return i
	return -1


static func height(floors: int, low := HouseKit.LOW, step := HouseKit.H) -> float:
	return low + step * floors + HouseKit.PARAPET


## на каком этаже точка на высоте y над землёй дома
static func level_of(y: float, floors: int, low := HouseKit.LOW, step := HouseKit.H) -> int:
	return clampi(floori((y - low + 0.3) / step), 0, floors - 1)


## этажи, которые рисуем внутри: этаж игрока и соседние
static func floors_near(level: int, floors: int) -> Array:
	return range(maxi(0, level - 1), mini(floors, level + 2))


# [пол первого этажа, высота этажа]: у школ этажи свои
func _levels(h: Dictionary) -> Vector2:
	if h.type == "T":
		return Vector2(SchoolStd.LOW, SchoolStd.H)
	if h.type != "S" or _school == null:
		return Vector2(HouseKit.LOW, HouseKit.H)
	return Vector2(_school.floor_y(0), _school.floor_y(1) - _school.floor_y(0))


func _top(h: Dictionary) -> float:
	var l := _levels(h)
	return height(h.floors, l.x, l.y)


## ближайшая дверь подъезда в пределах 30 м: {id, pos, out (наружу), house (-1 у домов "U"), section} или пусто
func door_near(pos: Vector3) -> Dictionary:
	var best := {}
	var near := 30.0
	for i: int in _active:
		var h: Dictionary = houses[i]
		if h.type == "S" or h.type == "T": # у школ вход свой
			continue
		for s in _doors(h).size():
			var door := door_pos(h, s)
			var d := door.distance_to(pos)
			if d < near:
				near = d
				best = {id = h.id, pos = door, out = h.xf.basis.z, house = i, section = s}
	var own := _own.door_near(pos, near)
	return best if own.is_empty() else own


# ===== геометрия =====

## двери подъезда в мире: середина проёма
func door_pos(h: Dictionary, s: int) -> Vector3:
	var hinges := _doors(h)
	return h.xf * ((hinges[s] as Transform3D) * Vector3(_leaf_size(h).x / 2.0, 0, 0))


static func _leaf_size(h: Dictionary) -> Vector2:
	return SchoolStd.LEAF if h.type == "T" else Vector2(HouseKit.DOOR_W, HouseKit.DOOR_H)


## расстояние на плоскости от точки до контура дома
static func gap(h: Dictionary, pos: Vector3) -> float:
	var at: Vector3 = h.xf.affine_inverse() * pos
	var x := span(h)
	return Vector2(maxf(0.0, maxf(x.x - at.x, at.x - x.y)), maxf(0.0, absf(at.z) - h.width / 2.0)).length()


## какой вид нужен на расстоянии d, если сейчас вид now (-1: не нарисован)
static func lod_for(d: float, now: int, near: float, middle: float, far: float) -> int:
	var lod := 0 if d < near else (1 if d < middle else (2 if d < far else -1))
	if now >= 0 and (lod > now or lod < 0): # уходим дальше: с запасом
		var edge: float = [near, middle, far][now]
		if d < edge + KEEP:
			return now
	return lod


# ===== кадр =====

func _process(dt: float) -> void:
	if city == null or city.target == null:
		return
	var p := city.target.global_position
	var at := Vector2(p.x, p.z)
	if _weak != Quality.weak(): # сменили уровень графики: решаем заново
		_weak = Quality.weak()
		_at = Vector2.INF
	if at.distance_to(_at) > STEP:
		_at = at
		_plan(p)
	var until := Time.get_ticks_usec() + BUDGET
	_make_mesh()
	while not _dirty.is_empty() and _want_mesh.is_empty():
		_build(_dirty.pop_back())
		if Time.get_ticks_usec() > until:
			break
	while not _bodies.is_empty():
		_solid(_bodies.pop_back())
		if Time.get_ticks_usec() > until:
			break
	_entrances(p, dt)


## вид каждого дома по расстоянию и какие тела нужны
func _plan(p: Vector3) -> void:
	var near := NEAR_PHONE if _weak else NEAR
	var far := city.far
	var r := ceili((far + KEEP) / _cell) + 1
	var middle := Vector2i((Vector2(p.x, p.z) / _cell).floor())
	var seen := {}
	var changed := {}
	for x in range(middle.x - r, middle.x + r + 1):
		for y in range(middle.y - r, middle.y + r + 1):
			for i: int in _cells.get(Vector2i(x, y), []):
				var h: Dictionary = houses[i]
				if h.type == "U": # дом уже на карте
					continue
				var d := gap(h, p)
				var lod := lod_for(d, h.lod, near, MIDDLE, far)
				if lod != h.lod:
					h.lod = lod
					changed[h.cell] = true
					if lod >= 0:
						_need(h, lod)
					_leaves(h, lod == 0)
					_occluder(h, lod == 0 or lod == 1) # ближе MIDDLE
					_sign(h, lod == 0 or lod == 1)
				if lod >= 0:
					seen[i] = true
				if d < city.solid and h.body == null and not _bodies.has(i):
					_bodies.append(i)
				elif d > city.solid + STEP * 2.0 and h.body != null:
					h.body.queue_free()
					h.body = null
	for i: int in _active.keys(): # уехали целиком: телепорт
		if not seen.has(i):
			var h: Dictionary = houses[i]
			_leaves(h, false)
			_occluder(h, false)
			_sign(h, false)
			if h.lod >= 0:
				h.lod = -1
				changed[h.cell] = true
			if h.body != null:
				h.body.queue_free()
				h.body = null
	_active = seen
	for cell: Vector2i in changed:
		if not _dirty.has(cell):
			_dirty.append(cell)


func _kit_of(type: String) -> GDScript:
	if type == "T":
		return SchoolStd
	return _school if type == "S" else HouseKit


# у HouseKit последний аргумент tower, у SchoolKit вместо него front
func _parts(h: Dictionary) -> Array:
	if h.type == "T":
		return [[SchoolStd.part(h.std), Transform3D.IDENTITY]]
	if h.type == "S":
		return _school.parts(h.type, h.length, h.width, h.sections, h.front)
	return HouseKit.parts(h.type, h.length, h.width, h.sections, h.tower)


func _stair_origins(h: Dictionary) -> Array:
	if h.type == "S":
		return _school.stair_origins(h.type, h.length, h.width, h.sections)
	return HouseKit.stair_origins(h.type, h.length, h.width, h.sections, h.tower)


func _doors(h: Dictionary) -> Array:
	if h.type == "T":
		return SchoolStd.doors(h.std.kind)
	if h.type == "S":
		return _school.doors(h.type, h.length, h.width, h.sections, h.front)
	return HouseKit.doors(h.type, h.length, h.width, h.sections, h.tower)


func _solids(h: Dictionary) -> Array:
	if h.type == "T":
		return SchoolStd.solids(h.std.kind, h.std.gym, h.std.front) + SchoolStd.rails_solid(h.std)
	if h.type == "S":
		return _school.solids(h.type, h.floors, h.length, h.width, h.sections, h.front)
	return HouseKit.solids(h.type, h.floors, h.length, h.width, h.sections, h.tower)


## створки дверей подъездов: в ближней модели проём пустой. Подъезд рядом их открывает
func _leaves(h: Dictionary, on: bool) -> void:
	var kit := _kit_of(h.type)
	if on == (not h.leaves.is_empty()) or kit == null:
		return
	if not on:
		for leaf: MeshInstance3D in h.leaves:
			leaf.queue_free()
		h.leaves = []
		return
	var mesh: Mesh = SchoolStd.door() if h.type == "T" else kit.door(h.type)
	var hinges := _doors(h)
	for s in hinges.size():
		var hinge: Transform3D = hinges[s]
		var leaf := MeshInstance3D.new()
		leaf.mesh = null if _core(h, s) else mesh
		leaf.material_override = kit.material()
		leaf.transform = h.xf * hinge
		add_child(leaf)
		h.leaves.append(leaf)


## вывеска единой школы
func _sign(h: Dictionary, on: bool) -> void:
	if h.type != "T" or on == (h.sign != null):
		return
	if not on:
		h.sign.queue_free()
		h.sign = null
		return
	h.sign = SchoolStd.signs(h.std)
	h.sign.transform = h.xf
	add_child(h.sign)


## стены дома закрывают то, что за ними: видеокарта это не рисует (выключатель Quality.OCCLUSION)
func _occluder(h: Dictionary, on: bool) -> void:
	if not on:
		if h.occluder != null:
			h.occluder.queue_free()
			h.occluder = null
		return
	if h.occluder != null or h.type != "P5": # у других типов проёмы и галереи свои
		return
	var shape := ArrayOccluder3D.new()
	var arrays := occluder_arrays(h)
	shape.set_arrays(arrays[0], arrays[1])
	var node := OccluderInstance3D.new()
	node.occluder = shape
	node.transform = h.xf
	add_child(node)
	h.occluder = node


## [вершины, индексы] в осях дома: коробки квартир чуть внутри стен. Лестничные клетки свободны: в них стоит камера
static func occluder_arrays(h: Dictionary) -> Array:
	var half := HouseStairs.W / 2.0 + 0.05
	var edge: float = h.length / 2.0 - 0.2
	var z: float = h.width / 2.0 - 0.2 # окна утоплены на 0,12
	var top: float = HouseKit.LOW + HouseKit.H * h.floors - 0.1
	var spans: Array = []
	var from := -edge
	for s: Vector3 in HouseKit.stair_origins(h.type, h.length, h.width, h.sections):
		spans.append([from, s.x - half])
		from = s.x + half
	spans.append([from, edge])
	var points := PackedVector3Array()
	var indices := PackedInt32Array()
	for span: Array in spans:
		if span[1] - span[0] < 0.5:
			continue
		var first := points.size()
		for n in 8: # биты номера: x, y, z
			points.append(Vector3(span[n & 1], top if n & 2 else 0.0, z if n & 4 else -z))
		for i: int in [0, 1, 3, 0, 3, 2, 4, 6, 7, 4, 7, 5, 0, 4, 5, 0, 5, 1, 2, 3, 7, 2, 7, 6, 0, 2, 6, 0, 6, 4, 1, 5, 7, 1, 7, 3]:
			indices.append(first + i)
	return [points, indices]


static func _key(type: String, floors: int, lod: int, part: String) -> String:
	return "%s|%d|%d|%s" % [type, floors, lod, part]


## поставить в очередь модели, которых ещё нет
func _need(h: Dictionary, lod: int) -> void:
	if _kit_of(h.type) == null:
		return
	for place: Array in _parts(h): # у галерейных есть ещё end_r, tower, tower_l
		var part: String = place[0]
		var key := _key(h.type, h.floors, lod, part)
		if not _meshes.has(key):
			_want_mesh[key] = [h.type, h.floors, lod, part]


## по одной модели за кадр: каждая строится один раз за игру
func _make_mesh() -> void:
	if _want_mesh.is_empty():
		return
	var key: String = _want_mesh.keys()[0]
	var a: Array = _want_mesh[key]
	_want_mesh.erase(key)
	var kit := _kit_of(a[0])
	_meshes[key] = kit.section(a[0], a[1], a[2], a[3]) if kit else null


## MultiMesh клетки заново: по одному на модель
func _build(cell: Vector2i) -> void:
	if _nodes.has(cell):
		_nodes[cell].queue_free()
		_nodes.erase(cell)
	var groups := {} ## ключ -> [вид, Array[Transform3D], Array[Color]]
	for i: int in _cells.get(cell, []):
		var h: Dictionary = houses[i]
		if h.lod < 0:
			continue
		var data := Color(h.color.r, h.color.g, h.color.b, fposmod(h.seed * 0.618034, 1.0))
		if _kit_of(h.type) == null:
			continue
		var entrance := 0
		for part: Array in _parts(h):
			var custom := data
			if h.type in GalleryKit.TYPES:
				if part[0] in ["tower_l", "well", "tower"]:
					custom.a += GalleryKit.ways(h.tower).find(["tower_l", "well", "tower"].find(part[0]) - 1) + 1
			elif h.type != "S" and h.type != "T" and (part[0] == "mid" or part[0] == "mirror"):
				entrance += 1
				custom.a += entrance # номер подъезда для таблички
			var key := _key(h.type, h.floors, h.lod, part[0])
			if _meshes.get(key) == null:
				continue
			if not groups.has(key):
				groups[key] = [h.lod, [], []]
			groups[key][1].append(h.xf * part[1])
			groups[key][2].append(custom)
	if groups.is_empty():
		return
	var node := Node3D.new()
	for key: String in groups:
		var g: Array = groups[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = _meshes[key]
		mm.instance_count = g[1].size()
		for n in g[1].size():
			mm.set_instance_transform(n, g[1][n])
			mm.set_instance_custom_data(n, g[2][n])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = HouseKit.material()
		if g[0] == 2 or (g[0] == 1 and _phone):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(mi)
	add_child(node)
	_nodes[cell] = node


## коробки [середина, размер, наклон вокруг X] одним телом; shift: сдвиг в осях дома
func _body(boxes: Array, xf: Transform3D, shift := Vector3.ZERO) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = Layers.CITY
	body.collision_mask = 0
	for b: Array in boxes:
		var shape := BoxShape3D.new()
		shape.size = b[1]
		var hold := CollisionShape3D.new()
		hold.shape = shape
		hold.transform = Transform3D(Basis(Vector3.RIGHT, b[2]), b[0] + shift)
		body.add_child(hold)
	body.transform = xf
	add_child(body)
	return body


func _solid(i: int) -> void:
	var h: Dictionary = houses[i]
	if h.body != null or _kit_of(h.type) == null:
		return
	h.body = _body(_solids(h), h.xf)
	_active[i] = true


# ===== подъезды вблизи =====

## лестницы рядом с игроком: столкновения, вид, дверь и лампа
func _entrances(p: Vector3, dt: float) -> void:
	var close: Array = [] ## [м, ключ, дом, секция]
	for i: int in _active:
		var h: Dictionary = houses[i]
		if _kit_of(h.type) == null or gap(h, p) > STAIR_SOLID:
			continue
		for s in _doors(h).size():
			var door := door_pos(h, s)
			var d := Vector2(door.x - p.x, door.z - p.z).length()
			if d < STAIR_SOLID:
				close.append([d, "%d:%d" % [i, s], i, s])
	close.sort()
	var keep := {}
	for n in close.size():
		var c: Array = close[n]
		keep[c[1]] = true
		if not _near.has(c[1]):
			_near[c[1]] = _open_entrance(c[2], c[3])
		if not houses[c[2]].type in ["S", "T"]:
			_show_stairs(_near[c[1]], n < INTERIORS and c[0] < INTERIOR, p)
	for key: String in _near.keys():
		if not keep.has(key):
			_close_entrance(_near[key])
			_near.erase(key)
	var lit := false # на телефоне и «низкой» горит только одна лампа
	for c: Array in close:
		var e: Dictionary = _near[c[1]]
		_door(e, p, dt)
		if not houses[e.house].type in ["S", "T"]:
			_lamp(e, p, dt, _weak and lit)
			lit = lit or e.lamp.visible
	_schools(p)


func _open_entrance(i: int, s: int) -> Dictionary:
	var h: Dictionary = houses[i]
	var root := Node3D.new()
	root.transform = h.xf
	add_child(root)
	var stair := Vector3.ZERO # у школы всё внутри даёт SchoolKit
	if h.type != "S" and h.type != "T":
		stair = _stair_origins(h)[s]
		var boxes := HouseStairs.solids(h.floors, HouseKit.H, not _core(h, s))
		if _side(h, s) < 0.0:
			for box: Array in boxes:
				box[0].x = -box[0].x
		var body := _body(boxes, Transform3D(_turn(h, s), stair))
		remove_child(body)
		root.add_child(body)
	var hinge: Transform3D = _doors(h)[s]
	var size := Vector3(_leaf_size(h).x, _leaf_size(h).y, 0.06)
	var wall := StaticBody3D.new()
	wall.collision_layer = Layers.CITY
	wall.collision_mask = 0
	var shape := CollisionShape3D.new()
	var form := BoxShape3D.new()
	form.size = size
	shape.shape = form
	wall.add_child(shape)
	wall.position = hinge * Vector3(size.x / 2.0, size.y / 2.0, 0)
	root.add_child(wall)
	var open_way: bool = h.type != "T" and (_core(h, s) or _kit_of(h.type).door(h.type).get_surface_count() == 0) # K4: вход с крыльца без двери
	shape.disabled = open_way
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.86, 0.62)
	lamp.light_energy = 1.2
	lamp.omni_range = 5.0
	lamp.shadow_enabled = false
	lamp.visible = false
	root.add_child(lamp)
	return {house = i, section = s, root = root, stair = stair, door = door_pos(h, s), shape = shape, open_way = open_way, open = 0.0, lamp = lamp, lamp_left = 0.0, view = null, floors = {}}


## подъезд уходит: дверь оставляем закрытой
func _close_entrance(e: Dictionary) -> void:
	_swing(e, 0.0)
	e.root.queue_free()


## -1: дверь и лестница отражены по X (зеркальная секция, у галерейных башня на торце -X)
static func _side(h: Dictionary, s: int) -> float:
	if h.type in GalleryKit.TYPES:
		return -1.0 if GalleryKit.ways(h.tower)[s] < 0 else 1.0
	return -1.0 if s % 2 == 1 else 1.0


## вход посередине длинного галерейного дома: ступени и проём без двери, лестница повёрнута к галерее
static func _core(h: Dictionary, s: int) -> bool:
	return h.type in GalleryKit.TYPES and GalleryKit.ways(h.tower)[s] == 0


static func _turn(h: Dictionary, s: int) -> Basis:
	return Basis(Vector3.UP, PI) if _core(h, s) else Basis.IDENTITY


## лестница внутри: этаж игрока и соседние. Вход с нуля земли, этажи и верх с нуля своего пола
func _show_stairs(e: Dictionary, on: bool, p: Vector3) -> void:
	var h: Dictionary = houses[e.house]
	var y: float = (h.xf.affine_inverse() * p).y
	_show_floors(e, on, floors_near(level_of(y, h.floors), h.floors), _stair_floor.bind(h, e))


func _stair_floor(f: int, h: Dictionary, e: Dictionary) -> Node3D:
	var node := Node3D.new()
	var top: bool = f == h.floors - 1
	var core := _core(h, e.section)
	node.add_child(_inside_mesh(h, ("core_" if core else "") + ("top" if top else "floor"), HouseKit.LOW + HouseKit.H * f, e))
	if f == 0 and not core:
		node.add_child(_inside_mesh(h, "lobby", 0.0, e))
	return node


func _inside_mesh(h: Dictionary, part: String, y: float, e: Dictionary) -> MeshInstance3D:
	var key := "stairs|%s|%s" % [h.type, part]
	if not _meshes.has(key):
		_meshes[key] = _kit_of(h.type).stairs(h.type, part)
	var mi := _interior(_meshes[key], _kit_of(h.type))
	mi.transform = Transform3D(_turn(h, e.section) * Basis.from_scale(Vector3(_side(h, e.section), 1, 1)), e.stair + Vector3(0, y, 0))
	return mi


func _interior(mesh: Mesh, kit: GDScript) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = kit.material()
	if _phone:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## в e.view держим ровно этажи wanted; make(f) строит узел этажа. Выключено: убираем всё
func _show_floors(e: Dictionary, on: bool, wanted: Array, make: Callable) -> void:
	if not on:
		if e.view != null:
			e.view.queue_free()
			e.view = null
			e.floors = {}
		return
	if e.view == null:
		e.view = Node3D.new()
		e.root.add_child(e.view)
	for f: int in e.floors.keys():
		if not f in wanted:
			e.floors[f].queue_free()
			e.floors.erase(f)
	for f: int in wanted:
		if not e.floors.has(f):
			e.floors[f] = make.call(f)
			e.view.add_child(e.floors[f])


## школы внутри: не больше INTERIORS, по расстоянию до стен
func _schools(p: Vector3) -> void:
	var close: Array = [] ## [м, номер дома]
	for i: int in _active:
		var h: Dictionary = houses[i]
		if h.type == "T" or h.type == "S" and _school != null:
			var d := gap(h, p)
			if d < INTERIOR:
				close.append([d, i])
	close.sort()
	var keep := {}
	for c: Array in close.slice(0, INTERIORS):
		var i: int = c[1]
		var h: Dictionary = houses[i]
		keep[i] = true
		if not _inner.has(i):
			var root := Node3D.new()
			root.transform = h.xf
			add_child(root)
			_inner[i] = {root = root, view = null, floors = {}}
		var l := _levels(h)
		var level := level_of((h.xf.affine_inverse() * p).y, h.floors, l.x, l.y)
		_show_floors(_inner[i], true, floors_near(level, h.floors), _school_floor.bind(h))
	for i: int in _inner.keys():
		if not keep.has(i):
			_inner[i].root.queue_free()
			_inner.erase(i)


func _school_floor(f: int, h: Dictionary) -> Node3D:
	if h.type == "T":
		return _std_floor(f, h)
	var node := Node3D.new()
	var key := "inner|%d|%d|%.1f|%.1f|%d|%.2f" % [f, h.floors, h.length, h.width, h.sections, h.front]
	if not _meshes.has(key):
		_meshes[key] = _school.interior(h.type, f, h.floors, h.length, h.width, h.sections, h.front)
	node.add_child(_interior(_meshes[key], _school))
	if _furniture != null:
		var up := Vector3(0, _school.floor_y(f), 0) # у SchoolKit ноль кабинета и холла на полу своего этажа
		var rooms: Array = []
		for room: Transform3D in _school.rooms(h.type, h.length, h.width, h.sections, h.front, f):
			rooms.append(room.translated(up))
		var lobby: Array = []
		if f == 0:
			lobby.append(_school.lobby_spot(h.type, h.length, h.width, h.sections, h.front).translated(up))
		node.add_child(_furniture.node(rooms, lobby))
		var body := _body(_furniture.solids(rooms, lobby), Transform3D.IDENTITY)
		remove_child(body)
		node.add_child(body)
	return node


func _std_floor(f: int, h: Dictionary) -> Node3D:
	var node := Node3D.new()
	var kind: String = h.std.kind
	var gym: bool = h.std.gym
	var key := "std|%s|%d|%s" % [kind, f, gym and f == 0]
	if not _meshes.has(key):
		_meshes[key] = SchoolStd.interior(kind, f, gym)
	node.add_child(_interior(_meshes[key], SchoolStd))
	node.add_child(SchoolStd.inner_signs(kind, f))
	var things := SchoolStd.things(kind, f, gym)
	node.add_child(SchoolFurniture.node_of(things))
	var body := _body(SchoolFurniture.solids_of(things), Transform3D.IDENTITY)
	remove_child(body)
	node.add_child(body)
	return node


func _door(e: Dictionary, p: Vector3, dt: float) -> void:
	var near: bool = absf(p.y - e.door.y) < 2.0 and Vector2(p.x - e.door.x, p.z - e.door.z).length() < DOOR_OPEN
	var folk: Node = (city.get_parent() as Game).sys("people") if city.get_parent() is Game else null
	near = near or (folk != null and folk.door_open(e.door)) # и перед прохожим
	var k := move_toward(e.open, 1.0 if near else 0.0, dt / DOOR_TIME)
	if k != e.open:
		_swing(e, k)


## 0 закрыта, 1 открыта наружу, во двор
func _swing(e: Dictionary, k: float) -> void:
	e.open = k
	var h: Dictionary = houses[e.house]
	e.shape.disabled = k > 0.3 or e.open_way
	if e.section < h.leaves.size():
		var hinge: Transform3D = _doors(h)[e.section]
		h.leaves[e.section].transform = h.xf * hinge * Transform3D(Basis(Vector3.UP, -smoothstep(0.0, 1.0, k) * PI / 2.0), Vector3.ZERO)


## лампа с датчиком движения: горит на этаже игрока и ещё LAMP_TIME после
func _lamp(e: Dictionary, p: Vector3, dt: float, off: bool) -> void:
	var h: Dictionary = houses[e.house]
	var at: Vector3 = h.xf.affine_inverse() * p - e.stair
	if absf(at.x) < HouseStairs.W / 2.0 + 0.3 and absf(at.z) < HouseStairs.D / 2.0 + 0.3 and at.y > -0.5 and at.y < height(h.floors):
		e.lamp_left = LAMP_TIME
		var level := level_of(at.y, h.floors)
		var y := HouseStairs.LOW + HouseKit.H * level + 2.4 if at.y > HouseStairs.LOW - 0.3 else 2.0
		e.lamp.position = e.stair + Vector3(0, y, 0)
	else:
		e.lamp_left = maxf(0.0, e.lamp_left - dt)
	e.lamp.visible = e.lamp_left > 0.0 and not off

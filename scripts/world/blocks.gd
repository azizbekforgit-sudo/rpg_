class_name Blocks
extends Node3D
## Типовые дома из assets/blocks/places.json (пишет tools/port/blocks.py). План 16, задачи 4 и 5.
## Дом рисуется секциями через MultiMesh, по клетке 192 м. Модели даёт HouseKit (school_kit.gd для школ),
## столкновения снаружи тоже он, внутри HouseStairs. Вблизи: дверь подъезда, лампа с датчиком.
## Местные оси дома: ноль на земле в середине, X вдоль дома, +Z во двор.

const FILE := "res://assets/blocks/places.json"
const KIT := "res://scripts/world/house_kit.gd"
const SCHOOL := "res://scripts/world/school_kit.gd"
const STAIRS := "res://scripts/world/house_stairs.gd"
# ===== что можно крутить =====
const NEAR := 60.0 ## м: подробный вид (телефон: NEAR_PHONE)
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
# те же числа, что в house_stairs.gd
const LOW := 0.9 ## первый этаж выше земли
const STAIR_W := 2.44
const STAIR_D := 5.3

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
var _near := {} ## "дом:секция" -> {house, section, door: Vector3, body, leaf, open, shape, inside, lamp_left, lamp}
var _at := Vector2.INF
var _kit: GDScript
var _school: GDScript
var _stairs: GDScript
var _phone := false


func _ready() -> void:
	_phone = Game.quality == "phone"
	if not FileAccess.file_exists(FILE):
		set_process(false)
		return
	_kit = load(KIT) if ResourceLoader.exists(KIT) else null
	_school = load(SCHOOL) if ResourceLoader.exists(SCHOOL) else null
	_stairs = load(STAIRS) if ResourceLoader.exists(STAIRS) else null
	read(JSON.parse_string(FileAccess.get_file_as_string(FILE)))


## разбор places.json
func read(data: Dictionary) -> void:
	_cell = float(data.get("cell", 192))
	for key: String in data.cells:
		var p := key.split("_")
		var cell := Vector2i(p[0].to_int(), p[1].to_int())
		for r: Array in data.cells[key]:
			var yaw := float(r[5]) + (PI if int(r[10]) < 0 else 0.0)
			var pos := Vector3(r[2], r[3], r[4])
			if not _cells.has(cell):
				_cells[cell] = []
			_cells[cell].append(houses.size())
			houses.append({id = str(r[0]), type = str(r[1]), pos = pos, yaw = yaw, length = float(r[6]), width = float(r[7]),
				floors = int(r[8]), sections = maxi(1, int(r[9])), color = Color8(int(r[11]), int(r[12]), int(r[13])),
				seed = int(r[14]), xf = Transform3D(Basis(Vector3.UP, yaw), pos), cell = cell, lod = -1, body = null})


# ===== что снаружи =====

## всё рядом с city.target построено: ждёт экран загрузки
func idle() -> bool:
	if houses.is_empty() or city == null or city.target == null:
		return true
	var p := city.target.global_position
	return _at.distance_to(Vector2(p.x, p.z)) <= STEP and _dirty.is_empty() and _want_mesh.is_empty() and _bodies.is_empty()


## точка внутри дома (там только подъезд: квартиры сплошные)
func inside(pos: Vector3) -> bool:
	return house_at(pos) >= 0


## номер дома, в контуре которого точка, или -1
func house_at(pos: Vector3) -> int:
	var middle := Vector2i((Vector2(pos.x, pos.z) / _cell).floor())
	for x in range(middle.x - 1, middle.x + 2):
		for y in range(middle.y - 1, middle.y + 2):
			for i: int in _cells.get(Vector2i(x, y), []):
				var h: Dictionary = houses[i]
				var at: Vector3 = h.xf.affine_inverse() * pos
				if absf(at.x) < h.length / 2.0 and absf(at.z) < h.width / 2.0 and at.y > -0.5 and at.y < height(h.floors):
					return i
	return -1


static func height(floors: int) -> float:
	return LOW + 2.8 * floors + 0.75


## ближайшая дверь подъезда в пределах 30 м: {id, pos, out (наружу), house, section} или пусто
func door_near(pos: Vector3) -> Dictionary:
	var best := {}
	var near := 30.0
	for i: int in _active:
		var h: Dictionary = houses[i]
		for s in h.sections:
			var door := door_pos(h, s)
			var d := door.distance_to(pos)
			if d < near:
				near = d
				best = {id = h.id, pos = door, out = h.xf.basis.z, house = i, section = s}
	return best


# ===== геометрия =====

## постоянная из HouseKit, пока его нет: запасное число
func _const(name_: String, fallback: float) -> float:
	if _kit == null:
		return fallback
	return float(_kit.get_script_constant_map().get(name_, fallback))


## середина секции вдоль дома
static func section_x(length: float, sections: int, s: int) -> float:
	return -length / 2.0 + (s + 0.5) * length / sections


## середина лестничной клетки секции в местных осях дома. Пролёты тянутся, лестница нет
## (та же формула, что в tools/port/blocks_check.py); зеркальная секция: сдвиг в другую сторону
func stair_pos(h: Dictionary, s: int) -> Vector3:
	var length: float = h.length / h.sections
	var at := 6.4 * (length - 2.6) / 14.8 + 1.3 - length / 2.0
	var z: float = _const("STAIR_Z", h.width / 2.0 - 0.2 - STAIR_D / 2.0)
	return Vector3(section_x(h.length, h.sections, s) + at * _side(s), 0, z)


## -1 у зеркальной секции
static func _side(s: int) -> float:
	return -1.0 if s % 2 == 1 else 1.0


## дверь: слева в клетке, под вторым маршем (HouseStairs.path начинается здесь)
func _door_local(h: Dictionary, s: int) -> Vector3:
	var c := stair_pos(h, s)
	return Vector3(c.x - 0.61 * _side(s), 0, h.width / 2.0 - 0.1)


func door_pos(h: Dictionary, s: int) -> Vector3:
	return h.xf * _door_local(h, s)


## расстояние на плоскости от точки до контура дома
static func gap(h: Dictionary, pos: Vector3) -> float:
	var at: Vector3 = h.xf.affine_inverse() * pos
	return Vector2(maxf(0.0, absf(at.x) - h.length / 2.0), maxf(0.0, absf(at.z) - h.width / 2.0)).length()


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
	var near := NEAR_PHONE if _phone else NEAR
	var far := city.far
	var r := ceili((far + KEEP) / _cell) + 1
	var middle := Vector2i((Vector2(p.x, p.z) / _cell).floor())
	var seen := {}
	var changed := {}
	for x in range(middle.x - r, middle.x + r + 1):
		for y in range(middle.y - r, middle.y + r + 1):
			for i: int in _cells.get(Vector2i(x, y), []):
				var h: Dictionary = houses[i]
				var d := gap(h, p)
				var lod := lod_for(d, h.lod, near, MIDDLE, far)
				if lod != h.lod:
					h.lod = lod
					changed[h.cell] = true
					if lod >= 0:
						_need(h, lod)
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
	return _school if type == "S" else _kit


## части дома: [имя части, место в доме]
func _parts(h: Dictionary) -> Array:
	var stretch: float = h.length / h.sections / _const("SECTION", 17.4)
	var deep: float = h.width / _const("DEPTH", h.width)
	var size := Basis.from_scale(Vector3(stretch, 1, deep))
	var out := []
	for s in h.sections:
		out.append(["mirror" if s % 2 == 1 else "mid", Transform3D(size, Vector3(section_x(h.length, h.sections, s), 0, 0))])
	var end := Basis.from_scale(Vector3(1, 1, deep))
	out.append(["end", Transform3D(end, Vector3(h.length / 2.0, 0, 0))])
	out.append(["end", Transform3D(Basis(Vector3.UP, PI) * end, Vector3(-h.length / 2.0, 0, 0))])
	return out


static func _key(type: String, floors: int, lod: int, part: String) -> String:
	return "%s|%d|%d|%s" % [type, floors, lod, part]


## поставить в очередь модели, которых ещё нет
func _need(h: Dictionary, lod: int) -> void:
	for part: String in ["mid", "mirror", "end"]:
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
		var data := Color(h.color.r, h.color.g, h.color.b, h.floors + fposmod(h.seed * 0.618034, 1.0) * 0.99)
		for part: Array in _parts(h):
			var key := _key(h.type, h.floors, h.lod, part[0])
			if _meshes.get(key) == null:
				continue
			if not groups.has(key):
				groups[key] = [h.lod, [], []]
			groups[key][1].append(h.xf * part[1])
			groups[key][2].append(data)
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
	var kit := _kit_of(h.type)
	if h.body != null or kit == null:
		return
	h.body = _body(kit.solids(h.type, h.floors, h.length, h.width), h.xf)
	_active[i] = true


# ===== подъезды вблизи =====

## лестницы рядом с игроком: столкновения, вид, дверь и лампа
func _entrances(p: Vector3, dt: float) -> void:
	if _stairs == null:
		return
	var close: Array = [] ## [м, ключ, дом, секция]
	for i: int in _active:
		var h: Dictionary = houses[i]
		if h.type == "S" or gap(h, p) > STAIR_SOLID:
			continue
		for s in h.sections:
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
		_show_stairs(_near[c[1]], n < INTERIORS and c[0] < INTERIOR)
	for key: String in _near.keys():
		if not keep.has(key):
			_near[key].root.queue_free()
			_near.erase(key)
	var lit := false # на телефоне горит только одна лампа
	for c: Array in close:
		var e: Dictionary = _near[c[1]]
		_door(e, p, dt)
		_lamp(e, p, dt, _phone and lit)
		lit = lit or e.lamp.visible


func _open_entrance(i: int, s: int) -> Dictionary:
	var h: Dictionary = houses[i]
	var root := Node3D.new()
	root.transform = h.xf
	add_child(root)
	var stair := stair_pos(h, s)
	var boxes: Array = _stairs.solids(h.floors)
	if s % 2 == 1:
		for b: Array in boxes:
			b[0].x = -b[0].x
	var body := _body(boxes, Transform3D.IDENTITY, stair)
	remove_child(body)
	root.add_child(body)
	# дверь: чёрная железная, петля слева
	var local := _door_local(h, s)
	var size := Vector3(_const("DOOR_W", 1.1), _const("DOOR_H", 2.05), 0.06)
	var side := _side(s)
	var hinge := Node3D.new()
	hinge.position = local - Vector3(size.x / 2.0 * side, 0, 0)
	root.add_child(hinge)
	var leaf := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color8(34, 34, 36)
	paint.metallic = 0.6
	paint.roughness = 0.5
	box.material = paint
	leaf.mesh = box
	leaf.position = Vector3(size.x / 2.0 * side, size.y / 2.0, 0)
	hinge.add_child(leaf)
	var wall := StaticBody3D.new()
	wall.collision_layer = Layers.CITY
	wall.collision_mask = 0
	var shape := CollisionShape3D.new()
	var form := BoxShape3D.new()
	form.size = size
	shape.shape = form
	wall.add_child(shape)
	wall.position = local + Vector3(0, size.y / 2.0, 0)
	root.add_child(wall)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.86, 0.62)
	lamp.light_energy = 1.2
	lamp.omni_range = 5.0
	lamp.shadow_enabled = false
	lamp.visible = false
	root.add_child(lamp)
	return {house = i, section = s, root = root, stair = stair, door = h.xf * local, hinge = hinge, shape = shape, open = 0.0, lamp = lamp, lamp_left = 0.0, view = null}


func _show_stairs(e: Dictionary, on: bool) -> void:
	if on == (e.view != null):
		return
	if not on:
		e.view.queue_free()
		e.view = null
		return
	var h: Dictionary = houses[e.house]
	var kit := _kit_of(h.type)
	if kit == null:
		return
	var mesh: Mesh = kit.stairs(h.type)
	var view := Node3D.new()
	for f in h.floors:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.position = e.stair + Vector3(0, LOW + 2.8 * f, 0)
		mi.scale.x = _side(e.section)
		if _phone:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view.add_child(mi)
	e.root.add_child(view)
	e.view = view


func _door(e: Dictionary, p: Vector3, dt: float) -> void:
	var near: bool = absf(p.y - e.door.y) < 2.0 and Vector2(p.x - e.door.x, p.z - e.door.z).length() < DOOR_OPEN
	var was: float = e.open
	e.open = move_toward(was, 1.0 if near else 0.0, dt / DOOR_TIME)
	if e.open == was:
		return
	e.hinge.rotation.y = -smoothstep(0.0, 1.0, e.open) * deg_to_rad(100.0) * _side(e.section) # наружу, во двор
	e.shape.disabled = e.open > 0.3


## лампа с датчиком движения: горит на этаже игрока и ещё LAMP_TIME после
func _lamp(e: Dictionary, p: Vector3, dt: float, off: bool) -> void:
	var h: Dictionary = houses[e.house]
	var at: Vector3 = h.xf.affine_inverse() * p - e.stair
	if absf(at.x) < STAIR_W / 2.0 + 0.3 and absf(at.z) < STAIR_D / 2.0 + 0.3 and at.y > -0.5 and at.y < height(h.floors):
		e.lamp_left = LAMP_TIME
		var level := clampi(floori((at.y - LOW + 0.3) / 2.8), 0, h.floors - 1)
		var y := LOW + 2.8 * level + 2.4 if at.y > LOW - 0.3 else 2.0
		e.lamp.position = e.stair + Vector3(0, y, 0)
	else:
		e.lamp_left = maxf(0.0, e.lamp_left - dt)
	e.lamp.visible = e.lamp_left > 0.0 and not off

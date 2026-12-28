class_name OwnShafts
extends Node3D
## Подъезды высоких домов города (тип "U", план 21, задачи 9-13). Снаружи дом стоит на карте со своим видом, здесь только то,
## что внутри лестничной клетки, створка двери, лампа и табличка. Места в assets/blocks/own.json (пишет tools/port/own_houses.py).
## Сборка вырезает в доме место 2,84 x 5,7 м от стены внутрь и проём 1,1 x 2,1; стены клетки (0,2 м) ставим сами, чтобы не выпасть.
## Оси клетки: как у HouseStairs (ноль на земле в середине, +Z наружу, к двери). У зеркальной всё отражено по X.
## Ставит blocks.gd: camera (2,2 м), шаги с эхом и door_near спрашивают его.

static var file := "res://assets/blocks/own.json"
# ===== что можно крутить =====
const NEAR := 25.0 ## м: лестница, столкновения и створка
const MOST := 2 ## столько подъездов сразу
const KEEP := 2.0 ## м: открытый подъезд держим дольше, чтобы два соседних не менялись местами
const FAR := 180.0 ## м: закрытые двери, лампы и таблички
const FAR_WEAK := 80.0 ## то же на телефоне и «низкой»
const STEP := 1.5 ## м пути, после которых решаем заново
# ==============================
const BUDGET := 2000 ## мкс за кадр на столкновения
const PORTION := 8 ## коробок в одном теле
const WALL := 0.2 ## толщина стен клетки
const FACE := HouseStairs.D / 2.0 + WALL ## лицо стены дома в осях клетки
const HINGE := Vector3(HouseKit.DOOR_W / 2.0, 0, 0.1) ## от середины проёма до петли, внутрь от лица стены

var city: City
var meshes := {} ## общие с blocks.gd: "stairs|P5|часть" -> Mesh
var shafts: Array = [] ## {id, section, no, xf, back, mirror: 1 или -1, floors, cell, slot: [MultiMesh, номер] или []}
var _cells := {} ## Vector2i -> Array номеров подъездов
var _size := 192.0
var _nodes := {} ## Vector2i -> Node3D с дверями и табличками клетки
var _open := {} ## номер подъезда -> {shaft, root, leaf, shape, open, lamp, lamp_left, floors: {этаж -> Node3D}, todo: Array коробок}
var _order: Array = [] ## открытые, ближний первым
var _at := Vector3.INF


func _ready() -> void:
	if not FileAccess.file_exists(file): # сборка ещё не записала: домов "U" просто нет
		set_process(false)
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
	if data is Dictionary:
		read(data)
	if shafts.is_empty():
		set_process(false)
	elif city: # модели строим на экране загрузки: в игре это был бы рывок
		for part: String in ["lobby", "floor", "top", "frame", "leaf", "mark", "mark_l"]:
			city.warm.append(func() -> void: _mesh(part))


func read(data: Dictionary) -> void:
	_size = float(data.get("cell", 192))
	for key: String in data.get("cells", {}):
		for h: Dictionary in data.cells[key]:
			var house := Transform3D(Basis(Vector3.UP, float(h.yaw)), Vector3(h.x, h.y, h.z))
			var list: Array = h.get("shafts", [])
			for n in list.size():
				var s: Dictionary = list[n]
				var xf := house * place(float(s.x), int(s.side), float(h.width))
				var cell := Vector2i((Vector2(xf.origin.x, xf.origin.z) / _size).floor())
				_cells.get_or_add(cell, []).append(shafts.size())
				shafts.append({id = str(h.id), section = n, no = int(s.get("no", n + 1)), xf = xf, back = xf.affine_inverse(),
					mirror = -1.0 if s.get("mirror", false) else 1.0, floors = maxi(1, int(s.floors)), cell = cell, slot = []})


## клетка в осях дома: середина вдоль дома x, у стены side
static func place(x: float, side: int, width: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, PI if side < 0 else 0.0), Vector3(x, 0, side * (width / 2.0 - FACE)))


# ===== что спрашивают снаружи =====

## всё рядом с city.target построено: ждёт экран загрузки
func idle() -> bool:
	if shafts.is_empty() or city == null or city.target == null:
		return true
	return _at.distance_to(city.target.global_position) <= STEP and _open.values().all(func(e: Dictionary) -> bool: return e.todo.is_empty())


## точка в лестничной клетке. Дальше NEAR от игрока клеток нет
func inside(pos: Vector3) -> bool:
	return _open.values().any(func(e: Dictionary) -> bool: return _within(e.shaft, pos, 0.0))


static func _within(s: Dictionary, pos: Vector3, more: float) -> bool:
	var at: Vector3 = s.back * pos
	return absf(at.x) < HouseStairs.W / 2.0 + more and absf(at.z) < FACE + more and at.y > -0.5 and at.y < top(s.floors)


## середина проёма двери на земле
static func door_pos(s: Dictionary) -> Vector3:
	return s.xf * Vector3(HouseKit.DOOR_OFF * s.mirror, 0, FACE - HINGE.z)


## ближайшая дверь ближе reach, поля как у Blocks.door_near
func door_near(pos: Vector3, reach: float) -> Dictionary:
	var best := {}
	for i: int in _around(pos, reach):
		var s: Dictionary = shafts[i]
		var door := door_pos(s)
		var d := door.distance_to(pos)
		if d < reach:
			reach = d
			best = {id = s.id, pos = door, out = s.xf.basis.z, house = -1, section = s.section}
	return best


## номера подъездов в клетках не дальше reach
func _around(pos: Vector3, reach: float) -> Array:
	var out: Array = []
	var a := Vector2i(((Vector2(pos.x, pos.z) - Vector2.ONE * reach) / _size).floor())
	var b := Vector2i(((Vector2(pos.x, pos.z) + Vector2.ONE * reach) / _size).floor())
	for x in range(a.x, b.x + 1):
		for y in range(a.y, b.y + 1):
			out.append_array(_cells.get(Vector2i(x, y), []))
	return out


# ===== числа клетки =====

## потолок клетки: пол верхнего этажа и ещё этаж
static func top(floors: int) -> float:
	return HouseStairs.LOW + HouseKit.H * floors


## стены вокруг клетки [[середина, размер, наклон], ...]: бока, зад, перед с проёмом, потолок и порог. Ниже земли на 0,3
static func walls(floors: int) -> Array:
	var low := -0.3
	var high := top(floors) + WALL
	var w := HouseStairs.W / 2.0
	var d := HouseStairs.D / 2.0
	var a := HouseKit.DOOR_OFF - HouseKit.DOOR_W / 2.0
	var b := HouseKit.DOOR_OFF + HouseKit.DOOR_W / 2.0
	return [
		_box(-w - WALL, -w, low, high, -FACE, FACE),
		_box(w, w + WALL, low, high, -FACE, FACE),
		_box(-w, w, low, high, -FACE, -d),
		_box(-w, a, low, HouseKit.DOOR_H, d, FACE),
		_box(b, w, low, HouseKit.DOOR_H, d, FACE),
		_box(-w, w, HouseKit.DOOR_H, high, d, FACE),
		_box(a, b, low, 0.0, d, FACE),
		_box(-w, w, low, 0.0, -d, -1.0), # под нижней площадкой: пол HouseStairs туда не доходит
		_box(-w, w, high - WALL, high, -d, d),
	]


static func _box(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> Array:
	return [Vector3(x0 + x1, y0 + y1, z0 + z1) / 2.0, Vector3(x1 - x0, y1 - y0, z1 - z0), 0.0]


## всё твёрдое в клетке, снизу вверх; mirror -1: отражено по X
static func solids(floors: int, mirror: float) -> Array:
	var out := walls(floors) + HouseStairs.solids(floors)
	for b: Array in out:
		b[0].x *= mirror
	return out


# ===== кадр =====

func _process(dt: float) -> void:
	if city == null or city.target == null:
		return
	var p := city.target.global_position
	if not _at.is_finite() or _at.distance_to(p) > STEP:
		_at = p
		_plan(p)
	_build(p)
	var weak := Quality.weak()
	var lit := false # на телефоне и «низкой» горит только одна лампа
	for i: int in _order:
		var e: Dictionary = _open[i]
		_show(e, p)
		_door(e, p, dt)
		_lamp(e, p, dt, weak and lit)
		lit = lit or e.lamp.visible


## какие подъезды открыты и в каких клетках видны двери
func _plan(p: Vector3) -> void:
	var far := FAR_WEAK if Quality.weak() else FAR
	var flat := Vector2(p.x, p.z)
	for cell: Vector2i in _cells:
		var corner := Vector2(cell) * _size
		var on := flat.distance_to(flat.clamp(corner, corner + Vector2.ONE * _size)) < far + (KEEP * 4.0 if _nodes.has(cell) else 0.0)
		if on and not _nodes.has(cell):
			_doors(cell)
		elif not on and _nodes.has(cell):
			_nodes[cell].queue_free()
			_nodes.erase(cell)
			for i: int in _cells[cell]:
				shafts[i].slot = []
	var close: Array = [] ## [м, номер]
	for i: int in _around(p, NEAR + KEEP):
		var at: Vector3 = shafts[i].back * p
		var d := Vector2(maxf(0.0, absf(at.x) - HouseStairs.W / 2.0), maxf(0.0, absf(at.z) - FACE)).length() - (KEEP if _open.has(i) else 0.0)
		if d < NEAR:
			close.append([d, i])
	close.sort()
	_order = close.slice(0, MOST).map(func(c: Array) -> int: return c[1])
	for i: int in _open.keys():
		if not i in _order:
			_close_shaft(i)
	for i: int in _order:
		if not _open.has(i):
			_open_shaft(i)


## закрытые двери, лампы и таблички клетки: по одному MultiMesh на модель
func _doors(cell: Vector2i) -> void:
	var node := Node3D.new()
	add_child(node)
	_nodes[cell] = node
	var groups := {leaf = [], mark = [], mark_l = []}
	for i: int in _cells[cell]:
		groups.leaf.append(i)
		groups["mark" if shafts[i].mirror > 0.0 else "mark_l"].append(i)
	for part: String in groups:
		var list: Array = groups[part]
		if list.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = _mesh(part)
		mm.instance_count = list.size()
		for n in list.size():
			var s: Dictionary = shafts[list[n]]
			mm.set_instance_custom_data(n, Color(0.9, 0.9, 0.9, s.no)) # целая часть: номер подъезда на табличке
			if part == "leaf":
				s.slot = [mm, n]
				_leaf_shown(s, not _open.has(list[n]))
			else:
				mm.set_instance_transform(n, s.xf)
		var view := MultiMeshInstance3D.new()
		view.multimesh = mm
		view.material_override = HouseKit.material()
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(view)


## петля закрытой двери в осях клетки
static func _hinge(s: Dictionary) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(HouseKit.DOOR_OFF * s.mirror - HINGE.x, 0, FACE - HINGE.z))


## дверь открытого подъезда рисует своя створка, в общей модели её прячем
func _leaf_shown(s: Dictionary, on: bool) -> void:
	if s.slot.is_empty():
		return
	var xf: Transform3D = s.xf * _hinge(s)
	if not on:
		xf.basis = Basis.from_scale(Vector3.ZERO)
	(s.slot[0] as MultiMesh).set_instance_transform(s.slot[1], xf)


func _open_shaft(i: int) -> void:
	var s: Dictionary = shafts[i]
	var root := Node3D.new()
	root.transform = s.xf
	add_child(root)
	var leaf := _view("leaf")
	leaf.transform = _hinge(s)
	root.add_child(leaf)
	_leaf_shown(s, false)
	var frame := _view("frame")
	frame.scale.x = s.mirror
	root.add_child(frame)
	var size := Vector3(HouseKit.DOOR_W, HouseKit.DOOR_H, 0.06)
	var wall := _body(root, [[_hinge(s) * Vector3(size.x / 2.0, size.y / 2.0, 0), size, 0.0]])
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.86, 0.62)
	lamp.light_energy = 1.2
	lamp.omni_range = 5.0
	lamp.shadow_enabled = false
	lamp.visible = false
	root.add_child(lamp)
	_open[i] = {shaft = s, root = root, leaf = leaf, shape = wall.get_child(0), open = 0.0, lamp = lamp, lamp_left = 0.0,
		floors = {}, todo = solids(s.floors, s.mirror)}


## подъезд уходит: дверь остаётся закрытой
func _close_shaft(i: int) -> void:
	_leaf_shown(shafts[i], true)
	_open[i].root.queue_free()
	_open.erase(i)


## столкновения порциями, не дольше BUDGET за кадр. Игрок уже внутри (перенос, загрузка): сразу все
func _build(p: Vector3) -> void:
	var until := Time.get_ticks_usec() + BUDGET
	for i: int in _order:
		var e: Dictionary = _open[i]
		var now: bool = not e.todo.is_empty() and _within(e.shaft, p, 1.0)
		while not e.todo.is_empty():
			if not now and Time.get_ticks_usec() > until:
				return
			_body(e.root, e.todo.slice(0, PORTION))
			e.todo = e.todo.slice(PORTION)


func _body(root: Node3D, boxes: Array) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = Layers.CITY
	body.collision_mask = 0
	for b: Array in boxes:
		var form := BoxShape3D.new()
		form.size = b[1]
		var hold := CollisionShape3D.new()
		hold.shape = form
		hold.transform = Transform3D(Basis(Vector3.RIGHT, b[2]), b[0])
		body.add_child(hold)
	root.add_child(body)
	return body


## этаж игрока и соседние
func _show(e: Dictionary, p: Vector3) -> void:
	var s: Dictionary = e.shaft
	var wanted := Blocks.floors_near(Blocks.level_of((s.back * p).y, s.floors), s.floors)
	for f: int in e.floors.keys():
		if not f in wanted:
			e.floors[f].queue_free()
			e.floors.erase(f)
	for f: int in wanted:
		if e.floors.has(f):
			continue
		var node := Node3D.new()
		node.scale.x = s.mirror
		var view := _view("top" if f == s.floors - 1 else "floor")
		view.position.y = HouseStairs.LOW + HouseKit.H * f
		node.add_child(view)
		if f == 0:
			node.add_child(_view("lobby"))
		e.root.add_child(node)
		e.floors[f] = node


## 0 закрыта, 1 открыта наружу, во двор
func _door(e: Dictionary, p: Vector3, dt: float) -> void:
	var door := door_pos(e.shaft)
	var near: bool = absf(p.y - door.y) < 2.0 and Vector2(p.x - door.x, p.z - door.z).length() < Blocks.DOOR_OPEN
	var k := move_toward(e.open, 1.0 if near else 0.0, dt / Blocks.DOOR_TIME)
	if k == e.open:
		return
	e.open = k
	e.shape.disabled = k > 0.3
	e.leaf.transform = _hinge(e.shaft) * Transform3D(Basis(Vector3.UP, -smoothstep(0.0, 1.0, k) * PI / 2.0), Vector3.ZERO)


## лампа с датчиком движения: горит на этаже игрока и ещё LAMP_TIME после
func _lamp(e: Dictionary, p: Vector3, dt: float, off: bool) -> void:
	var s: Dictionary = e.shaft
	if _within(s, p, 0.3):
		e.lamp_left = Blocks.LAMP_TIME
		var y: float = (s.back * p).y
		e.lamp.position.y = 2.0 if y < HouseStairs.LOW - 0.3 else HouseStairs.LOW + HouseKit.H * Blocks.level_of(y, s.floors) + 2.4
	else:
		e.lamp_left = maxf(0.0, e.lamp_left - dt)
	e.lamp.visible = e.lamp_left > 0.0 and not off


# ===== модели =====

func _view(part: String) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = _mesh(part)
	view.material_override = HouseKit.material()
	if Game.quality == "phone":
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return view


func _mesh(part: String) -> Mesh:
	var own := part in ["frame", "leaf", "mark", "mark_l"]
	var key := ("own|" if own else "stairs|P5|") + part
	if not meshes.has(key):
		match part:
			"frame":
				meshes[key] = _frame()
			"leaf":
				meshes[key] = HouseKit.door("P5")
			"mark", "mark_l":
				meshes[key] = _mark(part == "mark_l")
			_:
				meshes[key] = HouseKit.stairs("P5", part)
	return meshes[key]


## вход изнутри: светлая коробка вокруг створки, откосы, порог и кнопка. Без неё тёмная дверь сливалась со стеной
static func _frame() -> ArrayMesh:
	var b := HouseKit.Build.new()
	var d := HouseStairs.D / 2.0
	var x0 := HouseKit.DOOR_OFF - HouseKit.DOOR_W / 2.0
	var x1 := HouseKit.DOOR_OFF + HouseKit.DOOR_W / 2.0
	var h := HouseKit.DOOR_H
	b.box(Vector3(x0 - 0.03, h / 2.0, d - 0.02), Vector3(0.06, h, 0.05), HouseKit.WHITE, HouseKit.INSIDE)
	b.box(Vector3(x1 + 0.04, h / 2.0, d - 0.02), Vector3(0.08, h, 0.05), HouseKit.WHITE, HouseKit.INSIDE)
	b.box(Vector3((x0 + x1) / 2.0 + 0.01, h + 0.04, d - 0.02), Vector3(HouseKit.DOOR_W + 0.14, 0.08, 0.05), HouseKit.WHITE, HouseKit.INSIDE)
	b.side(x0, d, FACE, 0, h, 1, HouseKit.CONCRETE, HouseKit.INSIDE)
	b.side(x1, d, FACE, 0, h, -1, HouseKit.CONCRETE, HouseKit.INSIDE)
	b.under(x0, x1, d, FACE, h, HouseKit.CONCRETE, HouseKit.INSIDE)
	b.flat(x0, x1, d, FACE, 0.012, HouseKit.CONCRETE, HouseKit.INSIDE)
	b.box(Vector3(x1 + 0.22, 1.25, d - 0.02), Vector3(0.1, 0.14, 0.04), HouseKit.METAL, HouseKit.INSIDE)
	b.box(Vector3(x1 + 0.22, 1.25, d - 0.045), Vector3(0.05, 0.05, 0.02), Color8(60, 170, 90), HouseKit.INSIDE)
	return b.commit()


## лампа над дверью и табличка с номером. HouseKit ставит их на стену z = WIDTH / 2, сдвигаем к лицу нашей стены
static func _mark(left: bool) -> ArrayMesh:
	var b := HouseKit.Build.new()
	b.flip = left
	HouseKit.entrance_mark(b, HouseKit.DOOR_OFF, HouseKit.DOOR_H + 0.11, HouseKit.DOOR_OFF + 0.83, 1.7)
	var st := SurfaceTool.new()
	st.append_from(b.commit(), 0, Transform3D(Basis.IDENTITY, Vector3(0, 0, FACE - HouseKit.WIDTH / 2.0)))
	return st.commit()

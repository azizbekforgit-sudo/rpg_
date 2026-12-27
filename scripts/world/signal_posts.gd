extends Node3D
## Столбы светофоров и знаки по assets/data/signals.json (план 11, пункты 41 и 43). Система "signal_posts".
## Все столбы записаны в props.gd (source "Posts"), поэтому сбивание, полёт, звук и возврат готовые.

const DATA := "res://assets/data/signals.json"
const POLE := "res://assets/props/new/svetofor.glb"
const SIGN := "res://assets/props/new/yol_belgisi.glb"
const SHOW := 140.0 ## м: столбы светофоров
const SIGN_SHOW := 100.0 ## м: знаки
const MOST := {pc = 40, phone = 16} ## столбов сразу
const SIGNS_MOST := {pc = 30, phone = 12}
const FIRST_ID := -2000000 ## номера в props.gd идут отсюда вниз
const ROAD := 0.17 ## м: высота, пока под столбом ещё нет столкновений
const GROUNDED := 55.0 ## м: ближе земля точно есть, ставим по лучу
const MEDIAN := 1.5 ## м: на таком разделителе второй столб слева
const LAMPS := ["LampRed", "LampYellow", "LampGreen"]
const G := preload("res://scripts/cars/road_graph.gd")

var game: Game
var ways: Array = [] ## {junction, link, dir, pole: Vector2, forward: Vector2}
var _rows: Array = [] ## {kind: "signal"|"sign", sign, x, z, yaw, way, node, down, grounded}
var _broken := {} ## [junction, link, dir] -> сколько столбов этого подъезда лежит
var _queue: Array = [] ## номера в _rows, ближние первыми
var _scan := 0.0
var _tick := 0.0
var _walk_box: BoxMesh
var _clear: StandardMaterial3D
var _panel: ArrayMesh


func start() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA)) if FileAccess.file_exists(DATA) else null
	if not data is Dictionary:
		return
	_walk_box = BoxMesh.new()
	_walk_box.size = Vector3(0.04, 0.25, 0.25)
	_clear = StandardMaterial3D.new()
	_clear.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_clear.albedo_color = Color(0, 0, 0, 0)
	_panel = _yield_panel()
	for j: Dictionary in data.get("junctions", []):
		for w: Dictionary in j.ways:
			_way(int(j.id), w)
	for s: Array in data.get("signs", []):
		if s[0] == "walk" or s[0] == "yield":
			_rows.append({kind = "sign", sign = s[0], x = float(s[1]), z = float(s[2]), yaw = float(s[3]), way = {}, node = null, down = false, grounded = false})
	var props: Node = game.sys("props")
	if props:
		for i in _rows.size():
			var r: Dictionary = _rows[i]
			props._add({id = FIRST_ID - i, kind = "signal_new" if r.kind == "signal" else "sign_new", at = Vector2(r.x, r.z) / U.STUD,
				y = NAN, yaw = r.yaw, trunk = 0.0, source = "Posts", key = ""})
	var city: City = game.sys("city")
	if city and not game.is_ready: # модели читаем на экране загрузки
		for file: String in [POLE, SIGN]:
			city.warm.append(func() -> void: load(file))


func _way(junction: int, w: Dictionary) -> void:
	var link := int(w.link)
	var dir := int(w.dir)
	if link <= 0 or link >= G.links.size():
		return
	var l: Dictionary = G.links[link]
	var to: Vector3 = G.nodes[l.b if dir > 0 else l.a].pos
	var from: Vector3 = G.nodes[l.a if dir > 0 else l.b].pos
	var forward := Vector2(to.x - from.x, to.z - from.z).normalized()
	var way := {junction = junction, link = link, dir = dir, pole = Vector2(w.pole[0], w.pole[1]), forward = forward}
	ways.append(way)
	if int(w.has) != 0:
		return # столб этого подъезда уже стоит на карте
	var yaw := float(w.pole[2])
	_rows.append({kind = "signal", sign = "", x = float(w.pole[0]), z = float(w.pole[1]), yaw = yaw, way = way, node = null, down = false, grounded = false})
	if l.fwd > 0 and l.back > 0 and G.lane_count(link, dir) >= 2 and l.median * U.STUD >= MEDIAN:
		var at := Vector2(to.x, to.z) * U.STUD - forward * float(w.stop) # середина разделителя у стоп-линии
		_rows.append({kind = "signal", sign = "", x = at.x, z = at.y, yaw = yaw, way = way, node = null, down = false, grounded = false})


## подъезд, чей столб ближе всего к точке и кому смотрит лампа (normal пустой: любой). {} если дальше reach
func way_at(pos: Vector3, normal := Vector3.ZERO, reach := 12.0) -> Dictionary:
	var best := {}
	var near := reach
	var at := Vector2(pos.x, pos.z)
	var face := Vector2(normal.x, normal.z).normalized()
	for w: Dictionary in ways:
		var d: float = at.distance_to(w.pole)
		if d < near and (face == Vector2.ZERO or absf(face.dot(w.forward)) > 0.7):
			near = d
			best = w
	return best


func broke(way: Dictionary) -> void:
	if way.is_empty():
		return
	var key := [way.junction, way.link, way.dir]
	_broken[key] = _broken.get(key, 0) + 1
	var signals := game.sys("signals")
	if _broken[key] == 1 and signals and signals.has_method("break_way"):
		signals.break_way(way.junction, way.link, way.dir)


func fixed(way: Dictionary) -> void:
	var key := [way.get("junction"), way.get("link"), way.get("dir")]
	if not _broken.has(key):
		return
	_broken[key] -= 1
	if _broken[key] > 0:
		return
	_broken.erase(key)
	var signals := game.sys("signals")
	if signals and signals.has_method("fix_way"):
		signals.fix_way(way.junction, way.link, way.dir)


func way_of(id: int) -> Dictionary:
	return _rows[FIRST_ID - id].way


# ===== для props.gd: сбить и вернуть =====

## столб уходит с места: лампы гаснут, столкновение снимается
func take(id: int) -> Node3D:
	var r: Dictionary = _rows[FIRST_ID - id]
	var node: Node3D = r.node
	if node == null:
		return null
	r.node = null
	r.down = true
	if r.kind == "signal":
		var paint := SignalLamps.paint()
		var lamps: Array = node.get_meta("lamps")
		for i in lamps.size():
			(lamps[i] as MeshInstance3D).material_override = paint[i][0]
		for part: Node in node.get_meta("walk"):
			part.queue_free()
	var body := node.get_node("Body_")
	node.remove_child(body)
	body.queue_free()
	remove_child(node)
	return node


func give_back(id: int) -> void:
	_rows[FIRST_ID - id].down = false
	_scan = 0.0


# ===== что стоит рядом =====

func _process(dt: float) -> void:
	if _rows.is_empty() or game.focus() == null:
		return
	_scan -= dt
	if _scan <= 0.0:
		_scan = 0.5
		_plan(game.focus().global_position)
	if not _queue.is_empty(): # по одному за кадр
		var r: Dictionary = _rows[_queue.pop_front()]
		if r.node == null and not r.down:
			r.node = _make(r)
			_tick = 0.0
	_tick -= dt
	if _tick <= 0.0:
		_tick = _light()


func _plan(at: Vector3) -> void:
	var here := Vector2(at.x, at.z)
	var near := {"signal": [], "sign": []}
	for i in _rows.size():
		var r: Dictionary = _rows[i]
		var d := here.distance_to(Vector2(r.x, r.z))
		if d < (SHOW if r.kind == "signal" else SIGN_SHOW) and not r.down:
			near[r.kind].append([d, i])
	var want := {}
	var most := {"signal": MOST, "sign": SIGNS_MOST}
	for kind: String in near:
		near[kind].sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		for row: Array in near[kind].slice(0, most[kind][game.quality]):
			want[row[1]] = row[0]
	_queue = []
	for i in _rows.size():
		var r: Dictionary = _rows[i]
		if r.node and not want.has(i):
			r.node.queue_free()
			r.node = null
		elif r.node and not r.grounded and want[i] < GROUNDED:
			_ground(r)
	var missing := want.keys().filter(func(i: int) -> bool: return _rows[i].node == null)
	missing.sort_custom(func(a: int, b: int) -> bool: return want[a] < want[b])
	_queue = missing


func _ground(r: Dictionary) -> void:
	var query := PhysicsRayQueryParameters3D.create(Vector3(r.x, 3.0, r.z), Vector3(r.x, -3.0, r.z), Layers.CITY)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	r.grounded = not hit.is_empty()
	(r.node as Node3D).position.y = hit.position.y if r.grounded else ROAD


func _make(r: Dictionary) -> Node3D:
	var node: Node3D = (load(POLE if r.kind == "signal" else SIGN) as PackedScene).instantiate()
	node.position = Vector3(r.x, ROAD, r.z)
	node.rotation.y = r.yaw
	for mesh: Node in node.find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).visibility_range_end = SHOW
	var body := StaticBody3D.new()
	body.name = "Body_"
	body.collision_layer = Layers.PROPS
	var shape := CollisionShape3D.new()
	var form := CylinderShape3D.new()
	form.radius = 0.12
	form.height = 3.0
	shape.shape = form
	shape.position.y = 1.5
	body.add_child(shape)
	node.add_child(body)
	if r.kind == "signal":
		_add_walk(node)
		var lamps: Array = []
		for n: String in LAMPS:
			lamps.append(node.find_child(n, true, false))
		node.set_meta("lamps", lamps)
	elif r.sign == "yield":
		_make_yield(node)
	add_child(node)
	r.node = node
	_ground(r)
	return node


## пешеходный сигнал сбоку со стороны дороги (+X) и секунды под ним
func _add_walk(node: Node3D) -> void:
	var box := MeshInstance3D.new()
	box.mesh = _walk_box
	box.position = Vector3(0.2, 2.3, 0)
	box.visibility_range_end = 60.0
	node.add_child(box)
	var label := Label3D.new()
	label.position = Vector3(0.22, 2.03, 0)
	label.rotation.y = PI / 2
	label.pixel_size = 0.004
	label.font_size = 48
	label.visibility_range_end = 40.0
	node.add_child(label)
	node.set_meta("walk", [box, label])


## знак 5.16 у модели уже нарисован; для «Уступи дорогу» прячем табличку модели и ставим свою
func _make_yield(node: Node3D) -> void:
	for n: Node in node.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i)
			if m and m.resource_name != "Pole":
				mi.set_surface_override_material(i, _clear)
	var panel := MeshInstance3D.new()
	panel.mesh = _panel
	panel.visibility_range_end = SIGN_SHOW
	node.add_child(panel)


## белый треугольник остриём вниз с красной каймой, 0,7 м, низ на 2,2 м
static func _yield_panel() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var high := 0.7 * sqrt(3.0) / 2.0
	var corners := [Vector2(-0.35, 2.2 + high), Vector2(0.35, 2.2 + high), Vector2(0.0, 2.2)]
	var middle: Vector2 = (corners[0] + corners[1] + corners[2]) / 3.0
	for layer: Array in [[1.0, -0.095, Color(0.8, 0.05, 0.04)], [0.65, -0.097, Color(0.93, 0.93, 0.9)]]:
		var points := PackedVector3Array()
		for c: Vector2 in corners:
			var p := middle.lerp(c, layer[0])
			points.append(Vector3(p.x, p.y, layer[1]))
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.FORWARD, Vector3.FORWARD, Vector3.FORWARD])
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var m := StandardMaterial3D.new()
		m.albedo_color = layer[2]
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		mesh.surface_set_material(mesh.get_surface_count() - 1, m)
	return mesh


## лампы по way_light, пешеходный квадрат по walk_left. Возвращает, через сколько секунд красить снова
func _light() -> float:
	var next := 0.25
	var signals := game.sys("signals")
	var paint := SignalLamps.paint()
	var blink := Time.get_ticks_msec() / 500 % 2 == 0
	for r: Dictionary in _rows:
		if r.kind != "signal" or r.node == null:
			continue
		var state: String = signals.way_light(r.way.link, r.way.dir) if signals and signals.has_method("way_light") else ""
		var on: int = SignalLamps.ORDER.get(state, -1)
		if state == "off" or state == "":
			on = 1 if blink else -1
		elif state == "green":
			var ends := SignalLamps.ending(signals, r.way.link, r.way.dir)
			if ends > 0.0:
				next = minf(next, SignalLamps.toggle_in(ends))
				if not SignalLamps.lit(ends):
					on = -1
		var lamps: Array = r.node.get_meta("lamps")
		for i in lamps.size():
			(lamps[i] as MeshInstance3D).material_override = paint[i][1 if i == on else 0]
		var left: float = signals.walk_left(r.way.junction, "A") if signals and signals.has_method("walk_left") else 0.0
		var walk: Array = r.node.get_meta("walk")
		var go := left > 0.0
		(walk[0] as MeshInstance3D).material_override = paint[2 if go else 0][1]
		(walk[1] as Label3D).text = str(ceili(left)) if go else ""
		(walk[1] as Label3D).modulate = SignalLamps.ON[2]
	return next

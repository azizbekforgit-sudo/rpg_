extends Node3D
## Светофоры и знаки по assets/data/signals.json (планы 11 и 13). Система "signal_posts".
## Все столбы записаны в props.gd (source "Posts"), поэтому сбивание, полёт, звук и возврат готовые.

const DATA := "res://assets/data/signals.json"
const CAR_POLE := "res://assets/props/new/svetofor_mashina.glb"
const WALK_POLE := "res://assets/props/new/svetofor_piyoda.glb"
const SIGN := "res://assets/props/new/yol_belgisi.glb"
const MAST := "res://assets/props/new/svetofor_arka_%d.glb" ## 1..3: короткая, средняя, длинная балка
const SHOW := 140.0 ## м: столбы светофоров
const MAST_SHOW := 260.0 ## м: арки, их видно издалека
const SIGN_SHOW := 100.0 ## м: знаки
const MOST := {pc = 48, phone = 24} ## столбов светофоров сразу
const SIGNS_MOST := {pc = 30, phone = 12}
const FIRST_ID := -2000000 ## номера в props.gd идут отсюда вниз
const ROAD := 0.17 ## м: высота, пока под столбом ещё нет столкновений
const GROUNDED := 55.0 ## м: ближе земля точно есть, ставим по лучу
const LAMPS := ["LampRed", "LampYellow", "LampGreen"]
const MAST_LAMPS := ["LampRed", "LampYellow", "LampGreen", "LampRed2", "LampYellow2", "LampGreen2"] ## две головки
const WALK_LAMPS := ["WalkRed", "WalkGreen"]
const TICK := 0.1 ## с между проверками ламп
const HURRY := 3.0 ## с: столько в конце зелёная фигурка мигает
const FRONT := 0.004 ## м: цифры чуть впереди экрана (лицо модели смотрит в -Z)
const MAST_FRONT := 0.006 ## м: то же у арки

var game: Game
## {kind: "signal" (машинный) | "walk" (пешеходный) | "sign", sign, x, z, yaw, way, junction, phase, size (арка 1..3, иначе 0), node, down, grounded}
var _rows: Array = []
var _broken := {} ## [junction, link, dir] -> сколько столбов этого подъезда лежит
var _queue: Array = [] ## номера в _rows, ближние первыми
var _scan := 0.0
var _tick := 0.0
var _clear: StandardMaterial3D
var _panel: ArrayMesh


func start() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA)) if FileAccess.file_exists(DATA) else null
	if not data is Dictionary:
		return
	_clear = StandardMaterial3D.new()
	_clear.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_clear.albedo_color = Color(0, 0, 0, 0)
	_panel = _yield_panel()
	for j: Dictionary in data.get("junctions", []):
		var junction := int(j.id)
		for w: Dictionary in j.ways:
			var way := {junction = junction, link = int(w.link), dir = int(w.dir)}
			if w.has("mast"): # одна арка на подъезд
				_row("signal", w.mast, way, junction, String(w.phase), int(w.mast[3]))
			else:
				for q: Array in w.poles: # второй столб на разделителе уже здесь
					_row("signal", q, way, junction, String(w.phase))
		for c: Dictionary in j.walks:
			for q: Array in c.heads:
				_row("walk", q, {}, junction, String(c.phase))
	for s: Array in data.get("signs", []):
		if s[0] == "walk" or s[0] == "yield":
			_rows.append({kind = "sign", sign = s[0], x = float(s[1]), z = float(s[2]), yaw = float(s[3]), way = {}, junction = 0, phase = "", size = 0, node = null, down = false, grounded = false})
	var props: Node = game.sys("props")
	if props:
		for i in _rows.size():
			var r: Dictionary = _rows[i]
			props._add({id = FIRST_ID - i, kind = "sign_new" if r.kind == "sign" else ("signal_mast" if r.size > 0 else "signal_new"), at = Vector2(r.x, r.z) / U.STUD,
				y = NAN, yaw = r.yaw, trunk = 0.0, source = "Posts", key = ""})
	var city: City = game.sys("city")
	if city and not game.is_ready: # модели читаем на экране загрузки
		for file: String in [CAR_POLE, WALK_POLE, SIGN, MAST % 1, MAST % 2, MAST % 3]:
			city.warm.append(func() -> void: load(file))


func _row(kind: String, q: Array, way: Dictionary, junction: int, phase: String, size := 0) -> void:
	_rows.append({kind = kind, sign = "", x = float(q[0]), z = float(q[1]), yaw = float(q[2]), way = way, junction = junction, phase = phase, size = size, node = null, down = false, grounded = false})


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
	if r.kind != "sign":
		var paint := SignalLamps.paint()
		var lamps: Array = node.get_meta("lamps")
		for i in lamps.size():
			_wear(lamps[i], paint[i % 3 if r.kind == "signal" else i * 2][0])
		(node.get_meta("digits") as Label3D).text = ""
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
	var near := {"signal": [], "sign": []} ## пешеходные столбы считаются вместе с машинными
	for i in _rows.size():
		var r: Dictionary = _rows[i]
		var d := here.distance_to(Vector2(r.x, r.z))
		var group := "sign" if r.kind == "sign" else "signal"
		var show := SIGN_SHOW if group == "sign" else (MAST_SHOW if r.size > 0 else SHOW)
		if d < show and not r.down:
			near[group].append([d, i, 0 if r.size > 0 else 1])
	var want := {}
	var most := {"signal": MOST, "sign": SIGNS_MOST}
	for kind: String in near:
		near[kind].sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] if a[2] == b[2] else a[2] < b[2]) # арки первыми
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
	var mast: bool = r.size > 0
	var file: String = MAST % r.size if mast else {"signal": CAR_POLE, "walk": WALK_POLE, "sign": SIGN}[r.kind]
	var node: Node3D = (load(file) as PackedScene).instantiate()
	node.position = Vector3(r.x, ROAD, r.z)
	node.rotation.y = r.yaw
	for mesh: Node in node.find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).visibility_range_end = MAST_SHOW if mast else SHOW
	var body := StaticBody3D.new()
	body.name = "Body_"
	body.collision_layer = Layers.PROPS
	var shape := CollisionShape3D.new()
	var form := CylinderShape3D.new()
	form.radius = 0.2 if mast else 0.12 # у арки твёрдый только столб, балка нет
	form.height = 5.0 if mast else 3.0
	shape.shape = form
	shape.position.y = form.height / 2.0
	body.add_child(shape)
	node.add_child(body)
	if r.kind != "sign":
		var lamps: Array = []
		for n: String in (MAST_LAMPS if mast else (LAMPS if r.kind == "signal" else WALK_LAMPS)):
			lamps.append(node.find_child(n, true, false))
		node.set_meta("lamps", lamps)
		_add_digits(node, r.kind == "signal", mast)
	elif r.sign == "yield":
		_make_yield(node)
	add_child(node)
	r.node = node
	_ground(r)
	return node


## секунды на табло: место берём из пустого узла Digits
func _add_digits(node: Node3D, car: bool, mast: bool) -> void:
	var label := Label3D.new()
	label.position = (node.find_child("Digits", true, false) as Node3D).position + Vector3(0, 0, -(MAST_FRONT if mast else FRONT))
	label.rotation.y = PI
	label.font_size = 128 if mast else 96
	label.outline_size = 0
	label.pixel_size = 0.0106 if mast else (0.0032 if car else 0.002)
	label.shaded = false
	label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	label.visibility_range_end = 220.0 if mast else (90.0 if car else 45.0)
	node.add_child(label)
	node.set_meta("digits", label)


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


## лампы и цифры. Возвращает, через сколько секунд проверить снова
func _light() -> float:
	var signals := game.sys("signals")
	var paint := SignalLamps.paint()
	var blink := Time.get_ticks_msec() / 500 % 2 == 0
	for r: Dictionary in _rows:
		if r.kind == "sign" or r.node == null:
			continue
		var lamps: Array = r.node.get_meta("lamps")
		var digits: Label3D = r.node.get_meta("digits")
		if r.kind == "walk":
			var left: float = signals.walk_left(r.junction, r.phase) if signals else 0.0
			var go := left > 0.0
			_wear(lamps[0], paint[0][0 if go else 1])
			_wear(lamps[1], paint[2][1 if go and (left > HURRY or blink) else 0])
			_show(digits, str(signals.walk_count(r.junction, r.phase)) if signals else "", SignalLamps.ON[2 if go else 0])
			continue
		var state: String = signals.way_lamp(r.way.link, r.way.dir) if signals else ""
		var off := state == "off" or state == ""
		var on := [state == "red" or state == "redyellow", state == "yellow" or state == "redyellow" or (off and blink), state == "green" or (state == "blink" and blink)]
		for i in lamps.size():
			_wear(lamps[i], paint[i % 3][1 if on[i % 3] else 0]) # обе головки арки горят одинаково
		var text := "" if off or state == "yellow" else str(signals.way_count(r.way.link, r.way.dir))
		_show(digits, text, SignalLamps.ON[2 if state == "green" or state == "blink" else 0])
	return TICK


static func _wear(mesh: MeshInstance3D, material: Material) -> void:
	if mesh.material_override != material:
		mesh.material_override = material


static func _show(label: Label3D, text: String, colour: Color) -> void:
	if label.text != text:
		label.text = text
	if label.modulate != colour:
		label.modulate = colour

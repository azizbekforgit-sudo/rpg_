extends Node3D
## Предметы из inbox/props. Где стоят: assets/data/objects.json, строка {"n": имя, "at": место, "p": [x, y, z] м, "yaw": градусы}.
## at: id из places.json ("tsum", "Cafe1"), имя из new_places.json ("Мечеть") или "" (тогда x, z это метры карты). Перёд предмета -Z.
## Грузятся только рядом с игроком. Столкновения из object_info.json.

const NEAR := 80.0
const NEAR_CAR := 130.0 ## м: за рулём ставим раньше: на 100 км/ч 80 м это три секунды, предметы вырастали на глазах
const KEEP := 20.0 ## м: убираем на столько дальше, чем ставим
const CELL := 64.0 ## м: предметы по клеткам, вся карта целиком не перебирается
const WIDE := 16.0 ## м: запас на половину самого крупного предмета
const DIR := "res://assets/props/new/%s.glb"
## эти стоят на земле: высоту берём по полу под ними, а не из данных (прилавки тонули, подарки в площади)
const ON_FLOOR := ["meva_rastasi", "non_rastasi", "qovunlar", "ziravorlar", "tandir", "mangal", "osh_qozoni", "sovga_qutisi", "qand_tayoq", "karton_quti"]
const WINTER := ["qor_odam", "kichik_archa", "qand_tayoq", "sovga_qutisi"] ## ставим только зимой
const SETTLE := 60.0 ## м: ближе пол уже твёрдый
const STEP_UP := 0.6 ## м: дальше это не пол, а стол или крыша

var game: Game
var rows: Array = [] ## {n, xform, node, down}; down: сбит машиной, лежит у props.gd
var _info := {}
var _weights := {} ## имя -> PropStrength.weigh
var _scenes := {}
var _shapes := {} ## имя -> [[форма, место, наклон]]: формы общие на все копии предмета
var _grid := {} ## Vector2i -> номера в rows
var _shown := {} ## номер в rows -> true, у кого сейчас есть узел


func start() -> void:
	_info = _read("object_info.json", {})
	var frames := {"": Transform3D.IDENTITY}
	var list: Variant = _read("places.json", [])
	for p: Dictionary in (list if list is Array else list.places):
		frames[p.id] = Transform3D(Basis(Vector3.UP, deg_to_rad(float(p.yaw))), U.p(p.x, p.y, p.z))
	var fresh: Dictionary = _read("new_places.json", {})
	for n: String in fresh:
		frames[n] = Transform3D(Basis(Vector3.UP, deg_to_rad(float(fresh[n].yaw))), Vector3(fresh[n].x, 0, fresh[n].z))
	var life: Dictionary = _read("district_life.json", {}) # новые районы: tools/district_life.py
	var list_all: Array = _read("objects.json", [])
	var buried: Array = life.get("skip_objects", []).map(func(i: float) -> int: return int(i))
	for i in range(list_all.size() - 1, -1, -1):
		if i in buried:
			list_all.remove_at(i)
	var off: Array = _read("green_fix.json", {}).get("objects", []) # стояли на проезжей части
	for r: Dictionary in list_all + life.get("objects", []):
		if r.n in WINTER and not WorldLook.winter():
			continue
		if not frames.has(r.at) or not ResourceLoader.exists(DIR % r.n):
			push_warning("[objects] нет места или модели: %s, %s" % [r.at, r.n])
			continue
		var local := Transform3D(Basis(Vector3.UP, deg_to_rad(float(r.yaw))), Vector3(r.p[0], r.p[1], r.p[2]))
		var xform: Transform3D = frames[r.at] * local
		if off.any(func(o: Array) -> bool: return o[0] == r.n and Vector2(o[1], o[2]).distance_to(Vector2(xform.origin.x, xform.origin.z)) < 0.5):
			continue
		_grid.get_or_add(_cell(xform.origin), []).append(rows.size())
		rows.append({n = r.n, xform = xform, node = null, down = false})
	var city: City = game.sys("city")
	if city == null or game.is_ready:
		return
	var names := {}
	for r: Dictionary in rows:
		names[r.n] = true
	for n: String in names: # модели читаем на экране загрузки, а не на ходу
		city.warm.append(func() -> void: _scenes[n] = load(DIR % n))


static func _read(file: String, other: Variant) -> Variant:
	var path := "res://assets/data/" + file
	return JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else other


func _process(_dt: float) -> void:
	if rows.is_empty() or game.focus() == null:
		return
	var at := game.focus().global_position
	if game.focus() is Heli: # меряем по земле: с высоты предметы на улицах остаются
		at = (game.focus() as Heli).under()
	var phone := game.quality == "phone"
	var far := (NEAR if phone else NEAR_CAR) + KEEP # одинаково пешком и за рулём: вышел из машины, и ничего не исчезло
	for i: int in _shown.keys():
		var r: Dictionary = rows[i]
		if at.distance_to(r.xform.origin) > far:
			r.node.queue_free()
			r.node = null
			_shown.erase(i)
	var best := -1
	var near := NEAR_CAR if (game.focus() is Car or game.focus() is Heli) and not phone else NEAR
	for i: int in _around(at, near):
		var r: Dictionary = rows[i]
		if r.node == null and not r.down and at.distance_to(r.xform.origin) < near:
			near = at.distance_to(r.xform.origin)
			best = i
	for i: int in _shown:
		var r: Dictionary = rows[i]
		if r.n in ON_FLOOR and not r.has("settled") and at.distance_to(r.xform.origin) < SETTLE:
			_settle(r)
			break # по одному лучу за кадр
	if best >= 0: # по одному за кадр, ближний первым
		rows[best].node = _make(rows[best])
		_shown[best] = true


func _settle(r: Dictionary) -> void:
	r.settled = true
	var from: Vector3 = r.xform.origin + Vector3.UP * STEP_UP
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * STEP_UP * 2.0, Layers.CITY))
	if hit.is_empty():
		return
	r.xform.origin.y = hit.position.y
	r.node.position.y = hit.position.y


static func _cell(p: Vector3) -> Vector2i:
	return Vector2i((Vector2(p.x, p.z) / CELL).floor())


## номера предметов из клеток в квадрате ±reach метров вокруг точки
func _around(at: Vector3, reach: float) -> Array:
	var out: Array = []
	var from := _cell(at - Vector3(reach, 0, reach))
	var to := _cell(at + Vector3(reach, 0, reach))
	for x in range(from.x, to.x + 1):
		for y in range(from.y, to.y + 1):
			out.append_array(_grid.get(Vector2i(x, y), []))
	return out


# ===== для props.gd: сбить и вернуть =====

## стоящие рядом предметы как записи props.gd (at в studs). id отрицательные: старые предметы нумеруются с 1
func records(at: Vector2, radius: float) -> Array:
	var out: Array = []
	for i: int in _around(Vector3(at.x, 0, at.y) * U.STUD, radius * U.STUD + WIDE):
		var r: Dictionary = rows[i]
		if r.node == null or r.down:
			continue
		if not _weights.has(r.n):
			_weights[r.n] = PropStrength.weigh(r.n, _info.get(r.n, []))
		var w: Dictionary = _weights[r.n]
		var box: AABB = w.box
		var turn: Basis = r.xform.basis
		var pos: Vector3 = r.xform.origin
		var middle := pos + turn * Vector3(box.get_center().x, 0, box.get_center().z)
		var flat := Vector2(middle.x, middle.z) / U.STUD
		if box.size == Vector3.ZERO or at.distance_to(flat) > radius + Vector2(box.size.x, box.size.z).length() / 2.0 / U.STUD:
			continue
		out.append({id = -1 - i, kind = r.n, at = flat, y = pos.y, yaw = turn.get_euler().y, trunk = 0.0, source = "Objects", key = "",
			pos = Vector3(middle.x, pos.y, middle.z), fall = w.fall, from = w.from, kg = w.kg, box = box,
			half = Vector2(box.size.x, box.size.z) / 2.0 / U.STUD})
	return out


## предмет уходит с места вместе со столкновением; начало узла в основании
func take(id: int) -> Node3D:
	var r: Dictionary = rows[-1 - id]
	var node: Node3D = r.node
	if node == null:
		return null
	r.node = null
	r.down = true
	_shown.erase(-1 - id)
	for c: Node in node.get_children():
		if c is StaticBody3D:
			node.remove_child(c)
			c.queue_free()
	remove_child(node)
	node.transform = Transform3D(r.xform.basis, Vector3.ZERO)
	return node


func give_back(id: int) -> void:
	rows[-1 - id].down = false


func _make(r: Dictionary) -> Node3D:
	if not _scenes.has(r.n):
		_scenes[r.n] = load(DIR % r.n)
	var node: Node3D = _scenes[r.n].instantiate()
	node.transform = r.xform
	var body := StaticBody3D.new()
	body.collision_layer = Layers.PROPS
	for s: Array in _boxes(r.n):
		var c := CollisionShape3D.new()
		c.shape = s[0]
		c.position = s[1]
		c.rotation.x = s[2]
		body.add_child(c)
	if body.get_child_count() > 0:
		node.add_child(body)
	else:
		body.free()
	add_child(node)
	return node


func _boxes(n: String) -> Array:
	if not _shapes.has(n):
		var out: Array = []
		for b: Array in _info.get(n, []):
			if maxf(b[0], maxf(b[1], b[2])) < 0.5: # мелочь не мешает ходить
				continue
			var box := BoxShape3D.new()
			box.size = Vector3(b[0], b[1], b[2])
			out.append([box, Vector3(b[3], b[4], b[5]), deg_to_rad(b[6]) if b.size() > 6 else 0.0])
		_shapes[n] = out
	return _shapes[n]

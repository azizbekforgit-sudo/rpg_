extends Node3D
## Предметы из inbox/props. Где стоят: assets/data/objects.json, строка {"n": имя, "at": место, "p": [x, y, z] м, "yaw": градусы}.
## at: id из places.json ("tsum", "Cafe1"), имя из new_places.json ("Мечеть") или "" (тогда x, z это метры карты). Перёд предмета -Z.
## Грузятся только рядом с игроком. Столкновения из object_info.json.

const NEAR := 80.0
const FAR := 100.0
const DIR := "res://assets/props/new/%s.glb"

var game: Game
var rows: Array = [] ## {n, xform, node, down}; down: сбит машиной, лежит у props.gd
var _info := {}
var _weights := {} ## имя -> PropStrength.weigh
var _scenes := {}
var _next := 0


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
	for r: Dictionary in list_all + life.get("objects", []):
		if not frames.has(r.at) or not ResourceLoader.exists(DIR % r.n):
			push_warning("[objects] нет места или модели: %s, %s" % [r.at, r.n])
			continue
		var local := Transform3D(Basis(Vector3.UP, deg_to_rad(float(r.yaw))), Vector3(r.p[0], r.p[1], r.p[2]))
		rows.append({n = r.n, xform = frames[r.at] * local, node = null, down = false})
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
	for i in mini(60, rows.size()): # по кругу, не больше 60 проверок за кадр
		_next = (_next + 1) % rows.size()
		var r: Dictionary = rows[_next]
		var d := at.distance_to(r.xform.origin)
		if r.down:
			continue
		if r.node == null and d < NEAR:
			r.node = _make(r)
			return # по одному за кадр
		elif r.node != null and d > FAR:
			r.node.queue_free()
			r.node = null


# ===== для props.gd: сбить и вернуть =====

## стоящие рядом предметы как записи props.gd (at в studs). id отрицательные: старые предметы нумеруются с 1
func records(at: Vector2, radius: float) -> Array:
	var out: Array = []
	for i in rows.size():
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
	for b: Array in _info.get(r.n, []):
		if maxf(b[0], maxf(b[1], b[2])) < 0.5: # мелочь не мешает ходить
			continue
		var c := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(b[0], b[1], b[2])
		c.shape = box
		c.position = Vector3(b[3], b[4], b[5])
		if b.size() > 6:
			c.rotation.x = deg_to_rad(b[6])
		body.add_child(c)
	if body.get_child_count() > 0:
		node.add_child(body)
	else:
		body.free()
	add_child(node)
	return node

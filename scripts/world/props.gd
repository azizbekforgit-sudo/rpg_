extends Node3D
## Сбиваемые предметы (из PropKnock и PropIndex). Система "props".
## near(pos, r) -> [{id, kind, pos, yaw, trunk}] в метрах; hit(car, velocity, mass) -> новая скорость или -1.
## Машина зовёт hit каждый физический кадр: за AHEAD секунд до касания предмет уже перестаёт быть стеной.

const FILE := "res://assets/data/prop_index.json"
const CELL := 32.0 ## studs
const AHEAD := 0.04 ## с: за два шага физики до касания. Раньше: машина тормозила и мялась ещё до столба
const SAME_FLOOR := 1.6 ## м: выше и ниже этого от дороги предмет не задеть
const FLY_SPEED := 0.85 ## какую долю скорости машины получает самый лёгкий предмет
const FLY_UP := 4.0 ## м/с вверх у самого лёгкого
const BACK := 90.0 ## с до возврата
const CLEAR := 120.0 ## м: возвращаем, когда игрока рядом нет
const GONE := 250.0 ## м: уехал так далеко: всё сбитое там возвращается сразу
const FLYING := 12
const POST := "lamp_map" ## тонкая стойка карты у дороги (tools/port/posts.py): падает как lamp_post
const ARM := 2.0 ## м: деталь выше этого может быть рукой фонаря (PropStrength.reach)
const LAMP_KIND := ["lamp_double", "lamp_palm", "lamp_post", "lamp_double"]

signal knocked(kind: String, pos: Vector3, kg: float, speed: float) ## сбит предмет; speed машины, м/с (для звука)

var game
var struck: Array = [] ## что сбил последний hit: {pos (м)}; читает и чистит crash.gd
var _grid := {} ## Vector2i -> [запись]
var _map_props := {} ## Vector2i -> [Vector3(x, z, досягаемость)] в studs: предметы, собранные из деталей карты
var _words: Array[String] = []
var _numbers := {} ## слово -> номер в _words
var _down := {} ## id -> {record, taken, node, left}
var _loose := {} ## id -> до какого времени расшатан
var _shaken := {}
var _shaking: Array = [] ## [{record, taken, node, axis, t}]
var _clock := 0.0


func _ready() -> void:
	load_index()
	var city: City = game.sys("city") if game else null
	if city:
		city.is_prop = is_map_prop


## запись: at и trunk в studs (как в старой игре), pos в метрах. Деревья и фонари берём из green.json: их подвинули.
func load_index() -> void:
	var kinds := {} ## id -> вид из индекса
	for row: Array in JSON.parse_string(FileAccess.get_file_as_string(FILE)):
		var id := int(row[0])
		kinds[id] = row[1]
		if row[1] == POST: # список сделан по готовой карте: прятать нечего
			_add({id = id, kind = "lamp_post", at = Vector2(row[2], row[3]), y = NAN, yaw = 0.0, trunk = float(row[5]), source = "", key = ""})
			continue
		if row[1] != "tree" and row[1] != "traffic_light" and not str(row[1]).begins_with("lamp_") and not (Hide.point(row[2] * U.STUD, row[3] * U.STUD) or Hide.on_road(row[2] * U.STUD, row[3] * U.STUD) or Hide.in_work(row[2] * U.STUD, row[3] * U.STUD)):
			_add({id = id, kind = row[1], at = Vector2(row[2], row[3]), y = NAN, yaw = row[4], trunk = float(row[5]), source = "", key = ""})
	var chunks: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Trees.FILE)).chunks
	for key: String in chunks:
		for t: Array in chunks[key].t:
			# все деревья green.json: trees.gd рисует и делает твёрдым каждое (чистит их tools/port/streets_clean.py),
			# пропущенное тут стояло бы стеной
			# куст машине не мешает: для props его как дерева нет
			var species := TreeModel.species(int(t[0]), int(t[6]), 0.0)
			_add({id = int(t[0]), kind = "bush" if species == TreeModel.BUSH else "tree", at = Vector2(t[1], t[3]) / U.STUD, y = float(t[2]), yaw = t[4],
				trunk = PropStrength.trunk_of(PackedFloat64Array(t), species), source = "Trees", key = key, species = species})
		for l: Array in chunks[key].l:
			if Hide.point(l[2], l[4]) or Hide.on_road(l[2], l[4]) or Hide.in_work(l[2], l[4]):
				continue
			var kind: String = kinds.get(int(l[0]), "")
			if not kind.begins_with("lamp_"):
				kind = LAMP_KIND[int(l[1])]
			_add({id = int(l[0]), kind = kind, at = Vector2(l[2], l[4]) / U.STUD, y = float(l[3]), yaw = l[5], trunk = 0.0, source = "Lamps", key = key})


## в клетке лежат плотные массивы чисел: словарь на каждый из тысяч предметов занимал лишние мегабайты
func _add(r: Dictionary) -> void:
	var cell := Vector2i((r.at / CELL).floor())
	if not _grid.has(cell):
		_grid[cell] = []
	if r.source == "" and PropStrength.KINDS.has(r.kind):
		var reach: float = PropStrength.KINDS[r.kind].reach
		var from := Vector2i(((r.at - Vector2.ONE * reach) / CELL).floor())
		var to := Vector2i(((r.at + Vector2.ONE * reach) / CELL).floor())
		for x in range(from.x, to.x + 1):
			for y in range(from.y, to.y + 1):
				_map_props.get_or_add(Vector2i(x, y), []).append(Vector3(r.at.x, r.at.y, reach))
	_grid[cell].append(PackedFloat64Array([r.id, _word(r.kind), r.at.x, r.at.y, r.y, r.yaw, r.trunk, _word(r.source), _word(r.key), r.get("species", -1)]))


## деталь карты (метры) принадлежит урне, скамейке, светофору...: city.gd ставит её на слой предметов
func is_map_prop(p: Vector3) -> bool:
	var at := Vector2(p.x, p.z) / U.STUD
	for m: Vector3 in _map_props.get(Vector2i((at / CELL).floor()), []):
		if at.distance_squared_to(Vector2(m.x, m.y)) <= m.z * m.z:
			return true
	return false


## номер слова в общем списке (вид, источник, клетка)
func _word(text: String) -> int:
	if not _numbers.has(text):
		_numbers[text] = _words.size()
		_words.append(text)
	return _numbers[text]


## записи в радиусе (studs), каждый раз новые словари
func _around(at: Vector2, radius: float) -> Array:
	var found: Array = []
	var from := Vector2i(((at - Vector2.ONE * radius) / CELL).floor())
	var to := Vector2i(((at + Vector2.ONE * radius) / CELL).floor())
	for x in range(from.x, to.x + 1):
		for y in range(from.y, to.y + 1):
			for row: PackedFloat64Array in _grid.get(Vector2i(x, y), []):
				if at.distance_squared_to(Vector2(row[2], row[3])) <= radius * radius:
					found.append(record(row))
	return found


func record(row: PackedFloat64Array) -> Dictionary:
	var at := Vector2(row[2], row[3])
	var y := row[4]
	return {id = int(row[0]), kind = _words[int(row[1])], at = at, y = y, yaw = row[5], trunk = row[6], source = _words[int(row[7])], key = _words[int(row[8])], species = int(row[9]),
		pos = Vector3(at.x * U.STUD, 0.0 if is_nan(y) else y, at.y * U.STUD)}


func near(pos: Vector3, r: float) -> Array:
	return _around(Vector2(pos.x, pos.z) / U.STUD, r / U.STUD).map(func(p: Dictionary) -> Dictionary:
		return {id = p.id, kind = p.kind, pos = p.pos, yaw = p.yaw, trunk = p.trunk})


static func half_size(car: Node3D) -> Vector2:
	var half := Vector2.ZERO
	for c in car.get_children():
		if c is CollisionShape3D and c.shape is BoxShape3D:
			half = half.max(Vector2(absf(c.position.x) + c.shape.size.x / 2, absf(c.position.z) + c.shape.size.z / 2))
	return half if half != Vector2.ZERO else Vector2(0.9, 2.2)


func hit(car: RigidBody3D, velocity: Vector3, mass: float) -> float:
	var v := Vector2(velocity.x, velocity.z) / U.STUD
	var speed := v.length()
	var start := speed
	if start < 1.0:
		return -1.0
	var at := Vector2(car.global_position.x, car.global_position.z) / U.STUD
	var right := Vector2(car.global_basis.x.x, car.global_basis.x.z).normalized()
	var look := Vector2(car.global_basis.z.x, car.global_basis.z.z).normalized()
	var half := half_size(car) / U.STUD
	var around := _around(at, half.y + start * AHEAD + 6.0)
	var objects: Node = game.sys("objects")
	if objects:
		around.append_array(objects.records(at, half.y + start * AHEAD + 6.0))
	var film: Node = game.sys("film") # фонари улицы из ролика
	if film:
		around.append_array(film.records(at, half.y + start * AHEAD + 6.0))
	var road: float = car.global_position.y - (car.height if car is Car else 0.0)
	for record: Dictionary in around:
		var known: bool = PropStrength.KINDS.has(record.kind)
		if _down.has(record.id) or not (known or record.has("fall")):
			continue
		if record.has("fall") and absf(record.y - road) > SAME_FLOOR:
			continue
		var long: Variant = record.get("half", PropStrength.KINDS[record.kind].get("half") if known else null)
		if long != null:
			if not _meets(record, long, at, look, v, half):
				continue
		else:
			var r: float = PropStrength.KINDS[record.kind].r
			if record.kind == "tree":
				r = maxf(r, record.trunk / 2.0)
			if not PropStrength.touches(record.at - at, right, look, v, half, r, AHEAD):
				continue
		var need: float = record.from if record.has("from") else PropStrength.from(record.kind, record.trunk, record.get("species", -1))
		if _loose.get(record.id, 0.0) > _clock:
			need *= PropStrength.LOOSE
		var rest := PropStrength.after(speed, mass, need)
		if rest >= 0.0:
			# пусто (предмет ещё не подгружен): об пустоту не тормозим
			if knock(record, car, velocity):
				speed = rest
				struck.append({pos = record.pos})
				knocked.emit(record.kind, record.pos, _kg(record), velocity.length())
		elif need < INF and _shaken.get(record.id, 0.0) < _clock:
			# не хватило: качнулся и расшатан
			_shaken[record.id] = _clock + 1.5
			_loose[record.id] = _clock + PropStrength.LOOSE_TIME
			_wobble(record, car, velocity)
	return speed * U.STUD if speed < start else -1.0


## длинный предмет (скамейка, прилавок): коробка против коробки кузова сейчас и через AHEAD. Всё в studs
static func _meets(record: Dictionary, half_prop: Vector2, at: Vector2, look: Vector2, v: Vector2, half: Vector2) -> bool:
	var away: Vector2 = record.at - at
	if away.dot(v) <= 0.0:
		return false
	var it := CrashRules.body(Vector3(record.at.x, 0, record.at.y), Vector3(sin(record.yaw), 0, cos(record.yaw)), half_prop.x, half_prop.y, Vector3.ZERO, 1.0)
	for t: float in [0.0, 0.5, 1.0]:
		var p := at + v * AHEAD * t
		if CrashRules.touching(CrashRules.body(Vector3(p.x, 0, p.y), Vector3(look.x, 0, look.y), half.x, half.y, Vector3.ZERO, 1.0), it, 0.1):
			return true
	return false


static func _kg(record: Dictionary) -> float:
	return record.kg if record.has("kg") else PropStrength.KINDS[record.kind].get("kg", 150.0)


## снимает предмет с карты и собирает такой же из тех же деталей в его основании
func _lift(record: Dictionary, car_y: float) -> Dictionary:
	var city: City = game.sys("city")
	if city == null:
		return {}
	var node := Node3D.new()
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF # падает и качается в _process
	var taken: Array = []
	var base := Vector3(record.pos.x, record.y if not is_nan(record.y) else car_y, record.pos.z)
	if record.source == "Trees":
		var trees: Trees = city.get_children().filter(func(c: Node) -> bool: return c is Trees)[0]
		var piece := trees.piece(record.key, record.id)
		if piece == null:
			return {}
		node.add_child(piece)
		trees.set_hidden(record.key, record.id, true)
	elif record.source == "Lamps":
		var lamps: Lamps = city.get_node("Lamps")
		var piece := lamps.piece(record.key, record.id)
		if piece == null:
			return {}
		node.add_child(piece)
		lamps.set_hidden(record.key, record.id, true)
	elif record.source == "Film":
		node.add_child(game.sys("film").take(record.key))
	elif record.source == "Posts":
		var piece: Node3D = game.sys("signal_posts").take(record.id)
		if piece == null:
			return {}
		base = piece.position
		piece.position = Vector3.ZERO
		node.add_child(piece)
	elif record.source == "Objects":
		var piece: Node3D = game.sys("objects").take(record.id)
		if piece == null:
			return {}
		var shift: Vector3 = piece.basis * Vector3(record.box.get_center().x, 0, record.box.get_center().z)
		piece.position = -shift # начало в середине основания: вокруг него и падает
		node.add_child(piece)
	else:
		var reach := PropStrength.reach(record)
		var others := _around(record.at, reach * 2.0).filter(func(o: Dictionary) -> bool: return o.source != "Posts")
		var wide := reach * U.STUD ## м
		var mine := func(p: Vector3) -> bool:
			var best: Variant = PropStrength.owner(Vector2(p.x, p.z) / U.STUD, others, p.y > base.y + ARM)
			return best != null and best.id == record.id
		taken = city.take(base, wide, mine)
		var seen := taken.filter(func(d: Dictionary) -> bool: return not d.has("solid")) # остальное это столкновения
		if taken.is_empty(): # ни вида, ни столкновения: мешать нечему
			return {}
		var low := INF
		for part: Dictionary in seen:
			low = minf(low, part.low)
		if low < INF: # осталось одно столкновение без вида: убираем и его
			base.y = low
		for part: Dictionary in seen:
			var mesh := MeshInstance3D.new()
			mesh.mesh = part.mesh
			mesh.transform = Transform3D(part.xform.basis, part.xform.origin - base)
			var paint := StandardMaterial3D.new()
			paint.albedo_color = part.color.linear_to_srgb()
			mesh.material_override = paint
			mesh.set_meta("glass", part.glass)
			node.add_child(mesh)
	node.position = base
	add_child(node)
	if record.kind == "billboard":
		city.signs.set_hidden(base, PropStrength.KINDS.billboard.reach * U.STUD, true)
	return {record = record, node = node, taken = taken}


func _put_back(lifted: Dictionary) -> void:
	if lifted.has("post"):
		lifted.post.queue_free()
	lifted.node.queue_free()
	var city: City = game.sys("city")
	var record: Dictionary = lifted.record
	if record.source == "Trees":
		(city.get_children().filter(func(c: Node) -> bool: return c is Trees)[0] as Trees).set_hidden(record.key, record.id, false)
	elif record.source == "Lamps":
		(city.get_node("Lamps") as Lamps).set_hidden(record.key, record.id, false)
	elif record.source == "Film":
		game.sys("film").give_back(record.key)
	elif record.source == "Objects":
		game.sys("objects").give_back(record.id)
	elif record.source == "Posts":
		game.sys("signal_posts").give_back(record.id)
	else:
		city.give_back(lifted.taken)
		if record.kind == "billboard":
			city.signs.set_hidden(lifted.node.position, PropStrength.KINDS.billboard.reach * U.STUD, false)


func knock(record: Dictionary, car: RigidBody3D, velocity: Vector3) -> bool:
	var lifted := _lift(record, car.global_position.y)
	if lifted.is_empty():
		return false
	var fall: String = record.fall if record.has("fall") else PropStrength.KINDS[record.kind].fall
	var dir := Vector3(velocity.x, 0, velocity.z).normalized()
	lifted.merge({left = BACK, fall = fall, t = 0.0, axis = Vector3.UP.cross(dir).normalized(), base = lifted.node.transform})
	if fall == "fly":
		_throw(lifted, velocity)
	elif fall == "bend":
		for mesh: Node in lifted.node.get_children():
			if mesh.get_meta("glass", false):
				mesh.hide()
	_down[record.id] = lifted
	var posts: Node = game.sys("signal_posts")
	if posts and record.source == "Posts" and (record.kind == "signal_new" or record.kind == "signal_mast"): # светофор этого подъезда гаснет
		lifted.way = posts.way_of(record.id)
		posts.broke(lifted.way)
	return true


## лёгкое летит телом физики: чем тяжелее, тем ниже и медленнее, потом катится
func _throw(lifted: Dictionary, velocity: Vector3) -> void:
	var node: Node3D = lifted.node
	var record: Dictionary = lifted.record
	var turn := Basis(Vector3.UP, record.yaw) # коробка вдоль предмета, а не вдоль осей карты
	var box := AABB()
	var first := true
	for mesh: Node in node.get_children():
		if mesh is MeshInstance3D:
			var b: AABB = Transform3D(turn.inverse(), Vector3.ZERO) * mesh.transform * mesh.mesh.get_aabb()
			box = b if first else box.merge(b)
			first = false
	if record.has("box"): # новый предмет: коробка из паспорта
		box = AABB(record.box.position - Vector3(record.box.get_center().x, 0, record.box.get_center().z), record.box.size)
	var kg := _kg(record)
	var light := clampf(1.0 - kg / 200.0, 0.4, 1.0)
	var body := RigidBody3D.new()
	body.mass = maxf(kg, 1.0)
	body.linear_damp = 0.3
	body.angular_damp = 0.5
	# сбитое больше никому не мешает: ни эта машина, ни другие в него не упираются
	body.collision_layer = 0
	body.collision_mask = Layers.CITY | Layers.PROPS
	body.position = node.position
	var shape := CollisionShape3D.new()
	var form := BoxShape3D.new()
	form.size = box.size.max(Vector3.ONE * 0.1)
	shape.shape = form
	shape.transform = Transform3D(turn, turn * box.get_center())
	body.add_child(shape)
	for mesh: Node in node.get_children():
		mesh.reparent(body, false)
	add_child(body)
	var fast := clampf(velocity.length() / 14.0, 0.3, 1.0) # на малой скорости только отпихнуло
	body.linear_velocity = velocity * FLY_SPEED * light + Vector3(randf_range(-1.5, 1.5), randf_range(0.6, 1.0) * FLY_UP * light, randf_range(-1.5, 1.5)) * fast
	body.angular_velocity = Vector3.UP.cross(velocity.normalized()) * randf_range(1.0, 4.0) * fast + Vector3(randf_range(-2, 2), randf_range(-3, 3), randf_range(-2, 2)) * fast
	node.queue_free()
	lifted.node = body
	var flying := _down.values().filter(func(d: Dictionary) -> bool: return d.fall == "fly" and not (d.node as RigidBody3D).freeze)
	if flying.size() >= FLYING:
		(flying[0].node as RigidBody3D).freeze = true # самый старый замирает


func _wobble(record: Dictionary, car: RigidBody3D, velocity: Vector3) -> void:
	if record.source == "Objects" or record.source == "Posts": # новый стоит как стоял, только расшатан
		return
	var lifted := _lift(record, car.global_position.y)
	if lifted.is_empty():
		return
	lifted.merge({t = 0.0, axis = Vector3.UP.cross(Vector3(velocity.x, 0, velocity.z).normalized()).normalized(), base = lifted.node.transform})
	_down[record.id] = lifted.merged({fall = "wobble", left = 0.7})
	# пока качается, он всё ещё твёрдый: столкновение карты снято вместе с деталями
	var post := StaticBody3D.new()
	post.collision_layer = Layers.PROPS
	var shape := CollisionShape3D.new()
	var form := CylinderShape3D.new()
	form.radius = clampf((record.trunk / 2.0 if record.kind == "tree" else PropStrength.KINDS[record.kind].r * 0.4) * U.STUD, 0.12, 0.6)
	form.height = 3.0
	shape.shape = form
	shape.position.y = 1.5
	post.add_child(shape)
	post.position = lifted.node.position
	add_child(post)
	_down[record.id].post = post


func _process(dt: float) -> void:
	_clock += dt
	var focus: Node3D = game.focus() if game else null
	for id: int in _down.keys():
		var d: Dictionary = _down[id]
		d.left -= dt
		d.t += dt
		var base: Transform3D = d.base
		if d.fall == "wobble":
			var angle := deg_to_rad(5.0) * sin(d.t * 18.0) * maxf(0.0, 1.0 - d.t / 0.7)
			(d.node as Node3D).transform = Transform3D(Basis(d.axis, angle) * base.basis, base.origin)
			if d.left <= 0.0:
				_put_back(d)
				_down.erase(id)
			continue
		if d.fall != "fly":
			var time := 0.7 if d.fall == "fall" else 0.25
			var full := 86.0 if d.fall == "fall" else (25.0 if d.fall == "tilt" else 14.0)
			var k := minf(1.0, d.t / time)
			(d.node as Node3D).transform = Transform3D(Basis(d.axis, deg_to_rad(full) * k * k) * base.basis, base.origin)
		var away: float = focus.global_position.distance_to(base.origin) if focus else INF
		if away > GONE or (d.left <= 0.0 and away > CLEAR):
			if d.has("way"):
				game.sys("signal_posts").fixed(d.way)
			_put_back(d)
			_down.erase(id)

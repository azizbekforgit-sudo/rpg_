extends SceneTree
## Робот в настоящей игре без окна подходит к дверям домов и школ и заходит внутрь.
##   python tools/godot.py doors          по 12 пятиэтажек и семиэтажек, все школы, общежития и дома у кинотеатра, минут 5
##   python tools/godot.py doors S        только один тип: P5, G7, K4, D8, S (S это и единые школы SchoolStd: робот обходит их целиком)
##   python tools/godot.py doors kino_maktab_13 buny_maktab_15    только эти единые школы
##   python tools/godot.py doors mikro8_maktab:669    один дом
##   python tools/godot.py doors G7 places=C:/x.json    другой список домов вместо assets/blocks/places.json
##   python tools/godot.py doors all      все дома, около часа
## Печатает НЕ ВОШЁЛ по каждой закрытой двери и DOORS_OK или DOORS_BAD число.

const SOME := 12 ## столько домов частых типов
const MOVES := ["move_forward", "move_back", "move_left", "move_right", "sprint", "jump"]
const FAST := 6 ## школы обходим быстрее часов: шаг физики для героя остаётся 1/60 с
const NEAR := 0.45 ## м: дошёл
const WAIT := 5.0 ## с на один отрезок пути

var game: Game
var player: Node3D
var _still := 0
var _side := 0.0
var _clock := 0.0
var _early := 0 ## единых школ, которые не пройдены


func _initialize() -> void:
	seed(5)
	Game.testing = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("places="):
			Blocks.file = a.trim_prefix("places=")
	Game.quality = "pc"
	game = load("res://scenes/navoi.tscn").instantiate()
	root.add_child(game)
	if not game.is_ready:
		await game.started
	for act in InputMap.get_actions():
		InputMap.action_erase_events(act)
	game.sys("people").enabled = false
	game.sys("traffic").enabled = false
	player = game.sys("player")
	var blocks: Node = game.sys("city").get_node("Blocks")
	var everything := "all" in OS.get_cmdline_user_args()
	var by := {}
	for h: Dictionary in blocks.houses:
		by.get_or_add(h.type, []).append(h)
	var tours := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return not SchoolStd.find(a).is_empty())
	if not tours.is_empty() or "S" in OS.get_cmdline_user_args() or OS.get_cmdline_user_args().is_empty():
		var wrong := await _tours(blocks, by.get("T", []).filter(func(h: Dictionary) -> bool: return tours.is_empty() or h.id in tours))
		if not tours.is_empty():
			print("DOORS_OK" if wrong == 0 else "DOORS_BAD %d" % wrong)
			quit()
			return
		_early = wrong
	by.erase("T")
	var bad := _early
	var schools := [] ## [корпус школы, вошёл ли хоть в одну дверь]
	var only := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return by.has(a))
	var ids := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return (":" in a or "/" in a) and not a.begins_with("places="))
	for a in OS.get_cmdline_user_args(): # тип, которого на карте нет, не «всё открыто»
		if a != "all" and not by.has(a) and not a in ids and not a.begins_with("places="):
			print("НЕ ВОШЁЛ ", a, ": таких домов в places.json нет")
			print("DOORS_BAD 1")
			quit()
			return
	for type: String in by:
		if not only.is_empty() and type not in only:
			continue
		var list: Array = by[type]
		if not ids.is_empty():
			list = list.filter(func(h: Dictionary) -> bool: return h.id in ids)
			if list.is_empty():
				continue
		if list.size() > 100 and not everything:
			list.shuffle()
			list = list.slice(0, SOME)
		var fails := 0
		for h: Dictionary in list:
			if type == "S":
				var open := false
				for s: int in blocks._doors(h).size():
					var why := await _enter(blocks, h, s)
					open = open or why == ""
					if why != "":
						print("  дверь ", s, " школы ", h.id, " закрыта: ", why)
				schools.append([h, open])
				continue
			var doors := [randi() % maxi(1, h.sections)] if type == "P5" else range(blocks._doors(h).size()) # пятиэтажек много: один подъезд, у остальных каждый вход
			for s: int in doors:
				if (type == "P5" or type == "N") and not blocks.house_at(blocks.door_pos(h, s) + h.xf.basis.z * 0.5) in [-1, blocks.houses.find(h)]:
					print("  дверь ", s + 1, " дома ", h.id, " целиком за стеной соседнего дома, её не видно: пропускаю")
					continue
				var why := await _enter(blocks, h, s)
				if why != "":
					fails += 1
					print("НЕ ВОШЁЛ ", type, " ", h.id, " вход ", s + 1, " из ", blocks._doors(h).size(), " у (%d, %d): " % [h.pos.x, h.pos.z], why)
		if type == "S": # корпус, зажатый другими корпусами, не ошибка, если рядом открыт другой корпус этой же школы
			for one: Array in schools:
				var h: Dictionary = one[0]
				var name: String = h.id.get_slice(":", 0)
				if not one[1] and not schools.any(func(o: Array) -> bool: return o[1] and o[0].id.get_slice(":", 0) == name and o[0].pos.distance_to(h.pos) < 80.0):
					fails += 1
					print("НЕ ВОШЁЛ S ", h.id, " у (%d, %d)" % [h.pos.x, h.pos.z])
		bad += fails
		print("ДВЕРИ ", type, ": проверено ", list.size(), ", не войти ", fails)
	print("DOORS_OK" if bad == 0 else "DOORS_BAD %d" % bad)
	quit()


## единые школы: с улицы через главный вход в каждый класс на всех этажах, вверх правой лестницей, вниз левой,
## в спортзал, левым запасным выходом наружу и обратно, через столовую во двор. Всё ногами, без переносов
func _tours(blocks: Node, list: Array) -> int:
	var ticks := Engine.physics_ticks_per_second
	Engine.time_scale = FAST
	Engine.physics_ticks_per_second = ticks * FAST
	Engine.max_physics_steps_per_frame = 8 * FAST
	var bad := 0
	for h: Dictionary in list:
		var began := _clock
		var why := await _tour(blocks, h.std)
		if why != "":
			bad += 1
			print("НЕ ВОШЁЛ T ", h.id, " у (%d, %d): " % [h.pos.x, h.pos.z], why)
		else:
			print("ДВЕРИ T ", h.id, ": пройдена вся, ", _seen_rooms, " классов, %d с игры" % (_clock - began))
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = ticks
	print("ДВЕРИ единые школы: проверено ", list.size(), ", не пройти ", bad)
	return bad


var _seen_rooms := 0


func _tour(blocks: Node, school: Dictionary) -> String:
	var kind: String = school.kind
	var half := SchoolStd.length(kind) / 2.0
	var cell := half - 1.95
	var low := SchoolStd.LOW
	var way := [] # [что это, точка в осях школы]
	way.append(["крыльцо", Vector3(0, low, SchoolStd.ZF + 1.2)])
	way.append(["вестибюль", Vector3(0, low, 5.0)])
	way.append(["коридор", Vector3(0, low, 0)])
	_seen_rooms = 0
	for f in SchoolStd.FLOORS:
		var y := SchoolStd.floor_y(f)
		var rooms: Array = SchoolStd.rooms(kind, f).filter(func(r: Dictionary) -> bool: return r.type == "class")
		rooms.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.door < b.door)
		if f % 2: # пришли справа
			rooms.reverse()
		for r: Dictionary in rooms:
			_seen_rooms += 1
			var name := "этаж %d %s" % [f + 1, r.name]
			way.append([name + ", коридор", Vector3(r.door, y, 0)])
			way.append([name + ", дверь", Vector3(r.door, y, r.side * (SchoolStd.ZR + 0.7))])
			way.append([name + ", у доски", Vector3(r.x - r.w / 2.0 + 1.6, y, r.side * (SchoolStd.MID + 0.3))])
			way.append([name + ", дверь обратно", Vector3(r.door, y, r.side * (SchoolStd.ZR + 0.7))])
			way.append([name + ", снова коридор", Vector3(r.door, y, 0)])
		if f < SchoolStd.FLOORS - 1: # вверх: с первого справа, со второго слева
			_climb(way, half, 1.0 if f % 2 == 0 else -1.0, f, true)
	for f: int in [1, 0]: # вниз другой лестницей
		_climb(way, half, -1.0 if f else 1.0, f, false)
	if school.gym:
		way.append(["правая лестница", Vector3(cell, low, -5.0)])
		way.append(["переход", Vector3(cell, low, -SchoolStd.ZF - 1.5)])
		way.append(["спортзал", Vector3(cell, low, -SchoolStd.ZF - SchoolStd.PASSAGE - 3.0)])
		way.append(["переход обратно", Vector3(cell, low, -SchoolStd.ZF - 1.5)])
		way.append(["правая лестница обратно", Vector3(cell, low, -5.0)])
	way.append(["правый торец", Vector3(cell, low, 0)])
	way.append(["левый торец", Vector3(-cell, low, 0)])
	way.append(["левый запасный выход", Vector3(-cell, low, -6.0)])
	way.append(["левый запасный выход снаружи", Vector3(-cell, low, -SchoolStd.ZF - 0.8)])
	way.append(["левый запасный выход, назад", Vector3(-cell, low, -6.0)])
	way.append(["левый торец обратно", Vector3(-cell, low, 0)])
	way.append(["коридор у столовой", Vector3(0, low, 0)])
	way.append(["столовая", Vector3(0, low, -5.0)])
	way.append(["дворовая дверь", Vector3(0, low, -SchoolStd.ZF - 0.8)])
	way.append(["двор", Vector3(0, 0, -SchoolStd.ZF - 4.0)])

	var xf: Transform3D = school.xf
	var from := xf * Vector3(0, 0, SchoolStd.ZF + SchoolStd.PORCH.y + SchoolStd.PORCH_RUN + 2.0)
	player.teleport(from + Vector3.UP * 0.5, 0.0)
	game.sys("city").jump()
	var t := 0.0
	while t < 40.0 and (t < 4.0 or not blocks.idle()):
		t += await _frame()
	var last := from
	for step: Array in way:
		var to: Vector3 = xf * (step[1] as Vector3)
		var limit := 4.0 + last.distance_to(to) / 1.2
		t = 0.0
		while t < limit and not (_walk(to) and absf(player.global_position.y - to.y) < 1.4):
			await physics_frame # не по кадрам: в ускоренной игре за кадр герой проходит почти метр
			t += 1.0 / 60.0
			_clock += 1.0 / 60.0
		_release()
		if t >= limit:
			var at := xf.affine_inverse() * player.global_position
			return "%s: робот встал у (%.1f, %.1f, %.1f) в осях школы, мешает %s, на прямой %s" % [step[0], at.x, at.y, at.z, _touching(), _on_way(last, to)]
		last = to
	return ""


## маршрут по лестнице s (1 правая) между этажами f и f + 1
func _climb(way: Array, half: float, s: float, f: int, up: bool) -> void:
	var y := SchoolStd.floor_y(f)
	var p := SchoolStd._flights(s, half)
	var far := SchoolStd.STEP_Z + SchoolStd.RUN + 0.9
	var mid := y + SchoolStd.H / 2.0
	var name := "лестница %s %d-%d" % ["правая" if s > 0 else "левая", f + 1, f + 2]
	var line := [Vector3(p[0], y, 0.6), Vector3(p[0], mid, far), Vector3(p[1], mid, far), Vector3(p[1], y + SchoolStd.H, 0.6), Vector3(s * (half - SchoolStd.CELL - 1.0), y + SchoolStd.H, 0)]
	if not up:
		line = [Vector3(p[1], y + SchoolStd.H, 0.6), Vector3(p[1], mid, far), Vector3(p[0], mid, far), Vector3(p[0], y, 0.6), Vector3(s * (half - SchoolStd.CELL - 1.0), y, 0)]
	for i in line.size():
		way.append(["%s, точка %d" % [name, i + 1], line[i]])


## "" вошёл, иначе где застрял
func _enter(blocks: Node, h: Dictionary, s: int) -> String:
	var way: Array = []
	if h.type == "P5" or h.type == "N" or h.type == "S":
		var d: Vector3 = blocks.door_pos(h, s)
		var o: Vector3 = h.xf.basis.z
		if h.type == "S": # наружу смотрит сама дверь: без дворовой двери под вывеской это индекс 0
			o = h.xf.basis * (blocks._doors(h)[s] as Transform3D).basis.z
		way = [d + o * (6.0 if h.type == "S" else 5.0), d + o * 1.0, d - o * (2.0 if h.type == "S" else 1.2)]
	else:
		for p: Vector3 in blocks._kit_of(h.type).walk_path(h.type, h.floors, h.length, h.width, h.sections, h.tower, s).slice(0, 4):
			way.append(h.xf * p)
		way.push_front(way[0] + h.xf.basis.z * 4.0)
	player.teleport(way[0] + Vector3.UP * 0.5, 0.0)
	game.sys("city").jump()
	var t := 0.0
	while t < 6.0 and (t < 0.7 or not blocks.idle()):
		t += await _frame()
	await create_timer(0.8).timeout
	if not _on_way(way[0], way[1]).is_empty(): # напротив двери сосед или калитка: игрок подойдёт сбоку
		var round_way := _around(way[1], h.xf.basis)
		if round_way.is_empty():
			return "прохода к двери нет, напротив: %s" % [_on_way(way[0], way[1])]
		way = round_way + way.slice(2)
		player.teleport(way[0] + Vector3.UP * 0.5, 0.0)
		await create_timer(0.8).timeout
	for k in range(1, way.size()):
		t = 0.0
		while t < WAIT and not _walk(way[k]):
			t += await _frame()
		_release()
		if t >= WAIT:
			var left: Vector3 = way[k] - player.global_position
			return "шаг %d из %d, осталось %.1f м, робот у (%.1f, %.1f, %.1f), мешает %s, на прямой %s" % [k, way.size() - 1, Vector2(left.x, left.z).length(),
				player.global_position.x, player.global_position.y, player.global_position.z, _touching(), _on_way(way[k - 1], way[k])]
	return ""


## во что упёрся: имена твёрдых тел вплотную и их места
func _touching() -> Array:
	var q := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 0.6
	q.shape = ball
	q.transform = Transform3D(Basis(), player.global_position + Vector3.UP * 0.9)
	q.exclude = [player.get_rid()]
	var out := []
	for r: Dictionary in player.get_world_3d().direct_space_state.intersect_shape(q, 4):
		var body := r.collider as CollisionObject3D
		if body == null:
			continue
		var at: Transform3D = body.global_transform * PhysicsServer3D.body_get_shape_transform(body.get_rid(), r.shape)
		out.append("%s (%.1f, %.1f, %.1f)" % [body.name if not String(body.name).begins_with("@") else String(body.get_parent().name), at.origin.x, at.origin.y, at.origin.z])
	return out


func _frame() -> float:
	await process_frame
	var dt := root.get_process_delta_time()
	_clock += dt
	return dt


func _release() -> void:
	for a: String in MOVES:
		Input.action_release(a)


func _press(action: String, strength: float) -> void:
	if strength > 0.01:
		Input.action_press(action, minf(strength, 1.0))
	else:
		Input.action_release(action)


## жмёт кнопки, как игрок; упёрся: обходит боком. true: дошёл
func _walk(to: Vector3) -> bool:
	var d := to - player.global_position
	d.y = 0
	if d.length() <= NEAR:
		_release()
		return true
	var f := -root.get_camera_3d().global_basis.z
	f = Vector3(f.x, 0, f.z).normalized()
	var dir := d.normalized()
	var v: Vector3 = player.velocity
	_still = _still + 1 if Vector2(v.x, v.z).length() < 0.6 else 0
	if _still > 25:
		_still = 0
		_side = _clock + 1.2
	if _clock < _side:
		dir = dir.rotated(Vector3.UP, 1.75 if int(_clock / 7.0) % 2 else -1.75)
	_press("move_right", dir.dot(f.cross(Vector3.UP)))
	_press("move_left", -dir.dot(f.cross(Vector3.UP)))
	_press("move_forward", dir.dot(f))
	_press("move_back", -dir.dot(f))
	return false


func _capsule() -> PhysicsShapeQueryParameters3D:
	var q := PhysicsShapeQueryParameters3D.new()
	var body := CapsuleShape3D.new()
	body.radius = 0.31 # как у игрока, снизу 0,36 м не считаем: на такую ступеньку он зайдёт
	body.height = 1.24
	q.shape = body
	q.exclude = [player.get_rid()]
	return q


## твёрдое на прямой от a до b выше ступеньки: ["на 2.6 м City (650.4, 0.9, 1128.6) размер (6.0, 1.6, 0.1)", ...]
func _on_way(a: Vector3, b: Vector3) -> Array:
	var q := _capsule()
	var space := player.get_world_3d().direct_space_state
	var known := {}
	for i in 21:
		q.transform = Transform3D(Basis(), a.lerp(b, i / 20.0) + Vector3.UP * 0.98)
		for r: Dictionary in space.intersect_shape(q, 8):
			var key := "%s:%d" % [r.rid, r.shape]
			if known.has(key):
				continue
			var body: Transform3D = PhysicsServer3D.body_get_state(r.rid, PhysicsServer3D.BODY_STATE_TRANSFORM)
			var at := body * PhysicsServer3D.body_get_shape_transform(r.rid, r.shape)
			var size: Variant = PhysicsServer3D.shape_get_data(PhysicsServer3D.body_get_shape(r.rid, r.shape))
			known[key] = "на %.1f м %s (%.1f, %.1f, %.1f)" % [a.distance_to(b) * i / 20.0, r.collider.name if r.collider else "?", at.origin.x, at.origin.y, at.origin.z]
			if size is Vector3:
				known[key] += " размер (%.1f, %.1f, %.1f)" % [size.x * 2, size.y * 2, size.z * 2]
	return known.values()


## путь к точке to в обход соседей: сетка 0,4 м, начало не ближе 4 м. Пусто: прохода нет
func _around(to: Vector3, turn: Basis) -> Array:
	const CELL := 0.4
	var q := _capsule()
	var space := player.get_world_3d().direct_space_state
	var from := {Vector2i.ZERO: Vector2i.ZERO}
	var list: Array[Vector2i] = [Vector2i.ZERO]
	var n := 0
	while n < list.size():
		var c := list[n]
		n += 1
		if Vector2(c).length() * CELL >= 4.0:
			var out := []
			while c != Vector2i.ZERO:
				out.append(to + turn * Vector3(c.x * CELL, 0, c.y * CELL))
				c = from[c]
			return out + [to]
		for s: Vector2i in [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]:
			var next := c + s
			if from.has(next):
				continue
			q.transform = Transform3D(Basis(), to + turn * Vector3(next.x * CELL, 0.98, next.y * CELL))
			if space.intersect_shape(q, 1).is_empty():
				from[next] = c
				list.append(next)
	return []

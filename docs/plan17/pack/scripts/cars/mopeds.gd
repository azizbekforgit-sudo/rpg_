extends Node3D
## Взрослые на скутерах в потоке (PLAN.md, пункт 18). Ведёт своё ядро трафика: те же полосы, светофоры
## и стоп-линии, что у машин, только край дороги и своя скорость. Узел создаёт и зовёт traffic.gd.
## Сбитый ездок становится настоящим жителем: лежит, встаёт, кричит, поднимает скутер и едет дальше.

const Core := preload("res://scripts/cars/traffic_core.gd")
const G := preload("res://scripts/cars/road_graph.gd")
const Colors := preload("res://scripts/world/bike_colors.gd")
const S := U.STUD
const MOST := 3 ## рядом с игроком на ПК
const MOST_PHONE := 1
const SPEED := [30.0, 40.0] ## км/ч
const EDGE := 0.6 ## м от края полосы
const FAR := 200.0 ## м: дальше и не в кадре убираем
const LIE := 2.5 ## с лежит
const RISE := 1.5 ## с встаёт
const WALK_MOST := 15.0 ## с идёт к скутеру, потом просто садится

var traffic: Node
var core := Core.new()
var _list: Array = [] ## {bike, id (записи ядра), model, figure, npc, phase, t, yaw}
var _left: Array = [] ## угнанные и брошенные скутеры: уже не в потоке, но убирать их больше некому
var _move := 0.0
var _since := 0.0
var _slow := 0.0


func _ready() -> void:
	core.rnd.randomize()


func step(dt: float) -> void:
	var game: Game = traffic.game
	if core.signals == null and game.sys("signals"):
		core.use_signals(game.sys("signals"))
	_move += dt
	_since += dt
	_slow += dt
	if _move >= 0.05:
		core.step(minf(_move, 0.2), traffic._clock, _obstacles())
		_move = 0.0
		_since = 0.0
	for m: Dictionary in _list.duplicate():
		if not is_instance_valid(m.bike):
			_drop(m)
		elif m.phase == "ride":
			_drive(m, dt)
		else:
			_fallen(m, dt)
	if _slow >= 0.5:
		_slow = 0.0
		_tidy()
		if traffic.enabled and _list.size() < (MOST_PHONE if Game.quality == "phone" else MOST):
			_spawn()


func clear() -> void:
	for m: Dictionary in _list.duplicate():
		_drop(m)


## всё, что видят машины потока, и сами копии потока; велики не берём: там и свои скутеры
func _obstacles() -> Array:
	var out: Array = traffic._obstacles().filter(func(o: Dictionary) -> bool: return not o.has("bike"))
	for c: Core.Rec in traffic.core.cars.values():
		out.append({pos = c.pos, r = 4.5, vel = c.look * c.speed})
	return out


func _spawn() -> void:
	var at: Vector3 = traffic._viewer.pos
	for i in 20:
		var id: int = traffic._pick_link(at, traffic.SPAWN_MIN, traffic.SPAWN_MAX)
		if id == 0:
			return
		var l: Dictionary = G.links[id]
		if l.speed < 1:
			continue
		var dir := 1 if randf() < 0.5 else -1
		if G.lane_count(id, dir) < 1:
			dir = -dir
		var s: float = randf() * l.len
		var p: Vector3 = G.lane_point(id, dir, s / l.len)[0]
		var d: float = traffic._flat(p - at)
		if d < traffic.SPAWN_MIN or d > traffic.SPAWN_MAX or traffic.is_quiet(p) or traffic.nearest(p * S, 12.0) >= 0:
			continue
		var people: Node = traffic.game.sys("people")
		var model: int = NpcZones.pick_model(p * S, people.hour() if people else 12.0)
		if model <= 0 or PersonMesh.data(model).role == "child":
			continue
		var c := core.add(id, dir, s, "moped", G.lane_count(id, dir))
		if c == null:
			continue
		c.cap = randf_range(SPEED[0], SPEED[1]) / 3.6 * Core.M
		c.calm = true
		c.speed = c.cap * 0.7
		var bike := Bike.create("moped", Colors.of("moped", c.id))
		add_child(bike)
		bike.puppet = true
		var yaw := atan2(-c.look.x, -c.look.z)
		bike.global_transform = Transform3D(Basis(Vector3.UP, yaw), c.pos * S + _right(c))
		bike.reset_physics_interpolation()
		var m := {bike = bike, id = c.id, model = model, figure = null, npc = 0, phase = "ride", t = 0.0, yaw = yaw}
		_list.append(m)
		_seat(m)
		bike.thrown.connect(_on_thrown.bind(m))
		bike.pulled.connect(_on_pulled.bind(m))
		return


## фигура за рулём: не житель, только вид
func _seat(m: Dictionary) -> void:
	var bike: Bike = m.bike
	var root := Node3D.new()
	root.position.y = -1.5 * PersonMesh.TALL / PersonMesh.BASE_HEIGHT * S
	var person := PersonMesh.build(m.model)
	root.add_child(person)
	bike.seat.add_child(root)
	var pose := CarPoses.get_pose("car_drive")
	for b in person.get_bone_count():
		var a: Vector3 = pose.get(person.get_bone_name(b), Vector3.ZERO)
		person.set_bone_pose_rotation(b, Quaternion(Basis.from_euler(a * PI / 180.0, EULER_ORDER_XYZ)))
	m.figure = root
	bike.mount(root)


## сдвиг к правому краю своей полосы, м
func _right(c: Core.Rec) -> Vector3:
	if c.lane.i < G.lane_count(c.lane.link, c.lane.dir):
		return Vector3.ZERO
	var side: float = maxf(0.0, G.links[c.lane.link].w / 2.0 - EDGE * Core.M)
	return Vector3(-c.look.z, 0.0, c.look.x) * side * S


func _drive(m: Dictionary, dt: float) -> void:
	var bike: Bike = m.bike
	if bike.rider != m.figure: # на нём уже игрок
		_drop(m)
		return
	var c: Core.Rec = core.cars.get(m.id)
	if c == null:
		return # ядро убрало (тупик): приберёт _tidy
	var want := (c.pos + c.look * c.speed * minf(_since, 0.2)) * S + _right(c)
	var k := 1.0 - exp(-dt * 10.0)
	var from := bike.global_position
	var at := want if from.distance_to(want) > 12.0 else from.lerp(want, k)
	var ground: Variant = bike._ground(Vector3(at.x, from.y, at.z), 3.0)
	at.y = ground if ground != null else from.y
	var yaw := lerp_angle(m.yaw, atan2(-c.look.x, -c.look.z), k)
	bike.steer_now = clampf(-angle_difference(m.yaw, yaw) / maxf(dt, 0.001) * 1.2, -1.0, 1.0)
	m.yaw = yaw
	bike.global_transform = Transform3D(Basis(Vector3.UP, yaw), at)
	bike.speed = c.speed * S
	var night: bool = traffic._night
	if bike.lights != night:
		bike.set_lights(night)


## сбила машина игрока: ездок слетает и становится жителем
func _on_thrown(who: Node, power: float, m: Dictionary) -> void:
	if who != m.figure:
		return
	var bike: Bike = m.bike
	core.remove(m.id)
	bike.puppet = false
	who.queue_free()
	m.figure = null
	var at := bike.global_position + bike.global_basis.x * 1.2
	var people: Node = traffic.game.sys("people")
	var brain: Node = traffic.game.sys("brain")
	var id: int = people.spawn(m.model, at, {keep = true}) if people else 0
	if id == 0:
		m.phase = "gone"
		return
	if brain:
		brain.hold(id)
	people.hit(id, clampf(power * 0.2, 1.0, 10.0), {kind = "player", id = 1}, "carHit")
	people.play(id, "down")
	m.npc = id
	m.phase = "down"
	m.t = 0.0


## игрок стащил с седла: житель встаёт рядом и дальше сам по себе
func _on_pulled(who: Node, at: Vector3, m: Dictionary) -> void:
	if who != m.figure:
		return
	who.queue_free()
	m.figure = null
	core.remove(m.id)
	m.bike.puppet = false
	var people: Node = traffic.game.sys("people")
	if people:
		m.bike.set_meta("victim", people.spawn(m.model, at, {ejected = true}))
	_forget(m)


## лежит, встаёт, кричит, идёт к скутеру, садится
func _fallen(m: Dictionary, dt: float) -> void:
	var bike: Bike = m.bike
	var people: Node = traffic.game.sys("people")
	var npc: Variant = people.get_npc(m.npc) if people else null
	if bike.rider != null: # угнали, пока лежал: дальше житель сам
		_let_go(m)
		_forget(m)
		return
	if m.phase == "gone" or npc == null or npc.hp <= 0:
		return # скутер лежит, пока не приберёт _tidy
	m.t += dt
	match m.phase:
		"down":
			if m.t >= LIE:
				people.play(m.npc, "getup")
				m.phase = "rise"
				m.t = 0.0
		"rise":
			if m.t >= RISE:
				var focus: Node3D = traffic.game.focus()
				if focus:
					people.face(m.npc, focus.global_position)
				people.speak(m.npc, "crash_shout")
				m.phase = "shout"
				m.t = 0.0
		"shout":
			if m.t >= maxf(1.5, people.talking_left(m.npc) + 0.4):
				people.play(m.npc, "")
				people.move_to(m.npc, [bike.global_position])
				m.phase = "walk"
				m.t = 0.0
		"walk":
			var d: Vector3 = bike.global_position - npc.pos
			if Vector2(d.x, d.z).length() < 1.2 or m.t > WALK_MOST:
				_remount(m)


## снова в поток с ближней полосы; занято: попробуем в следующий кадр
func _remount(m: Dictionary) -> void:
	var bike: Bike = m.bike
	var found: Dictionary = G.nearest_link(bike.global_position / S)
	if found.is_empty():
		m.phase = "gone"
		return
	var dir := 1
	var forward := -bike.global_basis.z
	if (G.lane_point(found.link, 1, 0.0)[1] as Vector3).dot(forward) < 0.0 and G.lane_count(found.link, -1) > 0 or G.lane_count(found.link, 1) < 1:
		dir = -1
	var t: float = found.t if dir > 0 else 1.0 - found.t
	var c := core.add(found.link, dir, t * G.links[found.link].len, "moped", G.lane_count(found.link, dir))
	if c == null:
		return
	c.cap = SPEED[0] / 3.6 * Core.M
	c.calm = true
	m.id = c.id
	_let_go(m)
	bike.lying = false
	bike.puppet = true
	m.yaw = bike.global_rotation.y
	_seat(m)
	m.phase = "ride"


func _let_go(m: Dictionary) -> void:
	if m.npc == 0:
		return
	var brain: Node = traffic.game.sys("brain")
	if brain:
		brain.release(m.npc)
	var people: Node = traffic.game.sys("people")
	# угнали на глазах: пусть остаётся прохожим, иначе это он сам садится на скутер
	if people and m.bike.rider == null:
		people.despawn(m.npc)
	elif people and people.get_npc(m.npc):
		people.get_npc(m.npc).keep = false
	m.npc = 0


## далеко и не видно: убрать
func _tidy() -> void:
	for m: Dictionary in _list.duplicate():
		var at: Vector3 = m.bike.global_position / S
		var d: float = traffic._flat(at - traffic._viewer.pos)
		var lost: bool = m.phase == "ride" and not core.cars.has(m.id) or m.phase == "gone"
		if d > traffic.GONE or (d > FAR / S or lost) and not traffic._seen(at):
			_drop(m)
	# брошенные: без ездока, не свой, далеко и не в кадре
	for bike: Variant in _left.duplicate():
		if not is_instance_valid(bike):
			_left.erase(bike)
			continue
		var at: Vector3 = bike.global_position / S
		if bike.rider == null and not bike.has_meta("mine") and traffic._flat(at - traffic._viewer.pos) > FAR / S and not traffic._seen(at):
			_left.erase(bike)
			bike.queue_free()


## больше не наш: скутер остаётся, где стоит (на нём игрок)
func _forget(m: Dictionary) -> void:
	_list.erase(m)
	_left.append(m.bike)


## убрать из потока; скутер под игроком не трогаем
func _drop(m: Dictionary) -> void:
	core.remove(m.id)
	_list.erase(m)
	if not is_instance_valid(m.bike):
		return
	var taken: bool = m.bike.rider != null and m.bike.rider != m.figure
	_let_go(m)
	if not taken:
		m.bike.queue_free()
	else:
		_left.append(m.bike)

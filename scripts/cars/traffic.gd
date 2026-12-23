extends Node3D
## Поток: запись в TrafficCore + замороженная копия машины. Старое: TrafficService, Traffic.client.
## Снаружи метры, внутри ядра studs.

const Core := preload("res://scripts/cars/traffic_core.gd")
const G := preload("res://scripts/cars/road_graph.gd")
const PropStrength := preload("res://scripts/world/prop_strength.gd")
const Night := preload("res://scripts/world/night.gd")
const Quality := preload("res://scripts/world/quality.gd")
const S := U.STUD
const M := Core.M ## studs в метре по старой мерке
const SPAWN_MIN := 70.0 * M
const SPAWN_MAX := 100.0 * M
const GAP := 25.0 * M
const FAR := 130.0 * M
const UNSEEN_DIST := 40.0 * M
const UNSEEN_TIME := 2.0
const MIN_AGE := 15.0
const FAST := 60.0 / 3.6 * M
const RAM := 15.0 / 3.6 * M
const AHEAD := 0.35 ## с: за сколько до удара машина потока становится настоящей
const WALK_NEED := 5.0
const EMPTY_DIST := 60.0 * M
const EMPTY_TIME := 60.0
const EMPTY_MAX := 10
const ROUTE_LIMIT := 180.0
const SOLID := 25.0 ## м: ближе копия твёрдая
const DRIVER_IN := 70.0 ## м
const DRIVER_OUT := 80.0
const JACK := 18.0 ## studs
const WEIGHTS := {sedan = 17, city = 14, coupe = 11, van = 9, truck = 6, taxi = 12, hill_suv = 10, pickup = 9, tiny_car = 12}

var game: Game
var enabled := true
var core := Core.new()
var _views := {} ## id -> Car
var _pool := {} ## вид -> Array[Car]
var _born := {}
var _unseen := {}
var _service := {} ## id -> {target, since, arrived (время или -1)}
var _promoted := {} ## Car -> сколько пустует
var _quiet: Array = [] ## {pos, r, until}
var _spots := {} ## Vector2i -> Array связей
var _clock := 0.0
var _move := 0.0
var _slow := 0.0
var _since := 0.0 ## с прошлого шага ядра
var _people_at := 0.0
var _people: Array = []
var _viewer := {}
var _last_focus := Vector3.INF
var _posts: Array = []
var _shown := {} ## номер столба -> {node, phase, lamps}
var _lamp: Array = [] ## материалы [цвет][горит]
var _night := false
var _map := {} ## id светофора карты -> {node, phase} ({} если лампы нет)


func start() -> void:
	core.rnd.randomize()
	for id in range(1, G.links.size()):
		var l: Dictionary = G.links[id]
		if l.spawn > 0 and l.len > 30:
			var mid: Vector3 = (G.nodes[l.a].pos + G.nodes[l.b].pos) * 0.5
			_spots.get_or_add(_cell(mid), []).append(id)
	_posts = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/road_signals.json"))
	for colour: Color in [Color8(255, 40, 30), Color8(255, 190, 40), Color8(40, 255, 110)]:
		var pair := []
		for on in [false, true]:
			var m := StandardMaterial3D.new()
			m.albedo_color = colour if on else colour.lerp(Color8(20, 20, 20), 0.8)
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			pair.append(m)
		_lamp.append(pair)
	if not game.is_ready:
		await game.started
	set_physics_process(true)


static func _cell(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x / 128.0), floori(at.z / 128.0))


static func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()


# ===== что спрашивают другие =====

func near(pos: Vector3, r: float) -> Array:
	var out := []
	for c: Core.Rec in core.cars.values():
		if _flat(c.pos * S - pos) <= r:
			out.append({id = c.id, pos = c.pos * S, speed = c.speed * S, model = c.model, vel = c.look * c.speed * S})
	return out


func nearest(pos: Vector3, r: float) -> int:
	var best := -1
	for c: Core.Rec in core.cars.values():
		var d := _flat(c.pos * S - pos)
		if d <= r:
			best = c.id
			r = d
	return best


func get_car(id: int) -> Dictionary:
	var c: Core.Rec = core.cars.get(id)
	if c == null:
		return {}
	return {pos = c.pos * S, speed = c.speed * S, model = c.model, arrived = _service.has(id) and _service[id].arrived >= 0.0}


## служебная машина едет к месту с сиреной; -1: не вышло
func dispatch(kind: String, pos: Vector3) -> int:
	if not enabled:
		return -1
	var model := kind if kind in ["police", "fire"] else "van"
	var target := pos / S
	for _i in 20:
		var id := _pick_link(target, 60.0 * M, 110.0 * M)
		if id == 0:
			return -1
		var l: Dictionary = G.links[id]
		var dir := -1 if l.back > 0 and (l.fwd == 0 or randf() < 0.5) else 1
		var c := core.add(id, dir, l.len * 0.5, model)
		if c:
			c.siren = true
			if core.route(c, target):
				_service[c.id] = {target = target, since = _clock, arrived = -1.0}
				_born[c.id] = _clock
				return c.id
			remove(c.id)
	return -1


func retarget(id: int, pos: Vector3) -> bool:
	var c: Core.Rec = core.cars.get(id)
	if c == null or not _service.has(id) or not core.route(c, pos / S):
		return false
	_service[id].target = pos / S
	_service[id].arrived = -1.0
	c.hold = false
	return true


func remove(id: int) -> void:
	core.remove(id)
	_born.erase(id)
	_unseen.erase(id)
	_service.erase(id)
	var car: Car = _views.get(id)
	if car:
		_views.erase(id)
		_drop_driver(car)
		car.extras.set_siren(false)
		remove_child(car)
		_pool.get_or_add(car.kind, []).append(car)


## угонщик-житель: водителя выкинули, машина уезжает на газу
func steal(id: int) -> bool:
	var c: Core.Rec = core.cars.get(id)
	if c == null or _service.has(id):
		return false
	c.panic = 30.0
	return true


## выстрел, удар, взрыв рядом: все давят на газ
func panic_near(pos: Vector3) -> void:
	for c: Core.Rec in core.cars.values():
		if _flat(c.pos - pos / S) < 150.0:
			c.panic = 10.0


## глава: в этом месте поток не появляется seconds секунд; 0 снимает
func quiet(pos: Vector3, radius: float, seconds: float) -> void:
	_quiet = _quiet.filter(func(q: Dictionary) -> bool: return _flat(q.pos - pos / S) >= 1.0)
	if seconds > 0.0:
		_quiet.append({pos = pos / S, r = radius / S, until = _clock + seconds})


func is_quiet(at: Vector3) -> bool:
	return _quiet.any(func(q: Dictionary) -> bool: return _clock < q.until and _flat(at - q.pos) < q.r)


## можно ли жителю начать переход: по фазе или если 4 секунды никто не подъедет
func walk_allowed(phase: String, pos := Vector3.INF) -> bool:
	if phase != "":
		return Core.walk(_clock) >= WALK_NEED
	for c: Core.Rec in core.cars.values():
		var vel := c.look * c.speed
		var v2 := vel.x * vel.x + vel.z * vel.z
		if v2 <= 1.0:
			continue
		var d := pos / S - c.pos
		var k := clampf((d.x * vel.x + d.z * vel.z) / v2, 0.0, 4.0)
		if _flat(d - vel * k) < 10.0:
			return false
	return true


func ask(pos: Vector3) -> Dictionary:
	var id := nearest(pos, JACK * S)
	var enter := game.sys("enter")
	if id < 0 or enter == null or not enter.can_start(core.cars[id].speed, true):
		return {}
	return {dist = _flat(core.cars[id].pos * S - pos), text = "Угнать машину", call = func() -> void:
		var car := promote(id)
		if car:
			enter.enter(car)}


# ===== копии и настоящие машины =====

func _view(c: Core.Rec) -> Car:
	var car: Car = _views.get(c.id)
	if car:
		return car
	var free: Array = _pool.get(c.model, [])
	car = free.pop_back() if not free.is_empty() else Car.create(c.model)
	car.freeze = true
	car.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	car.collision_layer = 0
	car.collision_mask = 0
	car.driver = "traffic"
	car.transform = Transform3D(Basis.looking_at(c.look), c.pos * S + Vector3(0, car.height, 0))
	add_child(car)
	car.reset_physics_interpolation()
	car.extras.set_lights(false)
	car.extras.set_siren(c.siren)
	_views[c.id] = car
	return car


func _drop_driver(car: Car) -> void:
	var people := game.sys("people")
	if people and car.driver.is_valid_int():
		people.despawn(int(car.driver))
	car.driver = "traffic"


func _seat_driver(car: Car) -> void:
	var people := game.sys("people")
	if people and not car.driver.is_valid_int():
		var was := car.driver
		if people.seat(0, car) == 0:
			car.driver = was


## настоящая машина на том же месте, того же цвета, с тем же водителем и скоростью
func promote(id: int) -> Car:
	var c: Core.Rec = core.cars.get(id)
	var cars := game.sys("cars")
	if c == null or cars == null:
		return null
	var car := _view(c)
	_seat_driver(car)
	if car.driver == "traffic":
		car.driver = ""
	_views.erase(id)
	remove(id)
	remove_child(car)
	cars.add_child(car)
	cars.all.append(car)
	car.collision_layer = 1
	car.collision_mask = 1
	car.freeze = false
	car.linear_velocity = car.global_basis * Vector3(0, 0, -c.speed * S)
	car.coast = 2.0
	car.reset_physics_interpolation()
	_promoted[car] = 0.0
	# водитель-житель сам не тормозит: через полторы секунды ручник
	var instance := car.get_instance_id()
	get_tree().create_timer(1.5).timeout.connect(func() -> void:
		var left := instance_from_id(instance) as Car
		if left and left.driver.is_valid_int():
			left.handbrake = true)
	return car


func _clean_promoted(dt: float) -> void:
	var cars := game.sys("cars")
	var empty: Array = []
	for car: Variant in _promoted.keys():
		if not is_instance_valid(car) or not cars.all.has(car):
			_promoted.erase(car)
			continue
		if car.driver == "player" or _flat(car.global_position / S - _viewer.pos) < EMPTY_DIST:
			_promoted[car] = 0.0
			continue
		_promoted[car] += dt
		empty.append(car)
	empty.sort_custom(func(a: Car, b: Car) -> bool: return _promoted[a] > _promoted[b])
	for i in empty.size():
		var car: Car = empty[i]
		if _promoted[car] > EMPTY_TIME or i < empty.size() - EMPTY_MAX:
			_promoted.erase(car)
			_drop_driver(car)
			cars.remove(car)


# ===== появление и уборка =====

func _pick_link(at: Vector3, a: float, b: float) -> int:
	var list := []
	var total := 0.0
	var reach := ceili(b / 128.0)
	var cell := _cell(at)
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			for id: int in _spots.get(cell + Vector2i(dx, dz), []):
				var l: Dictionary = G.links[id]
				var d := _flat((G.nodes[l.a].pos + G.nodes[l.b].pos) * 0.5 - at)
				if d >= a and d <= b:
					list.append(id)
					total += l.spawn
	var x := randf() * total
	for id: int in list:
		x -= G.links[id].spawn
		if x <= 0.0:
			return id
	return 0


static func pick_model(x: float, narrow: bool) -> String:
	var total := 0.0
	for w: int in WEIGHTS.values():
		total += w
	x *= total
	for model: String in WEIGHTS:
		x -= WEIGHTS[model]
		if x <= 0.0:
			return "sedan" if model == "truck" and narrow else model
	return "sedan"


func _in_view(p: Vector3) -> bool:
	var d: Vector3 = p - _viewer.pos
	return _flat(d) <= 1.0 or d.normalized().dot(_viewer.look) >= cos(deg_to_rad(55.0))


## в кадре и луч свободен
func _seen(p: Vector3) -> bool:
	if not _in_view(p):
		return false
	var q := PhysicsRayQueryParameters3D.create((_viewer.pos + Vector3(0, 4, 0)) * S, (p + Vector3(0, 3, 0)) * S)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _try_spawn() -> void:
	var ordinary := core.cars.size() - _service.size()
	if ordinary >= int(Quality.value("traffic")):
		return
	for _i in 8:
		var id := _pick_link(_viewer.pos, SPAWN_MIN, SPAWN_MAX)
		if id == 0:
			continue
		var l: Dictionary = G.links[id]
		# чаще навстречу игроку, иначе машины разъезжаются и их никто не видит
		var toward := 1 if _flat(G.nodes[l.b].pos - _viewer.pos) < _flat(G.nodes[l.a].pos - _viewer.pos) else -1
		var dir := toward if randf() < 0.75 else -toward
		if G.lane_count(id, dir) < 1:
			dir = -dir
		var s: float = randf() * l.len
		var p: Vector3 = G.lane_point(id, dir, s / l.len)[0]
		# быстро едущему ставим впереди
		if _flat(_viewer.vel) > FAST and (p - _viewer.pos).dot(_viewer.vel) <= 0.0:
			continue
		if _flat(p - _viewer.pos) < SPAWN_MIN or (_flat(p - _viewer.pos) < SPAWN_MAX and _seen(p)):
			continue
		if is_quiet(p) or nearest(p * S, GAP * S) >= 0:
			continue
		var c := core.add(id, dir, s, pick_model(randf(), int(l.flags) % 2 == 1), randi_range(1, maxi(G.lane_count(id, dir), 1)))
		if c:
			c.speed = Core.SPEEDS[l.speed] * 0.7
			_born[c.id] = _clock
			if _flat(_viewer.pos - c.pos) < SPAWN_MAX * 1.2:
				core.route(c, _viewer.pos) # проедет мимо игрока, дальше свободно
			return


func _remove_old(dt: float) -> void:
	for id: int in core.cars.keys():
		var c: Core.Rec = core.cars[id]
		if _service.has(id):
			var call_: Dictionary = _service[id]
			if call_.arrived < 0.0 and _flat(c.pos - call_.target) < 45.0:
				call_.arrived = _clock
				c.hold = true
			if (_clock - call_.arrived < 90.0) if call_.arrived >= 0.0 else (_clock - call_.since < ROUTE_LIMIT):
				continue
			c.siren = false
			c.hold = false
			_service.erase(id)
		var d := _flat(c.pos - _viewer.pos)
		var visible_ := _in_view(c.pos)
		_unseen[id] = 0.0 if visible_ else _unseen.get(id, 0.0) + dt
		var old: bool = _clock - _born.get(id, _clock) >= MIN_AGE
		if d > FAR or (old and d > UNSEEN_DIST and _unseen[id] >= UNSEEN_TIME) or (not visible_ and is_quiet(c.pos)):
			remove(id)
	# машина могла уйти из затора внутри core.step: убираем её копию
	for id: int in _views.keys():
		if not core.cars.has(id):
			remove(id)


# ===== кадр =====

func _look_around(dt: float) -> bool:
	var focus := game.focus()
	if focus == null:
		return false
	var at := focus.global_position / S
	var camera := get_viewport().get_camera_3d()
	var vel := (at - _last_focus) / dt if _last_focus != Vector3.INF and dt > 0 else Vector3.ZERO
	_last_focus = at
	_viewer = {pos = at, vel = vel, look = -camera.global_basis.z if camera else Vector3.FORWARD}
	return true


func _obstacles() -> Array:
	var out := []
	var enter := game.sys("enter")
	var cars := game.sys("cars")
	if enter == null or enter.car_of_player() == null:
		out.append({pos = _viewer.pos, r = 1.5})
	if cars:
		for car: Car in cars.all:
			out.append({pos = car.global_position / S, r = 5.0})
	var people := game.sys("people")
	if people and _clock - _people_at >= 0.2:
		_people_at = _clock
		_people = []
		for n: Variant in people.near(_viewer.pos * S, 450.0 * S):
			if n.ride == null:
				_people.append({pos = n.pos / S, r = 1.2})
	out.append_array(_people)
	return out


## кого таранит машина игрока: окажется в прямоугольнике за 0.35 с и сближение быстрее 15 км/ч
func rammed(pos: Vector3, look: Vector3, vel: Vector3) -> Array:
	var out := []
	for c: Core.Rec in core.cars.values():
		var d := c.pos - pos
		var dist := _flat(d)
		var v := vel - c.look * c.speed
		if dist > 0.1 and dist < 120.0 and (v.x * d.x + v.z * d.z) / dist > RAM:
			for step in 8:
				var at := d - v * (AHEAD * step / 7.0)
				if absf(at.x * look.x + at.z * look.z) < 19.0 and absf(at.x * look.z - at.z * look.x) < 13.5:
					out.append(c.id)
					break
	return out


func _physics_process(dt: float) -> void:
	if not game.is_ready or not _look_around(dt):
		return
	_clock += dt
	_move += dt
	_slow += dt
	_since += dt
	var enter := game.sys("enter")
	var mine: Car = enter.car_of_player() if enter else null
	if mine:
		for id: int in rammed(mine.global_position / S, -mine.global_basis.z, mine.linear_velocity / S):
			promote(id)
	if _move >= 0.05:
		core.step(minf(_move, 0.2), _clock, _obstacles())
		_move = 0.0
		_since = 0.0
	if _slow >= 0.5:
		var night := game.sys("night")
		_night = night != null and Night.dark(night.hour) > 0.5
		if enabled:
			_remove_old(_slow)
			_try_spawn()
		else:
			for id: int in core.cars.keys():
				remove(id)
		if game.sys("cars"):
			_clean_promoted(_slow)
		_build_posts()
		_find_map_lamps()
		_headlights()
		_slow = 0.0
	_show(dt)
	_light()


func _show(dt: float) -> void:
	var k := 1.0 - exp(-dt * 12.0)
	for c: Core.Rec in core.cars.values():
		var car := _view(c)
		var target := (c.pos + c.look * c.speed * minf(_since, 0.2)) * S + Vector3(0, car.height, 0)
		var from := car.global_position
		var at := target if from.distance_to(target) > 40.0 * S else from.lerp(target, k)
		var yaw := lerp_angle(car.global_rotation.y, atan2(-c.look.x, -c.look.z), k)
		car.global_transform = Transform3D(Basis(Vector3.UP, yaw), at)
		car.linear_velocity = c.look * c.speed * S
		car.speed = c.speed * S
		car.handbrake = c.speed < 1.0 or c.state in ["Light", "Yield"]
		var d := _flat(at - _viewer.pos * S)
		car.collision_layer = 1 if d < SOLID else 0
		if d < DRIVER_IN:
			_seat_driver(car)
		elif d > DRIVER_OUT:
			_drop_driver(car)
		if d < 60.0:
			for tag: String in car.wheels:
				var w: Dictionary = car.wheels[tag]
				w.spin = fposmod(w.get("spin", 0.0) - car.speed * dt / w.radius, TAU)
				car.set_wheel(tag, 0.0, 0.0, w.spin)


## ночью фары у четырёх ближних копий
func _headlights() -> void:
	var list := _views.values()
	list.sort_custom(func(a: Car, b: Car) -> bool:
		return a.global_position.distance_squared_to(_viewer.pos * S) < b.global_position.distance_squared_to(_viewer.pos * S))
	for i in list.size():
		list[i].extras.set_lights(_night and i < 4)


## у светофоров карты одна зелёная лампа: кладём поверх свою и гасим по фазе.
## city.take сразу с give_back: только узнать, где она, город не меняется
func _find_map_lamps() -> void:
	var props := game.sys("props")
	var city := game.sys("city")
	if props == null or city == null:
		return
	var built := 0
	for rec: Dictionary in props.near(_viewer.pos * S, 100.0):
		if rec.kind != "traffic_light" or _map.has(rec.id):
			continue
		var at := Vector2(rec.pos.x, rec.pos.z) / S
		var reach: float = PropStrength.KINDS.traffic_light.reach
		var others: Array = props._around(at, reach * 2.0)
		var taken: Array = city.take(rec.pos, reach * S, func(p: Vector3) -> bool:
			var best: Variant = PropStrength.owner(Vector2(p.x, p.z) / S, others)
			return best != null and best.id == rec.id)
		city.give_back(taken)
		if taken.is_empty():
			continue # кусок города ещё не загружен
		var lamp := {}
		var housing := Vector3.INF
		for d: Dictionary in taken:
			if d.has("solid"):
				continue
			var colour: Color = (d.color as Color).linear_to_srgb()
			if colour.g > colour.r * 1.5:
				lamp = d
			elif colour.r < 0.3:
				housing = d.xform.origin
		if lamp.is_empty():
			_map[rec.id] = {}
			continue
		var out: Vector3 = lamp.xform.origin - (housing if housing != Vector3.INF else rec.pos)
		out.y = 0
		var mi := MeshInstance3D.new()
		mi.mesh = lamp.mesh
		mi.transform = lamp.xform
		mi.position += out.normalized() * 0.08 * S
		mi.visibility_range_end = 150.0
		add_child(mi)
		var look := Vector3(-sin(rec.yaw), 0, -cos(rec.yaw))
		var link: Dictionary = G.nearest_link(rec.pos / S + look * 10.0)
		var phase := "NS"
		if not link.is_empty():
			var l: Dictionary = G.links[link.link]
			var along: Vector3 = G.nodes[l.b].pos - G.nodes[l.a].pos
			phase = "NS" if absf(along.z) >= absf(along.x) else "EW"
		_map[rec.id] = {node = mi, phase = phase}
		built += 1
		if built >= 2: # не всё в один кадр
			return


# ===== светофоры: свои столбы там, где в карте нет моделей =====

func _part(parent: Node3D, size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size * S
	mi.mesh = box
	mi.material_override = material
	mi.position = at * S
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 150.0
	parent.add_child(mi)
	return mi


func _build_posts() -> void:
	var want := []
	for i in _posts.size():
		var d := Vector2(_posts[i][0] - _viewer.pos.x, _posts[i][1] - _viewer.pos.z).length()
		if d <= 150.0 / S:
			want.append([d, i])
	want.sort()
	var keep := {}
	for w: Array in want.slice(0, 12):
		var i: int = w[1]
		keep[i] = true
		if _shown.has(i):
			continue
		var r: Array = _posts[i]
		var node := Node3D.new()
		node.position = Vector3(r[0], 0.6, r[1]) * S
		node.rotation.y = r[2]
		add_child(node)
		var dark := StandardMaterial3D.new()
		dark.albedo_color = Color8(48, 50, 54)
		_part(node, Vector3(0.6, 14, 0.6), Vector3(0, 7, 0), dark)
		_part(node, Vector3(1.4, 3.8, 1), Vector3(0, 15, 0), dark)
		var lamps := []
		for k in 3:
			lamps.append(_part(node, Vector3(0.9, 0.9, 0.1), Vector3(0, 15 + (1 - k) * 1.15, -0.55), _lamp[k][0]))
		_shown[i] = {node = node, phase = r[3], lamps = lamps}
	for i: int in _shown.keys():
		if not keep.has(i):
			_shown[i].node.queue_free()
			_shown.erase(i)


func _light() -> void:
	var props := game.sys("props")
	for id: int in _map:
		var m: Dictionary = _map[id]
		if m.is_empty():
			continue
		(m.node as MeshInstance3D).visible = not (props and props._down.has(id)) # сбитый уехал вместе с лампой
		(m.node as MeshInstance3D).material_override = _lamp[2][1 if Core.light(m.phase, _clock) == "green" else 0]
	for s: Dictionary in _shown.values():
		var now: int = {red = 0, yellow = 1, green = 2}[Core.light(s.phase, _clock)]
		for k in 3:
			(s.lamps[k] as MeshInstance3D).material_override = _lamp[k][1 if k == now else 0]

extends Node
## Кто ведёт чужие машины главы: гонится за игроком, едет по готовому маршруту, участвует в гонке. Старое: server/Story/Pilot.

const Logic := preload("res://scripts/game/drive_logic.gd")
# числа, которые можно крутить
const PATIENCE := 1.0 ## с: столько упирается, потом сдаёт назад
const GRIP := 30.0 ## повороты маршрута: больше - быстрее в повороте
const BRAKE := 38.0 ## studs/с²: насколько рано тормозит перед поворотом
const SLOWEST := 34.0 ## studs/с в самом крутом повороте
const FLANK := 11.0 ## studs: чёрные заходят на столько сбоку от такси
const CUT := 26.0 ## studs перед носом: туда подрезают
const CROWD := 34.0 ## studs: ближе вторая машина к стоящему такси не лезет

var game: Game
var cars: Object ## story_cars.gd
var graph: Object ## scripts/cars/road_graph.gd (порт S2)
var drivers := {}


static func load_graph() -> Object:
	var path := "res://scripts/cars/road_graph.gd"
	return load(path).new() if ResourceLoader.exists(path) else null


func hunt(name_: String, speed: float) -> void:
	_add(name_, "hunt", speed)


## готовый маршрут (studs): lead один раз, потом loop по кругу без конца. После удара возвращается на него же
func track(name_: String, speed: float, lead: Array, loop: Array) -> void:
	_add(name_, "track", speed)
	var d: Dictionary = drivers[name_]
	d.ring = lead + loop
	d.lead = lead.size()
	var car: Object = cars.get_car(name_)
	d.at = nearest_on(d.ring, car.global_position / U.STUD, 0, d.ring.size(), d.lead) if car else 0


## номер ближайшей точки маршрута среди count, начиная с from; за концом снова начало кольца
static func nearest_on(ring: Array, pos: Vector3, from: int, count: int, lead: int) -> int:
	var best := from
	var near := INF
	for i in count:
		var k := wrap_on(from + i, ring.size(), lead)
		var far := Vector2(ring[k].x - pos.x, ring[k].z - pos.z).length_squared()
		if far < near:
			near = far
			best = k
	return best


static func wrap_on(i: int, size: int, lead: int) -> int:
	return i if i < size else lead + (i - size) % (size - lead)


## с какой скоростью (studs/с) здесь ехать, чтобы вписаться в повороты впереди: тормозит заранее
static func track_speed(ring: Array, at: int, lead: int, speed: float) -> float:
	var out := speed
	var way := 0.0
	for i in 16:
		var a: Vector3 = ring[wrap_on(at + i, ring.size(), lead)]
		var b: Vector3 = ring[wrap_on(at + i + 1, ring.size(), lead)]
		var c: Vector3 = ring[wrap_on(at + i + 2, ring.size(), lead)]
		var turn := absf(Vector2(b.x - a.x, b.z - a.z).angle_to(Vector2(c.x - b.x, c.z - b.z)))
		if turn > 0.05:
			var limit := maxf(SLOWEST, sqrt(GRIP * a.distance_to(b) / turn))
			out = minf(out, sqrt(limit * limit + 2.0 * BRAKE * way))
		way += a.distance_to(b)
	return out


## гонка: ехать по кольцу точек (studs), пока не остановят
func race(name_: String, speed: float, ring: Array) -> void:
	_add(name_, "race", speed)
	drivers[name_].ring = ring


func drop(name_: String) -> void:
	drivers.erase(name_)


func stop(name_: String) -> void:
	_add(name_, "stop", 0.0)


func clear() -> void:
	drivers.clear()


func _add(name_: String, mode: String, speed: float) -> void:
	drivers[name_] = {mode = mode, speed = speed, points = [], routed = 0.0, stuck = Logic.new_state(),
		flipped = 0.0, burst = 0.0, ring = [], at = 0, lead = 0, keep = 0.0, catch = true, spot = Vector3.ZERO, sees = false}


## где сейчас игрок: [позиция (studs), взгляд]
func _target() -> Array:
	var node := game.focus()
	var taxi: Object = cars.get_car("taxi")
	if taxi and taxi.global_position.distance_to(node.global_position) < 12.0 * U.STUD:
		node = taxi
	return [node.global_position / U.STUD, -node.global_basis.z]


## место на дороге у pos лицом по ходу toward
func on_road(pos: Vector3, toward: Vector3) -> Dictionary:
	if graph == null:
		return {}
	var near: Dictionary = graph.nearest_link(pos)
	if near.is_empty():
		return {}
	var l: Variant = graph.links[near.link]
	var a: Vector3 = graph.nodes[l.a].pos
	var b: Vector3 = graph.nodes[l.b].pos
	var dir := Logic.heading(graph, near.link, toward)
	var from := a if dir > 0 else b
	var to := b if dir > 0 else a
	var t := clampf((pos - from).dot(to - from) / (to - from).length_squared(), 0.05, 0.95)
	var lane: Array = graph.lane_point(near.link, dir, t)
	return {pos = lane[0], yaw = atan2(-lane[1].x, -lane[1].z)}


## менять на ходу: скорость, на каком расстоянии держаться (0: таранить), догонять ли отставшим
func tune(name_: String, speed: float, keep := 0.0, catch := true) -> void:
	if drivers.has(name_):
		drivers[name_].speed = speed
		drivers[name_].keep = keep
		drivers[name_].catch = catch


## после удара: рывок дальше по своему маршруту, а не толкотня на месте
func startle(name_: String) -> void:
	if drivers.has(name_):
		drivers[name_].burst = 2.6
		drivers[name_].points = []
		drivers[name_].stuck = Logic.new_state()


## полиция: едет к месту spot (studs), где видела игрока; видит сейчас: гонится за ним
func police(name_: String, speed: float, spot: Vector3, sees: bool) -> void:
	if not drivers.has(name_) or drivers[name_].mode != "police":
		_add(name_, "police", speed)
	drivers[name_].speed = speed
	drivers[name_].spot = spot
	drivers[name_].sees = sees


## видно ли место игроку: переставлять машины можно только там, где не видно
func seen(pos: Vector3) -> bool:
	var cam: Camera3D = cars.get_viewport().get_camera_3d() if cars.is_inside_tree() else null
	if cam == null or cam.global_position.distance_to(pos * U.STUD) > 160.0:
		return false
	return cam.is_position_in_frustum(pos * U.STUD + Vector3.UP)


## сколько можно ехать до поворота (studs/с): тормозим заранее, а не в стене
static func corner(pos: Vector3, points: Array, speed: float) -> float:
	var out := speed
	var from := pos
	var way := 0.0
	for i in mini(points.size() - 1, 3):
		var a: Vector3 = points[i] - from
		var b: Vector3 = points[i + 1] - points[i]
		way += a.length()
		if a.length() > 4.0 and b.length() > 4.0:
			var turn := absf(Vector2(a.x, a.z).angle_to(Vector2(b.x, b.z)))
			if turn > 0.35:
				var slow := lerpf(80.0, 34.0, clampf((turn - 0.35) / 1.2, 0.0, 1.0))
				out = minf(out, sqrt(slow * slow + 2.0 * 45.0 * maxf(0.0, way - 14.0)))
		from = points[i]
	return out


## объезд: насколько взять вбок (studs), если впереди медленная машина
static func dodge(car: Node3D, all: Array, skip: Object, speed: float, jams := 0) -> float:
	var reach := clampf(speed * 0.9, 25.0, 110.0)
	var best := 0.0
	var near := reach
	for o: Object in all:
		if o == car or o == skip or not is_instance_valid(o):
			continue
		var d: Vector3 = o.global_position - car.global_position
		if d.length_squared() > reach * reach * U.STUD * U.STUD:
			continue
		var r := car.global_basis.inverse() * d / U.STUD
		if r.z > -8.0 or -r.z > near or absf(r.x) > 8.5:
			continue
		if -o.linear_velocity.dot(car.global_basis.z) / U.STUD > speed - 6.0:
			continue
		near = -r.z
		best = r.x + (-11.0 if (r.x > -2.0) == (jams % 2 == 0) else 11.0) # чаще слева, как при обгоне; не вышло - справа
	return best


## съехала с дороги и до цели не проехать по прямой: сначала обратно на дорогу. null - прямо можно
static func detour(car: Node3D, roads: Variant, goal: Vector3) -> Variant:
	var pos := car.global_position / U.STUD
	var near: Dictionary = roads.nearest_link(pos)
	if near.is_empty() or near.dist < 26.0:
		return null
	var q := PhysicsRayQueryParameters3D.create(car.global_position + Vector3.UP * 0.7, goal * U.STUD + Vector3.UP * 0.7, Layers.CITY | Layers.PROPS)
	var hit: Dictionary = car.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return null
	var l: Dictionary = roads.links[near.link]
	return roads.nodes[l.a].pos.lerp(roads.nodes[l.b].pos, near.t)


func _back_on_road(name_: String, d: Dictionary, place: Dictionary) -> void:
	if place.is_empty() or seen(place.pos):
		return
	cars.move(name_, place)
	d.flipped = 0.0
	d.stuck = Logic.new_state()
	d.points = []


func step(name_: String, d: Dictionary, dt: float) -> void:
	var car: Object = cars.get_car(name_)
	if car == null or car.freeze and d.mode != "stop":
		return
	if cars.broken(name_) or d.mode == "stop" or graph == null:
		car.driver = "" # ручник, пока не встанет
		return
	car.driver = "story"
	var pos: Vector3 = car.global_position / U.STUD
	var look: Vector3 = -car.global_basis.z
	var target: Array = _target()
	var at: Vector3 = target[0]
	var away := Vector2(at.x - pos.x, at.z - pos.z).length()
	var hunting: bool = d.mode in ["hunt", "police"]
	if d.mode == "police" and not d.sees:
		at = d.spot
	var hidden := not seen(pos)
	# перевернулась: на колёса; отстала или застряла: тихо на дорогу, пока игрок не видит
	d.flipped = d.flipped + dt if car.global_basis.y.y < 0.3 else 0.0
	if d.flipped > 2.5 and not hidden:
		d.flipped = 0.0
		if car.has_method("flip"):
			car.flip()
	elif hidden and (d.flipped > 1.5 or d.stuck.jams >= 2):
		_back_on_road(name_, d, _on_track(d) if d.mode == "track" else on_road(pos, look))
		return
	elif d.mode == "hunt" and d.catch and hidden and away > Logic.LOST:
		var flat := Vector3(target[1].x, 0, target[1].z).normalized()
		_back_on_road(name_, d, on_road(at - flat * 150.0, target[1]))
		return
	var goal := at
	var near := Vector2(at.x - pos.x, at.z - pos.z).length()
	if hunting:
		if near < Logic.NEAR:
			d.points = []
		else:
			d.routed -= dt
			if d.routed <= 0 or d.points.is_empty():
				d.routed = 1.0
				d.points = Logic.route(graph, pos, look, at)
			while d.points.size() > 1 and Logic.passed(pos, look, d.points[0]):
				d.points.pop_front()
			goal = d.points[0] if not d.points.is_empty() else at
		if near < Logic.NEAR * 1.5 and (d.mode == "hunt" or d.sees):
			goal = _flank(name_, pos, at)
	elif d.mode == "track":
		d.at = nearest_on(d.ring, pos, d.at, 14, d.lead)
		var ahead := clampi(int(car.linear_velocity.length() / U.STUD * 0.5 / 32.0) + 1, 1, 3) # точка раз в 9 м
		d.points = []
		for i in 3:
			d.points.append(d.ring[wrap_on(d.at + ahead + i, d.ring.size(), d.lead)])
		goal = d.points[0]
	elif d.mode == "race":
		while not d.points.is_empty() and (Logic.passed(pos, look, d.points[0]) or Vector2(d.points[0].x - pos.x, d.points[0].z - pos.z).length() < 26.0):
			d.points.pop_front()
		if d.points.is_empty(): # старт или сбился: ближайшая точка впереди
			var best := INF
			for i: int in d.ring.size():
				var far: float = pos.distance_to(d.ring[i])
				if far < best and (d.ring[i] - pos).dot(look) > 0.0:
					best = far
					d.at = i
		while d.points.size() < 5:
			d.points.append(d.ring[d.at % d.ring.size()])
			d.at += 1
		goal = d.points[0]
	var out_of: Variant = detour(car, graph, goal)
	if out_of != null:
		goal = out_of
	var speed: float = track_speed(d.ring, d.at, d.lead, d.speed) if d.mode == "track" else corner(pos, d.points, d.speed)
	if hunting and _crowded(name_, pos, at): # другая уже у такси: ждёт сзади, а не лезет в кучу
		car.control(-0.5 if car.speed / U.STUD > 6.0 else 0.0, 0.0, car.speed / U.STUD <= 6.0)
		return
	if d.keep > 0.0 and away < d.keep + 25.0: # держится сзади, пока таранит другая
		speed = minf(speed, maxf(10.0, _speed_of_taxi() - (8.0 if away < d.keep else 0.0)))
	if d.mode == "police" and not d.sees and near < 30.0: # приехала, где видела: осматривается
		speed = 14.0
	var rel: Vector3 = car.global_transform.affine_inverse() * (goal * U.STUD) / U.STUD
	var system: Object = cars.game.sys("registry") if cars.get("game") else null
	if system and rel.z < -14.0 and d.mode != "race":
		var side := dodge(car, system.all().map(func(e: Dictionary) -> Object: return e.car), cars.get_car("taxi"), car.speed / U.STUD, d.stuck.jams)
		if side != 0.0:
			rel = Vector3(side, 0, -maxf(20.0, absf(car.speed / U.STUD) * 0.5))
	var was: int = d.stuck.jams
	var out := Logic.maneuver(d.stuck, rel.x, rel.z, car.speed / U.STUD, speed, car.linear_velocity.length() / U.STUD, dt, PATIENCE)
	if d.stuck.jams > was: # после заднего хода маршрут заново
		d.points = []
	car.control(out[0], out[1], false)
	if d.stuck.back <= 0.0 and car.global_basis.y.y > 0.8:
		_assist(car, rel, speed, 16.0 if d.burst > 0.0 else 5.0)
	d.burst -= dt


## место на маршруте чуть впереди: сюда машину ставят, только когда игрок не видит
func _on_track(d: Dictionary) -> Dictionary:
	var a: Vector3 = d.ring[wrap_on(d.at + 1, d.ring.size(), d.lead)]
	var b: Vector3 = d.ring[wrap_on(d.at + 2, d.ring.size(), d.lead)]
	return {pos = a, yaw = atan2(a.x - b.x, a.z - b.z)}


## заходит сбоку: сзади целится рядом с дверью со своей стороны, поравнялась: подрезает к носу
func _flank(name_: String, pos: Vector3, at: Vector3) -> Vector3:
	var taxi: Object = cars.get_car("taxi")
	if taxi == null or taxi.linear_velocity.length() < 3.0:
		return at
	var n := 0
	for other: String in drivers:
		if other == name_:
			break
		n += 1
	var side := 1.0 if n % 2 == 0 else -1.0
	var fwd: Vector3 = -taxi.global_basis.z
	var right: Vector3 = taxi.global_basis.x
	var along := (pos - at).dot(fwd)
	return at + fwd * CUT if along > -4.0 else at + right * side * FLANK + fwd * 14.0


## такси почти стоит, и рядом уже есть другая машина ближе этой
func _crowded(name_: String, pos: Vector3, at: Vector3) -> bool:
	var mine := pos.distance_to(at)
	if mine > CROWD or _speed_of_taxi() > 10.0:
		return false
	for other: String in drivers:
		var car: Object = cars.get_car(other)
		if other != name_ and car and not cars.broken(other) and drivers[other].mode in ["hunt", "police"] and (car.global_position / U.STUD).distance_to(at) < mine:
			return true
	return false


## после удара машина сюжета быстро выравнивается и набирает ход: иначе погоня превращается в толкучку
static func _assist(car: Object, rel: Vector3, speed: float, push: float) -> void:
	var real: float = car.linear_velocity.length() / U.STUD
	var angle := atan2(rel.x, -rel.z)
	var rate := clampf(real / 22.0, 0.55, 1.7)
	var spin := -clampf(angle * 2.0, -rate, rate) if absf(angle) > 0.35 else 0.0
	var help := absf(angle) < 0.9 and car.speed / U.STUD < speed * 0.85
	car.assist(-car.global_basis.z * push if help else Vector3.ZERO, spin)


func _speed_of_taxi() -> float:
	var taxi: Object = cars.get_car("taxi")
	return taxi.linear_velocity.length() / U.STUD if taxi else 0.0


func _init() -> void:
	process_physics_priority = -5 # до машин: assist после них каждый шаг стирал толчок пружин и мотора


func _physics_process(dt: float) -> void:
	for name_: String in drivers:
		step(name_, drivers[name_], dt)

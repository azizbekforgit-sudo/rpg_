extends Node
## Кто ведёт чужие машины главы: гонится за игроком, едет по готовому маршруту, участвует в гонке. Старое: server/Story/Pilot.

const Logic := preload("res://scripts/game/drive_logic.gd")
# числа, которые можно крутить
const PATIENCE := 1.0 ## с: столько упирается, потом сдаёт назад
const PATIENCE_WALL := 0.35 ## с: то же, если перед носом стена или столб
const LOOK_EVERY := 0.08 ## с: как часто водитель «смотрит» по сторонам
const LOOK_TIME := 0.9 ## с: на столько вперёд видит препятствие
const LOOK_SIDES := [0.0, 0.14, -0.14, 0.3, -0.3, 0.52, -0.52, 0.85, -0.85, 1.25, -1.25] ## рад: куда пробует свернуть
const STOPS := 9.0 ## м/с²: как тормозит перед препятствием, которое не объехать
const LEAD := 0.8 ## с: преследователь целится туда, где такси будет через столько
const GRIP := 30.0 ## повороты маршрута: больше - быстрее в повороте
const BRAKE := 28.0 ## studs/с²: насколько рано тормозит перед поворотом (сама машина может около 31)
const SLOWEST := 34.0 ## studs/с в самом крутом повороте
const FLANK := 11.0 ## studs: чёрные заходят на столько сбоку от такси
const CUT := 26.0 ## studs перед носом: туда подрезают
const CROWD := 34.0 ## studs: ближе вторая машина к стоящему такси не лезет
const VACANT := 6.0 ## м: ближе к другой машине на дорогу не ставим
const MOVED := 45.0 ## studs: уехала на столько - значит, не застряла
const IDLE_HIDDEN := 4.0 ## с на одном месте: переставить, если игрок не видит
const IDLE_SEEN := 10.0 ## с: переставить и на виду, но только далеко
const IDLE_FAR := 160.0 ## studs: это далеко
const IDLE_LAST := 16.0 ## с: переставить в любом случае
const JUMP_AGAIN := 15.0 ## с: отставшую переставляем к игроку не чаще
const RETRY := 0.5 ## с: место было занято или на виду, проверить снова
const IDLE_NEAR := 35.0 ## studs: ближе к игроку не трогаем: она толкается с ним

var game: Game
var cars: Object ## story_cars.gd
var graph: Object ## scripts/cars/road_graph.gd (порт S2)
var drivers := {}


static func load_graph() -> Object:
	var path := "res://scripts/cars/road_graph.gd"
	return load(path).new() if ResourceLoader.exists(path) else null


func hunt(name_: String, speed: float) -> void:
	_add(name_, "hunt", speed)


## готовый маршрут (studs): lead один раз, потом loop по кругу без конца. После удара возвращается на него же.
## edges: насколько можно отойти от линии влево (минус) и вправо при объезде, чтобы не выехать на тротуар
func track(name_: String, speed: float, lead: Array, loop: Array, edges := Vector2(-INF, INF)) -> void:
	_add(name_, "track", speed)
	var d: Dictionary = drivers[name_]
	d.ring = lead + loop
	d.lead = lead.size()
	d.edges = edges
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


func drop(name_: String) -> void:
	drivers.erase(name_)


func stop(name_: String) -> void:
	_add(name_, "stop", 0.0)


func clear() -> void:
	drivers.clear()


func _add(name_: String, mode: String, speed: float) -> void:
	drivers[name_] = {mode = mode, speed = speed, points = [], routed = 0.0, stuck = Logic.new_state(),
		flipped = 0.0, burst = 0.0, ring = [], at = 0, lead = 0, edges = Vector2(-INF, INF), keep = 0.0, catch = true, spot = Vector3.ZERO, sees = false,
		idle = 0.0, idle_at = Vector3.INF, retry = 0.0, look = 0.0, turn = 0.0, free = INF, wall = INF, escape = 0.0, exit_to = Vector3.ZERO, jumped = 0.0, slot = null}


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


## своё место у машины игрока, м: x вправо, y вперёд (погоня вне миссий, pursuit.gd); null: заходит сбоку сама
func slot(name_: String, place: Variant) -> void:
	if drivers.has(name_):
		drivers[name_].slot = place


## видно ли место игроку: переставлять машины можно только там, где не видно
func seen(pos: Vector3) -> bool:
	var cam: Camera3D = cars.get_viewport().get_camera_3d() if cars.is_inside_tree() else null
	if cam == null or cam.global_position.distance_to(pos * U.STUD) > 160.0:
		return false
	var at := pos * U.STUD + Vector3.UP
	if not cam.is_position_in_frustum(at):
		return false
	# за домом не видно, хоть и в кадре: смотрим на середину и оба края машины
	var side := (at - cam.global_position).cross(Vector3.UP).normalized() * 2.0
	for shift: Vector3 in [Vector3.ZERO, side, -side]:
		var q := PhysicsRayQueryParameters3D.create(cam.global_position, at + shift, Layers.CITY)
		if cam.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			return true
	return false


## на этом месте (studs) нет другой машины
func vacant(pos: Vector3, mine: Object = null) -> bool:
	var registry: Object = game.sys("registry") if game else null
	if registry == null:
		return true
	return registry.near(pos * U.STUD, VACANT).all(func(e: Dictionary) -> bool: return e.car == mine)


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


## объезд: насколько взять вбок (studs), если впереди медленная машина. room: край дороги слева и справа от машины
static func dodge(car: Node3D, all: Array, skip: Object, speed: float, jams := 0, room := Vector2(-INF, INF)) -> float:
	var reach := clampf(speed * 0.9, 25.0, 110.0)
	var near := reach
	var block := Vector3.INF
	var others := [] # все рядом в осях машины: x вправо, z назад
	for o: Object in all:
		if o == car or o == skip or not is_instance_valid(o):
			continue
		var d: Vector3 = o.global_position - car.global_position
		if d.length_squared() > reach * reach * U.STUD * U.STUD:
			continue
		var r := car.global_basis.inverse() * d / U.STUD
		others.append(r)
		if r.z > -8.0 or -r.z > near or absf(r.x) > 8.5:
			continue
		if -o.linear_velocity.dot(car.global_basis.z) / U.STUD > speed - 6.0:
			continue
		near = -r.z
		block = r
	if block == Vector3.INF:
		return 0.0
	var first := -11.0 if (block.x > -2.0) == (jams % 2 == 0) else 11.0 # чаще слева, как при обгоне; не вышло - справа
	for side: float in [first, -first]: # туда, где никто не едет рядом
		var x := block.x + side
		if x < room.x or x > room.y:
			continue
		if not others.any(func(r: Vector3) -> bool: return r != block and absf(r.x - x) < 7.0 and r.z < 10.0 and r.z > block.z - 25.0):
			return x
	return clampf(block.x + first, room.x, room.y)


## край дороги слева и справа от машины (studs), если у маршрута он задан
static func room_of(d: Dictionary, pos: Vector3) -> Vector2:
	if d.mode != "track" or not is_finite(d.edges.x):
		return d.edges
	var a: Vector3 = d.ring[d.at]
	var b: Vector3 = d.ring[wrap_on(d.at + 1, d.ring.size(), d.lead)]
	var dir := Vector2(b.x - a.x, b.z - a.z).normalized()
	var off := Vector2(pos.x - a.x, pos.z - a.z).dot(Vector2(-dir.y, dir.x))
	return Vector2(minf(d.edges.x - off, 0.0), maxf(d.edges.y - off, 0.0))


## точка на маршруте не ближе reach (studs): едет плавной дугой, а не от угла к углу
static func along(pos: Vector3, points: Array, reach: float) -> Vector3:
	var from := pos
	var left := reach
	for p: Vector3 in points:
		var way := Vector2(p.x - from.x, p.z - from.z).length()
		if way >= left:
			return from.lerp(p, left / way)
		left -= way
		from = p
	return points[-1]


## сколько метров свободно в сторону angle (рад, плюс вправо), если ехать всей шириной машины. Город и предметы,
## с skip ещё и машины (кроме перечисленных). moving: едущая машина не стена, смотрим, где она будет
static func room_ahead(car: Node3D, angle: float, reach: float, skip: Variant = null, moving := false) -> float:
	var dir := (-car.global_basis.z).rotated(Vector3.UP, -angle)
	dir.y = 0.0
	dir = dir.normalized()
	var right := dir.cross(Vector3.UP)
	var from: Vector3 = car.global_position + Vector3.UP * (0.55 - car.height)
	var space := car.get_world_3d().direct_space_state
	var out := reach
	for side: float in [-1.0, 0.0, 1.0]:
		var a: Vector3 = from + right * side * (car.half.x + 0.15)
		var q := PhysicsRayQueryParameters3D.create(a, a + dir * (reach + car.half.z), Layers.CITY | Layers.PROPS)
		if skip != null: # машины тоже считаются, кроме своей и цели
			q.exclude = skip
			if not moving:
				q.collision_mask |= Layers.CARS
		var hit := space.intersect_ray(q)
		if not hit.is_empty() and hit.normal.y < 0.6: # подъём дороги не стена
			out = minf(out, maxf(0.0, a.distance_to(hit.position) - car.half.z))
		if skip != null and moving: # машины отдельным лучом: за уехавшей может стоять стена
			q.collision_mask = Layers.CARS
			hit = space.intersect_ray(q)
			if not hit.is_empty():
				out = minf(out, _later(a.distance_to(hit.position) - car.half.z, hit.collider.get("linear_velocity"), dir))
	out = minf(out, _rail_ahead(car, dir, right, reach, null if moving else skip, skip))
	if skip != null and moving:
		out = minf(out, _rail_ahead(car, dir, right, reach, skip, skip, Layers.CARS))
	return out


## сколько свободно до машины, которая едет: где она окажется через 1,2 с
static func _later(far: float, velocity: Variant, dir: Vector3) -> float:
	var along: float = velocity.dot(dir) if velocity is Vector3 else 0.0
	return maxf(0.0, far + along * 1.2)


## перила: прутья тонкие, луч проходит между ними. Плоский ящик шириной с машину их не пропустит
## cars_too: не null - считать и машины; only: мерить только этот слой (едущие машины)
static func _rail_ahead(car: Node3D, dir: Vector3, right: Vector3, reach: float, cars_too: Variant, skip: Variant, only := 0) -> float:
	var space := car.get_world_3d().direct_space_state
	var box := BoxShape3D.new()
	box.size = Vector3((car.half.x + 0.1) * 2.0, 0.7, 0.1)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.transform = Transform3D(Basis(right, Vector3.UP, -dir), car.global_position + Vector3.UP * (1.0 - car.height))
	q.motion = dir * (reach + car.half.z)
	q.collision_mask = Layers.CITY | Layers.PROPS
	if cars_too != null:
		q.collision_mask |= Layers.CARS
	if only:
		q.collision_mask = only
	if skip != null:
		q.exclude = skip
	else:
		q.exclude = [car.get_rid()]
	var got := space.cast_motion(q)
	if got.is_empty() or got[1] >= 1.0:
		return INF
	q.transform.origin += q.motion * got[1]
	q.margin = 0.05
	var rest := space.get_rest_info(q)
	if not rest.is_empty() and rest.normal.y > 0.6: # подъём дороги не стена
		return INF
	var far := maxf(0.0, q.motion.length() * got[1] - car.half.z)
	return _later(far, rest.get("linear_velocity"), dir) if only else far


## водитель смотрит вперёд и выбирает, куда рулить: ближе всего к want (рад), но туда, где свободно.
## Пишет в d: turn (куда), free (м свободно там), wall (м до стены прямо по носу)
func _watch(d: Dictionary, car: Object, want: float, goal_far: float, dt: float) -> void:
	d.look -= dt
	if d.look > 0.0:
		return
	d.look = LOOK_EVERY
	var v: Vector3 = car.linear_velocity
	var pace := Vector2(v.x, v.z).length()
	var reach := clampf(pace * pace / (2.0 * STOPS) + 6.0, 6.0, 45.0) # весь тормозной путь
	# погоня видит машины всегда (такси таранить не боится), остальные только когда упёрлись
	var hunting: bool = d.mode in ["hunt", "police"]
	var skip: Variant = null
	if hunting:
		var taxi: Object = cars.get_car("taxi")
		skip = [car.get_rid()] if taxi == null else [car.get_rid(), taxi.get_rid()]
	elif car.linear_velocity.length() < 3.0 or d.stuck.jams > 0:
		skip = [car.get_rid()]
	d.wall = room_ahead(car, 0.0, 6.0, skip, hunting)
	d.slide = INF
	if pace > 8.0: # куда несёт на самом деле, а не куда смотрит нос
		var drift: float = (-car.global_basis.z).signed_angle_to(v, Vector3.DOWN)
		var room := room_ahead(car, drift, reach, skip, hunting)
		d.slide = room if room < reach else INF
	want = clampf(want, -1.25, 1.25)
	var need := minf(reach, maxf(3.0, goal_far))
	var best := INF
	for side: float in LOOK_SIDES:
		var angle := clampf(want + side, -1.4, 1.4)
		var free := room_ahead(car, angle, need, skip, hunting)
		var cost := absf(side) + (1.0 - free / need) * 4.0
		if cost < best:
			best = cost
			d.turn = angle
			d.free = free if free < need else INF
		if side == 0.0 and free >= need: # куда надо, туда и свободно
			return


## крутится на пятачке дольше 2,5 с: бросает цель и 1,8 с едет туда, где просторнее всего
func _escape(d: Dictionary, car: Object, pos: Vector3, goal: Vector3, dt: float) -> Vector3:
	d.escape -= dt
	if d.escape <= 0.0 and d.idle > 2.5 and car.linear_velocity.length() < 4.0:
		var best := -1.0
		for i in 12:
			var angle := TAU * i / 12.0
			var free := room_ahead(car, angle, 22.0, [car.get_rid()])
			free *= 1.15 if absf(angle_difference(angle, 0.0)) < 1.0 else 1.0 # вперёд охотнее
			if free > best:
				best = free
				d.exit_to = pos + (-car.global_basis.z).rotated(Vector3.UP, -angle) * maxf(8.0, free * 0.8) / U.STUD
		d.escape = 1.8
		d.points = []
	return d.exit_to if d.escape > 0.0 else goal


## сдаёт назад умно: сразу видит, куда потом ехать, и не упирается задом. true: сейчас назад
func _unstick(d: Dictionary, car: Object, want: float, dt: float) -> bool:
	var st: Dictionary = d.stuck
	if st.back <= 0.0:
		if absf(want) > 1.25 and d.wall < 2.0 and car.speed < 3.0: # цель сзади, а перед носом стена: сразу назад с рулём
			st.back = 1.4
			st.turn = 0.0
			st.since = 0.0
			st.side = -signf(want)
			st.jams = mini(st.jams + 1, 4)
		return false
	var back := room_ahead(car, PI, 6.0)
	if back < 1.0 or st.get("since", 0.0) > 0.45 and d.wall > 5.5 and absf(want) < 0.9: # сзади стена или впереди уже свободно
		st.back = 0.0
		return false
	st.since = st.get("since", 0.0) + dt
	return true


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


## true: поставили; false: место видно или занято, пусть едет сама. force: ставить, даже если видно. Встаёт сразу на ходу, а не с нуля: иначе тут же снова отстанет
func _back_on_road(name_: String, d: Dictionary, place: Dictionary, force := false) -> bool:
	if place.is_empty() or (not force and seen(place.pos)) or not vacant(place.pos, cars.get_car(name_)):
		d.retry = RETRY
		return false
	cars.move(name_, place)
	cars.launch(name_, minf(maxf(_speed_of_taxi(), 40.0), d.speed) * U.STUD * 3.6)
	d.flipped = 0.0
	d.stuck = Logic.new_state()
	d.points = []
	d.idle = 0.0
	d.jumped = JUMP_AGAIN
	return true


## топчется на одном месте (и взад-вперёд тоже): пора переставить. true: пора
static func idle(d: Dictionary, pos: Vector3, away: float, hidden: bool, dt: float) -> bool:
	if away < IDLE_NEAR or not d.idle_at.is_finite() or pos.distance_to(d.idle_at) > MOVED:
		d.idle = 0.0
		d.idle_at = pos
		return false
	d.idle += dt
	return d.idle > (IDLE_HIDDEN if hidden else (IDLE_SEEN if away > IDLE_FAR else IDLE_LAST))


func step(name_: String, d: Dictionary, dt: float) -> void:
	var car: Object = cars.get_car(name_)
	if car == null or car.freeze and d.mode != "stop":
		return
	if cars.broken(name_) or d.mode == "stop" or graph == null:
		car.driver = "" # ручник, пока не встанет
		return
	car.driver = cars.driver_of(name_) if cars.has_method("driver_of") else "story"
	var pos: Vector3 = car.global_position / U.STUD
	var look: Vector3 = -car.global_basis.z
	var target: Array = _target()
	var at: Vector3 = target[0]
	var away := Vector2(at.x - pos.x, at.z - pos.z).length()
	var hunting: bool = d.mode in ["hunt", "police"]
	if d.mode == "police" and not d.sees:
		at = d.spot
	elif hunting: # целится с упреждением: срезает угол, а не едет хвостом
		at += _lead(away)
	var hidden := not seen(pos)
	# перевернулась: на колёса; отстала или застряла: тихо на дорогу, пока игрок не видит
	d.flipped = d.flipped + dt if car.global_basis.y.y < 0.3 else 0.0
	if d.flipped > 2.5 and not hidden:
		d.flipped = 0.0
		if car.has_method("flip"):
			car.flip()
	var still := idle(d, pos, away, hidden, dt)
	d.retry -= dt
	d.jumped -= dt
	if d.retry > 0.0:
		pass
	elif still or (hidden and (d.flipped > 1.5 or d.stuck.jams >= 2)):
		if _back_on_road(name_, d, _on_track(d) if d.mode == "track" else on_road(pos, look), still and not hidden):
			return
	elif d.mode == "hunt" and d.catch and hidden and away > Logic.LOST and d.jumped <= 0.0:
		var flat := Vector3(target[1].x, 0, target[1].z).normalized()
		if _back_on_road(name_, d, on_road(at - flat * 150.0, target[1])):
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
				var space: PhysicsDirectSpaceState3D = car.get_world_3d().direct_space_state
				d.points = Logic.route(graph, pos, look, at, [Logic.roads_at(graph, pos, space), Logic.roads_at(graph, at, space)])
			while d.points.size() > 1 and Logic.passed(pos, look, d.points[0]):
				d.points.pop_front()
			goal = along(pos, d.points, clampf(car.linear_velocity.length() / U.STUD * 0.45, 16.0, 48.0)) if not d.points.is_empty() else at
		if near < Logic.NEAR * 1.5 and (d.mode == "hunt" or d.sees):
			goal = _flank(name_, pos, at) if d.keep <= 0.0 else _wait_spot(name_, pos, at)
			if d.slot != null:
				goal = target[0] + Vector3(-target[1].z, 0, target[1].x).normalized() * d.slot.x / U.STUD + Vector3(target[1].x, 0, target[1].z).normalized() * d.slot.y / U.STUD
	elif d.mode == "track":
		d.at = nearest_on(d.ring, pos, d.at, 14, d.lead)
		var ahead := clampi(int(car.linear_velocity.length() / U.STUD * 0.5 / 32.0) + 1, 1, 3) # точка раз в 9 м
		d.points = []
		for i in 3:
			d.points.append(d.ring[wrap_on(d.at + ahead + i, d.ring.size(), d.lead)])
		goal = d.points[0]
	goal = _escape(d, car, pos, goal, dt)
	var out_of: Variant = detour(car, graph, goal) if d.escape <= 0.0 else null
	if out_of != null:
		goal = out_of
	var speed: float = track_speed(d.ring, d.at, d.lead, d.speed) if d.mode == "track" else corner(pos, d.points, d.speed)
	if d.mode == "police" and not d.sees and near < 30.0: # осматривается, а не застряла
		d.idle = 0.0
	# другая уже у такси, или сейчас не её очередь, а такси стоит: ждёт, а не лезет в кучу
	if hunting and d.slot == null and (_crowded(name_, pos, at) or (d.keep > 0.0 and away < d.keep + 25.0 and _speed_of_taxi() < 10.0)):
		d.idle = 0.0
		car.control(-0.5 if car.speed / U.STUD > 6.0 else 0.0, 0.0, car.speed / U.STUD <= 6.0)
		return
	if d.keep > 0.0 and away < d.keep + 25.0: # держится сзади, пока таранит другая
		speed = minf(speed, maxf(10.0, _speed_of_taxi() - (8.0 if away < d.keep else 0.0)))
	if hunting:
		speed = _queue(name_, d, car, speed)
	if d.mode == "police" and not d.sees and near < 30.0: # приехала, где видела: осматривается
		speed = 14.0
	var rel: Vector3 = car.global_transform.affine_inverse() * (goal * U.STUD) / U.STUD
	var system: Object = cars.game.sys("registry") if cars.get("game") else null
	if system and rel.z < -14.0:
		var side := dodge(car, system.all().map(func(e: Dictionary) -> Object: return e.car), cars.get_car("taxi") if hunting else null, car.speed / U.STUD, d.stuck.jams, room_of(d, pos))
		if side != 0.0:
			rel = Vector3(side, 0, -maxf(20.0, absf(car.speed / U.STUD) * 0.5))
	var was: int = d.stuck.jams
	var want := atan2(rel.x, -rel.z)
	_watch(d, car, want, Vector2(rel.x, rel.z).length() * U.STUD - 3.0, dt)
	if absf(want) < 1.9 and (d.free < INF or absf(angle_difference(want, d.turn)) > 0.05): # прямо нельзя: объезжает и сбавляет
		var far := maxf(14.0, Vector2(rel.x, rel.z).length())
		rel = Vector3(sin(d.turn) * far, 0, -cos(d.turn) * far)
		if d.free < INF:
			speed = minf(speed, maxf(9.0, sqrt(2.0 * STOPS * maxf(0.0, d.free - 1.5)) / U.STUD))
	if d.get("slide", INF) < INF:
		speed = minf(speed, maxf(9.0, sqrt(2.0 * STOPS * maxf(0.0, d.slide - 1.5)) / U.STUD))
	_unstick(d, car, want, dt)
	var out := Logic.maneuver(d.stuck, rel.x, rel.z, car.speed / U.STUD, speed, car.linear_velocity.length() / U.STUD, dt, PATIENCE_WALL if d.wall < 1.2 else PATIENCE, d.wall)
	if d.stuck.jams > was: # после заднего хода маршрут заново; назад с рулём так, чтобы нос смотрел туда, где свободно
		d.points = []
		d.stuck.since = 0.0
		d.look = 0.0
		_watch(d, car, want, 12.0, 0.0)
		d.stuck.side = -signf(d.turn) if absf(d.turn) > 0.05 else d.stuck.side
	car.control(out[0], out[1], false)
	if d.stuck.back <= 0.0 and car.global_basis.y.y > 0.8:
		_assist(car, rel, speed, 16.0 if d.burst > 0.0 else 5.0)
	d.burst -= dt


## на сколько (studs) вперёд такси целиться
func _lead(away: float) -> Vector3:
	var taxi: Object = cars.get_car("taxi")
	if taxi == null or away < 25.0:
		return Vector3.ZERO
	var v: Vector3 = taxi.linear_velocity / U.STUD
	return Vector3(v.x, 0, v.z) * LEAD * clampf(away / 90.0, 0.2, 1.0)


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
	var side := _side(name_)
	var fwd: Vector3 = -taxi.global_basis.z
	var right: Vector3 = taxi.global_basis.x
	var along := (pos - at).dot(fwd)
	return at + fwd * CUT if along > -4.0 else at + right * side * FLANK + fwd * 14.0


## у каждой машины свой борт такси: одна справа, следующая слева
func _side(name_: String) -> float:
	return 1.0 if drivers.keys().find(name_) % 2 == 0 else -1.0


## не её очередь: едет своей стороной. Оказалась впереди: прямо, не подрезая, пока такси не пройдёт
func _wait_spot(name_: String, pos: Vector3, at: Vector3) -> Vector3:
	var taxi: Object = cars.get_car("taxi")
	if taxi == null:
		return at
	var fwd: Vector3 = -taxi.global_basis.z
	var along := (pos - at).dot(fwd)
	return at + taxi.global_basis.x * _side(name_) * FLANK * 1.3 + fwd * (along + 40.0 if along > -8.0 else 0.0)


## прямо впереди своя же машина: держит дистанцию. Чья очередь таранить, та ждущую объезжает
func _queue(name_: String, d: Dictionary, car: Object, speed: float) -> float:
	var reach := 14.0 + maxf(0.0, car.speed / U.STUD) * 0.4
	for other: String in drivers:
		var o: Object = cars.get_car(other)
		if other == name_ or o == null or cars.broken(other) or not drivers[other].mode in ["hunt", "police"]:
			continue
		if d.keep <= 0.0 and drivers[other].keep > 0.0:
			continue
		var r: Vector3 = car.global_transform.affine_inverse() * o.global_position / U.STUD
		if r.z < 0.0 and -r.z < reach and absf(r.x) < 7.0:
			speed = minf(speed, maxf(8.0, -o.linear_velocity.dot(car.global_basis.z) / U.STUD - 4.0))
	return speed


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
	var help: bool = absf(angle) < 0.9 and car.speed / U.STUD < speed * 0.85
	car.assist(-car.global_basis.z * push if help else Vector3.ZERO, spin)


func _speed_of_taxi() -> float:
	var taxi: Object = cars.get_car("taxi")
	return taxi.linear_velocity.length() / U.STUD if taxi else 0.0


func _init() -> void:
	process_physics_priority = -5 # до машин: assist после них каждый шаг стирал толчок пружин и мотора


func _physics_process(dt: float) -> void:
	for name_: String in drivers:
		step(name_, drivers[name_], dt)

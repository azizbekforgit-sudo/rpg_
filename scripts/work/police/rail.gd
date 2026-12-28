class_name PoliceRail
extends RefCounted
## Чужая машина едет по готовой линии дорог: беглец, фургон, колонна, машины у радара.
## Рядом с героем это настоящая физика (её можно прижать), дальше город ещё не твёрдый: машина скользит по линии.

const G := preload("res://scripts/cars/road_graph.gd")
const Convoy := preload("res://scripts/life/convoy.gd")
const S := U.STUD
# ===== что можно крутить =====
const SOLID := {pc = 62.0, phone = 40.0} ## м от героя: ближе настоящая физика
const SOLID_MORE := 14.0
const GAIN := 6.0 ## м/с²
const BRAKE := 9.0
const GRIP := 8.0 ## м/с² в повороте
const SLOWEST := 7.0 ## м/с в самом крутом
const LOOK := 34.0 ## м: насколько вперёд видит помеху
const LANE := 3.1 ## м: на столько объезжает
const SHIFT := 5.0 ## м/с вбок
const PULL_BACK := 2.6 ## 1/с: как быстро возвращается на линию
const SOON := 0.22 ## с: поворачивает заранее, иначе выносит наружу
const SWING := 1.2 ## м вбок от линии: пока не вернулся, газ не прибавляет
const LAG := 9.0 ## м: машина отстала от своей точки, точка ждёт
# ==============================

var game: Game
var car: Car
var path := PackedVector3Array()
var sums := PackedFloat32Array()
var limits := PackedFloat32Array() ## м/с: предел в каждой точке
var at := 0.0 ## м от начала
var speed := 0.0
var side := 0.0 ## м вправо от линии
var ghost := false
var dodges := true ## объезжает машины
var power := 14.0
var friends: Array = [] ## машины, которые не помеха
var _want_side := 0.0
var _room := INF
var _look := 0.0
var _swing := 0.0


## точки линии, м. false: линии нет
func setup(g: Game, c: Car, points: PackedVector3Array, top: float, turn_top := INF) -> bool:
	if points.size() < 3:
		return false
	game = g
	car = c
	path = points
	sums = Convoy.lengths(points)
	limits = pace(points, sums, top, turn_top)
	return true


## предел скорости в каждой точке: перед поворотом тормозит заранее
static func pace(points: PackedVector3Array, sums_: PackedFloat32Array, top: float, turn_top := INF) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(points.size())
	for i in points.size():
		var s: float = sums_[i]
		var a: Vector3 = Convoy.point(points, sums_, maxf(0.0, s - 6.0))[1]
		var b: Vector3 = Convoy.point(points, sums_, minf(sums_[-1], s + 6.0))[1]
		var turn := acos(clampf(a.dot(b), -1.0, 1.0))
		out[i] = top if turn < 0.06 else minf(top, maxf(SLOWEST, sqrt(GRIP * 12.0 / turn)))
		if turn > 0.35:
			out[i] = minf(out[i], turn_top)
	for i in range(points.size() - 2, -1, -1):
		out[i] = minf(out[i], sqrt(out[i + 1] * out[i + 1] + 2.0 * BRAKE * 0.7 * (sums_[i + 1] - sums_[i])))
	return out


## линия через точки [x, z] м по дорогам; closed: кольцо, laps кругов
static func through(points: Array, closed := false, laps := 1) -> PackedVector3Array:
	var links := road(points, closed)
	if links.is_empty():
		return PackedVector3Array()
	var first := Vector3(points[0][0], 0, points[0][1]) / S
	var last: Array = points[0] if closed else points[-1]
	var all := []
	for i in laps:
		all.append_array(links)
	return Convoy.line(all, first, Vector3(last[0], 0, last[1]) / S)


## связи [[link, dir]] через точки
static func road(points: Array, closed := false) -> Array:
	var out := []
	var list := points.duplicate()
	if closed:
		list.append(points[0])
	var look := Vector3.ZERO
	for i in list.size() - 1:
		var a := Vector3(list[i][0], 0, list[i][1]) / S
		var b := Vector3(list[i + 1][0], 0, list[i + 1][1]) / S
		if look == Vector3.ZERO:
			look = b - a
		var leg: Array = Convoy.plan(a, look, b)
		if leg.is_empty():
			return []
		if not out.is_empty() and leg[0] == out[-1]:
			leg = leg.slice(1)
		out.append_array(leg)
		if not out.is_empty():
			var l: Dictionary = G.links[out[-1][0]]
			look = (G.nodes[l.b].pos - G.nodes[l.a].pos) * int(out[-1][1])
	if closed and out.size() > 1 and out[0] == out[-1]:
		out.pop_back()
	return out


func place(s: float) -> void:
	at = clampf(s, 0.0, sums[-1])
	speed = 0.0
	var p := Convoy.point(path, sums, at)
	car.place(_pose(p[0], p[1]))


func _pose(pos: Vector3, dir: Vector3) -> Transform3D:
	var right := dir.cross(Vector3.UP)
	return Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.z)), pos + right * side + Vector3(0, car.height, 0))


func left() -> float:
	return sums[-1] - at


func limit() -> float:
	return limits[clampi(sums.bsearch(at), 0, limits.size() - 1)]


func moving() -> float:
	return speed if ghost else Vector2(car.linear_velocity.x, car.linear_velocity.z).length()


## каждый шаг физики: want м/с
func step(dt: float, want: float) -> void:
	want = minf(want, limit())
	var me := game.focus()
	var far := me.global_position.distance_to(car.global_position) if me else INF
	var solid: float = SOLID.get(Game.quality, SOLID.pc)
	var was := ghost
	ghost = far > solid + (0.0 if ghost else SOLID_MORE) or game.testing # в тестах физики нет
	_look -= dt
	if dodges and _look <= 0.0:
		_look = 0.12
		_choose_side()
	if _room < INF:
		want = minf(want, sqrt(2.0 * BRAKE * 0.6 * maxf(0.0, _room - 5.0)))
	if want > speed and not ghost and not was and absf(_swing) > SWING:
		want = speed
	speed = move_toward(speed, want, dt * (GAIN if want > speed else BRAKE))
	side = move_toward(side, _want_side, dt * minf(SHIFT, speed * 0.4))
	if ghost:
		at = minf(at + speed * dt, sums[-1])
		var g := Convoy.point(path, sums, at)
		if not was or not car.freeze:
			car.halt()
		car.follow(_pose(g[0], g[1]), g[1] * speed)
		return
	var p := Convoy.point(path, sums, at)
	if was or car.freeze and speed > 0.1:
		car.launch(speed * 3.6)
	var right: Vector3 = (p[1] as Vector3).cross(Vector3.UP)
	var off: Vector3 = p[0] + right * side - car.global_position
	off.y = 0.0
	_swing = off.dot(right)
	if off.dot(p[1]) < LAG:
		at = minf(at + speed * dt, sums[-1])
	if speed < 0.1 and off.length() < 1.5:
		car.control(0.0, 0.0, true)
		return
	var soon: Vector3 = Convoy.point(path, sums, minf(at + speed * SOON, sums[-1]))[1]
	Convoy.pull(car, soon * speed + (off * PULL_BACK).limit_length(7.0), soon, power)


## точка линии снова там, где машина: после толчков и заднего хода
func sync() -> void:
	var best := INF
	var from := at - 25.0
	for k in 26:
		var s := clampf(from + k * 2.0, 0.0, sums[-1])
		var d := car.global_position.distance_squared_to(Convoy.point(path, sums, s)[0])
		if d < best:
			best = d
			at = s


## докуда можно влево и вправо от линии, чтобы не съехать с дороги, м
func edges(s: float) -> Vector2:
	var p: Vector3 = Convoy.point(path, sums, s)[0]
	return road_edges(p, Convoy.point(path, sums, s)[1])


static func road_edges(p: Vector3, dir: Vector3) -> Vector2:
	var near: Dictionary = G.nearest_link(p / S)
	if near.is_empty():
		return Vector2.ZERO
	var l: Dictionary = G.links[near.link]
	var a: Vector3 = G.nodes[l.a].pos * S
	var u: Vector3 = (G.nodes[l.b].pos * S - a).normalized()
	if u.dot(dir) < 0.0:
		u = -u
	var axis: Vector3 = a.lerp(G.nodes[l.b].pos * S, near.t)
	var off := (p - axis).dot(u.cross(Vector3.UP))
	var half: float = ((l.fwd + l.back) * l.w + l.median) * 0.5 * S - 1.1
	var low := -half - off
	if l.median > 2.0: # через разделитель не лезет
		low = maxf(low, l.median * 0.5 * S + 1.1 - off)
	return Vector2(minf(0.0, low), maxf(0.0, half - off))


## помеха впереди: взять левее или правее, где свободнее
func _choose_side() -> void:
	var registry := game.sys("registry")
	_room = INF
	if registry == null or ghost:
		_want_side = 0.0
		return
	var list: Array = registry.near(car.global_position, LOOK + 8.0).filter(func(e: Dictionary) -> bool: return e.car != car and e.car not in friends)
	var edge := edges(minf(at + 10.0, sums[-1]))
	var best := -INF
	for x: float in [0.0, -LANE, LANE, -LANE * 2.0]:
		if x < edge.x or x > edge.y + 0.01:
			continue
		var free := _clear(list, x)
		var score := minf(free, LOOK) - absf(x) * 1.2 - absf(x - side) * 0.8
		if score > best:
			best = score
			_want_side = x
			_room = free


## м до машины, если ехать в x м правее линии; INF: свободно
func _clear(list: Array, x: float) -> float:
	if list.is_empty():
		return INF
	var d := car.half.z + 1.0
	while d < LOOK:
		var p := Convoy.point(path, sums, at + d)
		var q: Vector3 = p[0] + (p[1] as Vector3).cross(Vector3.UP) * x
		for e: Dictionary in list:
			var same: float = (e.vel as Vector3).dot(p[1])
			if same > speed + 1.0: # уезжает быстрее нас
				continue
			var o: Vector3 = e.pos + e.vel * minf(1.0, d / maxf(speed, 6.0)) * (1.0 if same > 0.0 else 0.6)
			if Vector2(o.x - q.x, o.z - q.z).length() < e.half.x + 1.5 + (e.half.z - e.half.x) * absf((e.look as Vector3).dot(p[1])) * 0.6:
				return d - car.half.z
		d += 3.0
	return INF

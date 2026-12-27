extends Node
## Путеводитель: путь по дорогам до цели, ближайший поворот и сколько осталось. Рисует hud.gd.
## Путь считается в другом потоке, чтобы игра не дёргалась; свернул с пути: считается заново.

const Logic := preload("res://scripts/game/drive_logic.gd")
const Graph := preload("res://scripts/cars/road_graph.gd")
const DIRECT := 45.0 ## м: ближе стрелка смотрит прямо на цель
const OFF := 30.0 ## м от линии: свернул
const OFF_FOR := 0.8 ## с
const AGAIN := 1.5 ## с между пересчётами
const MOVED := 30.0 ## м: цель уехала
const SPAN := 16.0 ## м: по стольку до и после смотрим на изгиб
const TURN := 0.65 ## рад
const SLIGHT := 0.35 ## рад: «левее» и «правее»

var target: Variant = null ## м
var path := PackedVector2Array() ## (x, z) м, начинается у игрока
var left := 0.0 ## м до цели по пути
var turn := {} ## {kind: left right slight_left slight_right back, dist, at}; пусто: прямо
var direct := true ## пути нет или цель рядом: смотреть прямо на неё

var _graph: Object = Graph.new()
var _made_for := Vector3.INF
var _task := -1
var _result: Array = []
var _off := 0.0
var _age := 0.0
var _least := INF


func aim(to: Variant) -> void:
	if to == null:
		target = null
		path = PackedVector2Array()
		_made_for = Vector3.INF
		turn = {}
		return
	target = to


## me, look: м; зовёт hud.gd каждый кадр
func step(dt: float, me: Vector3, look: Vector3) -> void:
	_age += dt
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_take(_result, me)
	if target == null:
		return
	var here := Vector2(me.x, me.z)
	var straight := here.distance_to(Vector2(target.x, target.z))
	if not path.is_empty():
		_follow(dt, here)
	var need: bool = _made_for.distance_to(target) > MOVED or _off > OFF_FOR or left > _least + 40.0
	if need and _task < 0 and _age > (0.0 if _made_for == Vector3.INF else AGAIN) and straight > DIRECT:
		_age = 0.0
		_off = 0.0
		_made_for = target
		var goal: Vector3 = target
		# стены между машиной и соседними дорогами меряем здесь: в другом потоке лучи пускать нельзя
		var space: PhysicsDirectSpaceState3D = get_viewport().find_world_3d().direct_space_state if is_inside_tree() else null
		var ends := [Logic.roads_at(_graph, me / U.STUD, space), Logic.roads_at(_graph, goal / U.STUD, space)]
		_task = WorkerThreadPool.add_task(func() -> void: _result = Logic.route(_graph, me / U.STUD, look, goal / U.STUD, ends))
	direct = straight < DIRECT or path.size() < 2
	if direct:
		left = straight
		turn = {}


func _take(points: Array, me: Vector3) -> void:
	path = PackedVector2Array([Vector2(me.x, me.z)])
	for p: Vector3 in points:
		var at := Vector2(p.x, p.z) * U.STUD
		if at.distance_to(path[path.size() - 1]) > 1.0:
			path.append(at)
	_least = INF


## съедает пройденное, меряет остаток и ищет ближайший поворот
func _follow(dt: float, here: Vector2) -> void:
	var best := INF
	var seg := 0
	var on := here
	for i in mini(path.size() - 1, 14):
		var p := Geometry2D.get_closest_point_to_segment(here, path[i], path[i + 1])
		if p.distance_to(here) < best - 0.5:
			best = p.distance_to(here)
			seg = i
			on = p
	_off = _off + dt if best > OFF else 0.0
	path = path.slice(seg)
	path[0] = on
	left = length(path)
	_least = minf(_least, left)
	turn = next_turn(path)


static func length(p: PackedVector2Array) -> float:
	var sum := 0.0
	for i in p.size() - 1:
		sum += p[i].distance_to(p[i + 1])
	return sum


static func point_at(p: PackedVector2Array, s: float) -> Vector2:
	for i in p.size() - 1:
		var d := p[i].distance_to(p[i + 1])
		if s <= d:
			return p[i].lerp(p[i + 1], maxf(0.0, s) / maxf(d, 0.001))
		s -= d
	return p[p.size() - 1]


## первый заметный изгиб пути в ближайших 600 м; мелкие виляния полос не считаются
static func next_turn(p: PackedVector2Array) -> Dictionary:
	var full := length(p)
	var s := 4.0
	while s < minf(full - 6.0, 600.0):
		var a := point_at(p, s) - point_at(p, s - SPAN)
		if s < SPAN: # у самого игрока смотрим по первому куску
			a = point_at(p, s) - p[0]
		var b := point_at(p, s + SPAN) - point_at(p, s)
		var angle := a.angle_to(b) if a.length() > 0.5 and b.length() > 0.5 else 0.0
		if absf(angle) > SLIGHT:
			var most := angle
			var at := s
			for k in 6: # вершина поворота чуть дальше
				var c := s + k * 4.0
				var next := (point_at(p, c) - point_at(p, c - SPAN)).angle_to(point_at(p, c + SPAN) - point_at(p, c))
				if absf(next) > absf(most) and signf(next) == signf(most):
					most = next
					at = c
			var side := "right" if most > 0.0 else "left"
			var kind := "back" if absf(most) > 2.4 else (side if absf(most) > TURN else "slight_" + side)
			return {kind = kind, dist = at, at = point_at(p, at)}
		s += 5.0
	return {}


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1

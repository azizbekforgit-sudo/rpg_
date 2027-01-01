extends RefCounted
## Чистая логика езды главы: руль и газ, маршрут. Старое: Story/DriveLogic. Всё в studs.
## graph: порт shared/RoadGraph (nodes[id].pos, links[id] {a,b,len}, nearest_link, lane_point, lane_count, exits).

const NEAR := 40.0 ## ближе этого едем прямо на цель
const LOST := 330.0 ## дальше (92 м): переставить за спину игрока
const STUCK := 2.0
const BACK := 1.0
const AROUND := 125.0 ## 35 м: с этих дорог можно начать маршрут и на этих закончить


static func enemy_speed(speed: float, try_n: int) -> float:
	return speed * (1.0 - 0.08 * clampi(try_n - 1, 0, 3))


## x вправо, z назад (оси машины) до точки; [газ, руль]
static func drive(x: float, z: float, forward: float, speed: float) -> Array:
	var angle := atan2(x, -z)
	var steer := clampf(angle * 2.0, -1.0, 1.0)
	var wanted := speed * maxf(0.3, 1.0 - absf(angle) * 0.6)
	var throttle := 0.2
	if forward < wanted:
		throttle = 1.0
	elif forward > wanted + 8.0:
		throttle = -0.6
	return [throttle, steer]


## state {slow, back} в секундах; true: сейчас сдаём назад
static func stuck(state: Dictionary, speed: float, dt: float) -> bool:
	if state.back > 0:
		state.back -= dt
		return true
	state.slow = state.slow + dt if absf(speed) < 4.0 else 0.0
	if state.slow >= STUCK:
		state.slow = 0.0
		state.back = BACK
		return true
	return false


## езда без тупиков: цель сзади - разворот в три приёма, упёрлись - назад с рулём, каждый раз дольше.
## state: {slow, back, turn, jams, side}; машина и робот-игрок ездят этим же. room: м свободно перед носом
static func maneuver(state: Dictionary, x: float, z: float, forward: float, speed: float, real: float, dt: float, patience := STUCK, room := 0.0) -> Array:
	var angle := atan2(x, -z)
	var out := drive(x, z, forward, speed)
	if state.back > 0.0:
		state.back -= dt
		return [-1.0, state.side]
	if real > 40.0:
		state.jams = 0
	if absf(angle) > 1.9 and absf(forward) < 45.0:
		state.turn += dt
		if state.turn > 1.7 and room <= 4.0: # вперёд уже повернули, а места нет: назад с обратным рулём
			state.turn = 0.0
			state.back = 1.3
			state.side = -signf(x)
		return [0.75, signf(x) if x != 0.0 else 1.0]
	state.turn = 0.0
	state.slow = state.slow + dt if absf(real) < 4.0 and speed > 6.0 else 0.0
	if state.slow >= patience:
		state.slow = 0.0
		state.jams = mini(state.jams + 1, 4)
		state.back = 0.8 + 0.6 * state.jams
		state.side = -out[1] if state.jams % 2 else signf(out[1]) * 0.6
	return out


static func new_state() -> Dictionary:
	return {slow = 0.0, back = 0.0, turn = 0.0, jams = 0, side = 0.0}


static func far_node(graph: Variant, link: int, dir: int) -> int:
	var l: Variant = graph.links[link]
	return l.b if dir > 0 else l.a


static func lanes(graph: Variant, link: int, dir: int) -> Array:
	return [graph.lane_point(link, dir, 0.15)[0], graph.lane_point(link, dir, 0.85)[0]]


## в какую сторону связи смотрит машина (с учётом одностороннего)
static func heading(graph: Variant, link: int, look: Vector3) -> int:
	var l: Variant = graph.links[link]
	var d: Vector3 = graph.nodes[l.b].pos - graph.nodes[l.a].pos
	var dir := 1 if d.dot(look) >= 0 else -1
	if graph.lane_count(link, dir) == 0:
		dir = -dir
	return dir


## дороги, с которых можно начать (или кончить) у pos: {link: расстояние до неё}. Ближайшая всегда, соседние
## в AROUND, если до них нет стены. space null (тесты, поток) - стены не проверяются
static func roads_at(graph: Variant, pos: Vector3, space: PhysicsDirectSpaceState3D = null) -> Dictionary:
	var near: Dictionary = graph.nearest_link(pos)
	if near.is_empty():
		return {}
	var out := {near.link: near.dist}
	var at := Vector2(pos.x, pos.z)
	var cell: float = graph.CELL
	var seen_ := {near.link: true}
	for cx in range(floori((pos.x - AROUND) / cell), floori((pos.x + AROUND) / cell) + 1):
		for cz in range(floori((pos.z - AROUND) / cell), floori((pos.z + AROUND) / cell) + 1):
			for id: int in graph._grid.get(Vector2i(cx, cz), []):
				if seen_.has(id):
					continue
				seen_[id] = true
				var l: Variant = graph.links[id]
				if int(l.get("flags", 0)) & 16:
					continue
				var a: Vector3 = graph.nodes[l.a].pos
				var b: Vector3 = graph.nodes[l.b].pos
				var on := Geometry2D.get_closest_point_to_segment(at, Vector2(a.x, a.z), Vector2(b.x, b.z))
				var far := at.distance_to(on)
				if far > AROUND:
					continue
				if space:
					var up := Vector3.UP * 0.7
					var q := PhysicsRayQueryParameters3D.create(pos * U.STUD + up, Vector3(on.x, pos.y, on.y) * U.STUD + up, Layers.CITY)
					if not space.intersect_ray(q).is_empty():
						continue
				out[id] = far
	return out


## точки по полосам от from до to (кратчайший путь по связям); последняя = to.
## ends: [roads_at(from), roads_at(to)], если стены проверены заранее.
## only: {связь: true}, путь только по этим дорогам (навигатор игрока). Тогда последняя точка - обочина у цели, а нет пути - []
static func route(graph: Variant, from: Vector3, look: Vector3, to: Vector3, ends := [], only := {}) -> Array:
	var first: Dictionary = graph.nearest_link(from)
	var goal: Dictionary = graph.nearest_link(to)
	if only.is_empty() and (first.is_empty() or goal.is_empty() or first.link == goal.link):
		return [to]
	var starts: Dictionary = ends[0] if ends.size() == 2 else roads_at(graph, from)
	var goals: Dictionary = ends[1] if ends.size() == 2 else roads_at(graph, to)
	var open := []
	var cost := {}
	var walled: Variant = graph.get("walled") # на полосе стена: дорого, но не запрет: у стены может быть цель
	for link: int in starts:
		var dir := heading(graph, link, look)
		# развернуться на месте часто короче, чем ехать вокруг
		for turned: Array in [[dir, 0.0], [-dir, 260.0]]:
			if turned[1] > 0.0 and graph.lane_count(link, turned[0]) == 0:
				continue
			var d: float = turned[1] + starts[link] * 2.0
			cost[link * turned[0]] = d
			var begin := {link = link, dir = turned[0], d = d, f = d, up = null, end = false}
			open.insert(open.bsearch_custom(begin, _farther), begin)
	for i in 12000:
		if open.is_empty():
			break
		var cur: Dictionary = open.pop_back() # список по убыванию f: ближайший в конце
		if cur.end:
			var path := []
			var at: Variant = cur.up
			while at != null:
				path.push_front(at)
				at = at.up
			var points := []
			for n in path.size() - 1:
				var pair := lanes(graph, path[n].link, path[n].dir)
				if n > 0:
					points.append(pair[0])
				points.append(pair[1])
			if only.is_empty():
				points.append(to)
			else:
				var last: Dictionary = path[path.size() - 1]
				points.append(curb(graph, last.link, last.dir, to))
			return points
		if cur.d > cost[cur.link * cur.dir]:
			continue
		if goals.has(cur.link): # конец пути с платой за то, сколько от дороги до цели
			var total: float = cur.d + goals[cur.link] * 2.0
			var done := {link = cur.link, dir = cur.dir, d = total, f = total, up = cur, end = true}
			open.insert(open.bsearch_custom(done, _farther), done)
		var node := far_node(graph, cur.link, cur.dir)
		var exits: Array = graph.exits(node, cur.link)
		if exits.is_empty():
			exits = graph.exits(node, 0) # тупик: разворот
		for e: Dictionary in exits:
			if not only.is_empty() and not only.has(e.link):
				continue
			var flags: Variant = graph.links[e.link].get("flags")
			if flags != null and int(flags) & 16 and not goals.has(e.link): # дорогу перекрыло здание; ошибочные пометки снимает tools/port/city_life.py open_streets()
				continue
			var key: int = e.link * e.dir
			# дворы дороже, крутой поворот тоже: едем по улицам, как люди
			var turn := absf(_course(graph, cur.link, cur.dir).angle_to(_course(graph, e.link, e.dir)))
			var d: float = cur.d + graph.links[e.link].len * (1.5 if narrow(graph, e.link) else 1.0) + (60.0 if turn > 1.2 else 0.0) + (300.0 if turn > 2.3 else 0.0)
			if walled != null and walled.has(e.link):
				d += 600.0
			if not cost.has(key) or d < cost[key]:
				cost[key] = d
				var far: Vector3 = graph.nodes[far_node(graph, e.link, e.dir)].pos
				var next := {link = e.link, dir = e.dir, d = d, f = d + far.distance_to(to), up = cur, end = false}
				open.insert(open.bsearch_custom(next, _farther), next)
	return [to] if only.is_empty() else []


## обочина связи напротив to
static func curb(graph: Variant, link: int, dir: int, to: Vector3) -> Vector3:
	var l: Variant = graph.links[link]
	var a: Vector3 = graph.nodes[l.a if dir > 0 else l.b].pos
	var b: Vector3 = graph.nodes[l.b if dir > 0 else l.a].pos
	var way := Vector2(b.x - a.x, b.z - a.z)
	var t := clampf(Vector2(to.x - a.x, to.z - a.z).dot(way) / maxf(way.length_squared(), 0.01), 0.0, 1.0)
	var at: Array = graph.lane_point(link, dir * maxi(1, graph.lane_count(link, dir)), t)
	return at[0] + Vector3(-at[1].z, 0, at[1].x) * l.w * 0.4


static func narrow(graph: Variant, link: int) -> bool:
	var kind: Variant = graph.links[link].get("speed") # 0: дворовый проезд
	return kind != null and int(kind) == 0


static func _course(graph: Variant, link: int, dir: int) -> Vector2:
	var l: Variant = graph.links[link]
	var d: Vector3 = (graph.nodes[l.b].pos - graph.nodes[l.a].pos) * dir
	return Vector2(d.x, d.z)


static func _farther(a: Dictionary, b: Dictionary) -> bool:
	return a.f > b.f


## точка пройдена: рядом, или чуть позади
static func passed(pos: Vector3, look: Vector3, point: Vector3) -> bool:
	var d := Vector3(point.x - pos.x, 0, point.z - pos.z)
	return d.length() < 20.0 or (d.length() < 60.0 and d.dot(look) < 0)


static func ends_early(rule: Dictionary, driven: float, elapsed: float) -> bool:
	return driven >= rule.studs or elapsed >= rule.seconds


static func arrived(within: float, distance: float, speed: float) -> bool:
	return distance <= within and speed < 4.0


## enemies: [{broken, distance}]; сколько секунд подряд все оторваны
static func lost(held: float, studs: float, enemies: Array, dt: float) -> float:
	for e: Dictionary in enemies:
		if not e.broken and e.distance <= studs:
			return 0.0
	return held + dt

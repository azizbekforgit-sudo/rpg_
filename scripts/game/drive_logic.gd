extends RefCounted
## Чистая логика езды главы: урон, починка, руль и газ, маршрут. Старое: Story/DriveLogic. Всё в studs.
## graph: порт shared/RoadGraph (nodes[id].pos, links[id] {a,b,len}, nearest_link, lane_point, lane_count, exits).

const HIT_WAIT := 0.7
const TAXI_HEALTH := 100.0
const MEND_AFTER := 5.0
const MEND_EVERY := 0.5
const MEND := 2.0
const NEAR := 40.0 ## ближе этого едем прямо на цель
const LOST := 200.0 ## дальше: переставить за спину игрока
const STUCK := 2.0
const BACK := 1.0
const LOOP := 500.0 ## дальше от центра погони поворачиваем обратно


static func player_rammed(taxi_toward: float, enemy_toward: float) -> bool:
	return maxf(0.0, taxi_toward) >= maxf(0.0, enemy_toward)


## [урон врагу, урон такси]
static func car_damage(mine: bool, dv: float) -> Array:
	return [minf(60.0, dv * (1.1 if mine else 0.5)), minf(16.0, dv * (0.1 if mine else 0.24))]


static func wall_damage(dv: float) -> float:
	return minf(16.0, dv * 0.15)


## [здоровье, накоплено времени]
static func mend(health: float, top: float, calm: float, bank: float, dt: float) -> Array:
	if health <= 0 or health >= top or calm < MEND_AFTER:
		return [health, 0.0]
	bank += dt
	while bank >= MEND_EVERY:
		bank -= MEND_EVERY
		health = minf(top, health + MEND)
	return [health, bank]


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


## точки по полосам от from до to (кратчайший путь по связям); последняя = to
static func route(graph: Variant, from: Vector3, look: Vector3, to: Vector3) -> Array:
	var first: Dictionary = graph.nearest_link(from)
	var goal: Dictionary = graph.nearest_link(to)
	if first.is_empty() or goal.is_empty() or first.link == goal.link:
		return [to]
	var start := {link = first.link, dir = heading(graph, first.link, look), d = 0.0, f = 0.0, up = null}
	var open := [start]
	var cost := {start.link * start.dir: 0.0}
	for i in 3000:
		if open.is_empty():
			break
		var best := 0
		for k in range(1, open.size()):
			if open[k].f < open[best].f:
				best = k
		var cur: Dictionary = open[best]
		open.remove_at(best)
		if cur.link == goal.link:
			var path := []
			var at: Variant = cur
			while at != null:
				path.push_front(at)
				at = at.up
			var points := []
			for n in path.size() - 1:
				var pair := lanes(graph, path[n].link, path[n].dir)
				if n > 0:
					points.append(pair[0])
				points.append(pair[1])
			points.append(to)
			return points
		var node := far_node(graph, cur.link, cur.dir)
		var exits: Array = graph.exits(node, cur.link)
		if exits.is_empty():
			exits = graph.exits(node, 0) # тупик: разворот
		for e: Dictionary in exits:
			var key: int = e.link * e.dir
			var d: float = cur.d + graph.links[e.link].len
			if not cost.has(key) or d < cost[key]:
				cost[key] = d
				var far: Vector3 = graph.nodes[far_node(graph, e.link, e.dir)].pos
				open.append({link = e.link, dir = e.dir, d = d, f = d + far.distance_to(to), up = cur})
	return [to]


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


## куда убегать с конца связи: от игрока, не в тупик, петлёй у центра; {link, dir}
static func flee_exit(graph: Variant, link: int, dir: int, player: Vector3, center: Vector3) -> Dictionary:
	var node := far_node(graph, link, dir)
	var exits: Array = graph.exits(node, link)
	if exits.is_empty():
		return {link = link, dir = -dir}
	var here: Vector3 = graph.nodes[node].pos
	var back := here.distance_to(center) > LOOP
	var best: Dictionary = exits[0]
	var score := -INF
	for e: Dictionary in exits:
		var far := far_node(graph, e.link, e.dir)
		var at: Vector3 = graph.nodes[far].pos
		var along := (at - here).normalized()
		var s := (at - player).normalized().dot(along) * 100.0
		if back: # далеко от центра: важнее вернуться
			s = s * 0.4 + (center - here).normalized().dot(along) * 100.0
		if graph.exits(far, e.link).is_empty():
			s -= 10000.0 # тупик
		if graph.links[e.link].get("flags") != null and int(graph.links[e.link].flags) & (2 + 16):
			s -= 10000.0 # перекрыто или помеха: там вязнет (в старом коде нет, сделал так)
		if s > score:
			best = e
			score = s
	return {link = best.link, dir = best.dir}

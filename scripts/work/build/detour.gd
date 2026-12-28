class_name BuildDetour
extends RefCounted
## Путь рабочего вокруг машины и вещей площадки: по углам, а не насквозь. Чистая геометрия сверху, без физики.
## Препятствие: {into: мир -> его оси, half: половины x и z, gap: ближе не подходить, turn: где стоит угол пути}.

# ===== что можно крутить =====
const CAR_GAP := 0.4 ## м от борта: ближе путь не проходит
const CAR_TURN := 1.2 ## м от борта: здесь поворачивают за угол
const THING_GAP := 0.25
const THING_TURN := 0.45
const LOW := 0.35 ## м: ниже перешагивает
const HIGH := 1.9 ## м: выше проходит под ним
const TRIES := 6 ## сколько раз добавлять в расчёт то, на что наткнулись
# ==============================


static func box(xf: Transform3D, half: Vector2, gap := THING_GAP, turn := THING_TURN) -> Dictionary:
	var flat := Transform3D(Basis(Vector3.UP, xf.basis.get_euler().y), xf.origin)
	return {xf = flat, into = flat.affine_inverse(), half = half, gap = gap, turn = turn}


static func car_box(car: Car) -> Dictionary:
	return box(car.global_transform, Vector2(car.half.x, car.half.z), CAR_GAP, CAR_TURN)


## твёрдое из place.json: [x, y, z, ширина, высота, глубина, поворот]; {} можно пройти
static func thing_box(site: Transform3D, r: Array) -> Dictionary:
	if r[1] + r[4] / 2.0 < LOW or r[1] - r[4] / 2.0 > HIGH:
		return {}
	return box(site * Transform3D(Basis(Vector3.UP, deg_to_rad(r[6])), Vector3(r[0], r[1], r[2])), Vector2(r[3], r[5]) / 2.0)


static func inside(p: Vector3, b: Dictionary) -> bool:
	var l: Vector3 = b.into * p
	return absf(l.x) < b.half.x + b.gap - 0.01 and absf(l.z) < b.half.y + b.gap - 0.01


## отрезок проходит через препятствие с запасом gap
static func crosses(from: Vector3, to: Vector3, b: Dictionary) -> bool:
	var a: Vector3 = b.into * from
	var d: Vector3 = b.into * to - a
	var near := 0.0
	var far := 1.0
	for pair: Array in [[a.x, d.x, b.half.x], [a.z, d.z, b.half.y]]:
		var edge: float = pair[2] + b.gap - 0.01
		if absf(pair[1]) < 0.0001:
			if absf(pair[0]) >= edge:
				return false
			continue
		var t1: float = (-edge - pair[0]) / pair[1]
		var t2: float = (edge - pair[0]) / pair[1]
		near = maxf(near, minf(t1, t2))
		far = minf(far, maxf(t1, t2))
	return near < far


## ни один отрезок пути не задевает препятствие
static func clear(from: Vector3, points: Array, b: Dictionary) -> bool:
	for p: Vector3 in points:
		if crosses(from, p, b):
			return false
		from = p
	return true


## точка внутри запаса: ближайшее место у его края
static func push_out(p: Vector3, boxes: Array) -> Vector3:
	for b: Dictionary in boxes:
		if not inside(p, b):
			continue
		var l: Vector3 = b.into * p
		var out_x: float = b.half.x + b.gap + 0.02
		var out_z: float = b.half.y + b.gap + 0.02
		if out_x - absf(l.x) < out_z - absf(l.z):
			l.x = out_x if l.x >= 0.0 else -out_x
		else:
			l.z = out_z if l.z >= 0.0 else -out_z
		p = b.xf * l
	return p


## точки от from до to, сама from не входит
static func path(from: Vector3, to: Vector3, boxes: Array) -> Array:
	var a := push_out(from, boxes)
	var b := push_out(to, boxes)
	var used: Array = []
	var rest := boxes.duplicate()
	var way: Array = [b]
	for i in TRIES:
		way = _search(a, b, used)
		var hit := rest.filter(func(o: Dictionary) -> bool: return not clear(a, way, o))
		if hit.is_empty():
			break
		used.append_array(hit)
		rest = rest.filter(func(o: Dictionary) -> bool: return clear(a, way, o))
	if a.distance_to(from) > 0.01:
		way.push_front(a)
	if b.distance_to(to) > 0.01:
		way.append(to)
	return way


## кратчайший путь по углам препятствий; пути нет: прямая
static func _search(a: Vector3, b: Vector3, boxes: Array) -> Array:
	var nodes: Array = [a, b]
	for o: Dictionary in boxes:
		for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var p: Vector3 = o.xf * Vector3(s.x * (o.half.x + o.turn), 0, s.y * (o.half.y + o.turn))
			p.y = a.y
			if not boxes.any(func(x: Dictionary) -> bool: return inside(p, x)):
				nodes.append(p)
	var cost: Array = []
	var back: Array = []
	var open: Array = []
	for i in nodes.size():
		cost.append(0.0 if i == 0 else INF)
		back.append(-1)
		open.append(i)
	while not open.is_empty():
		var now: int = open[0]
		for i: int in open:
			if cost[i] < cost[now]:
				now = i
		open.erase(now)
		if now == 1 or cost[now] == INF:
			break
		for i: int in open:
			var sum: float = cost[now] + (nodes[now] as Vector3).distance_to(nodes[i])
			if sum < cost[i] and not boxes.any(func(x: Dictionary) -> bool: return crosses(nodes[now], nodes[i], x)):
				cost[i] = sum
				back[i] = now
	if cost[1] == INF:
		return [b]
	var out: Array = []
	var at := 1
	while at > 0:
		out.push_front(nodes[at])
		at = back[at]
	return out

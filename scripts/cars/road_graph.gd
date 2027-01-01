extends RefCounted
## Граф дорог (порт shared/RoadGraph). studs, x = восток, z = юг, движение правое.
## Номера узлов и связей с 1, нулевой элемент пустой. lane > 0: по a→b, < 0: по b→a; 1 у осевой.
## t = 0..1 по направлению движения. Данные assets/data/road_graph.json: узел [x,z,cross,light].

const CELL := 128.0
const MAXR := 400.0

static var y := 0.6
static var nodes: Array = [null] ## {pos, cross, light, links}
static var links: Array = [null] ## {a, b, fwd, back, w, median, speed, spawn, flags, len}
static var _grid := {}
static var walled := {} ## id связи -> true: на полосе дом или забор (road_blocks.json), поток сюда не едет
static var _main := {} ## ответ main_part()


static func _static_init() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/road_graph.json"))
	if data is Dictionary:
		load_data(data)
	var blocks: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/road_blocks.json"))
	if blocks is Dictionary:
		for w: Array in blocks.get("walls", []):
			walled[int(w[0])] = true


static func load_data(data: Dictionary) -> void:
	y = data.get("y", 0.6)
	nodes = [null]
	links = [null]
	_grid = {}
	walled = {}
	_main = {}
	for n: Array in data.nodes:
		nodes.append({pos = Vector3(n[0], y, n[1]), cross = n[2] > 0, light = n[3] > 0, links = []})
	for l: Array in data.links:
		var id := links.size()
		var a := int(l[0])
		var b := int(l[1])
		var pa: Vector3 = nodes[a].pos
		var pb: Vector3 = nodes[b].pos
		links.append({a = a, b = b, fwd = int(l[2]), back = int(l[3]), w = float(l[4]), median = float(l[5]),
			speed = int(l[6]), spawn = float(l[7]), flags = int(l[8]), len = pa.distance_to(pb)})
		nodes[a].links.append(id)
		nodes[b].links.append(id)
		for cx in range(floori(minf(pa.x, pb.x) / CELL), floori(maxf(pa.x, pb.x) / CELL) + 1):
			for cz in range(floori(minf(pa.z, pb.z) / CELL), floori(maxf(pa.z, pb.z) / CELL) + 1):
				_grid.get_or_add(Vector2i(cx, cz), []).append(id)


## ближайшая связь: {link, t (по a→b), dist}; {} если дальше MAXR
static func nearest_link(pos: Vector3) -> Dictionary:
	var best := 0
	var bt := 0.0
	var bd := MAXR * MAXR
	var cell := Vector2i(floori(pos.x / CELL), floori(pos.z / CELL))
	var at := Vector2(pos.x, pos.z)
	for ring in int(ceil(MAXR / CELL)) + 1:
		for dx in range(-ring, ring + 1):
			var step := 1 if absi(dx) == ring or ring == 0 else ring * 2
			for dz in range(-ring, ring + 1, step):
				for id: int in _grid.get(cell + Vector2i(dx, dz), []):
					var a: Vector3 = nodes[links[id].a].pos
					var b: Vector3 = nodes[links[id].b].pos
					var s := Vector2(a.x, a.z)
					var e := Vector2(b.x - a.x, b.z - a.z)
					var t := clampf((at - s).dot(e) / e.length_squared(), 0.0, 1.0)
					var d := at.distance_squared_to(s + e * t)
					if d < bd:
						best = id
						bt = t
						bd = d
		if best > 0 and bd <= pow(ring * CELL, 2):
			break
	return {link = best, t = bt, dist = sqrt(bd)} if best > 0 else {}


static func nearest_node(pos: Vector3) -> int:
	var found := nearest_link(pos)
	if found.is_empty():
		return 0
	var l: Dictionary = links[found.link]
	return l.a if found.t < 0.5 else l.b


## смещение полосы вправо от оси по ходу движения
static func lane_offset(link: int, lane: int) -> float:
	var l: Dictionary = links[link]
	var i := absi(lane)
	if l.back == 0:
		return (i - 0.5 - l.fwd / 2.0) * l.w
	if l.fwd == 0:
		return (i - 0.5 - l.back / 2.0) * l.w
	# асфальт лежит поровну по обе стороны оси: на дороге 3+1 полосы сдвигаются к той стороне, где их меньше
	return l.median / 2.0 + (i - 0.5) * l.w - signi(lane) * (l.fwd - l.back) * l.w / 2.0


static func lane_count(link: int, dir: int) -> int:
	return links[link].fwd if dir > 0 else links[link].back


## [точка, направление]
static func lane_point(link: int, lane: int, t: float) -> Array:
	var l: Dictionary = links[link]
	var s: Vector3 = nodes[l.a].pos
	var e: Vector3 = nodes[l.b].pos
	if lane < 0:
		var swap := s
		s = e
		e = swap
	var d := e - s
	var u: Vector3 = d / l.len
	var right := Vector3(-u.z, 0, u.x)
	return [s + d * t + right * lane_offset(link, lane), u]


## выходы из узла: [{link, dir}]; dir 1 ехать a→b, -1 b→a
static func exits(node: int, from_link := 0) -> Array:
	var out := []
	for id: int in nodes[node].links:
		if id == from_link:
			continue
		var l: Dictionary = links[id]
		if l.a == node and l.fwd > 0:
			out.append({link = id, dir = 1})
		elif l.b == node and l.back > 0:
			out.append({link = id, dir = -1})
	return out


## выходы для потока: без связей, где на полосе стена
static func open_exits(node: int, from_link := 0) -> Array:
	return exits(node, from_link).filter(func(e: Dictionary) -> bool: return not walled.has(e.link))


## связи, по которым можно вести игрока: не перекрыты (флаг 16, walled), и по ним отовсюду можно доехать всюду.
## Остальное: тупики за домами и куски, отрезанные от города. Первый раз звать из главного потока
static func main_part() -> Dictionary:
	if not _main.is_empty():
		return _main
	var next := {} # узел -> куда можно
	var prev := {}
	for id in range(1, links.size()):
		var l: Dictionary = links[id]
		if int(l.flags) & 16 or walled.has(id):
			continue
		if l.fwd > 0:
			next.get_or_add(l.a, []).append(l.b)
			prev.get_or_add(l.b, []).append(l.a)
		if l.back > 0:
			next.get_or_add(l.b, []).append(l.a)
			prev.get_or_add(l.a, []).append(l.b)
	var best := {}
	var tried := {}
	for from: int in next:
		if tried.has(from):
			continue
		var out := _reach(next, from)
		var back := _reach(prev, from)
		var both := {}
		for n: int in out:
			if back.has(n):
				both[n] = true
				tried[n] = true
		if both.size() > best.size():
			best = both
		if best.size() * 2 > next.size(): # больше половины: крупнее уже не найти
			break
	for id in range(1, links.size()):
		var l: Dictionary = links[id]
		if not int(l.flags) & 16 and not walled.has(id) and best.has(l.a) and best.has(l.b):
			_main[id] = true
	return _main


static func _reach(ways: Dictionary, from: int) -> Dictionary:
	var seen := {from: true}
	var queue := [from]
	while not queue.is_empty():
		for n: int in ways.get(queue.pop_back(), []):
			if not seen.has(n):
				seen[n] = true
				queue.append(n)
	return seen


## по какой фазе светофора въезжают в узел в конце связи: "NS" | "EW" | "" (светофора нет)
static func phase_at(link: int, dir: int) -> String:
	var l: Dictionary = links[link]
	var from: Dictionary = nodes[l.a if dir > 0 else l.b]
	var to: Dictionary = nodes[l.b if dir > 0 else l.a]
	# короткая перемычка внутри большого перекрёстка: посередине не останавливаться
	if not to.light or (from.light and l.len < 60.0):
		return ""
	var d: Vector3 = to.pos - from.pos
	return "NS" if absf(d.z) >= absf(d.x) else "EW"

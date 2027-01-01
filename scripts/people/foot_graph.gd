class_name FootGraph
## Перенос shared/Npc/FootGraph.luau. Позиции в метрах. Номера узлов и связей с 1, как в данных.

const Roads := preload("res://scripts/cars/road_graph.gd")
const BLOCKS := "res://assets/data/road_blocks.json" ## tools/road_audit.py; здесь нужны foot и walks
const WALK_WIDE := 2.0 ## м
const WALK_Y := 0.17 ## м
const WALK_JOIN := 12.0 ## м: конец тротуара связываем с узлом ближе этого
const CELL := 40.0 * U.STUD
const NEAR := 60.0 * U.STUD
const CAP := 600

static var pos: PackedVector3Array = [] ## pos[0] пустой: счёт с 1
static var width: PackedFloat32Array = []
static var yard: PackedByteArray = []
static var adj: Array = []
static var adj_link: Array = []
static var flags: PackedInt32Array = []
static var crossed := {} ## переход -> {w: ширина дороги под ним, м, hits: [[м от узла a, полуширина м]]}
static var wild := {} ## переходы без светофора и без зебры рядом: в DEAR раз дороже, больше двух сразу не идут
static var barred := {} ## из них через четыре полосы или две половины проспекта, когда есть обход: пути там нет
static var light_of := {} ## переход -> [номер перекрёстка, "A"|"B" какую дорогу пересекает]
static var _grid := {}
static var _main := PackedByteArray() ## узел -> 1: из него можно дойти до города
const SIGNALS := "res://assets/data/signals.json"
const ZEBRA_NEAR := 12.0 ## м
const DEAR := 5.0
const DEAR_AGAIN := 10.0 ## с дикого перехода уже завернули: к зебре и подальше
const MANY_LANES := 4
const HALVES := 4.0 ## м между осями двух односторонних дорог: это половины одной
const KERB_SLIP := 0.5 ## м: конец связки стоит на краю асфальта
const JOINS := "res://assets/data/npc_links.json" ## tools/port/goals.py: [[x, z, x, z, через дорогу ли]], связки между кусками тротуаров и дорожки к дверям
const PIECE := 60 ## узлов: меньший отдельный кусок это обрывок
const ON_WAY := 3.5 ## м: сбоку от отрезка не дальше, значит он уже на нём
const SAME := 0.3 ## м: конец связки это уже готовый узел


static func ensure() -> void:
	if not pos.is_empty():
		return
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/foot_graph.json"))
	load_data(data)
	var blocks: Variant = JSON.parse_string(FileAccess.get_file_as_string(BLOCKS)) if FileAccess.file_exists(BLOCKS) else null
	if blocks is Dictionary:
		_close(data.links, blocks.get("foot", []))
		_add_walks(blocks.get("walks", []))
	_close(data.links, SchoolStd.closed_links()) # тропинки сквозь новые школы
	var signals: Variant = JSON.parse_string(FileAccess.get_file_as_string(SIGNALS)) if FileAccess.file_exists(SIGNALS) else null
	var zebras: Array = signals.get("zebras", []) if signals is Dictionary else []
	var added: Array = _add_crossings(data.links, signals.get("foot", {})) if signals is Dictionary else []
	var joins: Variant = JSON.parse_string(FileAccess.get_file_as_string(JOINS)) if FileAccess.file_exists(JOINS) else null
	if joins is Array:
		added.append_array(_add_joins(joins))
	_mark_crossings(data.links, zebras)
	for c: Array in added:
		_mark_crossing(c[0], c[1], c[2], zebras)
	_mark_unmarked(zebras)
	_open_only_ways()
	_mark_main()


## переходы по зебрам из signals.json: мешающие связи закрыть, свои узлы и связи добавить.
## foot: {close: [связи], nodes: [[x, z]], links: [[a, b, 1, перекрёсток, "A"|"B"] | [a, b, 0]]}; a, b < 0: новый узел.
## Возвращает новые переходы [[связь, узел a, узел b]]
static func _add_crossings(links: Array, foot: Dictionary) -> Array:
	_close(links, foot.get("close", []))
	var first := pos.size()
	for q: Array in foot.get("nodes", []):
		_add_node(Vector3(q[0], WALK_Y, q[1]))
	var added: Array = []
	for l: Array in foot.get("links", []):
		var a := int(l[0]) if int(l[0]) > 0 else first - int(l[0]) - 1
		var b := int(l[1]) if int(l[1]) > 0 else first - int(l[1]) - 1
		_in_grid(a) # у старого узла могли закрыть все связи
		_in_grid(b)
		var li := link_between(a, b)
		if not li:
			_join(a, b)
			li = flags.size() - 1
		if int(l[2]) == 1:
			flags[li] = 1
			light_of[li] = [int(l[3]), String(l[4])]
			added.append([li, a, b])
	return added


## связки из goals.py; возвращает новые переходы, как _add_crossings
static func _add_joins(joins: Array) -> Array:
	var added: Array = []
	for l: Array in joins:
		var a := _node_at(l[0], l[1])
		var b := _node_at(l[2], l[3])
		if a == b or adj[a].has(b):
			continue
		_join(a, b)
		if int(l[4]) == 1:
			flags[flags.size() - 1] = 1
			added.append([flags.size() - 1, a, b])
	return added


## узел в этой точке, а если его нет, новый
static func _node_at(x: float, z: float) -> int:
	var best := 0
	var bd := SAME
	for cx in range(floori((x - SAME) / CELL), floori((x + SAME) / CELL) + 1):
		for cz in range(floori((z - SAME) / CELL), floori((z + SAME) / CELL) + 1):
			for id: int in _grid.get(Vector2i(cx, cz), []):
				var d := Vector2(x, z).distance_to(Vector2(pos[id].x, pos[id].z))
				if d < bd:
					best = id
					bd = d
	if best == 0:
		_add_node(Vector3(x, WALK_Y, z))
		best = pos.size() - 1
	return best


static func _add_node(p: Vector3) -> void:
	pos.append(p)
	width.append(WALK_WIDE)
	yard.append(0)
	adj.append([])
	adj_link.append([])
	_in_grid(pos.size() - 1)


static func _in_grid(id: int) -> void:
	var k := Vector2i(floori(pos[id].x / CELL), floori(pos[id].z / CELL))
	if not _grid.has(k):
		_grid[k] = []
	if not _grid[k].has(id):
		_grid[k].append(id)


## какую дорогу пересекает каждый переход, есть ли на нём светофор или рядом зебра
static func _mark_crossings(links: Array, zebras: Array) -> void:
	for i in links.size():
		var li := i + 1
		if is_crossing(li):
			_mark_crossing(li, int(links[i][0]), int(links[i][1]), zebras)


static func _mark_crossing(li: int, na: int, nb: int, zebras: Array) -> void:
	var a := Vector2(pos[na].x, pos[na].z)
	var b := Vector2(pos[nb].x, pos[nb].z)
	var from := Vector2i((a.min(b) / U.STUD / Roads.CELL).floor())
	var to := Vector2i((a.max(b) / U.STUD / Roads.CELL).floor())
	var hits := []
	var wide_road := false
	var one_way: Array = [] ## м от a до осей односторонних дорог
	for x in range(from.x, to.x + 1):
		for z in range(from.y, to.y + 1):
			for id: int in Roads._grid.get(Vector2i(x, z), []):
				var road: Dictionary = Roads.links[id]
				var p: Vector3 = Roads.nodes[road.a].pos * U.STUD
				var q: Vector3 = Roads.nodes[road.b].pos * U.STUD
				var at: Variant = Geometry2D.segment_intersects_segment(a, b, Vector2(p.x, p.z), Vector2(q.x, q.z))
				if at == null:
					continue
				var t: float = a.distance_to(at)
				if hits.any(func(h: Array) -> bool: return absf(h[0] - t) < 1.0):
					continue # та же дорога: соседняя клетка или стык связей
				hits.append([t, ((road.fwd + road.back) * road.w + road.median) * 0.5 * U.STUD])
				wide_road = wide_road or road.fwd + road.back >= MANY_LANES or road.median > 0.0
				if road.fwd == 0 or road.back == 0:
					one_way.append(t)
	if hits.is_empty():
		return
	var wide: float = hits.reduce(func(sum: float, h: Array) -> float: return sum + h[1] * 2.0, 0.0)
	crossed[li] = {a = na, w = minf(wide, a.distance_to(b)), hits = hits}
	if light_of.has(li) or zebras.any(func(z: Array) -> bool:
			var c := Vector2(z[0], z[1])
			return Geometry2D.get_closest_point_to_segment(c, a, b).distance_to(c) <= ZEBRA_NEAR):
		return
	wild[li] = true
	if wide_road or (one_way.size() > 1 and one_way.max() - one_way.min() >= HALVES):
		barred[li] = true


## в данных есть связи поперёк дороги без пометки «переход»: люди шагали бы там на дорогу не глядя
static func _mark_unmarked(zebras: Array) -> void:
	for a in range(1, pos.size()):
		for i: int in adj[a].size():
			var b: int = adj[a][i]
			var li: int = adj_link[a][i]
			if b < a or is_crossing(li) or not _over_road(pos[a], pos[b]):
				continue
			_mark_crossing(li, a, b, zebras)
			if not crossed.has(li):
				continue
			var span := Vector2(pos[a].x, pos[a].z).distance_to(Vector2(pos[b].x, pos[b].z))
			if crossed[li].hits.all(func(h: Array) -> bool: return h[0] - h[1] >= -KERB_SLIP and h[0] + h[1] <= span + KERB_SLIP):
				flags[li] |= 1
			else: # конец стоит на самой дороге: это не переход от края до края
				crossed.erase(li)
				wild.erase(li)
				barred.erase(li)


## закрытый переход, без которого до квартала не дойти, остаётся просто диким
static func _open_only_ways() -> void:
	var part := PackedInt32Array()
	part.resize(pos.size())
	for s in range(1, pos.size()):
		if part[s] > 0:
			continue
		part[s] = s
		var todo := PackedInt32Array([s])
		var k := 0
		while k < todo.size():
			var id := todo[k]
			k += 1
			for i: int in adj[id].size():
				var nb: int = adj[id][i]
				if part[nb] == 0 and not barred.has(adj_link[id][i]):
					part[nb] = s
					todo.append(nb)
	for id in range(1, pos.size()):
		for i: int in adj[id].size():
			if barred.has(adj_link[id][i]) and part[id] != part[adj[id][i]]:
				barred.erase(adj_link[id][i])


## ширина проезжей части под переходом, м
static func cross_width(link: int, from: int, to: int) -> float:
	return crossed[link].w if crossed.has(link) else Vector2(pos[from].x, pos[from].z).distance_to(Vector2(pos[to].x, pos[to].z))


## сколько метров от узла from в сторону to до края проезжей части; 0: уже на краю или неизвестно
static func to_edge(link: int, from: int, to: int) -> float:
	if not crossed.has(link):
		return 0.0
	var span := Vector2(pos[from].x, pos[from].z).distance_to(Vector2(pos[to].x, pos[to].z))
	var forward: bool = crossed[link].a == from
	var best := span
	for h: Array in crossed[link].hits:
		best = minf(best, (h[0] if forward else span - h[0]) - h[1])
	return maxf(0.0, best)


## тропинки сквозь стены: убираем из соседей, номера остальных связей не сдвигаются
static func _close(links: Array, closed: Array) -> void:
	for raw: Variant in closed:
		var li := int(raw)
		for end in 2:
			var id := int(links[li - 1][end])
			var i: int = adj_link[id].find(li)
			if i < 0:
				continue
			adj[id].remove_at(i)
			adj_link[id].remove_at(i)
			if adj[id].is_empty():
				var k := Vector2i(floori(pos[id].x / CELL), floori(pos[id].z / CELL))
				_grid[k].erase(id)


## walks: [[[x, z], ...]] в метрах: свободные тротуары у больших дорог
static func _add_walks(walks: Array) -> void:
	var ends: Array = [] ## [узел, первый узел тротуара, последний]
	for run: Array in walks:
		var first := pos.size()
		for q: Array in run:
			_add_node(Vector3(q[0], WALK_Y, q[1]))
			if pos.size() - 1 > first:
				_join(pos.size() - 2, pos.size() - 1)
		var last := pos.size() - 1
		ends.append([first, first, last])
		ends.append([last, first, last])
	for e: Array in ends:
		var to := _near_end(e[0], e[1], e[2])
		if to and not adj[e[0]].has(to):
			_join(e[0], to)


static func _join(a: int, b: int) -> void:
	var li := flags.size()
	flags.append(0)
	adj[a].append(b)
	adj_link[a].append(li)
	adj[b].append(a)
	adj_link[b].append(li)


## ближайший к концу тротуара чужой узел ближе WALK_JOIN по эту сторону дороги; 0: нет
static func _near_end(id: int, first: int, last: int) -> int:
	var at := pos[id]
	var best := 0
	var bd := WALK_JOIN
	var from := Vector2i(floori((at.x - WALK_JOIN) / CELL), floori((at.z - WALK_JOIN) / CELL))
	var to := Vector2i(floori((at.x + WALK_JOIN) / CELL), floori((at.z + WALK_JOIN) / CELL))
	for x in range(from.x, to.x + 1):
		for z in range(from.y, to.y + 1):
			for other: int in _grid.get(Vector2i(x, z), []):
				if other >= first and other <= last:
					continue
				var d := Vector2(at.x, at.z).distance_to(Vector2(pos[other].x, pos[other].z))
				if d < bd and not _over_road(at, pos[other]):
					best = other
					bd = d
	return best


## отрезок (метры) пересекает ось какой-нибудь дороги
static func _over_road(a: Vector3, b: Vector3) -> bool:
	var s := Vector2(a.x, a.z) / U.STUD
	var e := Vector2(b.x, b.z) / U.STUD
	var from := Vector2i((s.min(e) / Roads.CELL).floor())
	var to := Vector2i((s.max(e) / Roads.CELL).floor())
	for x in range(from.x, to.x + 1):
		for z in range(from.y, to.y + 1):
			for li: int in Roads._grid.get(Vector2i(x, z), []):
				var p: Vector3 = Roads.nodes[Roads.links[li].a].pos
				var q: Vector3 = Roads.nodes[Roads.links[li].b].pos
				if Geometry2D.segment_intersects_segment(s, e, Vector2(p.x, p.z), Vector2(q.x, q.z)) != null:
					return true
	return false


## {nodes: [[x,y,z,width,yard]] в studs, links: [[a,b,flags]]}
static func load_data(d: Dictionary) -> void:
	pos = PackedVector3Array([Vector3.ZERO])
	width = PackedFloat32Array([0])
	yard = PackedByteArray([0])
	adj = [[]]
	adj_link = [[]]
	flags = PackedInt32Array([0])
	_grid = {}
	_main = PackedByteArray()
	crossed = {}
	wild = {}
	barred = {}
	light_of = {}
	for n: Array in d.nodes:
		var p := U.p(n[0], n[1], n[2])
		var k := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
		if not _grid.has(k):
			_grid[k] = []
		_grid[k].append(pos.size())
		pos.append(p)
		width.append(n[3] * U.STUD)
		yard.append(int(n[4]) % 2)
		adj.append([])
		adj_link.append([])
	for l: Array in d.links:
		var a := int(l[0])
		var b := int(l[1])
		var li := flags.size()
		flags.append(int(l[2]))
		adj[a].append(b)
		adj_link[a].append(li)
		adj[b].append(a)
		adj_link[b].append(li)
	for id in range(1, pos.size()): # узлы без связей (убраны с проезжей части): номер живёт, но его не находят
		if adj[id].is_empty():
			_grid[Vector2i(floori(pos[id].x / CELL), floori(pos[id].z / CELL))].erase(id)


static func count() -> int:
	return maxi(0, pos.size() - 1)


## ближайший узел не дальше NEAR; 0: нет
static func nearest(p: Vector3) -> int:
	var best := 0
	var bd := NEAR * NEAR
	var cx := floori(p.x / CELL)
	var cz := floori(p.z / CELL)
	for ring in ceili(NEAR / CELL) + 1:
		for dx in range(-ring, ring + 1):
			for dz in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dz)) != ring:
					continue
				for id: int in _grid.get(Vector2i(cx + dx, cz + dz), []):
					var q := pos[id]
					var d := (q.x - p.x) * (q.x - p.x) + (q.z - p.z) * (q.z - p.z)
					if d < bd:
						best = id
						bd = d
		if best and bd <= (ring * CELL) * (ring * CELL):
			break
	return best


static func neighbors(id: int) -> Array:
	return adj[id] if id > 0 and id < adj.size() else []


## соседи, к которым не надо идти через дикий переход; других нет: все
static func calm_neighbors(id: int) -> Array:
	var fine := neighbors(id).filter(func(i: int) -> bool: return not wild.has(link_between(id, i)))
	return fine if not fine.is_empty() else neighbors(id)


## узел, с которого человек в точке p идёт к to. Ближний узел бывает чужим: тогда переход, на котором он стоит
static func start_node(p: Vector3, to: int) -> int:
	var near := nearest(p)
	if link_between(near, to) > 0 or (near == to and not on_road(p)): # сменил путь посреди дороги: он всё ещё на переходе
		return near
	var at := Vector2(p.x, p.z)
	for nb: int in neighbors(to):
		if is_crossing(link_between(nb, to)) and Geometry2D.get_closest_point_to_segment(at,
				Vector2(pos[nb].x, pos[nb].z), Vector2(pos[to].x, pos[to].z)).distance_to(at) < ON_WAY:
			return nb
	return near


static func link_between(a: int, b: int) -> int:
	var i: int = neighbors(a).find(b)
	return adj_link[a][i] if i >= 0 else 0


static func is_crossing(link: int) -> bool:
	return link > 0 and flags[link] % 2 == 1


static func cross_phase(link: int) -> String:
	var f := flags[link] if link > 0 else 0
	if (f >> 1) % 2 == 1:
		return "NS"
	if (f >> 2) % 2 == 1:
		return "EW"
	return ""


static func _push(heap: Array, f: float, id: int) -> void:
	heap.append([f, id])
	var i := heap.size() - 1
	while i > 0 and heap[(i - 1) / 2][0] > heap[i][0]:
		var up := (i - 1) / 2
		var t: Array = heap[i]
		heap[i] = heap[up]
		heap[up] = t
		i = up


static func _pop(heap: Array) -> int:
	var top: int = heap[0][1]
	var last: Array = heap.pop_back()
	if not heap.is_empty():
		heap[0] = last
		var i := 0
		while true:
			var m := i
			for c: int in [i * 2 + 1, i * 2 + 2]:
				if c < heap.size() and heap[c][0] < heap[m][0]:
					m = c
			if m == i:
				break
			var t: Array = heap[i]
			heap[i] = heap[m]
			heap[m] = t
			i = m
	return top


## A* по частям: step(n) раскрывает не больше n узлов. Готово: done, путь в out ([] если пути нет или он дальше cap)
class Search extends RefCounted:
	var from := 0
	var to := 0
	var cap := CAP
	var shut := 0 ## связь, по которой не идти: там не дождался
	var dear := DEAR ## во столько раз дороже дикие переходы
	var done := false
	var out: Array = []
	var _heap: Array = []
	var _g := {}
	var _prev := {}
	var _closed := {}

	func _init(a: int, b: int, limit := CAP, no_link := 0) -> void:
		from = a
		to = b
		cap = limit
		shut = no_link
		if FootGraph.wild.has(shut):
			dear = DEAR_AGAIN
		if a <= 0 or b <= 0 or a >= FootGraph.pos.size() or b >= FootGraph.pos.size():
			done = true
			return
		_g[a] = 0.0
		FootGraph._push(_heap, FootGraph.pos[a].distance_to(FootGraph.pos[b]), a)

	func step(most: int) -> bool:
		if done:
			return true
		var end := FootGraph.pos[to]
		while not done:
			if _heap.is_empty():
				done = true
				break
			var cur := FootGraph._pop(_heap)
			if cur == to:
				out = [cur]
				while _prev.has(cur):
					cur = _prev[cur]
					out.append(cur)
				out.reverse()
				done = true
				break
			if _closed.has(cur):
				continue
			_closed[cur] = true
			if _closed.size() > cap:
				done = true
				break
			var list: Array = FootGraph.adj[cur]
			for i in list.size():
				var nb: int = list[i]
				var li: int = FootGraph.adj_link[cur][i]
				if _closed.has(nb) or (shut > 0 and li == shut) or FootGraph.barred.has(li):
					continue
				var ng: float = _g[cur] + FootGraph.pos[cur].distance_to(FootGraph.pos[nb]) * (dear if FootGraph.wild.has(li) else 1.0)
				if not _g.has(nb) or ng < _g[nb]:
					_g[nb] = ng
					_prev[nb] = cur
					FootGraph._push(_heap, ng + FootGraph.pos[nb].distance_to(end), nb)
			most -= 1
			if most <= 0:
				break
		return done


## A*: узлы от a до b включительно; [] если нет пути или дальше CAP. shut: связь, по которой не идти
static func path(a: int, b: int, shut := 0) -> Array:
	var s := Search.new(a, b, CAP, shut)
	s.step(CAP + 1)
	return s.out


## путь без точек за спиной: человек уже на этом отрезке, назад к ближнему узлу не идёт
static func ahead(way: Array, from: Vector3) -> Array:
	var out := way.duplicate()
	var p := Vector2(from.x, from.z)
	while out.size() > 1:
		var a := Vector2(out[0].x, out[0].z)
		var b := Vector2(out[1].x, out[1].z)
		var q := Geometry2D.get_closest_point_to_segment(p, a, b)
		if q.distance_to(p) > ON_WAY or (q.distance_to(a) < 0.3 and p.distance_to(a) > 1.0):
			break
		out.remove_at(0)
	return out


## ближайшая дорога: {middle: точка на оси, half: м до края, dist: м до оси}; {} если рядом нет
static func _road(p: Vector3) -> Dictionary:
	var got := Roads.nearest_link(p / U.STUD)
	if got.is_empty():
		return {}
	var l: Dictionary = Roads.links[got.link]
	var a: Vector3 = Roads.nodes[l.a].pos * U.STUD
	var b: Vector3 = Roads.nodes[l.b].pos * U.STUD
	return {middle = a.lerp(b, got.t), half = ((l.fwd + l.back) * l.w + l.median) * 0.5 * U.STUD, dist = got.dist * U.STUD}


## место на проезжей части
static func on_road(p: Vector3) -> bool:
	var r := _road(p)
	return not r.is_empty() and r.dist < r.half


## ближний край дороги, на метр за проезжей частью; сама точка, если она не на дороге
static func kerb(p: Vector3) -> Vector3:
	var r := _road(p)
	if r.is_empty() or r.dist >= r.half:
		return p
	var out := Vector3(p.x - r.middle.x, 0, p.z - r.middle.z)
	out = out.normalized() if out.length() > 0.05 else Vector3.RIGHT
	var at: Vector3 = Vector3(r.middle.x, p.y, r.middle.z) + out * (r.half + 1.0)
	var node := nearest(at) # у перекрёстка край одной дороги бывает серединой другой: тогда к тротуару
	return pos[node] if node and on_road(at) else at


## узел на обрывке тропинки, с которого никуда не дойти
static func is_stub(id: int) -> bool:
	return id < _main.size() and _main[id] == 0


## отметить узлы кусков, где не меньше PIECE узлов
static func _mark_main() -> void:
	_main = PackedByteArray()
	_main.resize(pos.size())
	var seen := PackedByteArray()
	seen.resize(pos.size())
	for s in range(1, pos.size()):
		if seen[s] or adj[s].is_empty():
			continue
		var part := PackedInt32Array([s])
		seen[s] = 1
		var i := 0
		while i < part.size():
			for nb: int in adj[part[i]]:
				if not seen[nb]:
					seen[nb] = 1
					part.append(nb)
			i += 1
		if part.size() >= PIECE:
			for id: int in part:
				_main[id] = 1


## сосед, который сильнее всего уводит от угрозы; в тупике 0
static func flee_step(id: int, threat: Vector3) -> int:
	if id <= 0 or id >= pos.size():
		return 0
	var n := pos[id]
	var away := n - threat
	away = away.normalized() if away.length() > 0.01 * U.STUD else Vector3.RIGHT
	var here := n.distance_to(threat)
	var best := 0
	var score := -INF
	for nb: int in adj[id]:
		var p := pos[nb]
		var step := p - n
		var s := step.normalized().dot(away) if step.length() > 0.01 * U.STUD else 0.0
		if p.distance_to(threat) < here - 2.0 * U.STUD: # мимо угрозы не бежать
			s -= 2.0
		if adj[nb].size() == 1:
			s -= 0.5 # тупик
		if s > score:
			best = nb
			score = s
	return 0 if score < -1.0 else best

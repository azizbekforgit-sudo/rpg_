class_name FootGraph
## Перенос shared/Npc/FootGraph.luau. Позиции в метрах. Номера узлов и связей с 1, как в данных.

const Roads := preload("res://scripts/cars/road_graph.gd")
const BLOCKS := "res://assets/data/road_blocks.json" ## tools/road_audit.py; здесь нужны foot и walks
const WALK_WIDE := 2.0 ## м
const WALK_Y := 0.17 ## м
const WALK_JOIN := 12.0 ## м: конец тротуара связываем с узлом ближе этого
const CELL := 40.0 * U.STUD
const NEAR := 60.0 * U.STUD
const CAP := 400

static var pos: PackedVector3Array = [] ## pos[0] пустой: счёт с 1
static var width: PackedFloat32Array = []
static var yard: PackedByteArray = []
static var adj: Array = []
static var adj_link: Array = []
static var flags: PackedInt32Array = []
static var _grid := {}


static func ensure() -> void:
	if not pos.is_empty():
		return
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/foot_graph.json"))
	load_data(data)
	var blocks: Variant = JSON.parse_string(FileAccess.get_file_as_string(BLOCKS)) if FileAccess.file_exists(BLOCKS) else null
	if blocks is Dictionary:
		_close(data.links, blocks.get("foot", []))
		_add_walks(blocks.get("walks", []))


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
			var p := Vector3(q[0], WALK_Y, q[1])
			var k := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
			if not _grid.has(k):
				_grid[k] = []
			_grid[k].append(pos.size())
			pos.append(p)
			width.append(WALK_WIDE)
			yard.append(0)
			adj.append([])
			adj_link.append([])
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


## A*: узлы от a до b включительно; [] если нет пути или дальше CAP
static func path(a: int, b: int) -> Array:
	if a <= 0 or b <= 0 or a >= pos.size() or b >= pos.size():
		return []
	var heap: Array = []
	var g := {a: 0.0}
	var from := {}
	var done := {}
	var expanded := 0
	_push(heap, pos[a].distance_to(pos[b]), a)
	while not heap.is_empty():
		var cur := _pop(heap)
		if cur == b:
			var out := [cur]
			while from.has(cur):
				cur = from[cur]
				out.push_front(cur)
			return out
		if done.has(cur):
			continue
		done[cur] = true
		expanded += 1
		if expanded > CAP:
			return []
		for nb: int in adj[cur]:
			var ng: float = g[cur] + pos[cur].distance_to(pos[nb])
			if not done.has(nb) and (not g.has(nb) or ng < g[nb]):
				g[nb] = ng
				from[nb] = cur
				_push(heap, ng + pos[nb].distance_to(pos[b]), nb)
	return []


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

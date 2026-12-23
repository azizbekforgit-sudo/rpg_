class_name FootGraph
## Перенос shared/Npc/FootGraph.luau. Позиции в метрах. Номера узлов и связей с 1, как в данных.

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
	if pos.is_empty():
		load_data(JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/foot_graph.json")))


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

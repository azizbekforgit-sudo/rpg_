class_name TrafficCore
extends RefCounted
## Ядро трафика (порт RoadGraphTraffic): полоса, дистанция, перекрёсток, светофор, помеха, паника.
## Без физики и узлов. Всё в studs. obstacles = [{pos, r}].

const G := preload("res://scripts/cars/road_graph.gd")
const M := 1.0 / 0.28
const LEN := 16.0
const SPEEDS := [20.0 / 3.6 * M, 40.0 / 3.6 * M, 60.0 / 3.6 * M]
const ACCEL := 14.0
const BRAKE := 40.0
const TURN_SPEED := 22.0 / 3.6 * M
const MIN_GAP := 8.0 ## просвет между бамперами: MIN_GAP + скорость × HEADWAY
const HEADWAY := 1.0
const LOOK := 160.0 ## на сколько вперёд строить маршрут
const CYCLE := [[18.0, "NS"], [3.0, "NSy"], [18.0, "EW"], [3.0, "EWy"], [8.0, "ped"]]
const PERIOD := 50.0


class Turn:
	var p0: Vector3
	var p1: Vector3
	var p2: Vector3
	var len := 0.1


class Lane:
	var link := 0
	var dir := 1
	var i := 1
	func _init(l: int, d: int, n: int) -> void:
		link = l
		dir = d
		i = n


class Step:
	var lane: Lane
	var turn: Turn
	var straight := true
	var side := 0
	var granted := false


class Rec:
	var id := 0
	var model := "sedan"
	var lane: Lane
	var s := 0.0 ## вдоль полосы; < 0 = ещё на повороте
	var turn: Turn
	var from := 0 ## с какой полосы въехал
	var ahead: Array[Step] = []
	var speed := 0.0
	var state := "Cruise" ## Cruise Follow Light Yield Blocked Panic Gone
	var reason := ""
	var stopped := 0.0
	var light_at := -1000.0 ## когда в голове очереди был красный
	var blocked := 0.0
	var panic := 0.0
	var siren := false
	var hold := false
	var horn := false
	var held := {} ## занятые перекрёстки
	var plan: Array = [] ## Lane: маршрут к вызову
	var pos: Vector3
	var look: Vector3


var rnd := RandomNumberGenerator.new()
var random: Callable = func() -> float: return rnd.randf()
var cars := {} ## id -> Rec
var next_id := 0
var gone := 0
var _keys := {} ## ключ полосы -> Array[Rec]
var _held := {} ## перекрёсток -> {id: {from, lane, angle, straight, heading}}
var _coming := {}
var _spans := {}
var _cluster := {} ## узел -> общий перекрёсток


# ---- светофоры: общий цикл ----
static func phase_now(t: float) -> Array:
	var x := fposmod(t, PERIOD)
	for c: Array in CYCLE:
		if x < c[0]:
			return [c[1], c[0] - x]
		x -= c[0]
	return ["ped", 0.0]


static func light(phase: String, t: float) -> String:
	var now: String = phase_now(t)[0]
	if now == phase:
		return "green"
	return "yellow" if now == phase + "y" else "red"


## сколько секунд ещё идти пешеходам, 0 = нельзя
static func walk(t: float) -> float:
	var p := phase_now(t)
	return p[1] if p[0] == "ped" else 0.0


func _init() -> void:
	# перекрёстки, соединённые короткими перемычками, занимаются как один
	var parent := {}
	var find := func(i: int) -> int:
		while parent.has(i) and parent[i] != i:
			i = parent[i]
		return i
	for n in range(1, G.nodes.size()):
		var links: Array = G.nodes[n].links
		var junction := links.size() != 2
		if not junction:
			var a: Dictionary = G.links[links[0]]
			var b: Dictionary = G.links[links[1]]
			junction = a.fwd + a.back != b.fwd + b.back
		if junction:
			parent[n] = n
	for id in range(1, G.links.size()):
		var l: Dictionary = G.links[id]
		if l.len < 45.0 and parent.has(l.a) and parent.has(l.b):
			var a: int = find.call(l.a)
			var b: int = find.call(l.b)
			if a != b:
				parent[a] = b
	for n: int in parent:
		_cluster[n] = find.call(n)


static func _key(l: Lane) -> int:
	return l.link * 32 + l.i * 2 + (1 if l.dir > 0 else 0)


static func _ends(l: Lane) -> Array:
	var link: Dictionary = G.links[l.link]
	return [link.a, link.b] if l.dir > 0 else [link.b, link.a]


## отступ стоп-линии от узла
static func _setback(node: int, link: int) -> float:
	var n: Dictionary = G.nodes[node]
	if n.links.size() < 3:
		return 0.0
	var half := 0.0
	for id: int in n.links:
		if id != link:
			var l: Dictionary = G.links[id]
			half = maxf(half, (l.fwd + l.back) * l.w / 2.0 + l.median / 2.0)
	return minf(half + 3.0, G.links[link].len * 0.45)


## [начало, длина] полосы без перекрёстков
func _span(l: Lane) -> Array:
	var k := l.link * 2 + (1 if l.dir > 0 else 0)
	var v: Array = _spans.get(k, [])
	if v.is_empty():
		var e := _ends(l)
		var a := _setback(e[0], l.link)
		v = [a, maxf(1.0, G.links[l.link].len - a - _setback(e[1], l.link))]
		_spans[k] = v
	return v


func _lane_pos(l: Lane, s: float) -> Array:
	return G.lane_point(l.link, l.i * l.dir, (_span(l)[0] + s) / G.links[l.link].len)


static func _bezier(t: Turn, u: float) -> Array:
	var v := 1.0 - u
	var p := t.p0 * (v * v) + t.p1 * (2.0 * v * u) + t.p2 * (u * u)
	var d := (t.p1 - t.p0) * (2.0 * v) + (t.p2 - t.p1) * (2.0 * u)
	return [p, d.normalized() if d.length() > 1e-3 else (t.p2 - t.p0).normalized()]


func _make_turn(a: Lane, b: Lane) -> Turn:
	var from := _lane_pos(a, _span(a)[1])
	var to := _lane_pos(b, 0.0)
	var t := Turn.new()
	t.p0 = from[0]
	t.p2 = to[0]
	var u0: Vector3 = from[1]
	var u2: Vector3 = to[1]
	var cross := u0.x * u2.z - u0.z * u2.x
	t.p1 = (t.p0 + t.p2) * 0.5
	if u0.dot(u2) < -0.9:
		t.p1 += u0 * 14.0 # разворот
	elif absf(cross) > 0.2:
		var d := t.p2 - t.p0
		var k := (d.x * u2.z - d.z * u2.x) / cross
		if k > 0.0 and k < 80.0:
			t.p1 = t.p0 + u0 * k
	var length := 0.0
	var last := t.p0
	for i in range(1, 9):
		var p: Vector3 = _bezier(t, i / 8.0)[0]
		length += p.distance_to(last)
		last = p
	t.len = maxf(length, 0.1)
	return t


## куда дальше после полосы l
func _choose(l: Lane, forced: Lane) -> Step:
	var to: int = _ends(l)[1]
	var u: Vector3 = G.lane_point(l.link, l.i * l.dir, 1.0)[1]
	var exits: Array = G.exits(to, l.link)
	if exits.is_empty():
		exits = [{link = l.link, dir = -l.dir}]
	var opts := []
	var total := 0.0
	for e: Dictionary in exits:
		var v: Vector3 = G.lane_point(e.link, e.dir, 0.0)[1]
		var cross := u.x * v.z - u.z * v.x # > 0 направо
		var side := 0 if u.dot(v) > 0.7 else (1 if cross > 0 else -1)
		var w := 60.0 if side == 0 else (25.0 if side == 1 else 15.0)
		var link: Dictionary = G.links[e.link]
		if link.w < 6.0:
			w *= 0.1 # узко: объезжать стороной
		if (int(link.flags) >> 4) & 1 == 1:
			w *= 0.02 # на полосе дом или разделитель: только если другого пути нет
		if forced and forced.link == e.link and forced.dir == e.dir:
			opts = [[e, side, 1.0]]
			total = 1.0
			break
		opts.append([e, side, w])
		total += w
	var pick: Array = opts[-1]
	var x: float = random.call() * total
	for o: Array in opts:
		x -= o[2]
		if x <= 0.0:
			pick = o
			break
	var exit: Dictionary = pick[0]
	var side_: int = pick[1]
	var n: int = G.lane_count(exit.link, exit.dir)
	var i := n if side_ == 1 else (1 if side_ == -1 else mini(l.i, n))
	var st := Step.new()
	st.lane = Lane.new(exit.link, exit.dir, i)
	st.turn = _make_turn(l, st.lane)
	st.straight = side_ == 0
	st.side = side_
	return st


func _extend(c: Rec) -> void:
	var total := 0.0
	for st in c.ahead:
		total += _span(st.lane)[1]
	while total < LOOK or c.ahead.size() < 2:
		var last: Lane = c.ahead[-1].lane if not c.ahead.is_empty() else c.lane
		var forced: Lane = null
		for k in c.plan.size() - 1:
			if c.plan[k].link == last.link and c.plan[k].dir == last.dir:
				forced = c.plan[k + 1]
				break
		var st := _choose(last, forced)
		c.ahead.append(st)
		total += _span(st.lane)[1]


func _register(c: Rec) -> void:
	_keys.get_or_add(_key(c.lane), []).append(c)


func _unregister(c: Rec) -> void:
	if _keys.has(_key(c.lane)):
		_keys[_key(c.lane)].erase(c)


func _place(c: Rec) -> void:
	var p: Array = _bezier(c.turn, clampf(1.0 + c.s / c.turn.len, 0.0, 1.0)) if c.s < 0.0 and c.turn else _lane_pos(c.lane, c.s)
	c.pos = p[0]
	c.look = p[1]


## null, если на этом месте уже кто-то есть
func add(link: int, dir: int, s: float, model := "sedan", lane := 1) -> Rec:
	var n: int = G.lane_count(link, dir)
	if n < 1:
		return null
	var l := Lane.new(link, dir, clampi(lane, 1, n))
	s = clampf(s, 0.0, _span(l)[1])
	var p := _lane_pos(l, s)
	for o: Rec in cars.values():
		if o.pos.distance_to(p[0]) < LEN + MIN_GAP:
			return null
	next_id += 1
	var c := Rec.new()
	c.id = next_id
	c.model = model
	c.lane = l
	c.s = s
	c.pos = p[0]
	c.look = p[1]
	cars[c.id] = c
	_register(c)
	_extend(c)
	return c


func _release(c: Rec, cluster: int) -> void:
	c.held.erase(cluster)
	if _held.has(cluster):
		_held[cluster].erase(c.id)


func remove(id: int) -> void:
	var c: Rec = cars.get(id)
	if c == null:
		return
	for cl: int in c.held.keys():
		_release(c, cl)
	for st in c.ahead:
		if st.granted:
			_coming[_key(st.lane)] -= 1
	_unregister(c)
	cars.erase(id)


## кто впереди по маршруту: [просвет между бамперами, скорость, кто]
func _leader(c: Rec) -> Array:
	var best := INF
	var bv := 0.0
	var br: Rec = null
	var mine := _key(c.lane)
	var len_: float = _span(c.lane)[1]
	for o: Rec in _keys.get(mine, []):
		if o != c and (o.s > c.s or (o.s == c.s and o.id < c.id)):
			var gap := o.s - c.s - LEN
			if gap < best:
				best = gap
				bv = o.speed
				br = o
	# передний свернул не туда, куда я, но ещё не ушёл с моего места
	for o: Rec in cars.values():
		if o != c and o.s < LEN and o.turn:
			var gap := INF
			if o.from == mine:
				gap = len_ - c.s + o.turn.len + o.s - LEN
			elif c.s < 0.0 and o.from == c.from and (o.s > c.s or (o.s == c.s and o.id < c.id)):
				gap = o.s - c.s - LEN
			if gap < best:
				best = gap
				bv = o.speed
				br = o
	if best < INF:
		return [best, bv, br]
	var d := len_ - c.s
	for st in c.ahead:
		if d > LOOK:
			break
		d += st.turn.len
		for o: Rec in _keys.get(_key(st.lane), []):
			if o != c and d + o.s - LEN < best:
				best = d + o.s - LEN
				bv = o.speed
				br = o
		if best < INF:
			break
		d += _span(st.lane)[1]
	return [best, bv, br]


## точка на d studs впереди
func _point_ahead(c: Rec, d: float) -> Vector3:
	var s := c.s + d
	var len_: float = _span(c.lane)[1]
	if s <= len_:
		if s < 0.0 and c.turn:
			return _bezier(c.turn, clampf(1.0 + s / c.turn.len, 0.0, 1.0))[0]
		return _lane_pos(c.lane, s)[0]
	s -= len_
	for st in c.ahead:
		if s <= st.turn.len:
			return _bezier(st.turn, s / st.turn.len)[0]
		s -= st.turn.len
		var l: float = _span(st.lane)[1]
		if s <= l:
			return _lane_pos(st.lane, s)[0]
		s -= l
	var last: Lane = c.ahead[-1].lane
	return _lane_pos(last, _span(last)[1])[0]


func _obstacle_gap(c: Rec, obstacles: Array) -> float:
	var reach := c.speed * 1.5 + 6.0 * M
	# сначала отсеять далёкие, точки маршрута считать только ради близких
	var close := []
	for o: Dictionary in obstacles:
		var dx: float = o.pos.x - c.pos.x
		var dz: float = o.pos.z - c.pos.z
		var r: float = reach + LEN + o.r + 4.0
		if dx * dx + dz * dz < r * r:
			close.append(o)
	if close.is_empty():
		return INF
	var d := LEN / 2.0
	while d <= reach + LEN / 2.0:
		var p := _point_ahead(c, d)
		for o: Dictionary in close:
			var dx: float = o.pos.x - p.x
			var dz: float = o.pos.z - p.z
			var r: float = o.r + 3.2
			if dx * dx + dz * dz < r * r:
				return maxf(0.0, d - LEN / 2.0 - o.r - 2.0)
		d += 4.0
	return INF


static func _compatible(a: Dictionary, b: Dictionary) -> bool:
	if a.from == b.from:
		# с одного подъезда: правая полоса не должна уходить левее левой
		return a.lane == b.lane or (a.lane - b.lane) * (a.angle - b.angle) > 0
	return a.straight and b.straight and (a.heading as Vector3).dot(b.heading) < -0.9


## можно ли въехать из конца полосы на следующую: "" да, иначе почему нет
func _may_enter(c: Rec, t: float) -> String:
	var st := c.ahead[0]
	var e := _ends(c.lane)
	var cluster: int = _cluster.get(e[1], 0)
	var inside: bool = cluster != 0 and _cluster.get(e[0], 0) == cluster and c.held.has(cluster)
	if not inside and not c.siren:
		var phase: String = G.phase_at(c.lane.link, c.lane.dir)
		if phase != "" and light(phase, t) != "green":
			# на жёлтый проезжает тот, кто уже не успеет остановиться
			var can: bool = c.speed * c.speed / (2.0 * BRAKE) <= _span(c.lane)[1] - c.s + 1.0
			if light(phase, t) == "red" or can:
				return "Light"
	if cluster == 0 or c.held.has(cluster):
		return ""
	# не выезжать на перекрёсток, если за ним некуда встать
	var k := _key(st.lane)
	var tail := INF
	for o: Rec in _keys.get(k, []):
		if o != c:
			tail = minf(tail, o.s)
	var next_len: float = _span(st.lane)[1]
	var far: int = _ends(st.lane)[1]
	var need: float = (_coming.get(k, 0) + 1) * (LEN + 2.0)
	if c.stopped < 12.0 and _cluster.get(far, 0) != cluster and tail < minf(need, next_len) - LEN / 2.0:
		return "Yield"
	var look: Vector3 = _lane_pos(c.lane, 0.0)[1]
	var out: Vector3 = _lane_pos(st.lane, 0.0)[1]
	var mine := {
		from = _key(Lane.new(c.lane.link, c.lane.dir, 0)),
		lane = c.lane.i,
		angle = atan2(look.x * out.z - look.z * out.x, look.dot(out)), # > 0 направо
		straight = st.straight,
		heading = look,
	}
	for o: Rec in cars.values():
		if o != c and o.stopped > c.stopped + 8.0 and o.stopped < 16.0 and o.reason == "Yield":
			if _cluster.get(_ends(o.lane)[1], 0) == cluster:
				return "Yield"
	var h: Dictionary = _held.get_or_add(cluster, {})
	for id: int in h:
		var holder: Rec = cars.get(id)
		if id != c.id and not _compatible(mine, h[id]) and not (c.stopped > 14.0 and holder and holder.stopped > 10.0):
			return "Yield"
	h[c.id] = mine
	c.held[cluster] = true
	return ""


## наложатся ли кузова (коробки 15 × 6.6)
static func overlaps(pa: Vector3, la: Vector3, pb: Vector3, lb: Vector3) -> bool:
	var d := pb - pa
	if d.x * d.x + d.z * d.z > 290.0:
		return false
	for x: Vector3 in [la, lb, Vector3(-la.z, 0, la.x), Vector3(-lb.z, 0, lb.x)]:
		var ha := 7.5 * absf(la.x * x.x + la.z * x.z) + 3.3 * absf(la.x * x.z - la.z * x.x)
		var hb := 7.5 * absf(lb.x * x.x + lb.z * x.z) + 3.3 * absf(lb.x * x.z - lb.z * x.x)
		if absf(d.x * x.x + d.z * x.z) > ha + hb:
			return false
	return true


## кто помешает проехать move вперёд (наезда не бывает по построению)
func _hit_after(c: Rec, move: float) -> Rec:
	var near := []
	for o: Rec in cars.values():
		var dx := o.pos.x - c.pos.x
		var dz := o.pos.z - c.pos.z
		if o != c and dx * dx + dz * dz < pow(18.0 + move, 2):
			near.append(o)
	if near.is_empty():
		return null
	var p := _point_ahead(c, move)
	var look := _point_ahead(c, move + 1.5) - p
	look = look.normalized() if look.length() > 0.05 else c.look
	for o: Rec in near:
		if overlaps(p, look, o.pos, o.look):
			return o
	return null


func step(dt: float, t: float, obstacles: Array = []) -> void:
	var ids := cars.keys()
	ids.sort()
	for id: int in ids:
		var c: Rec = cars.get(id)
		if c:
			_step_car(c, dt, t, obstacles)


func _step_car(c: Rec, dt: float, t: float, obstacles: Array) -> void:
	_extend(c)
	var link: Dictionary = G.links[c.lane.link]
	var want: float = SPEEDS[link.speed] if link.speed < SPEEDS.size() else SPEEDS[1]
	if c.panic > 0.0:
		c.panic -= dt
		want *= 1.5
	elif c.siren:
		want *= 1.4
	var state := "Panic" if c.panic > 0.0 else "Cruise"
	var reason := ""
	if c.hold:
		want = 0.0
		reason = "Blocked"
	var len_: float = _span(c.lane)[1]
	var st := c.ahead[0]
	if c.s < 0.0 or (len_ - c.s < 40.0 and st.side != 0):
		want = minf(want, TURN_SPEED)

	var limit := INF # сколько ещё можно проехать
	var lead := _leader(c)
	var gap: float = lead[0]
	if gap < INF:
		var v := maxf(0.0, lead[1] + (gap - MIN_GAP - c.speed * HEADWAY) * 0.8)
		if v < want:
			want = v
			state = "Follow"
			reason = ""
			# очередь за светофором: красный впереди виден всей колонне
			var front: Rec = lead[2]
			if front and t - front.light_at < 0.3:
				c.light_at = front.light_at
				reason = "Light"
		limit = maxf(0.0, gap - 2.0)

	# въезд на следующую полосу
	var d := len_ - c.s
	if d <= c.speed * c.speed / (2.0 * BRAKE) + 12.0 and not st.granted:
		var why := _may_enter(c, t)
		if why == "Light":
			c.light_at = t
		if why == "":
			st.granted = true
			_coming[_key(st.lane)] = _coming.get(_key(st.lane), 0) + 1
		else:
			var v := sqrt(2.0 * BRAKE * 0.7 * maxf(0.0, d - 0.5))
			if v < want:
				want = v
				state = why
				reason = why
			limit = minf(limit, maxf(0.0, d))

	if not obstacles.is_empty():
		var og := _obstacle_gap(c, obstacles)
		if og < INF:
			var v := sqrt(2.0 * BRAKE * 0.7 * og)
			if v < want:
				want = v
				state = "Blocked"
				reason = "Blocked"
			limit = minf(limit, og)

	c.speed = minf(want, c.speed + ACCEL * dt) if want > c.speed else maxf(want, c.speed - BRAKE * dt)
	var move := minf(c.speed * dt, limit)
	if move > 0.0:
		var o := _hit_after(c, move)
		if o:
			move = 0.0
			state = "Yield"
			reason = "Yield"
			if t - o.light_at < 0.3:
				c.light_at = o.light_at
				reason = "Light"
	if move < c.speed * dt:
		c.speed = move / dt
	c.s += move

	c.stopped = c.stopped + dt if c.speed < 1.0 else 0.0
	# помеха: сигналит через 5 с, объезжает соседней полосой через 12 с
	if state == "Blocked":
		c.blocked += dt
		c.horn = c.blocked > 5.0
		if c.blocked > 12.0 and c.s >= 0.0:
			_change_lane(c)
	else:
		c.blocked = 0.0
		c.horn = false
	c.state = state
	c.reason = reason
	# безнадёжный затор: машина уходит (Gone), служба ставит новую в другом месте
	if c.stopped > 18.0 and reason != "Light" and reason != "Blocked" and not c.siren:
		c.state = "Gone"
		remove(c.id)
		gone += 1
		return

	# переход на следующую полосу
	while true:
		var l: float = _span(c.lane)[1]
		var nx := c.ahead[0]
		if c.s < l or not nx.granted:
			c.s = minf(c.s, l)
			break
		_unregister(c)
		c.from = _key(c.lane)
		c.ahead.pop_front()
		c.s = c.s - l - nx.turn.len
		c.turn = nx.turn
		c.lane = nx.lane
		_register(c)
		_coming[_key(c.lane)] -= 1
		_extend(c)
	# освободить перекрёстки, которые уже позади
	if c.s > LEN * 0.8:
		var e := _ends(c.lane)
		for cl: int in c.held.keys():
			if _cluster.get(e[1], 0) != cl or (_cluster.get(e[0], 0) != cl and not c.ahead[0].granted and len_ - c.s > 30.0):
				_release(c, cl)
	_place(c)


func _change_lane(c: Rec) -> void:
	var n: int = G.lane_count(c.lane.link, c.lane.dir)
	for i: int in [c.lane.i - 1, c.lane.i + 1]:
		if i < 1 or i > n:
			continue
		var other := Lane.new(c.lane.link, c.lane.dir, i)
		if _keys.get(_key(other), []).any(func(o: Rec) -> bool: return absf(o.s - c.s) < LEN + MIN_GAP):
			continue
		var old: Vector3 = _lane_pos(c.lane, c.s)[0]
		_unregister(c)
		for a in c.ahead:
			if a.granted:
				_coming[_key(a.lane)] -= 1
		c.lane = other
		_register(c)
		c.ahead.clear()
		_extend(c)
		var to := _lane_pos(other, c.s + 24.0)
		c.turn = Turn.new()
		c.turn.p0 = old
		c.turn.p1 = old + to[1] * 12.0
		c.turn.p2 = to[0]
		c.turn.len = 26.0
		c.s -= 2.0 # плавный переход по дуге
		c.blocked = 0.0
		return


# ===== вызов служебной машины =====

## точка дороги, ближайшая к цели: сюда и подъезжают, если цель стоит в стороне
static func road_point(target: Vector3) -> Vector3:
	var found: Dictionary = G.nearest_link(target)
	if found.is_empty():
		return target
	var l: Dictionary = G.links[found.link]
	return (G.nodes[l.a].pos as Vector3).lerp(G.nodes[l.b].pos, found.t)


static func plan_length(c: Rec) -> float:
	var sum := 0.0
	for l: Lane in c.plan:
		sum += G.links[l.link].len
	return sum


## машина с сиреной на одной из связей spots; из шести возможных берём с самым коротким путём
func send(model: String, target: Vector3, spots: Array) -> Rec:
	var best: Rec = null
	var best_len := INF
	var found := 0
	var list := spots.duplicate()
	for _i in 30:
		if list.is_empty() or found >= 6:
			break
		var id: int = list.pop_at(int(random.call() * list.size()))
		var dir := 1 if G.lane_count(id, 1) > 0 else -1
		if G.lane_count(id, -dir) > 0 and random.call() < 0.5:
			dir = -dir
		var c := add(id, dir, G.links[id].len * 0.5, model)
		if c == null:
			continue
		c.siren = true
		if route(c, target) and plan_length(c) < best_len:
			if best:
				remove(best.id)
			best = c
			best_len = plan_length(c)
			found += 1
		else:
			if not c.plan.is_empty():
				found += 1
			remove(c.id)
	return best


## true: приехала. Проехала мимо (ушла с пути): строим путь заново
func answer(c: Rec, target: Vector3) -> bool:
	var stop := road_point(target)
	if Vector2(c.pos.x - target.x, c.pos.z - target.z).length() < 45.0 or Vector2(c.pos.x - stop.x, c.pos.z - stop.z).length() < 25.0:
		return true
	if not c.plan.any(func(l: Lane) -> bool: return l.link == c.lane.link):
		route(c, target)
	return false


## кратчайший путь по связям до точки: машина поедет к вызову
func route(c: Rec, target: Vector3) -> bool:
	var goal: Dictionary = G.nearest_link(target)
	if goal.is_empty():
		return false
	var k := func(l: Lane) -> int: return l.link * 2 + (1 if l.dir > 0 else 0)
	var start := Lane.new(c.lane.link, c.lane.dir, 1)
	var open := [{l = start, f = 0.0, d = 0.0}]
	var from := {}
	var cost := {k.call(start): 0.0}
	for _n in 6000:
		if open.is_empty():
			break
		var bi := 0
		for i in range(1, open.size()):
			if open[i].f < open[bi].f:
				bi = i
		var cur: Dictionary = open.pop_at(bi)
		if cur.l.link == goal.link:
			var plan := [cur.l]
			var p: Lane = from.get(k.call(cur.l))
			while p:
				plan.push_front(p)
				p = from.get(k.call(p))
			c.plan = plan
			# уже выданный въезд не трогаем, остальное перестроить
			c.ahead.resize(1 if not c.ahead.is_empty() and c.ahead[0].granted else 0)
			_extend(c)
			return true
		var to: int = _ends(cur.l)[1]
		for e: Dictionary in G.exits(to, cur.l.link):
			var l := Lane.new(e.link, e.dir, 1)
			var d: float = cur.d + G.links[e.link].len
			if not cost.has(k.call(l)) or d < cost[k.call(l)]:
				cost[k.call(l)] = d
				from[k.call(l)] = cur.l
				open.append({l = l, d = d, f = d + (G.nodes[_ends(l)[1]].pos as Vector3).distance_to(target)})
	return false

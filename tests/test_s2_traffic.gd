extends RefCounted
## Ядро трафика: светофор и долгий прогон без наездов и вечных пробок.
const T := preload("res://scripts/cars/traffic_core.gd")
const G := preload("res://scripts/cars/road_graph.gd")
## полный прогон (5 и 10 минут): S2_LONG=1 python tools/godot.py test s2_traffic. В общем наборе 45 с: лимит 300 с на всех
var full := OS.get_environment("S2_LONG") == "1"


func test_cycle(t: Object) -> void:
	t.ok(T.light("NS", 0.0) == "green" and T.light("NS", 19.0) == "yellow" and T.light("NS", 30.0) == "red", "фаза NS")
	t.ok(T.light("EW", 22.0) == "green" and T.light("EW", 40.0) == "yellow" and T.light("EW", 5.0) == "red", "фаза EW")
	t.near(T.walk(43.0), 7.0, 0.001, "пешеходам 7 с")
	t.near(T.walk(10.0), 0.0, 0.001, "пешеходам нельзя")
	t.near(T.walk(93.0), 7.0, 0.001, "цикл 50 с")


## порт tools/test/unit/2_traffic.luau: три района по 20 машин на 10 минут, те же зёрна
func _lcg(seed0: int) -> Callable:
	var state := [seed0]
	return func() -> float:
		state[0] = (state[0] * 48271) % 2147483647
		return state[0] / 2147483647.0


func _overlap(a: T.Rec, b: T.Rec) -> bool:
	var d := b.pos - a.pos
	if d.length() > 16.0:
		return false
	for x: Vector3 in [a.look, Vector3(-a.look.z, 0, a.look.x), b.look, Vector3(-b.look.z, 0, b.look.x)]:
		var ha := 7.0 * absf(a.look.dot(x)) + 3.0 * absf(Vector3(-a.look.z, 0, a.look.x).dot(x))
		var hb := 7.0 * absf(b.look.dot(x)) + 3.0 * absf(Vector3(-b.look.z, 0, b.look.x).dot(x))
		if absf(d.dot(x)) > ha + hb:
			return false
	return true


func _spawn(core: TrafficCore, near: Array) -> void:
	var id: int = near[int(core.random.call() * near.size())]
	var dir := -1 if G.links[id].back > 0 and core.random.call() < 0.5 else 1
	if G.lane_count(id, dir) > 0:
		var at: float = core.random.call() * G.links[id].len
		core.add(id, dir, at, "sedan", 1 + int(core.random.call() * G.lane_count(id, dir)))


func test_old_districts(t: Object) -> void:
	var steps := 6000 if full else 450
	var configs := [[11, Vector3.ZERO, 1500.0], [5, Vector3(1200, 0, 2600), 1500.0], [99, Vector3(300, 0, -500), 900.0]]
	for cfg: Array in (configs if full else configs.slice(0, 1)):
		var core := T.new()
		core.random = _lcg(cfg[0])
		var near: Array = range(1, G.links.size()).filter(func(i: int) -> bool:
			return G.links[i].spawn > 0.2 and (G.nodes[G.links[i].a].pos as Vector3).distance_to(cfg[1]) < cfg[2])
		for _i in 2000:
			if core.cars.size() >= 20:
				break
			_spawn(core, near)
		t.ok(core.cars.size() == 20, "20 машин, зерно %d" % cfg[0])
		var hits := {}
		var stuck := {}
		var moved := 0.0
		for n in range(1, steps + 1):
			core.step(0.1, n * 0.1)
			for _i in 20:
				if core.cars.size() >= 20:
					break
				_spawn(core, near)
			var list := core.cars.values()
			for i in list.size():
				var a: T.Rec = list[i]
				moved += a.speed * 0.1
				if a.stopped > (40.0 if a.reason == "Light" else 20.0):
					stuck[a.id] = true
				for j in range(i + 1, list.size()):
					if _overlap(a, list[j]):
						hits[Vector2i(mini(a.id, list[j].id), maxi(a.id, list[j].id))] = true
		print("  трафик зерно %d: наездов %d, застрявших %d, скорость %.1f км/ч, ушло из затора %d" % [cfg[0], hits.size(), stuck.size(), moved / 20.0 / (steps * 0.1) * 0.28 * 3.6, core.gone])
		t.ok(hits.is_empty() and stuck.is_empty(), "без наездов и застрявших, зерно %d" % cfg[0])
		t.ok(core.gone <= 12, "заторов не много, зерно %d" % cfg[0])


## ставит машины на случайные связи, где в старом коде появляется поток
func _fill(core: TrafficCore, count: int) -> void:
	var spots: Array = range(1, G.links.size()).filter(func(i: int) -> bool: return G.links[i].spawn > 0 and G.links[i].len > 30)
	var tries := 0
	while core.cars.size() < count and tries < 4000:
		tries += 1
		var id: int = spots[core.rnd.randi() % spots.size()]
		var dir := 1 if G.lane_count(id, 1) > 0 else -1
		core.add(id, dir, core.rnd.randf() * G.links[id].len)


func test_long_run(t: Object) -> void:
	var core := T.new()
	core.rnd.seed = 7
	_fill(core, 60)
	t.ok(core.cars.size() == 60, "60 машин")
	var hits := 0
	var worst := 0.0
	var removed := 0
	var moved := 0.0
	var red := 0
	var clock := 0.0
	var steps := 3000 if full else 450
	for n in steps: # по 0.1 с
		clock += 0.1
		core.step(0.1, clock)
		for c: T.Rec in core.cars.values():
			moved += c.speed * 0.1
			red += 1 if c.reason == "Light" else 0
			if c.reason != "Light":
				worst = maxf(worst, c.stopped)
		if n % 10 == 0:
			var list := core.cars.values()
			for i in list.size():
				for j in range(i + 1, list.size()):
					if T.overlaps(list[i].pos, list[i].look, list[j].pos, list[j].look):
						hits += 1
			removed += 60 - core.cars.size()
			_fill(core, 60)
	print("  трафик: машино-кадров у красного %d, " % red, "наложений %d, дольше всех стоял %.1f с, ушло из заторов %d, в среднем %.1f км/ч" % [hits, worst, core.gone, moved / 60.0 / (steps * 0.1) * 0.28 * 3.6])
	t.ok(hits == 0, "без наездов")
	t.ok(worst <= 60.0, "никто не стоит дольше 60 с")
	t.ok(moved / 60.0 / (steps * 0.1) > 10.0, "поток едет")


## сколько машин на какой улице
func test_street_cars(t: Object) -> void:
	var traffic := preload("res://scripts/cars/traffic.gd")
	for id in range(1, G.links.size()):
		var want: Array = traffic.cars_for(id, 0.0)
		if T.avenue(id):
			t.ok(want == [20, 24], "проспект")
			break
	t.ok(traffic.cars_for(0, INF) == [0, 1], "вдали от дорог")


## дорогу перегородили: через 15 с машина разворачивается или объезжает, но не стоит вечно
func test_closed_road(t: Object) -> void:
	for id in range(1, G.links.size()):
		var l: Dictionary = G.links[id]
		if l.fwd != 1 or l.back != 1 or l.len < 300.0:
			continue
		var core := T.new()
		var c: T.Rec = core.add(id, 1, l.len * 0.3)
		var u: Vector3 = (G.nodes[l.b].pos - G.nodes[l.a].pos).normalized()
		var wall := []
		for side in range(-9, 10): # поперёк всей улицы
			wall.append({pos = G.nodes[l.a].pos + u * l.len * 0.6 + Vector3(-u.z, 0, u.x) * side * 4.0, r = 3.4, vel = Vector3.ZERO})
		var turned := false
		for n in 400:
			core.step(0.1, n * 0.1, wall)
			turned = turned or c.lane.dir < 0 or c.lane.link != id
		t.ok(turned, "развернулась у стены")
		return


## задача 69: вызванная полиция доезжает, в том числе к цели в стороне от дороги
func test_police_arrives(t: Object) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var links: Array = range(1, G.links.size()).filter(func(i: int) -> bool:
		return G.links[i].spawn > 0 and G.links[i].len > 30 and (G.nodes[G.links[i].a].pos as Vector3).length() < 2000.0)
	var ok := 0
	for n in 15:
		var core := T.new()
		core.rnd.seed = n
		var l: Dictionary = G.links[links[rng.randi() % links.size()]]
		var u: Vector3 = ((G.nodes[l.b].pos - G.nodes[l.a].pos) as Vector3).normalized()
		var target: Vector3 = (G.nodes[l.a].pos as Vector3).lerp(G.nodes[l.b].pos, rng.randf()) + Vector3(-u.z, 0, u.x) * [0.0, 30.0, 80.0][n % 3]
		var spots := links.filter(func(i: int) -> bool:
			var d: float = ((G.nodes[G.links[i].a].pos + G.nodes[G.links[i].b].pos) * 0.5 as Vector3).distance_to(target)
			return d >= 214.0 and d <= 393.0)
		var c: T.Rec = core.send("police", target, spots)
		if c == null:
			continue
		for step in 450: # 45 с
			core.step(0.1, step * 0.1)
			if not core.cars.has(c.id):
				break
			if step % 5 == 0 and core.answer(c, target):
				ok += 1
				break
	print("  полиция доехала за 45 с: %d из 15" % ok)
	t.ok(ok >= 13, "доезжает")


func _long_link() -> int:
	for id in range(1, G.links.size()):
		var l: Dictionary = G.links[id]
		if l.fwd == 1 and l.back == 1 and l.len > 300.0 and l.w > T.BODY:
			return id
	return 0


## проехал впритирку: машина остаётся в потоке. Едет в неё: становится настоящей заранее
func test_rammed(t: Object) -> void:
	var traffic: Node = preload("res://scripts/cars/traffic.gd").new()
	var id := _long_link()
	var c: T.Rec = traffic.core.add(id, 1, G.links[id].len * 0.5)
	c.speed = 30.0
	var side := Vector3(-c.look.z, 0, c.look.x)
	for gap: float in [7.5, 9.0, 13.0]:
		t.ok(traffic.rammed(c.pos - c.look * 25.0 + side * gap, c.look, c.look * 100.0).is_empty(), "обгон в %.1f studs не задевает" % gap)
		t.ok(traffic.rammed(c.pos + c.look * 40.0 + side * gap, -c.look, -c.look * 80.0).is_empty(), "встречный разъезд в %.1f studs" % gap)
	t.ok(traffic.rammed(c.pos - c.look * 25.0 + side * 2.0, c.look, c.look * 100.0) == [c.id], "сзади в неё")
	t.ok(traffic.rammed(c.pos + side * 20.0, -side, -side * 60.0) == [c.id], "сбоку в неё")
	traffic.free()


## машина игрока тремя кругами, как в traffic.gd
func _body(at: Vector3, look: Vector3, vel := Vector3.ZERO) -> Array:
	return [-0.6, 0.0, 0.6].map(func(part: float) -> Dictionary: return {pos = at - look * 7.8 * part, r = 3.4, vel = vel, mine = true})


## перекрыл полосу: трое объезжают по одному, никто не разворачивается, вбок не быстрее 1,2 м/с
func test_round(t: Object) -> void:
	var core := T.new()
	var id := _long_link()
	var p: Array = G.lane_point(id, 1, 0.5)
	var wall := _body(p[0], p[1])
	var list: Array = []
	for i in 3:
		list.append(core.add(id, 1, G.links[id].len * 0.5 - 50.0 - 30.0 * i))
	var side := 0.0
	var turned := false
	for n in 600:
		core.step(0.05, n * 0.05, wall)
		for c: T.Rec in list:
			side = maxf(side, absf(c.slide))
			turned = turned or c.lane.link == id and c.lane.dir < 0
	for c: T.Rec in list:
		t.ok(c.lane.link != id or c.pos.distance_to(p[0]) > 20.0 and (c.pos - p[0]).dot(p[1]) > 0.0, "объехала")
	t.ok(not turned, "без разворота")
	t.ok(side <= T.SIDE_RATE + 0.01, "вбок плавно")


## игрок едет навстречу по нашей полосе: прижимается вправо и сбавляет, влево не уходит
func test_meet(t: Object) -> void:
	var core := T.new()
	var id := _long_link()
	var c: T.Rec = core.add(id, 1, 30.0)
	c.speed = 30.0
	var look := c.look
	var right := Vector3(-look.z, 0, look.x)
	var at := c.pos + look * 260.0 - right * 4.6 # разойтись можно, если прижаться
	var left := 0.0
	var most := 0.0
	for n in 120:
		at -= look * 50.0 * 0.05
		core.step(0.05, n * 0.05, _body(at, -look, -look * 50.0))
		left = minf(left, c.shift)
		most = maxf(most, c.shift)
	t.ok(left > -0.1, "влево не уходит: %.1f" % left)
	t.ok(most > 2.0, "прижалась вправо: %.1f" % most)


## игрок едет по самому правому краю нашей полосы, встречная полоса пустая: обходит слева на ходу и возвращается
func test_meet_left(t: Object) -> void:
	var core := T.new()
	var id := _long_link()
	var c: T.Rec = core.add(id, 1, 30.0)
	var own: float = T.SPEEDS[G.links[id].speed]
	c.speed = own
	var look := c.look
	var right := Vector3(-look.z, 0, look.x)
	var at := c.pos + look * 260.0 + right * 4.0
	var left := 0.0
	var slow := INF
	var side := 0.0
	for n in 140:
		at -= look * 30.0 * 0.05
		core.step(0.05, n * 0.05, _body(at, -look, -look * 30.0))
		left = minf(left, c.shift)
		side = maxf(side, absf(c.slide))
		if c.lane.link == id and c.s < G.links[id].len * 0.6: # дальше уже тормозит к повороту
			slow = minf(slow, c.speed)
	t.ok(left < -4.0, "обошла слева: %.1f" % left)
	t.ok(slow > own * 0.8, "не встала: %.1f из %.1f" % [slow, own])
	t.ok(side > T.SIDE_RATE and side <= T.MEET_RATE + 0.01, "вбок уверенно: %.1f" % side)


## служебная стоит на полосе: через 4 с она помеха, следующая мигает влево и объезжает
func test_round_parked(t: Object) -> void:
	var core := T.new()
	var id := _long_link()
	var still: T.Rec = core.add(id, 1, G.links[id].len * 0.5)
	still.hold = true
	var c: T.Rec = core.add(id, 1, G.links[id].len * 0.5 - 60.0)
	var wink := false
	var early := false
	for n in 500:
		core.step(0.05, n * 0.05)
		wink = wink or c.wink < 0
		early = early or c.shift < -1.0 and not wink
	t.ok(wink and not early, "сначала поворотник, потом вбок")
	t.ok(c.lane.link != id or c.s > still.s + T.LEN, "объехала")


## авария закрыла обе полосы: улица помечена, убрали машины: снова открыта
func test_shut(t: Object) -> void:
	var core := T.new()
	var id := _long_link()
	var wall := []
	for dir: int in [1, -1]:
		var p: Array = G.lane_point(id, dir, 0.6 if dir > 0 else 0.4)
		wall.append_array(_body(p[0], p[1]))
	core.add(id, 1, G.links[id].len * 0.2)
	var was := false
	for n in 800:
		core.step(0.05, n * 0.05, wall)
		was = was or core.shut.has(id)
	t.ok(was, "улица закрыта")
	core.step(0.05, 41.0)
	t.ok(not core.shut.has(id), "и снова открыта")


## задетая машина возвращается на полосу под своим номером
func test_join(t: Object) -> void:
	var core := T.new()
	var id := _long_link()
	var l: Dictionary = G.links[id]
	var p: Array = G.lane_point(id, 1, 0.4)
	var side := Vector3(-p[1].z, 0, p[1].x)
	t.ok(core.join(77, p[0], side, "van") == null, "стоит поперёк: рано")
	t.ok(core.join(77, p[0] + side * 9.0, p[1], "van") == null, "далеко от полосы: рано")
	var c: T.Rec = core.join(77, p[0] + side * 3.0, p[1], "van")
	t.ok(c != null and core.cars[77] == c and c.lane.dir == 1, "вернулась под своим номером")
	t.ok(c.pos.distance_to(p[0] + side * 3.0) < 0.1, "без скачка с места")
	t.ok(core.join(78, p[0] + p[1] * 8.0, p[1], "van") == null, "место занято")
	for n in 60:
		core.step(0.1, n * 0.1)
	t.ok(absf(c.shift) < 0.1 and c.speed > 5.0, "встала на середину и едет")

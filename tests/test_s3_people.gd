extends RefCounted
## Жители: граф, 80 человек 3 минуты, появление не на глазах, урон.

const PeopleScript := preload("res://scripts/people/people.gd")


func test_path_and_graph(t: Object) -> void:
	FootGraph.ensure()
	t.ok(FootGraph.count() > 100, "узлов %d" % FootGraph.count())
	var a := FootGraph.nearest(Game.SPAWN)
	t.ok(a > 0, "у спавна есть узел")
	var b: int = FootGraph.neighbors(a)[0]
	t.ok(FootGraph.path(a, b).size() >= 2, "путь до соседа")


## 80 жителей, 3 минуты: идут по своим связям, никто не стоит колом
func test_eighty_residents(t: Object) -> void:
	seed(7)
	var p: Node = PeopleScript.new()
	FootGraph.ensure()
	var viewer := {pos = Game.SPAWN, look = Vector3.FORWARD}
	var near_ids: Array = []
	for i in range(1, FootGraph.pos.size()):
		if FootGraph.pos[i].distance_to(Game.SPAWN) < 85.0 and not FootGraph.neighbors(i).is_empty():
			near_ids.append(i)
	for i in 80:
		p.spawn(1 + i % 80, FootGraph.pos[near_ids[i % near_ids.size()]], {keep = true})
	t.near(p.count(), 80, 0, "появились все")
	var last := {}
	var still := {}
	var off := 0.0
	var worst_still := 0.0
	var roads := _roads(Game.SPAWN, 100.0)
	var samples := 0
	var on_road := 0
	for i in 3600:
		p.step(0.05, [viewer])
		for n in p.all():
			if not n.keep:
				continue
			if last.has(n.id) and n.base.distance_to(last[n.id]) < 0.001 and not n.waiting:
				still[n.id] = still.get(n.id, 0.0) + 0.05
				worst_still = maxf(worst_still, still[n.id])
			else:
				still[n.id] = 0.0
			last[n.id] = n.base
			if i % 20 == 0 and n.node and not _crossing(n):
				samples += 1
				if _on_road(roads, n.pos):
					on_road += 1
			# от своей связи в сторону не дальше бокового шага
			if n.at < n.path.size() and n.last_node:
				var a := FootGraph.pos[n.last_node]
				var b: Vector3 = n.path[n.at]
				var q := Geometry3D.get_closest_point_to_segment(n.pos, a, b)
				off = maxf(off, Vector2(q.x - n.pos.x, q.z - n.pos.z).length())
	t.ok(worst_still <= 3.5, "дольше всех стоял %s с" % worst_still)
	print("на проезжей части вне перехода: ", on_road, " из ", samples, " замеров, участков дорог рядом ", roads.size())
	t.ok(roads.size() > 0 and on_road <= samples / 100, "на дороге %d из %d" % [on_road, samples])
	t.ok(off <= 1.05, "от тротуара ушёл на %s м" % off)
	p.free()


## дикий переход: сразу на дороге не больше двух, начавший доходит без остановки посреди полосы
func test_wild_crossing(t: Object) -> void:
	FootGraph.ensure()
	var from := 0
	var to := 0
	var link := 0
	for a in range(1, FootGraph.pos.size()):
		for b: int in FootGraph.neighbors(a):
			var li := FootGraph.link_between(a, b)
			if FootGraph.wild.has(li) and not FootGraph.barred.has(li) and FootGraph.to_edge(li, a, b) > 1.0 and FootGraph.to_edge(li, b, a) > 1.0:
				from = a
				to = b
				link = li
		if link:
			break
	t.ok(link > 0, "дикий переход есть")
	var p: Node = PeopleScript.new()
	for i in 5:
		var id: int = p.spawn(1 + i, FootGraph.pos[from], {keep = true})
		p.move_to(id, [FootGraph.pos[to]], 1.4)
	var most := 0
	var begun := {}
	var stood := 0
	for i in 600:
		p.step(0.05, [])
		var on: Array = p.all().filter(func(n: Variant) -> bool: return n.on_link == link)
		most = maxi(most, on.size())
		for n: Variant in on:
			begun[n.id] = true
			stood += 1 if n.moved <= 0.0 and i > 0 else 0
	t.ok(most >= 1 and most <= PeopleScript.WILD_MOST, "сразу на дороге %d" % most)
	t.ok(stood <= begun.size(), "стояли на дороге %d шагов" % stood)
	p.free()


func test_not_spawned_in_view(t: Object) -> void:
	seed(3)
	var p: Node = PeopleScript.new()
	var v := {pos = Game.SPAWN, look = Vector3.FORWARD}
	var bad := 0
	var seen := {}
	for i in 1200:
		p.step(0.05, [v])
		for n in p.all():
			if not seen.has(n.id):
				seen[n.id] = true
				var d: float = n.pos.distance_to(v.pos)
				if d < 44.0 or PeopleScript.sees(v, n.pos) and d < PeopleScript.SPAWN_SEEN - 1.0:
					bad += 1
	t.ok(seen.size() >= 5, "пришли %d" % seen.size())
	t.ok(bad == 0, "на глазах появилось %d" % bad)
	p.free()


func test_hit_down_and_story(t: Object) -> void:
	var p: Node = PeopleScript.new()
	var kinds: Array = []
	p.stimulus.connect(func(kind: String, _pos: Vector3, _d: Dictionary) -> void: kinds.append(kind))
	var id: int = p.spawn(1, Game.SPAWN)
	t.ok(p.hit(id, 30, {kind = "player", id = 1}), "удар прошёл")
	p.hit(id, 500)
	t.ok(p.get_npc(id).state == "Down" and p.get_npc(id).hp == 0, "упал")
	t.ok(not p.hit(id, 10), "лежачего не бьём")
	t.ok(kinds == ["hit", "hit", "down"], "события %s" % [kinds])
	var safe: int = p.spawn(1, Game.SPAWN, {safe = true, story = true})
	t.ok(not p.hit(safe, 50), "неуязвимый")
	p.free()


## машина: до 10 км/ч отталкивает, до 40 роняет, быстрее лежит. Едет по X, человек чуть сбоку
func test_run_over(t: Object) -> void:
	for c: Array in [[5.0, "Walk"], [25.0, "Fall"], [60.0, "Down"]]:
		var p: Node = PeopleScript.new()
		var id: int = p.spawn(1, Vector3(3, 0, 0.3))
		var step: float = c[0] / 3.6 * 0.05
		for i in int(3.0 / step):
			p._traffic(0.05, [], [{key = 1, pos = Vector3(step * i, 0, 0), driver = {}}])
		var n: Variant = p.get_npc(id)
		t.ok(n.state == c[1], "%d км/ч: %s, ждали %s" % [c[0], n.state, c[1]])
		t.ok(n.pos.z > 0.9, "%d км/ч: убран с пути, z %s" % [c[0], n.pos.z])
		t.ok((n.hp == 0.0) == (c[1] == "Down"), "%d км/ч: здоровье %s" % [c[0], n.hp])
		p.free()


func test_say_once(t: Object) -> void:
	var p: Node = PeopleScript.new()
	var a: int = p.spawn(1, Game.SPAWN)
	var b: int = p.spawn(2, Game.SPAWN + Vector3(3, 0, 0))
	t.ok(p.say(a, "hello", 1), "первый говорит")
	t.ok(not p.say(b, "hello", 1), "второй рядом молчит")
	t.ok(NpcLines.line("hello", "seller", 1, true) != NpcLines.line("hello", "buyer", 1, true), "у продавца свои слова")
	p.free()


func test_car_path(t: Object) -> void:
	var hit := PeopleScript.car_path(Vector3.ZERO, Vector3(5, 0, 0), Vector3(3, 0, 0.5), 0.25)
	t.ok(hit.has("hit"), "наезд")
	var rush := PeopleScript.car_path(Vector3.ZERO, Vector3(1, 0, 0), Vector3(6, 0, 0), 0.1)
	t.ok(rush.has("time"), "предупреждение: %s" % rush)
	t.ok(PeopleScript.car_path(Vector3.ZERO, Vector3(5, 0, 0), Vector3(3, 0, 5), 0.25).is_empty(), "мимо")
	t.ok((rush.line as Vector3).z < 0.0, "прыгать в сторону от пути: %s" % rush.line)
	var truck := Vector3(1.6, 1.5, 4.0)
	t.ok(PeopleScript.car_path(Vector3.ZERO, Vector3(5, 0, 0), Vector3(3, 0, 1.6), 0.25, truck).has("hit"), "широкая машина задевает")


## участки дорог рядом: [a, b, половина ширины]
func _roads(at: Vector3, r: float) -> Array:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/road_graph.json"))
	var out := []
	for l: Array in d.links:
		var a: Array = d.nodes[int(l[0]) - 1]
		var b: Array = d.nodes[int(l[1]) - 1]
		var pa := Vector2(a[0], a[1]) * U.STUD
		var pb := Vector2(b[0], b[1]) * U.STUD
		if Geometry2D.get_closest_point_to_segment(Vector2(at.x, at.z), pa, pb).distance_to(Vector2(at.x, at.z)) < r:
			out.append([pa, pb, ((l[2] + l[3]) * l[4] + l[5]) / 2.0 * U.STUD])
	return out


## идёт по переходу или стоит у него
func _crossing(n: Variant) -> bool:
	var next := FootGraph.nearest(n.path[n.at]) if n.at < n.path.size() else 0
	for a: int in [n.node, n.last_node, next]:
		for nb: int in FootGraph.neighbors(a):
			var link := FootGraph.link_between(a, nb)
			if FootGraph.is_crossing(link) and Geometry2D.get_closest_point_to_segment(Vector2(n.pos.x, n.pos.z),
					Vector2(FootGraph.pos[a].x, FootGraph.pos[a].z), Vector2(FootGraph.pos[nb].x, FootGraph.pos[nb].z)).distance_to(Vector2(n.pos.x, n.pos.z)) < 1.5:
				return true
	return false


func _on_road(roads: Array, at: Vector3) -> bool:
	var p := Vector2(at.x, at.z)
	for r: Array in roads:
		if Geometry2D.get_closest_point_to_segment(p, r[0], r[1]).distance_to(p) < r[2] - 0.3:
			return true
	return false


func test_poi(t: Object) -> void:
	Poi.ensure()
	var bench: Dictionary = Poi.get_point("bench1")
	t.ok(not bench.is_empty() and bench.capacity == 2, "лавка на двоих")
	t.ok(Poi.reserve("bench1", 1) and Poi.reserve("bench1", 2) and not Poi.reserve("bench1", 3), "мест два")
	t.ok(not Poi.find("bench", bench.pos, 1.0).any(func(p: Dictionary) -> bool: return p.id == "bench1"), "занятую не предлагает")
	Poi.release_all(1)
	t.ok(Poi.find("bench", bench.pos, 1.0)[0].id == "bench1", "освободилась")
	Poi.release_all(2)

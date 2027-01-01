extends RefCounted
## Кирпичики машин и свадебная колонна: чистые расчёты, без окна и физики.

const Bricks := preload("res://scripts/life/bricks_car.gd")
const Convoy := preload("res://scripts/life/convoy.gd")
const G := preload("res://scripts/cars/road_graph.gd")
const HALF := Vector3(0.9, 0.7, 2.2)


func test_bumper(t: Object) -> void:
	var car := Transform3D.IDENTITY # нос в -Z, зад в +Z
	var touch := Transform3D(Basis.IDENTITY, Vector3(0, 0, 4.5))
	t.ok(Bricks.bumper(car, HALF, touch, HALF, 2.0) > 2.0, "бампер в бампер: катится")
	t.ok(Bricks.bumper(car, HALF, touch, HALF, 5.0) == 0.0, "быстрее 10 км/ч не толкает")
	t.ok(Bricks.bumper(car, HALF, Transform3D(Basis.IDENTITY, Vector3(0, 0, 8)), HALF, 2.0) == 0.0, "далеко")
	t.ok(Bricks.bumper(car, HALF, Transform3D(Basis.IDENTITY, Vector3(0, 0, -4.5)), HALF, 2.0) == 0.0, "спереди не толкают")
	t.ok(Bricks.bumper(car, HALF, Transform3D(Basis(Vector3.UP, PI / 2), Vector3(0, 0, 4.5)), HALF, 2.0) == 0.0, "боком не толкают")


func test_sheep(t: Object) -> void:
	var way: Vector3 = Bricks.flee(Vector3(5, 0, 0), Vector3.ZERO, Vector3.ZERO, 45.0)
	t.ok(way.x > 0.99, "бежит прочь: %s" % way)
	way = Bricks.flee(Vector3(50, 0, 0), Vector3(45, 0, 0), Vector3.ZERO, 45.0)
	t.ok(way.x < 0.0, "у края возвращается: %s" % way)
	for model: String in ["sheep", "melon"]:
		var node: Node3D = Bricks.make_prop(model)
		t.ok(node != null and not node.find_children("*", "MeshInstance3D", true, false).is_empty(), model)
		node.free()
	t.ok(Bricks.make_prop("non") == null, "чужую вещь не берёт")


func test_goal(t: Object) -> void:
	for yaw: float in [0.0, 1.3, -2.4]:
		var turn := Basis(Vector3.UP, yaw)
		var gate := Vector3(20, 0, 5)
		t.ok(Bricks.crossed(gate + turn * Vector3(0.5, 0, 1), gate + turn * Vector3(0.5, 0, -1), gate, yaw), "в ворота, yaw %s" % yaw)
		t.ok(not Bricks.crossed(gate + turn * Vector3(2, 0, 1), gate + turn * Vector3(2, 0, -1), gate, yaw), "мимо")
		t.ok(not Bricks.crossed(gate + turn * Vector3(0, 0, -1), gate + turn * Vector3(0, 0, 1), gate, yaw), "с другой стороны")


## дорога колонны по настоящему городу: доходит, без разрывов и скачков. Излом -0.27 это настоящий разворот на 150° у [1318, -512]
func test_way(t: Object) -> void:
	G.nearest_link(Vector3.ZERO)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20
	var found := 0
	for k in 40:
		var from: Dictionary = G.links[rng.randi() % G.links.size()]
		var to: Dictionary = G.links[rng.randi() % G.links.size()]
		var a: Vector3 = (G.nodes[from.a].pos + G.nodes[from.b].pos) / 2.0
		var b: Vector3 = (G.nodes[to.a].pos + G.nodes[to.b].pos) / 2.0
		var links: Array = Convoy.plan(a, G.nodes[from.b].pos - G.nodes[from.a].pos, b)
		if links.size() < 2:
			continue
		found += 1
		var path: PackedVector3Array = Convoy.line(links, a, b)
		var sums: PackedFloat32Array = Convoy.lengths(path)
		var gap := 0.0
		var sharp := 1.0
		var last := Vector3.ZERO
		for i in range(1, path.size()):
			var d := path[i] - path[i - 1]
			gap = maxf(gap, d.length())
			if d.length() > 0.3:
				if last != Vector3.ZERO:
					sharp = minf(sharp, last.dot(d.normalized()))
				last = d.normalized()
		t.ok(gap < 25.0, "дыра %.1f м" % gap)
		t.ok(sharp > -0.3, "излом %.2f" % sharp)
		t.ok(path[-1].distance_to(b * U.STUD) < 60.0, "до места %.0f м" % path[-1].distance_to(b * U.STUD))
		var end: Array = Convoy.point(path, sums, sums[-1])
		t.ok((end[0] as Vector3).distance_to(path[-1]) < 0.1, "конец линии")
	t.ok(found >= 25, "дорога нашлась %d раз из 40" % found)


func test_tune(t: Object) -> void:
	var wav: AudioStreamWAV = Convoy.tune()
	t.ok(absf(wav.get_length() - 4.0) < 0.1 and wav.loop_mode == AudioStreamWAV.LOOP_FORWARD, "4 секунды по кругу")


## каждый случай дороги встаёт в пустом мире, просит и отпускает: кто проехал мимо, того запомнили
func test_cases(t: Object) -> void:
	var a1: Object = load("res://tests/test_a1_life.gd").new()
	var game: Game = await a1._world()
	var life: Node = game._systems.life
	life._scripts = [load("res://scripts/life/bricks_car.gd"), load("res://scripts/life/bricks_people.gd")]
	var books: Dictionary = life.read_books()
	var roads := books.values().filter(func(b: Dictionary) -> bool: return b.get("kind") == "road")
	t.ok(roads.size() == 10, "случаев на дороге %d" % roads.size())
	var at := {pos = Vector3.ZERO, yaw = 0.0}
	for l: Dictionary in G.links.filter(func(x: Variant) -> bool: return x is Dictionary): # большая прямая дорога, с неё поедет колонна
		if l.len > 300.0 and l.speed >= 1 and not l.flags & 8:
			at = {pos = (G.nodes[l.a].pos.lerp(G.nodes[l.b].pos, 0.3)) * U.STUD, yaw = 0.0}
			var u: Vector3 = (G.nodes[l.b].pos - G.nodes[l.a].pos).normalized()
			at.yaw = atan2(-u.x, -u.z)
			break
	for book: Dictionary in roads:
		t.ok(life.unknown(book).is_empty(), "%s: незнакомое %s" % [book.id, life.unknown(book)])
		game._focus.position = at.pos + Vector3(3, 0, 3)
		var run: RefCounted = life.begin(book, at.pos, at.yaw)
		a1._steps(game, run, 9.0)
		for who: String in book.cast:
			t.ok(run.person(who) != 0, "%s: нет %s" % [book.id, who])
		for who: String in book.get("cars", {}):
			t.ok(run.car(who) != null, "%s: нет машины %s" % [book.id, who])
		for who: String in book.get("props", {}):
			t.ok(run.prop(who) != null, "%s: нет вещи %s" % [book.id, who])
		if book.id == "wedding_convoy":
			t.ok(run.car("convoy_5") != null and run.person("convoy_5_driver") != 0, "шесть машин колонны")
		if book.id != "road_inspector": # пешего не останавливает
			t.ok(run.asked, "%s: просьбу не видно" % book.id)
			game._focus.position = run.spot + Vector3(120, 0, 0)
			a1._steps(game, run, 20.0)
			t.ok("passed_by" not in run.facts, "%s: молча ушёл, а записан отказ: %s" % [book.id, run.facts])
		run.wipe()
		life.runs.clear()
		# ветки, которым не нужны руки игрока и физика, доходят до конца
		for name_: String in book.branches:
			var verbs: Array = book.branches[name_].map(func(s: Dictionary) -> String: return s.do)
			if verbs.any(func(v: String) -> bool: return v in ["push", "tow", "give_ride", "carry", "mini", "herd", "kick", "eat", "goto"] or v == "follow_convoy"):
				continue
			game._focus.position = at.pos + Vector3(3, 0, 3)
			run = life.begin(book, at.pos, at.yaw)
			a1._steps(game, run, 1.0)
			run.go(name_)
			a1._steps(game, run, 45.0)
			t.ok(run.over, "%s, ветка %s не кончилась: %s" % [book.id, name_, run._now])
			run.wipe()
			life.runs.clear()
	a1._close(game)


func _floor() -> Node3D:
	var world := Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(world)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(400, 1, 400)
	body.add_child(shape)
	body.position.y = -0.5
	world.add_child(body)
	return world


func _car(world: Node3D, at: Vector3, kind := "eski_sedan") -> Car:
	var car := Car.create(kind)
	car.position = at + Vector3.UP * car.height
	world.add_child(car)
	return car


## настоящая физика: толкают пешком, тянут на тросе, ведут по дуге
func test_pull(t: Object) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var world := _floor()
	var pushed := _car(world, Vector3.ZERO)
	var head := _car(world, Vector3(20, 0, -9))
	var towed := _car(world, Vector3(20, 0, 0))
	var bend := _car(world, Vector3(-60, 0, 20), "biznes_sedan")
	head.driver = "1"
	bend.driver = "2"
	var path := PackedVector3Array([Vector3(-60, 0, 20), Vector3(-60, 0, 10)])
	for k in range(1, 9): # четверть круга радиусом 10 м
		path.append(Vector3(-50 - 10 * cos(k * PI / 16), 0, 10 - 10 * sin(k * PI / 16)))
	path.append(Vector3(-20, 0, 0))
	path.append(Vector3.ZERO)
	var sums: PackedFloat32Array = Convoy.lengths(path)
	var s := 0.0
	var off := 0.0
	var gap := 0.0
	for i in 3:
		await tree.physics_frame
	for i in 600:
		if i < 480:
			Convoy.pull(pushed, -pushed.global_basis.z * Bricks.PUSH_WALK, -pushed.global_basis.z, 9.0)
		Convoy.pull(head, Vector3(0, 0, -5), Vector3.FORWARD)
		var hook := head.to_global(Vector3(0, 0, head.half.z))
		var nose := towed.to_global(Vector3(0, 0, -towed.half.z))
		Bricks.pull_rope(towed, hook, nose, head.linear_velocity)
		gap = maxf(gap, hook.distance_to(nose))
		var speed: float = Convoy.SLOW if sums[-1] - s > 3.0 else 0.0
		s += speed / 60.0
		var p: Array = Convoy.point(path, sums, s)
		var d: Vector3 = p[0] - bend.global_position
		d.y = 0.0
		off = maxf(off, d.length())
		Convoy.pull(bend, p[1] * speed + (d * 1.2).limit_length(4.0), p[1])
		await tree.physics_frame
	t.ok(-pushed.position.z > 9.0 and -pushed.position.z < 14.0, "толкали 8 с: %.1f м" % -pushed.position.z)
	t.ok(pushed.linear_velocity.length() < 1.0, "отпустили и почти встала: %.1f м/с" % pushed.linear_velocity.length())
	t.ok(-towed.position.z > 25.0, "на тросе: %.1f м" % -towed.position.z)
	t.ok(gap < Bricks.ROPE_LOST, "трос не рвётся: %.1f м" % gap)
	t.ok(head.position.z - towed.position.z < -head.half.z - towed.half.z, "не догнала тягач")
	t.ok(off < 2.5, "колонна держит дугу: отошла на %.1f м" % off)
	t.ok(bend.global_basis.y.y > 0.95 and absf(angle_difference(bend.rotation.y, -PI / 2)) < 0.3, "повернула: %.2f" % bend.rotation.y)
	world.free()

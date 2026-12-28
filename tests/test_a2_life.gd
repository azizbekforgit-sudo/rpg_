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

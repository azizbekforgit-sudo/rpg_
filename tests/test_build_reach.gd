extends RefCounted
## Настоящий город без окна: на трёх стройках и всех 13 ступенях дома капсула героя от ворот доходит до каждой точки задач и начальника.
## Герой по точкам не ставится: по сетке 0,4 м ищем, куда можно дойти ногами (ступенька 0,35 м), как игрок.
## Дом: у каждого подъезда можно войти. Соседние дома: что чужое стоит на участке.

const CELL := 0.4
const HALF := 27.0 ## м от середины участка
const STEP_UP := 0.36
const DROP := 0.7
const USE := 2.0 ## м: ближе E точно действует (BuildTask.REACH 2,5)

var _space: PhysicsDirectSpaceState3D
var _q := PhysicsShapeQueryParameters3D.new()


func _capsule() -> void:
	var body := CapsuleShape3D.new()
	body.radius = 0.31
	body.height = 1.24
	_q.shape = body
	_q.collision_mask = Layers.CITY | Layers.PROPS


## пол под точкой от высоты y; INF: нет
func _floor(p: Vector3, y: float) -> float:
	var hit := _space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, y + STEP_UP + 0.25, p.z), Vector3(p.x, y - DROP, p.z), Layers.CITY))
	return hit.position.y if hit else INF


func _free(p: Vector3) -> bool:
	_q.transform = Transform3D(Basis(), p + Vector3.UP * 1.0) # снизу 0,38 м не считаем: туда герой шагнёт
	return _space.intersect_shape(_q, 1).is_empty()


## клетка -> точка мира, куда дошли ногами
func _flood(xf: Transform3D, start: Vector3) -> Dictionary:
	var first := Vector2i(roundi(start.x / CELL), roundi(start.z / CELL))
	var at := xf * Vector3(first.x * CELL, 0, first.y * CELL)
	var y := _floor(at, 0.4)
	if y == INF:
		return {}
	var seen := {first: Vector3(at.x, y, at.z)}
	var list: Array[Vector2i] = [first]
	var n := 0
	while n < list.size():
		var c := list[n]
		n += 1
		for s: Vector2i in [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]:
			var next := c + s
			if seen.has(next) or absf(next.x * CELL) > HALF or absf(next.y * CELL) > HALF:
				continue
			var p := xf * Vector3(next.x * CELL, 0, next.y * CELL)
			var was: float = seen[c].y
			p.y = _floor(p, was)
			if p.y == INF or p.y - was > STEP_UP or not _free(p):
				continue
			seen[next] = p
			list.append(next)
	return seen


func _near(seen: Dictionary, p: Vector3) -> float:
	var best := INF
	for q: Vector3 in seen.values():
		if absf(q.y - p.y) < 1.2:
			best = minf(best, Vector2(q.x - p.x, q.z - p.z).length())
	return best


## все места, куда задачи посылают героя на площадке i
func _goals(site: BuildSite, i: int) -> Dictionary:
	var out := {}
	for n: String in ["boss", "zone", "truck", "brick_pallet", "carry_to", "sand", "cement", "water", "mixer_use", "form"]:
		out[n] = site.at(i, n)
	out["круг: тачка"] = site.at(i, [3.0, 0.1, 13.2])
	for n: String in ["sand_stand", "cement", "mixer_use", "water", "carry_stand"]:
		out["круг: " + n] = site.at(i, n)
	for p: Array in site.data.points.planks:
		out["круг: доски %s" % [p]] = site.at(i, p)
	var pallet: Array = site.data.points.brick_pallet
	out["круг: кирпич"] = site.at(i, [pallet[0], 0.1, pallet[2] + 1.2])
	for k: int in site.data.points.walls.size():
		var w: Array = site.data.points.walls[k]
		out["круг: стенка %d" % k] = site.at(i, [w[0], 0.1, w[2] + 0.9])
	if site.stage(i) >= 8:
		for k: int in site.data.points.paint.size():
			var p: Array = site.data.points.paint[k]
			out["круг: краска %d" % k] = site.at(i, [p[0], 0.1, p[2] + 1.0])
	return out


func test_points_open(t: Object) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	Game.testing = true
	Game.quality = "pc"
	var game: Game = load("res://scenes/navoi.tscn").instantiate()
	tree.root.add_child(game)
	if not game.is_ready:
		await game.started
	game.sys("people").enabled = false
	game.sys("traffic").enabled = false
	var player: Node3D = game.sys("player")
	var work: Work = game.sys("work")
	var site: BuildSite = work.worlds.build
	_capsule()
	_q.exclude = [player.get_rid()]
	var blocks: Node = game.sys("city").get_node_or_null("Blocks")
	for i in site.count():
		player.teleport(site.at(i, "road") + Vector3.UP * 0.5, 0.0)
		game.sys("city").jump()
		var wait := 0.0
		while wait < 12.0 and (wait < 3.0 or blocks and not blocks.idle()):
			await tree.process_frame
			wait += tree.root.get_process_delta_time()
		_space = player.get_world_3d().direct_space_state
		_foreign(t, site, i)
		for stage in BuildSite.LAST + 1:
			work._state.memo["house%d" % i] = {pts = stage * BuildSite.PER_STAGE, color = 0, wall = 0}
			site._dress_house(i)
			site._solidify(i, true)
			await tree.physics_frame
			await tree.physics_frame
			var seen := _flood(site.xf(i), Vector3(-24.0, 0, 6.0))
			t.ok(seen.size() > 1000, "площадка %d ступень %d: от дороги не войти, клеток %d" % [i, stage, seen.size()])
			var goals := _goals(site, i)
			for n: String in goals:
				var d := _near(seen, goals[n])
				t.ok(d < (0.45 if n.begins_with("круг") else USE), "площадка %d ступень %d: %s не достать, ближе %.1f м не подойти" % [i, stage, n, d])
			if stage >= 2:
				for k: int in site.data.points.doors.size():
					var door: Array = site.data.points.doors[k]
					var d := _near(seen, site.at(i, [door[0], 0.45, -7.0]))
					t.ok(d < 0.6, "площадка %d ступень %d: в подъезд %d не войти (%.1f м)" % [i, stage, k, d])
				var rooms := 0 # пол первого этажа, куда дошли
				for q: Vector3 in seen.values():
					var l := site.local(i, q)
					if l.x > -10.8 and l.x < 18.8 and l.z > -18.8 and l.z < -5.2 and q.y > 0.3 and q.y < 1.0:
						rooms += 1
				print("      площадка ", i, " ступень ", stage, ": дошли клеток ", seen.size(), ", внутри дома ", snappedf(rooms * CELL * CELL, 1.0), " м² из 400")
	game.queue_free()
	await tree.process_frame
	Game.testing = false


## чужое твёрдое на участке: что это и где
func _foreign(t: Object, site: BuildSite, i: int) -> void:
	var found := []
	var q := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(43, 6, 43)
	q.shape = box
	q.transform = site.xf(i) * Transform3D(Basis(), Vector3(0, 3.6, 0))
	q.collision_mask = Layers.CITY | Layers.PROPS
	for r: Dictionary in _space.intersect_shape(q, 200):
		if r.collider and site.is_ancestor_of(r.collider):
			continue
		var at := (PhysicsServer3D.body_get_state(r.rid, PhysicsServer3D.BODY_STATE_TRANSFORM) as Transform3D) * PhysicsServer3D.body_get_shape_transform(r.rid, r.shape)
		var l := site.local(i, at.origin)
		var size: Variant = PhysicsServer3D.shape_get_data(PhysicsServer3D.body_get_shape(r.rid, r.shape))
		found.append("(%.1f, %.1f, %.1f) половина %s" % [l.x, l.y, l.z, size])
	t.ok(found.is_empty(), "на участке %d чужое, штук %d: %s" % [i, found.size(), found.slice(0, 5)])

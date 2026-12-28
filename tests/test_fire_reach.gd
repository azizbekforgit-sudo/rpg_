extends RefCounted
## Настоящий город без окна: у каждого вызова синий прямоугольник свободен, от него ногами можно дойти до круга за бортом
## и до людей, огонь огнетушителем достаётся с пола, а между крышей машины и целью лестницы нет стены.
## Герой по точкам не ставится: по сетке 0,4 м ищем, куда можно дойти (образец: test_build_reach.gd).

const Ladder := preload("res://scripts/work/fire/ladder.gd")
const CELL := 0.4
const HALF := 34.0 ## м от машины
const STEP_UP := 0.36
const DROP := 0.7
const TRUCK := Vector3(2.7, 2.2, 8.9)
const TAIL := 5.35 ## м от середины машины до круга
const ROOF := 3.05
const PIVOT := 2.45
const SKIP := ["school", "drill"] ## школа в test_fire_school.gd, двор части без машины

var _space: PhysicsDirectSpaceState3D
var _q := PhysicsShapeQueryParameters3D.new()


func _floor(p: Vector3, y: float) -> float:
	var hit := _space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, y + STEP_UP + 0.25, p.z), Vector3(p.x, y - DROP, p.z), Layers.CITY))
	return hit.position.y if hit else INF


func _free(p: Vector3) -> bool:
	_q.transform = Transform3D(Basis(), p + Vector3.UP)
	return _space.intersect_shape(_q, 1).is_empty()


func _flood(start: Vector3) -> Array:
	var seen := {Vector2i.ZERO: start}
	var list: Array[Vector2i] = [Vector2i.ZERO]
	var n := 0
	while n < list.size():
		var c := list[n]
		n += 1
		for s: Vector2i in [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]:
			var next := c + s
			if seen.has(next) or next.length() * CELL > HALF:
				continue
			var was: float = seen[c].y
			var p := start + Vector3(next.x * CELL, 0, next.y * CELL)
			p.y = _floor(p, was)
			if p.y == INF or p.y - was > STEP_UP or not _free(p):
				continue
			seen[next] = p
			list.append(next)
	return seen.values()


static func _near(seen: Array, p: Vector3, tall := 1.2) -> float:
	var best := INF
	for q: Vector3 in seen:
		if absf(q.y - p.y) < tall:
			best = minf(best, Vector2(q.x - p.x, q.z - p.z).length())
	return best


## что мешает: имена и размеры
func _what(shape: Shape3D, at: Transform3D) -> String:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = at
	q.collision_mask = Layers.CITY | Layers.PROPS
	var out := []
	for r: Dictionary in _space.intersect_shape(q, 6):
		out.append("%s/%s" % [r.collider.get_parent().name, r.collider.name] if r.collider else "?")
	return ", ".join(out)


func test_fire_points_open(t: Object) -> void:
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
	var body := CapsuleShape3D.new()
	body.radius = 0.31
	body.height = 1.24
	_q.shape = body
	_q.collision_mask = Layers.CITY | Layers.PROPS
	_q.exclude = [player.get_rid()]
	var box := BoxShape3D.new()
	box.size = TRUCK
	var blocks: Node = game.sys("city").get_node_or_null("Blocks")
	for row: Dictionary in Work.read_jobs().fire.tasks:
		if row.id in SKIP:
			continue
		for v: Dictionary in row.variants:
			var name_ := "%s:%s" % [row.id, v.id]
			t.ok(v.has("park"), name_ + ": нет места для машины")
			if not v.has("park"):
				continue
			var at := Vector3(v.park[0], 0.4, v.park[1])
			player.teleport(at + Vector3.UP * 0.5, 0.0)
			game.sys("city").jump()
			var wait := 0.0
			while wait < 12.0 and (wait < 2.5 or blocks and not blocks.idle()):
				await tree.process_frame
				wait += tree.root.get_process_delta_time()
			await tree.physics_frame
			await tree.physics_frame
			_space = player.get_world_3d().direct_space_state
			var y := _floor(at, 0.5)
			t.ok(y != INF, name_ + ": под машиной нет земли")
			if y == INF:
				continue
			at.y = y
			var turn := Basis(Vector3.UP, deg_to_rad(v.park[2]))
			var why := _what(box, Transform3D(turn, at + Vector3.UP * (0.5 + TRUCK.y / 2)))
			t.ok(why == "", name_ + ": машина упирается в " + why)
			var seen := _flood(at)
			t.ok(seen.size() > 1000, "%s: от машины никуда не уйти, клеток %d" % [name_, seen.size()])
			for side: float in [-1.0, 1.0]:
				var d := _near(seen, at + turn * Vector3(0, 0, TAIL * side))
				t.ok(d < 0.5, "%s: к борту (%d) не подойти, %.1f м" % [name_, side, d])
			for key: String in ["at", "owner_at"]:
				if v.has(key):
					var p := Vector3(v[key][0], y, v[key][1])
					t.ok(_near(seen, p, 2.0) < 1.5, "%s: %s не достать, %.1f м" % [name_, key, _near(seen, p, 2.0)])
			var high := Vector3.INF
			if row.id == "cat":
				high = Vector3(v.cat[0], v.cat[1], v.cat[2])
			elif row.id == "wheel":
				high = Vector3(v.cabin[0], v.cabin[1] + 0.4, v.cabin[2])
			elif v.id == "balcony":
				high = Vector3(v.fires[0][0], v.fires[0][1], v.fires[0][2])
			if high != Vector3.INF:
				for side: float in [-1.0, 1.0]:
					var from := at + turn * Vector3(0, ROOF, PIVOT * side)
					t.ok(from.distance_to(high) - Ladder.SHORT <= Ladder.LONG, name_ + ": лестница короткая")
					var hit := _space.intersect_ray(PhysicsRayQueryParameters3D.create(from, high.move_toward(from, 1.0), Layers.CITY | Layers.PROPS))
					t.ok(hit.is_empty(), "%s: на пути лестницы %s у %s" % [name_, hit.get("collider").name if hit else "", hit.get("position", "")])
			else:
				for f: Array in v.get("fires", []) + v.get("spread", []):
					if f[3]: # пушка: достаёт с места
						t.ok(Vector2(f[0] - at.x, f[2] - at.z).length() < 30.0, name_ + ": пушка не достаёт")
						continue
					var d := INF
					for q: Vector3 in seen: # огнетушитель 5 м от руки, ближе 1,7 м жжёт
						var far := q.distance_to(Vector3(f[0], y + 0.6, f[2]))
						if far > 1.8:
							d = minf(d, far)
					t.ok(d < 4.2, "%s: огонь %s с пола не достать, ближе %.1f м не подойти" % [name_, f, d])
			print("      ", name_, ": клеток ", seen.size(), " пол ", snappedf(y, 0.01))
	game.queue_free()
	await tree.process_frame
	Game.testing = false

extends SceneTree
# помощник place_street.py: берёт первый кандидат с ровным полом (луч вниз)

func _initialize() -> void:
	Game.testing = true
	var game: Game = load("res://scenes/navoi.tscn").instantiate()
	root.add_child(game)
	if not game.is_ready:
		await game.started
	var city: City = game.sys("city")
	var dummy := Node3D.new()
	game.add_child(dummy)
	var items: Array = JSON.parse_string(FileAccess.get_file_as_string("res://.agents/team3/tmp/street_in.json"))
	var out: Array = []
	var taken: Array = [] # [Vector2, радиус]
	var zone := ""
	for it: Dictionary in items:
		if it.c.is_empty():
			print("НЕТ МЕСТА ", it.n, " ", it.zone)
			continue
		if it.zone != zone or Vector2(it.c[0][0], it.c[0][1]).distance_to(Vector2(dummy.position.x, dummy.position.z)) > 50.0:
			zone = it.zone
			dummy.position = Vector3(it.c[0][0], 1, it.c[0][1])
			game.set_focus(dummy)
			city.jump()
			await city.ready_around
			for f in 10:
				await physics_frame
		var found := false
		var r: float = maxf(it.hw, it.hd)
		for c: Array in it.c:
			var at := Vector2(c[0], c[1])
			if at.distance_to(Vector2(dummy.position.x, dummy.position.z)) > 75.0:
				continue
			if taken.any(func(t: Array) -> bool: return at.distance_to(t[0]) < r + t[1] + 0.5):
				continue
			var basis := Basis(Vector3.UP, deg_to_rad(it.yaw))
			var ys: Array = []
			for k: Vector2 in [Vector2.ZERO, Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
				var p := Vector3(at.x, 0, at.y) + basis * Vector3(k.x * it.hw, 0, k.y * it.hd)
				var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 30, p + Vector3.DOWN * 5)
				var hit := root.world_3d.direct_space_state.intersect_ray(q)
				ys.append(hit.position.y if hit else 99.0)
			if ys.max() - ys.min() > 0.2 or ys[0] > 1.5 or ys[0] < -0.5:
				continue
			taken.append([at, r])
			out.append({n = it.n, at = "", p = [c[0], snappedf(ys[0], 0.01), c[1]], yaw = it.yaw, by = "A1", face = it.zone.begins_with("stop_")})
			found = true
			break
		if not found:
			print("НЕТ МЕСТА ", it.n, " ", it.zone)
	FileAccess.open("res://.agents/team3/tmp/street_out.json", FileAccess.WRITE).store_string(JSON.stringify(out))
	print("СТОИТ ", out.size())
	quit()

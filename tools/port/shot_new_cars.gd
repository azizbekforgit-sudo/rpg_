extends SceneTree
## Снимки новых машин: строй (a2_10.png) и вид из-за руля (a2_10_wheel.png). Запуск: shot_new_cars.py

func _initialize() -> void:
	Game.testing = true
	var game: Game = load("res://scenes/navoi.tscn").instantiate()
	root.add_child(game)
	if not game.is_ready:
		await game.started
	var fleet: Node = game.sys("cars")
	var player: Node3D = game.focus()
	var start := player.global_position
	await create_timer(120.0).timeout
	var traffic: Node = game.sys("traffic")
	var seen := {}
	var moving := 0
	for c in traffic.core.cars.values():
		seen[c.model] = seen.get(c.model, 0) + 1
		moving += int(c.speed > 1.0)
	print("ТРАФИК машин ", traffic.core.cars.size(), " едут ", moving, " ", seen)
	for place: String in fleet.lots.keys():
		var at: Vector3 = fleet.lots[place]
		for i in 240: # держим игрока над местом, пока грузится город
			player.global_position = at + Vector3(0, 40, 0)
			await physics_frame
		fleet.fill_lots(at)
		print("СТОЯНКА ", place, " ", "нет места" if fleet.lots.has(place) else "стоит")
		if place == "Вокзал" and not fleet.lots.has(place):
			var car: Car = fleet.all[-1]
			var cam := Camera3D.new()
			game.add_child(cam)
			cam.far = 1500
			cam.look_at_from_position(car.global_position + Vector3(9, 7, 9), car.global_position)
			cam.make_current()
			await _save("a2_11")
			cam.queue_free()
	player.global_position = start
	quit()


func _save(name_: String) -> void:
	for i in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://docs/proof/%s.png" % name_)
	print("СНИМОК ", name_)

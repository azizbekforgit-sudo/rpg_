extends SceneTree
## Проверка сборки: godot --path . --script res://scripts/dev/check_run.gd -- ПАПКА_ДЛЯ_СНИМКОВ
## Садится в машину, едет, стреляет лучом в дом, снимает кадры и печатает память.

var out_dir := ""


func _initialize() -> void:
	out_dir = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else ""
	_run()


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _shot(name: String) -> void:
	if out_dir == "" or DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))


func _run() -> void:
	var game: Node3D = (load("res://scenes/game.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await _frames(90)
	var player: CharacterBody3D = game.get_node("Player")
	var car: CharacterBody3D = game.get_node("Car")
	print("персонаж стоит: ", player.is_on_floor(), "  высота ", snappedf(player.global_position.y, 0.01))
	print("машина стоит: ", car.is_on_floor(), "  высота ", snappedf(car.global_position.y, 0.01))
	await _shot("1_spawn")

	Input.action_press("interact")
	await _frames(2)
	Input.action_release("interact")
	var from := car.global_position
	# окно может потерять фокус, и движок отпустит кнопку: жмём заново каждый кадр
	for i in 150:
		Input.action_press("move_forward")
		await physics_frame
	await _shot("2_drive")
	Input.action_release("move_forward")
	print("в машине: ", game.driving, "  проехала, м: ", snappedf(car.global_position.distance_to(from), 0.1),
		"  высота ", snappedf(car.global_position.y, 0.01))

	# луч в ближайший дом: коллизия должна остановить
	var best := {}
	var info: Dictionary = load("res://scripts/city.gd").data()
	for key: String in info.boxes:
		for b: Array in info.boxes[key]:
			var d := Vector2(b[0], b[1]).distance_to(Vector2(car.global_position.x, car.global_position.z))
			if best.is_empty() or d < best.d:
				best = {"d": d, "b": b}
	var box: Array = best.b
	var center := Vector3(box[0], 1.0, box[1])
	var query := PhysicsRayQueryParameters3D.create(center + Vector3(80, 0, 0), center)
	var hit: Dictionary = game.get_world_3d().direct_space_state.intersect_ray(query)
	print("стена дома твёрдая: ", not hit.is_empty() and hit.collider.name == "Walls")

	var camera := Camera3D.new()
	camera.far = 3000.0
	game.add_child(camera)
	camera.position = Vector3(box[0] + 120.0, 110.0, box[1] + 160.0)
	camera.look_at(Vector3(box[0], 0, box[1]))
	camera.make_current()
	await _frames(30)
	await _shot("3_above")
	print("FPS: ", Performance.get_monitor(Performance.TIME_FPS),
		"  вызовов отрисовки: ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"  треугольников в кадре: ", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	print("память движка, МБ: ", int(OS.get_static_memory_usage() / 1048576.0),
		"  видеопамять, МБ: ", int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0))
	if DisplayServer.get_name() != "headless":
		var ps := "(Get-Process -Id %d).WorkingSet64" % OS.get_process_id()
		var lines: Array = []
		OS.execute("powershell", ["-NoProfile", "-Command", ps], lines)
		print("весь процесс игры, МБ: ", int(str(lines[0]).to_int() / 1048576.0))
	quit()

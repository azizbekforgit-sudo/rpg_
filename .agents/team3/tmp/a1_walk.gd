extends SceneTree
# прогулка: старт, новая машина (3 с газа), базар -> docs/proof/a1_30.png

var sheet := Image.create_empty(1920, 360, false, Image.FORMAT_RGB8)

func snap(i: int) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.resize(640, 360)
	sheet.blit_rect(img, Rect2i(0, 0, 640, 360), Vector2i(i * 640, 0))

func wait(sec: float) -> void:
	await create_timer(sec).timeout

func _initialize() -> void:
	Game.testing = true
	var game: Game = load("res://scenes/navoi.tscn").instantiate()
	root.add_child(game)
	if not game.is_ready:
		await game.started
	for act in InputMap.get_actions():
		InputMap.action_erase_events(act)
	await wait(2.0)
	await snap(0)
	var cars: Node = game.sys("cars")
	var car: Car = cars.spawn("krossover", Vector3(Game.SPAWN.x, 0.3, Game.SPAWN.z + 8.0), -PI / 2)
	await wait(1.0)
	print("САДИМСЯ ", game.sys("enter").put(car))
	await wait(1.0)
	var from := car.global_position
	Input.action_press("move_forward")
	await wait(3.0)
	await snap(1)
	Input.action_release("move_forward")
	print("ПРОЕХАЛ м ", from.distance_to(car.global_position))
	var cam := Camera3D.new()
	game.add_child(cam)
	cam.far = 1500
	var dummy := Node3D.new()
	game.add_child(dummy)
	dummy.position = Vector3(510, 1, -285)
	game.set_focus(dummy)
	cam.look_at_from_position(Vector3(496, 4, -268), Vector3(512, 0, -290))
	cam.make_current()
	var city: City = game.sys("city")
	city.jump()
	await city.ready_around
	await wait(3.0)
	cam.make_current()
	await snap(2)
	sheet.save_png("res://docs/proof/a1_30.png")
	print("память МБ ", roundi(OS.get_static_memory_usage() / 1e6), " видео МБ ", roundi(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1e6))
	quit()

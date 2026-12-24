extends SceneTree
# облёт новых мест: 14 кадров на один лист docs/proof/a1_1.png
const P := [
	[Vector3(-420,55,150), Vector3(-440,0,0)], [Vector3(-640,1,20), Vector3(-690,14,-50)], [Vector3(8,1,-150), Vector3(-31,5,-114)],
	[Vector3(1215,1,1560), Vector3(1170,12,1605)], [Vector3(352,1,1640), Vector3(398,11,1628)], [Vector3(1915,1,3280), Vector3(1929,9,3328)],
	[Vector3(330,45,880), Vector3(231,0,858)], [Vector3(1010,1,890), Vector3(1050,10,796)], [Vector3(470,60,-230), Vector3(560,0,-330)],
	[Vector3(1100,1,-475), Vector3(1115,8,-427)], [Vector3(-5,1,145), Vector3(16,12,190)], [Vector3(-375,1,-365), Vector3(-330,10,-403)],
	[Vector3(-905,1,295), Vector3(-927,8,236)], [Vector3(560,60,1300), Vector3(600,0,1390)]]

func _initialize() -> void:
	Game.testing = true
	var game: Game = load("res://scenes/navoi.tscn").instantiate()
	root.add_child(game)
	if not game.is_ready:
		await game.started
	var dummy := Node3D.new()
	game.add_child(dummy)
	var cam := Camera3D.new()
	game.add_child(cam)
	cam.far = 1500
	var sheet := Image.create_empty(2560, 1440, false, Image.FORMAT_RGB8)
	var city: City = game.sys("city")
	for i in P.size():
		var from: Vector3 = P[i][0] + Vector3.UP * (1.7 if P[i][0].y <= 1.0 else 0.0)
		dummy.position = Vector3(P[i][1].x, 1, P[i][1].z)
		game.set_focus(dummy)
		cam.look_at_from_position(from, P[i][1])
		cam.make_current()
		city.jump()
		await city.ready_around
		for f in 90:
			await process_frame
		cam.make_current()
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		img.resize(640, 360)
		sheet.blit_rect(img, Rect2i(0, 0, 640, 360), Vector2i(i % 4 * 640, i / 4 * 360))
		print("КАДР ", i + 1)
	sheet.save_png("res://docs/proof/a1_1.png")
	quit()

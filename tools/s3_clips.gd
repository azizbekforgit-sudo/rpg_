extends SceneTree
## Раскадровка клипов сбоку: 6 кадров в ряд, строка на клип → docs/proof/<имя>.png. Клипы списком после имени.

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var name_ := a[0]
	var list: Array = Array(a.slice(1))
	root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.size = Vector2i(1280, 720)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.93, 0.93, 0.9)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.45
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 60, 0)
	root.add_child(sun)
	var floor_ := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1, 0.02, 14)
	floor_.mesh = box
	floor_.position.y = -0.011
	root.add_child(floor_)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.size = 12.6
	root.add_child(cam)
	cam.look_at_from_position(Vector3(10, 0.9, 0), Vector3(0, 0.9, 0))
	cam.make_current()
	var people: Array[Skeleton3D] = []
	for i in 6:
		var sk := PersonMesh.build(21)
		root.add_child(sk)
		sk.position = Vector3(0, 0, 5.25 - i * 2.1) # слева направо
		people.append(sk)
	var out := Image.create(1280, 260 * list.size(), false, Image.FORMAT_RGB8)
	for row in list.size():
		var clip := Clips.get_clip(list[row])
		# камера со стороны бьющей руки или ноги, как на старых картинках
		var side := -10.0 if clip.has("hit") and clip.hit[0].begins_with("Left") else 10.0
		cam.look_at_from_position(Vector3(side, 0.9, 0), Vector3(0, 0.9, 0))
		for i in 6:
			people[i].position.z = (5.25 - i * 2.1) * signf(side)
		for i in 6:
			ClipPlayer.apply(people[i], FightCurve.sample(clip, clip.len * i / (6.0 if clip.get("loop", false) else 5.0)))
		for f in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		out.blit_rect(img, Rect2i(0, 230, 1280, 260), Vector2i(0, 260 * row))
	DirAccess.make_dir_recursive_absolute("res://docs/proof")
	out.save_png("res://docs/proof/%s.png" % name_)
	print("СНИМОК docs/proof/", name_, ".png: ", ", ".join(list))
	quit()

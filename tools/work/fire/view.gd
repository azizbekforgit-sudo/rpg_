extends SceneTree
## Снимок одной части без города: godot -s res://tools/work/fire/view.gd -- имя x,y,z tx,ty,tz [имя ...]. Картинки: docs/work/pics

func _initialize() -> void:
	go.call_deferred()


func go() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.55, 0.72, 0.92)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.66, 0.68, 0.76)
	e.ambient_light_energy = 0.75
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 30, 0)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200, 200)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.5, 0.52, 0.42)
	plane.material = mat
	ground.mesh = plane
	root.add_child(ground)
	var site: Node3D = load("res://scripts/work/fire/site.gd").new()
	root.add_child(site)
	site._read()
	site.xf = Transform3D.IDENTITY
	site._build()
	site.show_all(3)
	root.size = Vector2i(1280, 720)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.current = true
	var a := OS.get_cmdline_user_args()
	for i in range(0, a.size() - 2, 3):
		cam.look_at_from_position(_v(a[i + 1]), _v(a[i + 2]))
		for k in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("res://docs/work/pics/%s.jpg" % a[i], 0.85)
	print("VIEW_OK")
	quit()


func _v(s: String) -> Vector3:
	var p := s.split(",")
	return Vector3(p[0].to_float(), p[1].to_float(), p[2].to_float())

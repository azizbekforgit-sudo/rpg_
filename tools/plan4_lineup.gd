extends SceneTree
## Люди в ряд на сером фоне: godot -s res://tools/plan4_lineup.gd -- <файл> <номер> [номер...]

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.72, 0.78, 0.84)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.82, 0.9)
	env.environment.ambient_light_energy = 0.6
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 205, 0)
	world.add_child(sun)
	var n := a.size() - 1
	for i in n:
		for back in 2:
			var sk := PersonMesh.build(int(a[i + 1]))
			world.add_child(sk)
			sk.position = Vector3(-(i - (n - 1) / 2.0) * 1.3 , 0 if back == 0 else 2.0, 0)
			sk.rotation.y = 0.35 if back == 0 else PI
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.fov = 32
	cam.look_at_from_position(Vector3(0, 2.0, -7.4), Vector3(0, 1.95, 0))
	cam.make_current()
	for i in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://docs/proof/%s.png" % a[0])
	quit()

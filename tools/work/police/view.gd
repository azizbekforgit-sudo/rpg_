extends SceneTree
## Снимок одного участка без игры: python tools/work/police/view.py  (docs/work/pics/police_1..3.png)

const SHOTS := {
	police_1 = [Vector3(-30, 9.5, 47), Vector3(-6, 3.5, 6), 0.0],
	police_2 = [Vector3(-24.5, 2.75, 5.4), Vector3(-15.5, 1.9, -1.2), 0.0],
	police_3 = [Vector3(25.5, 2.6, 17.5), Vector3(17.5, 1.0, 10), 0.35],
}


func _initialize() -> void:
	var site: Node3D = load("res://scripts/work/police/site.gd").new()
	root.add_child(site)
	site.start()
	site._show_room(0.0)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	root.add_child(sun)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	root.add_child(world)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(300, 300)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.55, 0.53, 0.46)
	plane.material = paint
	ground.mesh = plane
	ground.position = site.xf.origin
	root.add_child(ground)
	var car: Car = load("res://scripts/cars/car.gd").create("police")
	site._root.add_child(car)
	site.dress_car(car)
	car.position = Vector3(19, 0.1 + car.height, 10.6)
	car.rotation.y = PI
	var cam := Camera3D.new()
	cam.fov = 62
	root.add_child(cam)
	cam.make_current()
	for shot: String in SHOTS:
		var s: Array = SHOTS[shot]
		var night: float = s[2]
		site._night(night)
		sun.light_energy = lerpf(1.3, 0.05, night)
		sun.global_basis = site.xf.basis * Basis.from_euler(Vector3(-0.75, 0.6, 0))
		world.environment.background_color = Color(0.6, 0.76, 0.92).lerp(Color(0.04, 0.05, 0.1), night)
		world.environment.ambient_light_color = Color(0.75, 0.8, 0.9)
		world.environment.ambient_light_energy = lerpf(0.55, 0.12, night)
		cam.look_at_from_position(site.xf * (s[0] as Vector3), site.xf * (s[1] as Vector3))
		for i in 12:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://docs/work/pics/%s.png" % shot)
	quit()

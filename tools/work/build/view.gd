extends SceneTree
## Снимок площадки без города: -s res://tools/work/build/view.gd -- имя ступень x y z смотреть_x смотреть_y смотреть_z [час]
## Запускать через очередь: python tools/work/build/view.py имя ступень ...

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	Game.testing = true
	var look := WorldLook.new()
	root.add_child(look)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 400)
	ground.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.55, 0.5, 0.4)
	ground.material_override = mat
	root.add_child(ground)
	var site := BuildSite.new()
	site._sites = [site._sites[0]]
	site._sites[0].xf = Transform3D.IDENTITY
	var fake := Fake.new()
	fake.book = {pts = int(a[1]) * BuildSite.PER_STAGE, color = 0 if int(a[1]) > 8 else -1, wall = 60}
	site.work = fake
	root.add_child(site)
	site.start()
	site.watch.call_deferred(0, 500.0 if a.size() > 8 and a[8] == "far" else 20.0, 0.0)
	var cam := Camera3D.new()
	cam.far = 900
	cam.fov = 60
	root.add_child(cam)
	cam.look_at_from_position(Vector3(a[2].to_float(), a[3].to_float(), a[4].to_float()), Vector3(a[5].to_float(), a[6].to_float(), a[7].to_float()))
	cam.make_current()
	if a.size() > 8 and a[8] == "night":
		site.material("night").emission_energy_multiplier = 1.6
	for i in 30:
		await process_frame
	root.get_texture().get_image().save_png("res://docs/work/pics/%s.png" % a[0])
	print("СНИМОК ", a[0])
	quit(0)


class Fake extends Work:
	var book := {}
	func _init() -> void:
		pass
	func _ready() -> void:
		pass
	func memo(_key: String, _value: Variant = null) -> Variant:
		return book

extends SceneTree
## Снимки новых машин: строй (a2_10.png) и вид из-за руля (a2_10_wheel.png). Запуск: shot_new_cars.py

func _initialize() -> void:
	Game.testing = true
	var game: Game = load("res://scenes/navoi.tscn").instantiate()
	root.add_child(game)
	if not game.is_ready:
		await game.started
	var at := Game.SPAWN + Vector3.UP * 80.0
	var floor_ := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(120, 1, 120)
	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color(0.35, 0.36, 0.38)
	box.material = grey
	floor_.mesh = box
	game.add_child(floor_)
	floor_.global_position = at + Vector3.DOWN * 0.5
	var cars: Array[Car] = []
	for k: String in Car.BASE:
		var car := Car.create(k)
		var i := cars.size()
		car.position = at + Vector3((i % 5 - 2) * 4.2, car.height, (i / 5 - 1) * 7.5)
		car.rotation.y = 0.35
		game.add_child(car)
		cars.append(car)
	var cam := Camera3D.new()
	game.add_child(cam)
	cam.far = 1500
	cam.fov = 55
	cam.look_at_from_position(at + Vector3(0, 11, -22), at + Vector3(0, 0, -1))
	cam.make_current()
	await _save("a2_10")
	var car := cars[0]
	cam.fov = 75
	var eye: Vector3 = car.to_global(Car.vec(Car.parts(car.kind).eye) * U.STUD)
	cam.look_at_from_position(eye, eye - car.global_basis.z * 4.0 + Vector3.DOWN * 0.8)
	await _save("a2_10_wheel")
	quit()


func _save(name_: String) -> void:
	for i in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://docs/proof/%s.png" % name_)
	print("СНИМОК ", name_)

extends SceneTree
## Снимок 40 новых жителей строем (4 ряда по 10).

func _initialize() -> void:
	Game.testing = true
	for a in InputMap.get_actions():
		InputMap.action_erase_events(a)
	var game: Game = load("res://scenes/navoi.tscn").instantiate()
	root.add_child(game)
	if not game.is_ready:
		await game.started
	var people: Node = game.sys("people")
	var player: CharacterBody3D = game.sys("player")
	var o := player.global_position
	await create_timer(1.0).timeout
	for n: Variant in people.all().duplicate():
		people.despawn(n.id)
	people.set_brain(Callable())
	for i in 40:
		var at := o + Vector3((i % 10 - 4.5) * 1.1, 0.1, -4.0 - (i / 10) * 2.0)
		var id: int = people.spawn(93 + i, at, {keep = true, yaw = PI})
		people.set_state(id, "Job")
	player.teleport(o + Vector3(12, 0, 0), 0.0)
	var cam := Camera3D.new()
	cam.fov = 60
	cam.far = 800
	game.add_child(cam)
	cam.look_at_from_position(o + Vector3(0, 5.5, 4.0), o + Vector3(0, 0.3, -7.0))
	cam.make_current()
	await create_timer(2.5).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://docs/proof/a3_20.png")
	print("СНИМОК docs/proof/a3_20.png жителей ", people.count())
	quit()

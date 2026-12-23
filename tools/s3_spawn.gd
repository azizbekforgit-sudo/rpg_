extends SceneTree
## Замер: сколько мс стоит новый житель по частям.


func _initialize() -> void:
	Game.testing = true
	var game: Game = load("res://scenes/navoi.tscn").instantiate()
	root.add_child(game)
	if not game.is_ready:
		await game.started
	var people: Node = game.sys("people")
	var view: Node
	for c: Node in people.get_children():
		if c.has_method("shown"):
			view = c
	await create_timer(2.0).timeout
	view.set_process(false)
	people.set_physics_process(false)
	for i in 8:
		var model := 40 + i * 3
		var at: Vector3 = Game.SPAWN + Vector3(i, 0, 3)
		var t0 := Time.get_ticks_usec()
		people.spawn(model, at, {keep = true})
		var t1 := Time.get_ticks_usec()
		var s: Variant = view._create(model)
		var t2 := Time.get_ticks_usec()
		await process_frame
		await process_frame
		var t3 := Time.get_ticks_usec()
		var s2: Variant = view._create(model)
		var t4 := Time.get_ticks_usec()
		people._spawn_around([{pos = at + Vector3(200, 0, 0), look = Vector3.FORWARD}])
		var t5 := Time.get_ticks_usec()
		print("spawn ", (t1 - t0) / 1000.0, "  вид новой модели ", (t2 - t1) / 1000.0, "  два кадра ", (t3 - t2) / 1000.0, "  вид из кэша ", (t4 - t3) / 1000.0, "  spawn_around ", (t5 - t4) / 1000.0)
	quit()

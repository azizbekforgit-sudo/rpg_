extends SceneTree
## Сколько мс на кадр берут 40 жителей на виду: шаг, мозг и показ, вызванные руками.


func _initialize() -> void:
	seed(6)
	Game.testing = true
	for a in InputMap.get_actions():
		InputMap.action_erase_events(a)
	var game: Game = load("res://scenes/navoi.tscn").instantiate()
	root.add_child(game)
	if not game.is_ready:
		await game.started
	var people: Node = game.sys("people")
	var brain: Node = game.sys("brain")
	var player: CharacterBody3D = game.sys("player")
	player.teleport(Game.SPAWN + Vector3(-6, -0.8, 14), 0.0)
	await create_timer(2.0).timeout
	var at := player.global_position
	for i in 40:
		people.spawn(1 + i * 2, at + Vector3((i % 8 - 3.5) * 1.6, 0, -4.0 - (i / 8) * 2.0), {keep = true})
	await create_timer(3.0).timeout
	var view: Node
	var rooms: Node
	for c: Node in people.get_children():
		if c.has_method("shown"):
			view = c
		if c is RoomPeople:
			rooms = c
	for n: Node in [people, brain, view, rooms]:
		n.set_process(false)
		n.set_physics_process(false)
	var used := {people = 0, brain = 0, view = 0, rooms = 0}
	var cam := Camera3D.new()
	cam.fov = 65
	game.add_child(cam)
	cam.look_at_from_position(at + Vector3(0, 10, 6), at + Vector3(0, 0, -9))
	cam.make_current()
	var frames := 600
	view._sort_left = INF # предел качества снимаем: меряем 40 и больше на виду
	for n: Variant in people.all():
		if view.shown(n.id):
			view.shown(n.id).hidden = false
	for i in frames:
		await process_frame
		var t := Time.get_ticks_usec()
		people._physics_process(1.0 / 60.0)
		var t1 := Time.get_ticks_usec()
		brain._physics_process(1.0 / 60.0)
		var t2 := Time.get_ticks_usec()
		view._process(1.0 / 60.0)
		var t3 := Time.get_ticks_usec()
		rooms._physics_process(1.0 / 60.0)
		used.people += t1 - t
		used.brain += t2 - t1
		used.view += t3 - t2
		used.rooms += Time.get_ticks_usec() - t3
	var total := 0.0
	for k: String in used:
		var ms: float = used[k] / 1000.0 / frames
		total += ms
		print(k, ": ", snappedf(ms, 0.001), " мс")
	var seen := 0
	for n: Variant in people.all():
		if view.shown(n.id) and view.shown(n.id).root.visible:
			seen += 1
	print("ИТОГО ", snappedf(total, 0.001), " мс на кадр; жителей ", people.all().size(), ", показано ", seen, "; статическая память ", int(OS.get_static_memory_usage() / 1048576), " МБ, видео ", int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576), " МБ, вызовов отрисовки ", int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://docs/proof/%s.png" % OS.get_cmdline_user_args()[0])
	quit()

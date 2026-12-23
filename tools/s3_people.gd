extends SceneTree
## Снимок жителей на тротуаре в игре + замер: стена из жителя, время кадра, память.
## Аргументы: имя снимка, [phone]

var game: Game


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var name_ := args[0]
	seed(11)
	Game.testing = true
	if "phone" in args:
		Game.quality = "phone"
		root.size = Vector2i(960, 540)
	for a in InputMap.get_actions():
		InputMap.action_erase_events(a)
	game = load("res://scenes/navoi.tscn").instantiate()
	root.add_child(game)
	if not game.is_ready:
		await game.started
	var people: Node = game.sys("people")
	var player: CharacterBody3D = game.sys("player")
	# самый длинный прямой участок тротуара рядом со стартом
	var a := 0
	var b := 0
	for i in range(1, FootGraph.pos.size()):
		if FootGraph.pos[i].distance_to(Game.SPAWN) < 60.0:
			for j: int in FootGraph.neighbors(i):
				if not FootGraph.is_crossing(FootGraph.link_between(i, j)) and (a == 0 or FootGraph.pos[i].distance_to(FootGraph.pos[j]) > FootGraph.pos[a].distance_to(FootGraph.pos[b])):
					a = i
					b = j
	var from := FootGraph.pos[a]
	var dir := (FootGraph.pos[b] - from).normalized()
	var side := Vector3(-dir.z, 0, dir.x)
	player.teleport(from - dir * 4.0 + side * 3.0, 0.0)
	var cam := Camera3D.new()
	cam.fov = 55
	cam.far = 800
	game.add_child(cam)
	cam.look_at_from_position(from + dir * 0.0 - side * 6.0 + Vector3.UP * 3.4, from + dir * 10.0 + Vector3.UP * 0.6)
	cam.make_current()
	for i in 14:
		var at := from + dir * (1.0 + i * 1.6) + side * (-1.2 + (i % 4) * 0.8)
		var id: int = people.spawn(1 + (i * 7) % 87, at, {keep = true})
		people.move_to(id, [FootGraph.pos[b] if i % 2 == 0 else from], 1.4)
	await _wait(2.5)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://docs/proof")
	root.get_texture().get_image().save_png("res://docs/proof/%s.png" % name_)
	print("СНИМОК docs/proof/", name_, ".png жителей ", people.count())
	var t0 := Time.get_ticks_usec()
	for i in 60:
		people.view._process(1.0 / 60.0)
	var view_ms := (Time.get_ticks_usec() - t0) / 60000.0
	print("FPS ", Engine.get_frames_per_second(), " вызовов ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		" память МБ ", roundi(OS.get_static_memory_usage() / 1e6), " видео МБ ", roundi(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1e6),
		" показ жителей мс ", snappedf(view_ms, 0.01))
	if "front" in args: # вплотную спереди идущего: лицо должно смотреть в камеру
		var walker: Variant = people.all().filter(func(n: Variant) -> bool: return n.keep and n.moved > 0)[0]
		var fwd := Vector3(-sin(walker.yaw), 0, -cos(walker.yaw))
		cam.look_at_from_position(walker.pos + fwd * 3.2 + Vector3.UP * 1.6, walker.pos + Vector3.UP * 1.0)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://docs/proof/%s_front.png" % name_)
	# стена из жителя: стоит в метре перед игроком, игрок идёт прямо на него
	for n: Variant in people.all().duplicate():
		people.despawn(n.id)
	people.enabled = true
	var start := FootGraph.pos[a] + Vector3.UP * 0.1
	player.teleport(start, 0.0)
	cam.look_at_from_position(start + Vector3(0, 3, 5), start + Vector3(0, 1, -2))
	var wall: int = people.spawn(9, start + Vector3(0, -0.1, -1.0), {keep = true})
	people.set_state(wall, "Job")
	await _wait(0.5)
	var sh: Variant = people.view.shown(wall)
	print("тело: выключено ", sh.shape.disabled, " на ", sh.body.global_position, " игрок ", player.global_position, " маска ", player.collision_mask, " слой ", sh.body.collision_layer, " житель ", people.get_npc(wall).pos, " старт ", start)
	Input.action_press("move_forward")
	await _wait(1.5)
	Input.action_release("move_forward")
	var npc: Variant = people.get_npc(wall)
	print("игрок прошёл ", snappedf(start.z - player.global_position.z, 0.01), " м, до жителя ", snappedf(Vector2(player.global_position.x - npc.pos.x, player.global_position.z - npc.pos.z).length(), 0.01))
	print("системы ", game.report())
	quit()


func _wait(sec: float) -> void:
	await create_timer(sec).timeout

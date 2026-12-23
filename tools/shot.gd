extends SceneTree
## Снимок настоящей игры. Зовёт tools/godot.py shot. Печатает место, скорость кадров, память, вызовы отрисовки.

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var opt := {}
	for i in range(1, a.size() - 1, 2):
		opt[a[i].trim_prefix("--")] = a[i + 1]
	Game.quality = opt.get("quality", "pc")
	Game.testing = true
	if opt.has("at"):
		Game.spawn_override = _v(opt.at)
	var game: Game = load("res://scenes/navoi.tscn").instantiate()
	root.add_child(game)
	if not game.is_ready:
		await game.started
	# настоящая клавиатура не должна двигать игрока во время снимка; --do жмёт действия сам
	for act in InputMap.get_actions():
		InputMap.action_erase_events(act)
	if opt.has("night"): # час вручную: --night 21.5
		game.sys("night").forced = float(opt.night)
	for i in 20:
		await process_frame
	for step: String in opt.get("do", "").split(" ", false):
		var p := step.split(":")
		if p[0] != "wait":
			if not InputMap.has_action(p[0]):
				print("НЕТ ДЕЙСТВИЯ ", p[0])
				continue
			Input.action_press(p[0])
		await create_timer(p[1].to_float() if p.size() > 1 else 0.2).timeout
		if p[0] != "wait":
			Input.action_release(p[0])
			await process_frame
	if opt.has("look"):
		var cam := Camera3D.new()
		game.add_child(cam)
		cam.far = 1500
		var from := _v(opt.at) + Vector3.UP * 1.7 if opt.has("at") else game.focus().global_position + Vector3(0, 2, 6)
		cam.look_at_from_position(from, _v(opt.look))
		cam.make_current()
	for i in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://docs/proof")
	var file := "res://docs/proof/%s.png" % a[0]
	root.get_texture().get_image().save_png(file)
	print("СНИМОК ", file, " игрок ", game.focus().global_position.snapped(Vector3.ONE * 0.01))
	print("FPS ", Engine.get_frames_per_second(), " вызовов ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		" треугольников ", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), " память МБ ", roundi(OS.get_static_memory_usage() / 1e6),
		" видео МБ ", roundi(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1e6))
	print("системы ", game.report())
	quit()


func _v(s: String) -> Vector3:
	var p := s.split(",")
	return Vector3(p[0].to_float(), p[1].to_float(), p[2].to_float())

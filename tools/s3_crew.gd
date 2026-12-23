extends SceneTree
## Люди главы в ряд: профессор (машет), Карим-бобо, Соя, трое в чёрных шарфах.

var game: Game


func _initialize() -> void:
	var name_ := OS.get_cmdline_user_args()[0]
	Game.testing = true
	for a in InputMap.get_actions():
		InputMap.action_erase_events(a)
	game = load("res://scenes/navoi.tscn").instantiate()
	root.add_child(game)
	if not game.is_ready:
		await game.started
	var people: Node = game.sys("people")
	var player: CharacterBody3D = game.sys("player")
	var chapter: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/chapter_one.json"))
	var crew: Object = load("res://scripts/game/crew.gd").new()
	crew.game = game
	crew.init(chapter)
	game.add_child(crew)
	player.teleport(Game.SPAWN + Vector3(-6, -0.8, 6), 0.0)
	await create_timer(1.0).timeout
	var at := player.global_position
	var who := ["aziz", "karim", "soya", "scarf_1", "scarf_2", "scarf_3"]
	for i in who.size():
		var pos := at + Vector3(-1.6, 0, (i - 2.5) * 0.9)
		var id: int = crew.put(who[i], pos / U.STUD, (pos + Vector3(5, 0, 0)) / U.STUD)
		var n: Variant = people.get_npc(id)
		print(who[i], ": номер ", id, " модель ", n.model if n else 0, " наряд '", n.wear if n else "", "'")
	crew.play("aziz", "wave")
	var cam := Camera3D.new()
	cam.fov = 62
	game.add_child(cam)
	cam.look_at_from_position(at + Vector3(2.8, 2.6, 0), at + Vector3(-1.6, 0.8, 0))
	player.teleport(at + Vector3(-5, 0.2, 0), 0.0)
	cam.make_current()
	await create_timer(1.0).timeout
	crew.play("aziz", "wave")
	await create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://docs/proof/%s.png" % name_)
	print("СНИМОК docs/proof/", name_, ".png системы ", game.report())
	quit()

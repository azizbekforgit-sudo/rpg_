extends SceneTree
## Мозг в игре: жители гуляют, удар, выстрел, прошло 20 с → 4 кадра в одной картинке.

var game: Game
var cam: Camera3D
var people: Node
var brain: Node
var player: CharacterBody3D
var frames: Array[Image] = []


func _initialize() -> void:
	var name_ := OS.get_cmdline_user_args()[0]
	seed(9)
	Game.testing = true
	for a in InputMap.get_actions():
		InputMap.action_erase_events(a)
	game = load("res://scenes/navoi.tscn").instantiate()
	root.add_child(game)
	if not game.is_ready:
		await game.started
	people = game.sys("people")
	brain = game.sys("brain")
	player = game.sys("player")
	brain.director.enabled = false
	player.teleport(Game.SPAWN + Vector3(-6, -0.8, 6), 0.0)
	await _wait(1.0)
	var at := player.global_position
	var ids: Array = []
	for i in 7:
		var a := TAU * i / 7.0
		var id: int = people.spawn(2 + i * 9, at + Vector3(cos(a) * 3.5, 0, sin(a) * 3.5 - 1.0), {keep = true})
		ids.append(id)
	cam = Camera3D.new()
	cam.fov = 60
	game.add_child(cam)
	cam.look_at_from_position(at + Vector3(0, 6.5, 9.0), at + Vector3(0, 0.5, -1.0))
	cam.make_current()
	await _wait(1.5)
	await _grab("гуляют")
	var victim: Variant = people.get_npc(ids[0])
	people.hit(ids[0], 5.0, {kind = "player", id = 1})
	await _wait(1.6)
	await _grab("удар")
	brain.emit("shot", at, {source = {kind = "player", id = 1}})
	await _wait(1.5)
	await _grab("выстрел")
	await _wait(18.0)
	await _grab("прошло 20 с")
	for id: int in ids:
		print(brain.debug_text(id))
	print("узлов памяти: ", int(OS.get_static_memory_usage() / 1048576), " МБ статической, видео ", int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576), " МБ, fps ", Engine.get_frames_per_second(), ", жителей ", people.all().size())
	var out := Image.create(1280, 720, false, frames[0].get_format())
	for i in 4:
		frames[i].resize(640, 360)
		out.blit_rect(frames[i], Rect2i(0, 0, 640, 360), Vector2i(640 * (i % 2), 360 * (i / 2)))
	out.save_png("res://docs/proof/%s.png" % name_)
	print("СНИМОК docs/proof/", name_, ".png системы ", game.report())
	quit()


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _grab(what: String) -> void:
	await RenderingServer.frame_post_draw
	frames.append(root.get_texture().get_image())
	var count := {}
	for n: Variant in people.near(player.global_position, 30.0):
		count[n.state] = count.get(n.state, 0) + 1
	print(what, ": ", count)

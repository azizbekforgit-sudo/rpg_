extends SceneTree
## Раскадровка игрока сбоку в настоящей игре: стоит, два кадра шага, бег, прыжок → docs/proof/<имя>.png

var game: Game
var cam: Camera3D
var player: CharacterBody3D
var frames: Array[Image] = []


func _initialize() -> void:
	var name_ := OS.get_cmdline_user_args()[0]
	Game.testing = true
	# настоящие клавиши в окно не пускаем: только то, что нажимает скрипт
	for a in InputMap.get_actions():
		InputMap.action_erase_events(a)
	game = load("res://scenes/navoi.tscn").instantiate()
	root.add_child(game)
	if not game.is_ready:
		await game.started
	player = game.sys("player")
	cam = Camera3D.new()
	cam.fov = 45
	game.add_child(cam)
	cam.make_current()
	process_frame.connect(_follow)
	await _wait(1.5)
	await _grab()
	# камера смотрит сбоку, поэтому "вправо" ведёт игрока поперёк кадра
	Input.action_press("move_right")
	await _wait(0.5)
	await _grab()
	await _wait(0.12)
	await _grab()
	Input.action_press("sprint")
	await _wait(0.5)
	await _grab()
	Input.action_release("sprint")
	Input.action_release("move_right")
	await _wait(0.5)
	Input.action_press("jump")
	await _wait(0.22)
	await _grab()
	Input.action_release("jump")
	var out := Image.create(400 * frames.size(), 560, false, frames[0].get_format())
	for i in frames.size():
		out.blit_rect(frames[i], Rect2i(440, 80, 400, 560), Vector2i(400 * i, 0))
	DirAccess.make_dir_recursive_absolute("res://docs/proof")
	out.save_png("res://docs/proof/%s.png" % name_)
	print("СНИМОК docs/proof/", name_, ".png игрок ", player.global_position, " на полу ", player.is_on_floor())
	print("системы ", game.report())
	quit()


func _follow() -> void:
	var at := player.global_position
	cam.look_at_from_position(Vector3(at.x + 7.0, 1.9, at.z), Vector3(at.x, 1.9, at.z))


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _grab() -> void:
	await RenderingServer.frame_post_draw
	frames.append(root.get_texture().get_image())
	print("кадр ", frames.size(), " поз ", player.global_position.snapped(Vector3.ONE * 0.01), " ввод ", Input.get_vector("move_left", "move_right", "move_forward", "move_back"), " pads ", Input.get_connected_joypads())

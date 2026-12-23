extends SceneTree
## Драка в игре: стойка, удар попал, блок, житель упал → 4 кадра в одной картинке.

var game: Game
var cam: Camera3D
var people: Node
var combat: Node
var player: CharacterBody3D
var foe := 0
var frames: Array[Image] = []


func _initialize() -> void:
	var name_ := OS.get_cmdline_user_args()[0]
	seed(5)
	Game.testing = true
	for a in InputMap.get_actions():
		InputMap.action_erase_events(a)
	game = load("res://scenes/navoi.tscn").instantiate()
	root.add_child(game)
	if not game.is_ready:
		await game.started
	people = game.sys("people")
	combat = game.sys("combat")
	player = game.sys("player")
	people.enabled = false
	for n: Variant in people.all():
		people.despawn(n.id)
	people.enabled = true
	var at := Game.SPAWN + Vector3(-6, -0.8, 6)
	player.teleport(at, 0.0)
	await _wait(1.0)
	at = player.global_position
	foe = people.spawn(11, at + Vector3(0, 0, -0.85), {keep = true, yaw = PI})
	people.set_state(foe, "Fight")
	cam = Camera3D.new()
	cam.fov = 45
	game.add_child(cam)
	cam.look_at_from_position(at + Vector3(3.8, 2.0, -0.4), at + Vector3(0, 1.05, -0.45))
	cam.make_current()
	combat._fight_until = combat.now() + 30
	await _wait(0.6)
	await _grab("стойка")
	_attack(true)
	_attack(false)
	await _wait(0.2)
	await _grab("удар")
	await _wait(0.8)
	combat.npc_guard(foe, true)
	await _wait(0.4)
	_attack(true)
	_attack(false)
	await _wait(0.2)
	await _grab("блок")
	combat.npc_guard(foe, false)
	await _wait(0.8)
	people.get_npc(foe).hp = 5.0
	_attack(true)
	_attack(false)
	await _wait(1.4)
	await _grab("упал")
	var before: float = player.hp
	people.despawn(foe)
	foe = people.spawn(90, player.global_position + Vector3(0, 0, -0.9), {keep = true, yaw = PI})
	people.set_state(foe, "Fight")
	await _wait(0.3)
	combat.npc_swing(foe, false, 0.45)
	await _wait(0.45)
	combat.npc_strike(foe, 6.0)
	await _wait(0.1)
	print("игрок: hp ", before, " -> ", player.hp)
	# сильный удар: держим кнопку
	await _wait(1.0)
	_attack(true)
	await _wait(0.9)
	_attack(false)
	await _wait(0.3)
	print("после сильного: житель hp ", people.get_npc(foe).hp)
	var z := player.global_position
	_key("dodge", true)
	await _wait(0.45)
	print("уклон сдвинул на ", snappedf(player.global_position.distance_to(z), 0.01), " м")
	var out := Image.create(1280, 720, false, frames[0].get_format())
	for i in 4:
		frames[i].resize(640, 360)
		out.blit_rect(frames[i], Rect2i(0, 0, 640, 360), Vector2i(640 * (i % 2), 360 * (i / 2)))
	DirAccess.make_dir_recursive_absolute("res://docs/proof")
	out.save_png("res://docs/proof/%s.png" % name_)
	print("СНИМОК docs/proof/", name_, ".png системы ", game.report())
	quit()


func _key(action: String, down: bool) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = down
	Input.parse_input_event(e)


func _attack(down: bool) -> void:
	_key("attack", down)
	Input.flush_buffered_events()


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _grab(what: String) -> void:
	await RenderingServer.frame_post_draw
	frames.append(root.get_texture().get_image())
	var n: Variant = people.get_npc(foe)
	print(what, ": житель hp ", n.hp, " ", n.state, " игрок hp ", player.hp)

extends SceneTree
## Водитель за стеклом, продавец за прилавком, гости кафе → 4 кадра в одной картинке.

var game: Game
var cam: Camera3D
var people: Node
var player: CharacterBody3D
var frames: Array[Image] = []


func _initialize() -> void:
	var name_ := OS.get_cmdline_user_args()[0]
	seed(4)
	Game.testing = true
	for a in InputMap.get_actions():
		InputMap.action_erase_events(a)
	game = load("res://scenes/navoi.tscn").instantiate()
	root.add_child(game)
	if not game.is_ready:
		await game.started
	people = game.sys("people")
	player = game.sys("player")
	cam = Camera3D.new()
	cam.fov = 55
	game.add_child(cam)
	cam.make_current()
	var rooms: Node = game.sys("rooms")
	var cars: Node = game.sys("cars")
	var car: Node3D = cars.all[0]
	people.seat(7, car)
	await _wait(1.0)
	var at := car.global_position
	player.teleport(car.to_global(Vector3(9, 0.5, 0)), 0.0) # чтобы не загораживал
	await _wait(0.5)
	cam.look_at_from_position(car.to_global(Vector3(-3.2, 0.9, -2.2)), car.to_global(Vector3(0, 0.3, 0)))
	await _wait(0.5)
	await _grab()
	print("водитель: ", car.driver, " машина ", car.kind)
	for kind: String in ["FoodShop", "Cafe", "Cafe"]:
		var room: Dictionary = rooms.live.filter(func(r: Dictionary) -> bool: return r.place.kind == kind)[0]
		player.teleport(RoomPeople.point(room.place, 0, 14) + Vector3.UP * 0.3, 0.0)
		var from := Vector3(5, 7, 8) if kind == "FoodShop" else (Vector3(8, 9, 12) if frames.size() == 2 else Vector3(-14, 8, 6))
		var to := Vector3(15, 2, 15) if kind == "FoodShop" else (Vector3(-2, 2, -6) if frames.size() == 2 else Vector3(2, 2, 2))
		await _wait(6.0)
		cam.look_at_from_position(RoomPeople.point(room.place, from.x, from.z) + Vector3.UP * from.y * U.STUD, RoomPeople.point(room.place, to.x, to.z) + Vector3.UP * to.y * U.STUD)
		await _wait(0.4)
		await _grab()
		var kids: Array = people.get_children().filter(func(n: Node) -> bool: return n is RoomPeople)
		for id: String in kids[0].crowds:
			print(kind, " ", id, ": ", kids[0].crowds[id].people.map(func(p: Dictionary) -> String: return "%s/%s" % [people.get_npc(p.id).state, people.get_npc(p.id).anim] if p.id else "нет"))
	var out := Image.create(1280, 720, false, frames[0].get_format())
	for i in 4:
		frames[i].resize(640, 360)
		out.blit_rect(frames[i], Rect2i(0, 0, 640, 360), Vector2i(640 * (i % 2), 360 * (i / 2)))
	out.save_png("res://docs/proof/%s.png" % name_)
	print("СНИМОК docs/proof/", name_, ".png системы ", game.report())
	quit()


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _grab() -> void:
	await RenderingServer.frame_post_draw
	frames.append(root.get_texture().get_image())

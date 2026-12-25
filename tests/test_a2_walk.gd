extends RefCounted
## A2-11: игрок сам, клавишей «вперёд», проходит маршруты новых зданий. Запуск отдельно: test a2_walk
## Точки в studs здания: [x, z] или [x, z, высота пола в м, которую там ждём].

const ROUTES := {
	"Фарход: ступени, двери, фойе, обратно": ["farhod", [[-76.8, 170.0], [-76.8, 95.0, 1.2], [-76.8, 55.0, 1.2], [-76.8, 95.0, 1.2], [-76.8, 170.0, 0.0]]],
	"Спорт: ступени, двери, фойе, арена": ["sport", [[-7.3, 185.0], [-7.3, 120.0], [-7.3, 90.0], [-7.3, 45.0], [-7.3, 0.0]]],
	"Спорт: лестница, галерея, красная лестница": ["sport", [[-7.3, 90.0], [-20.0, 68.6], [-70.0, 68.6, 5.9], [-99.0, 68.6, 5.9], [-99.0, -80.0, 5.9], [-16.0, -80.0, 5.9], [-16.0, -62.0], [-16.0, -41.0, 2.1]]],
	"Крыло: лестница на крышу": ["sport_square", [[395.0, 89.8], [381.0, 89.8], [340.0, 89.8, 4.9], [325.0, 89.8, 4.9]]],
	"ЦУМ: под барабан, галерея, обратно": ["tsum", [[103.6, 110.0], [103.6, 0.0], [62.0, 0.0], [103.6, 0.0], [103.6, 110.0]]],
}

var tree: SceneTree
var game: Game


func test_routes(t: Object) -> void:
	if not OS.get_cmdline_user_args().has("a2_walk"):
		t.ok(true, "пропущен")
		return
	tree = Engine.get_main_loop() as SceneTree
	await tree.process_frame
	Game.testing = true
	game = load("res://scenes/navoi.tscn").instantiate()
	tree.root.add_child(game)
	if not game.is_ready:
		await game.started
	var player: CharacterBody3D = game.sys("player")
	var rooms: Rooms = game.sys("rooms")
	var cam := Camera3D.new()
	game.add_child(cam)
	for title: String in ROUTES:
		var room: Dictionary = rooms.live.filter(func(r: Dictionary) -> bool: return r.place.id == ROUTES[title][0])[0]
		var points: Array = ROUTES[title][1]
		var node: Node3D = room.node
		player.teleport(node.global_transform * (Vector3(points[0][0], 0, points[0][1]) * U.STUD) + Vector3.UP * 0.3)
		await _wait(2.0) # начинка и столкновения
		for i in range(1, points.size()):
			var p: Array = points[i]
			var goal: Vector3 = node.global_transform * (Vector3(p[0], 0, p[1]) * U.STUD)
			var ok := await _go(player, cam, goal)
			var local: Vector3 = node.global_transform.affine_inverse() * player.global_position
			var where := "studs x %.1f z %.1f, высота %.2f м" % [local.x / U.STUD, local.z / U.STUD, player.global_position.y]
			print("      ", title, " точка ", i, " ", "дошёл" if ok else "ЗАСТРЯЛ", ": ", where)
			t.ok(ok, "%s, точка %d: застрял, %s" % [title, i, where])
			if not ok:
				break
			if p.size() > 2:
				t.near(player.global_position.y, p[2], 0.5, "%s, точка %d: высота" % [title, i])
		await _wait(1.0) # двери за спиной должны закрыться, а рядом с ними открыться
		for door: Node3D in rooms.groups(room).filter(func(g: Node3D) -> bool: return g.get_meta("Auto", false)):
			var far := Vector2(door.global_position.x - player.global_position.x, door.global_position.z - player.global_position.z).length() > 5.0
			if far:
				t.ok(not door.get_meta("Open", false), title + ": дверь не закрылась " + door.name)
	await _pool(t, player, cam, rooms)
	await _seats(t, player, cam, rooms)
	Input.action_release("move_forward")
	game.queue_free()


## A2-12: в бассейн у Фархода можно войти и выйти (бортик 0.45 м, прыжком), здоровье не убывает
func _pool(t: Object, player: CharacterBody3D, cam: Camera3D, rooms: Rooms) -> void:
	var node: Node3D = rooms.live.filter(func(r: Dictionary) -> bool: return r.place.id == "farhod")[0].node
	player.teleport(node.global_transform * (Vector3(0, 0, 245) * U.STUD) + Vector3.UP * 0.3)
	await _wait(1.0)
	var hp: float = player.hp
	for p: Array in [[210.0, "вошёл"], [245.0, "вышел"]]:
		var ok := await _go(player, cam, node.global_transform * (Vector3(0, 0, p[0]) * U.STUD), true)
		await _wait(1.0)
		var local: Vector3 = node.global_transform.affine_inverse() * player.global_position
		print("      бассейн: ", p[1] if ok else "НЕ " + p[1], " z %.1f studs, высота %.2f м" % [local.z / U.STUD, player.global_position.y])
		t.ok(ok and player.global_position.y < 0.5, "бассейн: не " + p[1])
	t.near(player.hp, hp, 0, "в воде не тонут")


## A2-13: на каждом месте сесть кнопкой «Сесть», встать и отойти
func _seats(t: Object, player: CharacterBody3D, cam: Camera3D, rooms: Rooms) -> void:
	for id: String in ["farhod", "sport"]:
		var room: Dictionary = rooms.live.filter(func(r: Dictionary) -> bool: return r.place.id == id)[0]
		player.teleport(room.node.global_position)
		await _wait(1.5)
		var seats: Array = room.prompts.filter(func(p: Dictionary) -> bool: return p.kind == "sit")
		var done := 0
		var texts := {}
		for p: Dictionary in seats:
			var at: Vector3 = room.node.global_transform * (p.local as Vector3)
			player.teleport(at + Vector3.DOWN * 3.0 * U.STUD)
			await _wait(0.2)
			var ask: Dictionary = rooms.ask(player.global_position)
			if not str(ask.get("text", "")).begins_with("Сесть"):
				t.ok(false, "%s: у места нет кнопки «Сесть», а %s" % [id, ask.get("text", "ничего")])
				continue
			texts[ask.text] = true
			ask.call.call()
			await _wait(0.4)
			var sat: bool = player.seated()
			var up: Dictionary = rooms.ask(player.global_position)
			if up.get("text", "") == "Встать":
				up.call.call()
			await _wait(0.8)
			var from := player.global_position
			var moved := 0.0
			for dir: Vector3 in [room.node.global_basis.x, -room.node.global_basis.x, room.node.global_basis.z, -room.node.global_basis.z]:
				await _go(player, cam, from + dir * 1.2)
				moved = maxf(moved, from.distance_to(player.global_position))
				if moved > 0.7:
					break
			var fine: bool = sat and not player.seated() and moved > 0.7 and absf(from.y - at.y) < 2.0
			t.ok(fine, "%s место %s: сел %s, отошёл %.1f м, высота %.1f / %.1f" % [id, p.local, sat, moved, from.y, at.y])
			done += int(fine)
		print("      ", id, ": мест ", seats.size(), ", сел и встал ", done, " ", texts.keys())


func _go(player: CharacterBody3D, cam: Camera3D, goal: Vector3, hops := false) -> bool:
	var step := 0
	var best := INF
	var lost := 0.0
	while lost < 2.5:
		var to := goal - player.global_position
		to.y = 0
		if to.length() < 0.6:
			Input.action_release("move_forward")
			Input.action_release("jump")
			await _wait(0.3)
			return true
		cam.look_at_from_position(player.global_position + Vector3.UP * 3.0, player.global_position + Vector3.UP * 3.0 + to.normalized())
		cam.make_current()
		Input.action_press("move_forward")
		if hops: # прыгает нажатиями: одно нажатие, один прыжок
			step += 1
			if step % 40 == 1:
				Input.action_press("jump")
			elif step % 40 == 10:
				Input.action_release("jump")
		await tree.physics_frame
		lost += 1.0 / Engine.physics_ticks_per_second
		if to.length() < best - 0.2:
			best = to.length()
			lost = 0.0
	Input.action_release("move_forward")
	Input.action_release("jump")
	return false


func _wait(seconds: float) -> void:
	await tree.create_timer(seconds).timeout

extends RefCounted
## Старая docs/WALK.md (12 шагов) действиями управления, снимок docs/proof/walk_NN.png на каждый шаг.
## Запуск: python tools/s4_walk.py s4_walk2. Между дальними местами перенос (пишется в ход).

var main: SceneTree
var game: Game
var story: Node
var bot: Object
var root: Window
var dented: Object ## седан после аварии: его и везём на мойку


func run(tree: SceneTree) -> void:
	main = tree
	game = tree.game
	story = tree.story
	bot = tree.bot
	root = tree.root
	if OS.get_cmdline_user_args().has("villa"):
		await _villa()
		return
	if OS.get_cmdline_user_args().has("exit"):
		await _exit_mid_stage()
		return
	await _cars_steps()
	await _fight_street()
	if OS.get_cmdline_user_args().has("fix"): # только машины, драка и мойка
		await _wash_step()
		return
	await _places()


func _say(text: String) -> void:
	main._say(text)


func _wait(seconds: float) -> void:
	await main._wait(seconds)


func _tap(action: String) -> void:
	await main._tap(action)


func _walk(to: Vector3, near: float, limit := 25.0) -> bool:
	return await main._walk(to, near, limit)


func _shot(n: int, note: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://docs/proof/walk_%02d.png" % n)
	_say("шаг %02d: %s | деньги %d, hp %d, звёзд %d" % [n, note, game.sys("economy").money, int(game.sys("player").hp), game.sys("wanted").stars])


func _car() -> Object:
	return game.sys("enter").car_of_player()


func _cars() -> Array:
	return game.sys("cars").get_children().filter(func(c: Node) -> bool: return c is Car)


func _nearest_car(kind: String) -> Object:
	var at: Vector3 = game.sys("player").global_position
	var best: Object = null
	for c: Object in _cars():
		if c.kind == kind and (best == null or c.global_position.distance_to(at) < best.global_position.distance_to(at)):
			best = c
	return best


## подойти к двери водителя и нажать E
func _board(car: Object) -> bool:
	var side: Vector3 = -car.global_basis.x * 2.0
	if not await _walk(car.global_position + side, 0.8, 15.0):
		_say("  к машине пешком не дошёл, перенесён к двери")
		game.sys("player").teleport(car.global_position + side + Vector3.UP * 0.3)
		await _wait(0.5)
	await _tap("interact")
	var t := 0.0
	while t < 6.0 and _car() != car:
		t += await bot._frame()
	return _car() == car


func _hold(actions: Array, seconds: float) -> Dictionary:
	var out := {top = 0.0, up = 0.0}
	for a: String in actions:
		Input.action_press(a)
	var t := 0.0
	while t < seconds:
		t += await bot._frame()
		var car: Object = _car()
		if car:
			out.top = maxf(out.top, car.speed * 3.6)
			out.up = maxf(out.up, car.global_position.y)
	for a: String in actions:
		Input.action_release(a)
	return out


## поставить машину на дорогу (метры), носом по направлению dir
func _park(car: Object, at: Vector3, dir: Vector3) -> void:
	car.global_transform = Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.z)), at + Vector3.UP * (car.height + 0.1))
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.reset_physics_interpolation()
	car.wake()
	await _wait(1.0)


func _cars_steps() -> void:
	var player: Node3D = game.sys("player")
	_say("машины у старта: %s" % [_cars().filter(func(c: Object) -> bool: return c.global_position.distance_to(player.global_position) < 90.0).map(func(c: Object) -> String: return c.kind)])
	var sedan: Object = _nearest_car("sedan")
	if sedan == null:
		_say("СЕДАНА НЕТ")
		return
	var ok := await _board(sedan)
	await _wait(1.0)
	await _shot(1, "сел в седан: %s, грузовик рядом: %s" % [ok, _nearest_car("truck") != null])
	# 2. бордюр: на проспекте главы вправо на тротуар
	var places: Object = story._part("places")
	var start: Dictionary = places.get_place("start")
	var road: Dictionary = places.offset(start, 0, 60)
	var dir := Vector3(-sin(road.yaw), 0, -cos(road.yaw))
	await _park(sedan, road.pos * U.STUD, dir)
	var from: Vector3 = sedan.global_position
	await _hold(["move_forward"], 1.0)
	var slow := await _hold(["move_forward", "move_right"], 0.7)
	await _hold(["move_forward"], 1.5)
	await _shot(2, "бордюр: высота %.2f -> %.2f м, скорость до %d, уехал на %d м, цела %d" % [from.y, sedan.global_position.y, int(slow.top), int(sedan.global_position.distance_to(from)), int(sedan.health)])
	# 3. столб
	var lamp := {}
	for p: Dictionary in game.sys("props").near(road.pos * U.STUD + dir * 40.0, 40.0):
		if str(p.kind).begins_with("lamp_"):
			lamp = p
			break
	if lamp.is_empty():
		_say("СТОЛБА РЯДОМ НЕТ")
	else:
		var from_road: Vector3 = lamp.pos - road.pos * U.STUD
		var side := from_road - dir * from_road.dot(dir)
		side.y = 0
		side = side.normalized()
		await _park(sedan, Vector3(lamp.pos.x, road.pos.y * U.STUD, lamp.pos.z) - side * 24.0, side)
		sedan.repair()
		var down: int = game.sys("props")._down.size()
		sedan.linear_velocity = side * 12.0 # разгон задан: перед столбом нет 24 м чистой дороги
		var run := await _hold(["move_forward"], 2.0)
		await _shot(3, "столб: разгон до %d, после %d км/ч, упавших +%d, цела %d, вмятин %d" % [int(run.top), int(sedan.speed * 3.6), game.sys("props")._down.size() - down, int(sedan.health), sedan.hits.size()])
	# 4. авария: седан, потом грузовик
	for kind: String in ["sedan", "truck"]:
		sedan.repair()
		var other: Object = game.sys("cars").spawn(kind, road.pos * U.STUD + dir * 25.0 + Vector3.UP, road.yaw)
		await _park(other, road.pos * U.STUD + dir * 25.0, dir)
		await _wait(2.0)
		_say("  %s стоит на высоте %.2f" % [kind, other.global_position.y])
		await _park(sedan, road.pos * U.STUD, dir)
		var hp: float = other.health
		await _hold(["move_forward"], 2.6)
		await _wait(0.6)
		_say("  авария с %s: мой %d (вмятин %d), его %d -> %d (вмятин %d), высота его %.2f" % [kind, int(sedan.health), sedan.hits.size(), int(hp), int(other.health), other.hits.size(), other.global_position.y])
		if kind == "truck":
			await _shot(4, "авария с грузовиком")
		game.sys("cars").remove(other)
	dented = sedan
	await _tap("interact") # выйти
	await _wait(2.0)
	_say("  вышел из седана: %s" % (_car() == null))


func _fight_street() -> void:
	var player: Node3D = game.sys("player")
	var people: Node = game.sys("people")
	player.teleport(game.spawn_point())
	await _wait(5.0)
	var npc: Variant = null
	for n: Variant in people.near(player.global_position, 80.0):
		var o: Variant = people.get_npc(n) if n is int else n
		if o.state == "Walk" and o.stat != "cop" and not o.story and o.ride == null:
			npc = o
			break
	if npc == null:
		_say("ЖИТЕЛЯ РЯДОМ НЕТ")
		return
	player.teleport(npc.pos + Vector3(2.5, 0.3, 0))
	_say("  перенесён к жителю")
	await _wait(0.5)
	var hp: float = npc.get("hp") if npc.get("hp") != null else -1.0
	var hits: Array = []
	var seen := func(fx: Dictionary) -> void: hits.append(fx.get("what"))
	game.sys("combat").effect.connect(seen)
	for i in 3:
		player.teleport(npc.pos + Vector3(0, 0.3, 1.3), 0.0) # лицом на -Z, к нему
		await _wait(0.2)
		await _tap("attack")
		await _wait(0.25)
	_say("  удары: %s, до жителя %.1f м, hp %.0f" % [hits, player.global_position.distance_to(npc.pos), npc.hp])
	game.sys("combat").effect.disconnect(seen)
	await _wait(0.6)
	await _hold(["block"], 0.6)
	await _tap("dodge")
	await _wait(2.0)
	await _shot(5, "драка: hp жителя %d -> %d, его состояние %s" % [int(hp), int(npc.get("hp") if npc.get("hp") != null else -1), npc.state])


## войти в заведение пешком: пробуем подход с восьми сторон
func _enter_place(id: String) -> bool:
	var rooms: Node = game.sys("rooms")
	var player: Node3D = game.sys("player")
	var at: Vector3 = rooms.place(id).pos
	var yaw := deg_to_rad(float(rooms.place(id).yaw))
	for k in [0, 4, 2, 6, 1, 3, 5, 7]:
		var away := Vector3(sin(yaw + k * PI / 4), 0, cos(yaw + k * PI / 4))
		player.teleport(at + away * 14.0 + Vector3.UP * 1.0)
		await _wait(1.5)
		if rooms.at(player.global_position) == id:
			continue
		await _walk(at, 1.0, 9.0)
		if rooms.at(player.global_position) == id:
			return true
	return false


func _room(id: String) -> Dictionary:
	for room: Dictionary in game.sys("rooms").live:
		if room.place.id == id:
			return room
	return {}


## подойти к кнопке вида kind внутри и нажать E; что показала подсказка
func _use(id: String, kind: String) -> String:
	var room := _room(id)
	for p: Dictionary in room.get("prompts", []):
		if p.kind != kind:
			continue
		var at: Vector3 = room.node.global_transform * (p.local as Vector3)
		var player: Node3D = game.sys("player")
		if not await _walk(Vector3(at.x, player.global_position.y, at.z), 1.0, 8.0):
			_say("  до кнопки %s пешком не дошёл, перенесён" % kind)
			player.teleport(Vector3(at.x, player.global_position.y + 0.2, at.z))
			await _wait(0.5)
		var ask: Dictionary = game.sys("rooms").ask(player.global_position)
		await _tap("interact")
		await _wait(0.8)
		return str(ask.get("text", "подсказки нет"))
	return "кнопки %s нет" % kind


func _visit(id: String) -> bool:
	var inside := await _enter_place(id)
	if not inside:
		_say("  %s: пешком не вошёл, перенесён внутрь" % id)
		game.sys("player").teleport(game.sys("rooms").place(id).pos + Vector3.UP * 1.0)
		await _wait(1.5)
	return inside


func _places() -> void:
	var player: Node3D = game.sys("player")
	var economy: Node = game.sys("economy")
	var inside := await _visit("p05")
	await _wait(2.0)
	await _shot(6, "автосалон: вошёл пешком %s" % inside)
	inside = await _visit("p02")
	player.hp = 50.0
	var money: int = economy.money
	var coffee := await _use("p02", "tool")
	var after_coffee: int = economy.money
	var hp: float = player.hp
	var sit := await _use("p02", "sit")
	await _wait(1.0)
	await _shot(7, "кафе: вошёл %s, «%s» -%d сум, hp 50 -> %d; «%s», сидит %s" % [inside, coffee, money - after_coffee, int(hp), sit, player.seated()])
	await _tap("interact")
	await _wait(1.0)
	_say("  встал: %s" % (not player.seated()))
	inside = await _visit("p03")
	var wash := await _use("p03", "laundry")
	await _wait(4.0)
	await _shot(8, "прачечная: вошёл %s, «%s»" % [inside, wash])
	await _wait(10.0)
	_say("  прачечная через 14 с")
	await _shot(80, "прачечная после 12 с")
	inside = await _visit("p01")
	money = economy.money
	var take := await _use("p01", "take")
	var pay := await _use("p01", "pay")
	await _shot(9, "продукты: вошёл %s, «%s», «%s», списано %d" % [inside, take, pay, money - economy.money])
	await _wash_step()
	inside = await _visit("p13")
	await _wait(2.0)
	await _shot(11, "вилла: вошёл пешком %s" % inside)
	var seat := await _use("p13", "sit")
	await _shot(111, "вилла: «%s», сидит %s, высота %.1f" % [seat, player.seated(), player.global_position.y])
	if player.seated():
		await _tap("interact")
		await _wait(1.0)
	inside = await _visit("p14")
	await _wait(2.0)
	var square: Vector3 = game.sys("rooms").place("p14").pos
	var back: Vector3 = player.global_position
	player.teleport(square + Vector3(0, 0.5, 34.0), 0.0)
	await _wait(2.0)
	await _shot(121, "новогодняя площадь издалека")
	player.teleport(back)
	await _wait(1.0)
	var gift := await _use("p14", "gift")
	await _wait(0.5)
	await _shot(12, "новогодняя площадь: дошёл %s, «%s», кадров в секунду %d" % [inside, gift, int(Performance.get_monitor(Performance.TIME_FPS))])


func _wash_step() -> void:
	var rooms: Node = game.sys("rooms")
	var player: Node3D = game.sys("player")
	var place: Dictionary = rooms.place("p04")
	var yaw := deg_to_rad(float(place.yaw))
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	player.teleport(place.pos + fwd * 25.0 + Vector3.UP)
	await _wait(2.0)
	var car: Object = dented
	var t0 := 0.0
	while game.sys("combat").fighting() and t0 < 30.0: # после драки в машину не сесть
		t0 += await bot._frame()
	player.hp = 100.0
	await _wait(0.5)
	var best := {}
	for side: float in [1.0, -1.0]: # с какой стороны заезд
		await _park(car, place.pos + fwd * side * 16.0, -fwd * side)
		if not await _board(car):
			_say("  в машину у мойки не сел")
			return
		var money: int = game.sys("economy").money
		var t := 0.0
		var shot := false
		while t < 14.0:
			bot._press("move_forward", 0.5 if car.speed < 3.0 else 0.0)
			var dt: float = await bot._frame()
			t += dt
			if int(t / 2.0) != int((t - dt) / 2.0):
				_say("  мойка %d с: машина %.1f м от середины, участки %s, за рулём %s" % [int(t), car.global_position.distance_to(place.pos),
					game.sys("rooms")._use._washes.get("p04", {}).keys(), _car() != null])
			if not shot and car.global_position.distance_to(place.pos) < 3.0:
				shot = true
				await _shot(10, "мойка: внутри")
		bot._release()
		best = {paid = money - game.sys("economy").money, dents = car.hits.size(), dist = car.global_position.distance_to(place.pos), through = shot}
		await _wait(1.0)
		await _tap("interact")
		await _wait(2.0)
		_say("  вышел после мойки: %s, скорость %.1f м/с" % [_car() == null, car.speed])
		if shot:
			break
	await _shot(101, "мойка: проехал %s, списано %d, вмятин осталось %d" % [best.through, best.paid, best.dents])


## «Ещё проверить» главы: выйти из машины посреди этапа и вернуться
func _exit_mid_stage() -> void:
	var player: Node3D = game.sys("player")
	player.teleport(game.spawn_point())
	story.abort()
	story.begin()
	story.stage_id = "drop"
	await _wait(4.0)
	var taxi: Object = _car()
	if taxi == null:
		_say("на этапе drop игрок не в такси")
		return
	if Game.quality == "phone": # настоящими касаниями по кнопкам
		var from: Vector3 = taxi.global_position
		await _touch("gas", 1.5)
		_say("  касание ГАЗ: проехал %.1f м" % taxi.global_position.distance_to(from))
		await _touch("brake", 0.8)
		await _wait(2.0)
		await _shot(131, "телефон за рулём")
		await _touch("exit", 0.15)
	else:
		await _tap("interact")
	await _wait(3.0)
	await _shot(13, "вышел из такси посреди drop: в машине %s, этап %s, идёт %s" % [_car() != null, story.stage_id, story.busy()])
	await _wait(8.0)
	_say("  через 8 с пешком: этап %s, попытка %d" % [story.stage_id, story._run.try])
	var ok := await _board(taxi)
	await _wait(1.0)
	await _shot(14, "сел обратно: %s, этап %s" % [ok, story.stage_id])


## палец на кнопке телефона
func _touch(name_: String, seconds: float) -> void:
	var touch: CanvasLayer = game.sys("touch")
	var at: Vector2 = touch.rect(name_, touch._size()).get_center() * touch.scale.x
	for down: bool in [true, false]:
		var e := InputEventScreenTouch.new()
		e.index = 0
		e.position = at * (Vector2(root.size) / root.get_visible_rect().size) # окно и картинка разного размера
		e.pressed = down
		Input.parse_input_event(e)
		await main.process_frame
		_say("  DBG касание %s %s: в %s, окно %s, картинка %s, пальцы %s, газ %s" % [name_, down, e.position, root.size, root.get_visible_rect().size, touch._fingers, Input.is_action_pressed("move_forward")])
		await _wait(seconds if down else 0.2)


## шаг 11 пешком: дверь, лестница в середине дома, второй этаж, сесть (точки в studs дома)
func _villa() -> void:
	var rooms: Node = game.sys("rooms")
	var player: Node3D = game.sys("player")
	var place: Dictionary = rooms.place("p13")
	var yaw := deg_to_rad(float(place.yaw))
	var basis := Basis(Vector3.UP, yaw)
	player.teleport(place.pos + basis * Vector3(0, 0, 48) * U.STUD + Vector3.UP) # на улице перед воротами
	await _wait(3.0)
	await _shot(11, "вилла с улицы")
	var room := _room("p13")
	var n := 112
	for step: Array in [[Vector2(0, 34), "сад"], [Vector2(0, 22), "в дверях"], [Vector2(0, 11), "у лестницы"], [Vector2(0, -12), "наверху"], [Vector2(1.5, -22), "на втором этаже"]]:
		var p: Vector2 = step[0]
		var to: Vector3 = room.node.global_transform * (Vector3(p.x, 0, p.y) * U.STUD)
		var ok := await _walk(Vector3(to.x, player.global_position.y, to.z), 0.9, 10.0)
		var local: Vector3 = room.node.global_transform.affine_inverse() * player.global_position / U.STUD
		_say("  %s: дошёл %s, место в доме %s" % [step[1], ok, local.round()])
		if n <= 116:
			await _shot(n, "вилла: %s" % step[1])
			n += 1
		if not ok:
			break
	var ask: Dictionary = rooms.ask(player.global_position)
	await _tap("interact")
	await _wait(1.5)
	await _shot(117, "вилла наверху: «%s», сидит %s" % [ask.get("text", "подсказки нет"), player.seated()])

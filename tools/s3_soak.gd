extends SceneTree
## Задача 56: долгий прогон настоящей игры случайными действиями. Аргументы: номер куска, секунды.
## Печатает действия (чтобы найти ошибку по месту), память процесса, видеопамять и время шага.

const HOURS := [6.0, 9.0, 13.0, 18.0, 19.5, 22.0, 1.0]
const ACTIONS := ["walk", "walk", "car", "car", "fight", "fight", "room", "night", "events", "talk", "wanted"]


## последним в кадре: сколько заняли все _process и _physics_process
class Meter extends Node:
	var process_from := 0
	var physics_from := 0
	var process: Array[float] = []
	var physics: Array[float] = []
	var label := "" ## что сейчас делаем: чтобы найти, где скачок
	var spikes := {} ## действие -> [сколько кадров дольше 30 мс, худший]

	var last := [0, 0, 0] ## узлов, объектов, жителей на прошлом кадре
	var log_left := 40

	func _process_counts() -> Array:
		return [int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), int(Performance.get_monitor(Performance.OBJECT_COUNT)), count.call() if count.is_valid() else 0]

	var count := Callable()

	func _spike(ms: float, kind: String) -> void:
		if ms > 30.0:
			var now := _process_counts()
			if log_left > 0:
				log_left -= 1
				print("скачок ", kind, " ", snappedf(ms, 1.0), " мс, ", label, ": узлов ", now[0] - last[0], ", объектов ", now[1] - last[1], ", жителей ", now[2] - last[2])
			var got: Array = spikes.get_or_add(label, [0, 0.0])
			got[0] += 1
			got[1] = maxf(got[1], snappedf(ms, 1.0))

	func _ready() -> void:
		process_priority = 100000
		process_physics_priority = 100000
		get_tree().process_frame.connect(func() -> void: process_from = Time.get_ticks_usec())
		get_tree().physics_frame.connect(func() -> void: physics_from = Time.get_ticks_usec())

	func _process(_dt: float) -> void:
		if process_from:
			process.append((Time.get_ticks_usec() - process_from) / 1000.0)
			_spike(process[-1], "кадр")
			last = _process_counts()

	func _physics_process(_dt: float) -> void:
		if physics_from:
			physics.append((Time.get_ticks_usec() - physics_from) / 1000.0)
			_spike(physics[-1], "физика")


var game: Game
var people: Node
var brain: Node
var player: CharacterBody3D
var meter := Meter.new()
var server: Array[float] = [] ## раз в секунду: худший шаг физики по счётчику Godot
var done := {}
var clock := 0.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	seed(100 + int(args[0]))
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
	meter.count = func() -> int: return people.all().size()
	root.add_child(meter)
	await _wait(5.0)
	_memory("начало")
	meter.process.clear()
	meter.physics.clear()
	var start := Time.get_ticks_msec()
	var next_report := 60.0
	while clock < float(args[1]):
		var what: String = ACTIONS.pick_random()
		done[what] = done.get(what, 0) + 1
		print("действие ", snappedf(clock, 1), " с: ", what, " | жителей ", people.all().size())
		meter.label = what
		await call("_do_" + what)
		_release()
		_memory("после " + what)
		clock = (Time.get_ticks_msec() - start) / 1000.0
		if clock >= next_report:
			next_report += 60.0
			_memory("минута %d" % int(clock / 60))
	_memory("конец")
	Node.print_orphan_nodes()
	_times("логика кадра (_process)", meter.process)
	_times("логика физики (_physics_process)", meter.physics)
	_times("шаг физики по Godot, худший за секунду", server)
	print("действия: ", done)
	print("скачки дольше 30 мс [кадров, худший]: ", meter.spikes)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://docs/proof/s3_soak_%s.png" % args[0])
	print("системы ", game.report())
	quit()


func _times(name: String, list: Array[float]) -> void:
	if list.is_empty():
		return
	var sorted := list.duplicate()
	sorted.sort()
	var sum := 0.0
	for v: float in sorted:
		sum += v
	print(name, ": кадров ", sorted.size(), ", среднее ", snappedf(sum / sorted.size(), 0.01), " мс, 95% ", snappedf(sorted[int(sorted.size() * 0.95)], 0.01),
		", 99% ", snappedf(sorted[int(sorted.size() * 0.99)], 0.01), ", худший ", snappedf(sorted[-1], 0.01))


func _memory(label: String) -> void:
	var out := []
	OS.execute("powershell", ["-NoProfile", "-Command", "$p = Get-Process -Id %d; '{0} {1}' -f $p.WorkingSet64, $p.PrivateMemorySize64" % OS.get_process_id()], out)
	var parts: PackedStringArray = str(out[0]).strip_edges().split(" ") if not out.is_empty() else PackedStringArray(["0", "0"])
	print("ПАМЯТЬ ", label, ": процесс ", int(parts[0].to_int() / 1048576), " МБ (частная ", int(parts[-1].to_int() / 1048576), "), видео ",
		int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576), " МБ, объектов ", int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		", узлов ", int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), ", сирот ", int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		", жителей ", people.all().size(), ", fps ", Engine.get_frames_per_second())


func _wait(sec: float) -> void:
	var left := sec
	var tick := 1.0
	while left > 0:
		await create_timer(minf(left, 0.25)).timeout
		left -= 0.25
		tick -= 0.25
		if tick <= 0:
			tick = 1.0
			server.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)


func _key(action: String, down: bool) -> void:
	if not InputMap.has_action(action):
		return
	var e := InputEventAction.new()
	e.action = action
	e.pressed = down
	Input.parse_input_event(e)


func _tap(action: String, hold := 0.05) -> void:
	_key(action, true)
	await _wait(hold)
	_key(action, false)


func _release() -> void:
	for a: String in ["move_forward", "move_back", "move_left", "move_right", "sprint", "jump", "attack", "block", "handbrake"]:
		_key(a, false)


func _near_point(r: float) -> Vector3:
	var node := FootGraph.nearest(player.global_position + Vector3(randf_range(-r, r), 0, randf_range(-r, r)))
	return FootGraph.pos[node] if node else Game.SPAWN


func _do_walk() -> void:
	if player.seated():
		return
	if randf() < 0.5:
		player.teleport(_near_point(150.0) + Vector3.UP * 0.3, randf() * TAU)
	for i in 4:
		_release()
		_key(["move_forward", "move_forward", "move_left", "move_right"].pick_random(), true)
		if randf() < 0.4:
			_key("sprint", true)
		if randf() < 0.3:
			_key("jump", true)
		await _wait(randf_range(1.0, 2.5))


func _do_car() -> void:
	var enter: Node = game.sys("enter")
	var cars: Array = game.sys("cars").all.filter(func(c: Node3D) -> bool: return not c.has_meta("story_locked"))
	if cars.is_empty():
		return
	var car: Node3D = cars.pick_random()
	if enter.car_of_player() == null:
		player.teleport(car.to_global(Vector3(-2.2, 0.3, 0)), 0.0)
		await _wait(0.8)
		enter.enter(car)
		await _wait(4.0)
	if enter.car_of_player() == null:
		_why(enter, car)
		return
	for i in 6:
		_release()
		_key("move_forward" if randf() < 0.8 else "move_back", true)
		if randf() < 0.5:
			_key("move_left" if randf() < 0.5 else "move_right", true)
		if randf() < 0.15:
			_key("handbrake", true)
		await _wait(randf_range(1.0, 2.5))
	_release()
	_key("handbrake", true)
	await _wait(2.5)
	_key("handbrake", false)
	if randf() < 0.7:
		enter.exit()
		await _wait(3.0)


## почему посадка не вышла
func _why(enter: Node, car: Node3D) -> void:
	var seat: int = car.driver_seat()
	var spots := [enter.door_spot(car, seat, -1.0), enter.door_spot(car, seat, 1.0)]
	print("  в машину не сел: ", car.kind, " состояние=", enter._state.get("name", "") if enter._car else "нет", " скорость=", snappedf(car.linear_velocity.length() / U.STUD, 0.1),
		" до сиденья=", snappedf(player.global_position.distance_to(car.seat_position(seat)) / U.STUD, 0.1), " двери=", spots.map(func(v: Variant) -> bool: return v != null),
		" hp=", player.hp, " active=", player.active, " драка=", enter._fighting(), " наклон=", snappedf(car.global_basis.y.y, 0.01), " водитель=", car.driver, " y игрока-машины=", snappedf(player.global_position.y - car.global_position.y, 0.1))


func _foot() -> void:
	var enter: Node = game.sys("enter")
	if enter.car_of_player() != null:
		enter.eject()
		await _wait(0.5)


func _do_fight() -> void:
	await _foot()
	var fwd := Vector3(-sin(player.yaw), 0, -cos(player.yaw))
	var id: int = people.spawn(1 + randi() % 92, player.global_position + fwd * 1.0, {stat = ["tough", "street", "shy", "old"].pick_random()})
	if id == 0:
		return
	if randf() < 0.6:
		brain.force(id, "Fight", {enemy = {kind = "player", id = 1}})
	for i in 14:
		var n: Variant = people.get_npc(id)
		if n:
			var to: Vector3 = n.pos - player.global_position
			player.yaw = atan2(-to.x, -to.z)
		var roll := randf()
		if roll < 0.55:
			await _tap("attack")
		elif roll < 0.65:
			await _tap("attack", 0.6)
		elif roll < 0.8:
			await _tap("block", 0.7)
		else:
			await _tap("dodge")
		await _wait(randf_range(0.2, 0.7))


func _do_room() -> void:
	await _foot()
	var rooms: Node = game.sys("rooms")
	var room: Dictionary = rooms.live.pick_random()
	print("  заведение ", room.place.kind, " ", room.place.id)
	player.teleport(RoomPeople.point(room.place, 0, 12) + Vector3.UP * 0.3, 0.0)
	await _wait(4.0)
	if randf() < 0.4:
		brain.emit("shot", player.global_position, {source = {kind = "player", id = 1}})
	for i in 3:
		_release()
		_key(["move_forward", "move_left", "move_right", "move_back"].pick_random(), true)
		await _wait(1.0)
	_release()
	await _tap("interact")
	await _wait(1.0)


func _do_night() -> void:
	var night: Node = game.sys("night")
	if night:
		night.forced = HOURS.pick_random()
		print("  час ", night.forced)
	await _wait(3.0)


func _do_events() -> void:
	brain.emit(["shot", "explosion", "horn", "aim", "siren"].pick_random(), _near_point(15.0), {source = {kind = "player", id = 1}})
	await _wait(4.0)


func _do_talk() -> void:
	await _foot()
	var fwd := Vector3(-sin(player.yaw), 0, -cos(player.yaw))
	people.spawn(1 + randi() % 92, player.global_position + fwd * 1.3)
	await _wait(0.5)
	await _tap("talk")
	await _wait(3.0)


func _do_wanted() -> void:
	var wanted: Node = game.sys("wanted")
	wanted.report(["hit", "carjack", "knockout", "hitCop", "downCop"].pick_random(), player.global_position)
	print("  звёзд ", wanted.stars)
	await _wait(randf_range(6.0, 14.0))
	if randf() < 0.5:
		wanted.clear()
	var people_near: Array = people.near(player.global_position, 8.0)
	if not people_near.is_empty():
		var lying: Variant = people_near[0]
		if not lying.story and lying.seat < 0:
			people.hit(lying.id, 999.0, {kind = "player", id = 1})
			await _wait(1.0)
			wanted.call_service("103", lying.pos)

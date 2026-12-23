extends SceneTree
## Прохождение главы по старой docs/WALK_CHAPTER_1.md действиями управления, снимок на каждый шаг.
## Запуск: python tools/s4_walk.py. Ходит и ездит нажатиями; телепорт только когда застрял (пишется в ход).

const Bot := preload("res://tests/test_s4_chapter.gd")
const SCALE := 2.0
const LOG := "res://.agents/team1/tmp/walk.txt"

var bot: Object = Bot.new()
var game: Game
var story: Node


func _initialize() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(LOG))
	Game.testing = true
	Game.quality = "phone" if OS.get_cmdline_user_args().has("--phone") else "pc"
	game = load("res://scenes/navoi.tscn").instantiate()
	root.add_child(game)
	if not game.is_ready:
		await game.started
	for act in InputMap.get_actions():
		InputMap.action_erase_events(act) # настоящая клавиатура не мешает
	story = game.sys("story")
	bot.tree = self
	bot.game = game
	bot.story = story
	Engine.time_scale = SCALE
	Engine.physics_ticks_per_second = int(60 * SCALE)
	Engine.max_physics_steps_per_frame = 32
	await _wait(2.0)
	if OS.get_cmdline_user_args().has("touch"): # все кнопки телефона касанием
		await load("res://tools/s4_touch_all.gd").new().run(self)
	elif OS.get_cmdline_user_args().has("walk2"): # старая docs/WALK.md
		await load("res://tools/s4_walk2.gd").new().run(self)
	else:
		await _chapter()
	quit()


func _say(text: String) -> void:
	print(text)
	var f := FileAccess.open(LOG, FileAccess.READ_WRITE if FileAccess.file_exists(LOG) else FileAccess.WRITE)
	f.seek_end()
	f.store_line(text)


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _shot(n: int, note: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://docs/proof/walk_ch_%02d.png" % n)
	var car: Object = game.sys("enter").car_of_player()
	var eco: Object = game.sys("economy")
	var wanted: Object = game.sys("wanted")
	_say("шаг %02d: %s | этап %s, поз %s studs, в машине %s, hp %d, деньги %d, звёзд %d" % [n, note, story.stage_id,
		(game.focus().global_position / U.STUD).round(), car != null, int(game.sys("player").hp), eco.money, wanted.stars])


func _tap(action: String) -> void:
	for down: bool in [true, false]:
		var e := InputEventAction.new()
		e.action = action
		e.pressed = down
		Input.parse_input_event(e)
		await _wait(0.15)


## идти пешком нажатиями к точке (метры); false = не дошёл
func _walk(to: Vector3, near: float, limit := 25.0) -> bool:
	var player: Node3D = game.sys("player")
	var spent := 0.0
	var stuck := 0.0
	while spent < limit:
		var d := to - player.global_position
		d.y = 0
		if d.length() <= near:
			break
		var f := -root.get_camera_3d().global_basis.z
		f = Vector3(f.x, 0, f.z).normalized()
		var dir := d.normalized()
		if stuck > 1.0: # обойти препятствие боком
			dir = dir.rotated(Vector3.UP, PI / 2)
			if stuck > 2.0:
				stuck = 0.0
		var x := dir.dot(f.cross(Vector3.UP))
		var y := dir.dot(f)
		bot._press("move_right", x)
		bot._press("move_left", -x)
		bot._press("move_forward", y)
		bot._press("move_back", -y)
		var before := player.global_position
		var dt: float = await bot._frame()
		spent += dt
		stuck = stuck + dt if player.global_position.distance_to(before) < 0.5 * dt or stuck > 1.0 else 0.0
	bot._release()
	return Vector2(to.x - player.global_position.x, to.z - player.global_position.z).length() <= near + 0.5


## играть этап роботом, пока он не сменится; mid вызывается один раз через after секунд
func _until_next(limit: float, after := -1.0, mid := Callable()) -> void:
	var stage: String = story.stage_id
	var spent := 0.0
	bot._best = INF
	bot._lost = 0.0
	while story.busy() and story.stage_id == stage and spent < limit:
		var dt: float = await bot._frame()
		if stage == "chase" and int((spent + dt) / 20.0) != int(spent / 20.0):
			_say("  погоня %d с: попытка %d, красная %d hp %s, такси %s" % [int(spent), story._run.try, int(story._run.cars.health("red")), bot._where("red"), bot._where("taxi")])
		spent += dt
		if after >= 0 and spent >= after:
			after = -1.0
			await mid.call()
		var type := _type()
		if type == "fight":
			await _fight_step()
		elif type == "pickup":
			var module: Object = story._attempt.get("module")
			if module and not await _walk(module._at * U.STUD, 1.0, 4.0):
				_say("к листу не дошёл пешком, переставлен")
				bot._teleport(module._at)
		elif type != "video":
			bot._play(dt)
	bot._release()
	if story.stage_id == stage and story.busy():
		_say("ЭТАП %s НЕ КОНЧИЛСЯ за %d с" % [stage, int(limit)])


func _type() -> String:
	for s: Dictionary in story.data.stages:
		if s.id == story.stage_id:
			return s.type
	return ""


## подойти к живому врагу пешком и ударить
func _fight_step() -> void:
	var people: Node = game.sys("people")
	for s: Dictionary in story.data.stages:
		if s.id != story.stage_id:
			continue
		for e: Dictionary in s.enemies:
			if story._run.crew == null:
				return
			var id: int = story._run.crew.npc_id(e.who)
			var npc: Variant = people.get_npc(id) if id else null
			if npc == null or npc.state == "Down":
				continue
			if not await _walk(npc.pos, 1.4, 3.0):
				return
			await _walk(npc.pos, 0.9, 0.2) # повернуться лицом
			await _tap("attack")
			await _wait(0.3)
			return


func _video(n: int, note: String) -> void:
	await _wait(2.5)
	await _shot(n, note)
	if _type() != "video":
		return
	var module: Object = story._attempt.get("module")
	if module:
		module._skipped = true
	var stage: String = story.stage_id
	while story.busy() and story.stage_id == stage:
		await process_frame


func _chapter() -> void:
	var places: Object = story._part("places")
	var start: Dictionary = places.get_place("start")
	var prof: Vector3 = Vector3(story._stand._at.x, start.pos.y, story._stand._at.z) * U.STUD
	game.sys("player").teleport(places.offset(start, 0, 40).pos * U.STUD + Vector3.UP) # к метке «1»
	await _wait(2.0)
	if not await _walk(prof, 1.5):
		_say("к профессору пешком не дошёл, поставлен рядом")
		bot._teleport(places.offset(start, 8, 3).pos)
		await _wait(1.0)
	await _wait(0.5)
	await _shot(1, "у профессора, до E")
	var money: int = game.sys("economy").money
	await _tap("interact")
	await _wait(1.0)
	if not story.busy():
		_say("E не начала главу, зову ask напрямую")
		var ask: Dictionary = story.ask(game.focus().global_position)
		if ask.is_empty():
			_say("ГЛАВУ НЕ НАЧАТЬ: ask пуст")
			return
		ask.call.call()
		await _wait(1.0)
	for stage: String in ["meet"]:
		if story.stage_id == stage:
			await _until_next(30.0)
	await _video(2, "видео 1")
	await _wait(2.0)
	await _shot(3, "drive: за рулём")
	await _until_next(90.0)
	await _video(4, "видео 2")
	await _until_next(120.0, 3.0, func() -> void: await _shot(4, "ambush: погоня сзади"))
	await _wait(1.0)
	await _until_next(150.0, 2.0, func() -> void: await _shot(5, "drop: метка «!»"))
	await _video(6, "видео 3")
	await _until_next(600.0, 6.0, func() -> void: await _shot(6, "chase: красная впереди"))
	await _video(7, "видео 4")
	await _wait(3.0)
	await _shot(7, "fight")
	# шаг 8: нарочно проиграть
	var before: int = game.sys("economy").money
	game.sys("player").hurt(1000.0)
	var spent := 0.0
	while spent < 20.0 and not (story.busy() and story._run.try == 2 and not story._attempt.is_empty()):
		spent += await bot._frame()
	await _wait(2.0)
	await _shot(8, "после проигрыша: этап %s, деньги было %d" % [story.stage_id, before])
	await _until_next(200.0)
	await _wait(0.5)
	await _shot(9, "page: лист")
	await _until_next(40.0)
	await _video(10, "видео 5")
	await _wait(3.0)
	await _shot(10, "police: звёзды и машины")
	await _until_next(200.0)
	await _until_next(200.0, 3.0, func() -> void: await _shot(11, "library: к Карим-бобо"))
	await _wait(2.5)
	await _shot(12, "конец: видео 6")
	var module: Object = story._attempt.get("module")
	if module and _type() == "video":
		module._skipped = true
	await _wait(3.0)
	_say("награда: +%d, глава идёт: %s" % [game.sys("economy").money - money, story.busy()])
	await _shot(12, "конец: у такси, награда")
	await _wait(65.0)
	game.sys("player").teleport(places.offset(start, 8, 3).pos * U.STUD + Vector3.UP)
	await _wait(2.0)
	var again: Dictionary = story.ask(game.focus().global_position)
	await _shot(13, "через минуту: подсказка «%s»" % again.get("text", "нет"))

extends SceneTree
## Живая проверка без окна: начало миссии за 100 м, затемнение, сценка целиком, посадка за руль.
## godot --headless --path . -s tools/mission_start.gd
const Pilot := preload("res://scripts/game/pilot.gd")
const Scene_ := preload("res://scripts/game/stages/scene.gd")
var bad := 0
func ok(yes: bool, what: String) -> void:
	print(("ок: " if yes else "НЕТ: ") + what)
	bad += 0 if yes else 1
func _initialize() -> void:
	var line := [Vector3(10, 0, 0), Vector3(10, 0, 10)]
	ok(Pilot.along(Vector3.ZERO, line, 4.0).is_equal_approx(Vector3(4, 0, 0)), "точка впереди на прямой")
	ok(Pilot.along(Vector3.ZERO, line, 15.0).is_equal_approx(Vector3(10, 0, 5)), "точка впереди за углом")
	ok(Pilot.along(Vector3.ZERO, line, 99.0).is_equal_approx(Vector3(10, 0, 10)), "дальше конца не уходит")
	ok(Scene_.LIMIT >= 40.0, "сценка звучит целиком")
	Game.testing = true
	Game.quality = "pc"
	var game: Game = load("res://scenes/navoi.tscn").instantiate()
	root.add_child(game)
	if not game.is_ready:
		await game.started
	await create_timer(1.0).timeout
	var story := game.sys("story")
	game.sys("economy").chapter("chapter_one", 1000)
	story._unstand()
	story._stand_up()
	var spot := Vector3.INF
	for s: Object in story._stands:
		if s._data.id == "birthday":
			spot = s.spot()
	var player: Node3D = game.sys("player")
	player.set_physics_process(false)
	player.teleport(spot + Vector3(160, 1, 0), 0.0)
	await create_timer(0.3).timeout
	ok(story.invite() == "", "за 160 м не предлагает")
	player.teleport(spot + Vector3(80, 1, 0), 0.0)
	await create_timer(0.3).timeout
	ok(story.invite() != "", "за 80 м предлагает: " + story.invite())
	story.accept()
	ok(not story.busy(), "сначала темнеет")
	await create_timer(1.2).timeout
	ok(story.busy() and story.data.id == "birthday", "миссия началась, этап " + story.stage_id)
	player.set_physics_process(true)
	await create_timer(1.0).timeout
	var module: Object = story._attempt.get("module")
	ok(module != null and module._shots.size() >= 5, "сценка: кадров %d" % (module._shots.size() if module else 0))
	var t := 0.0
	while story.stage_id == "start" and t < 40.0:
		await create_timer(0.5).timeout
		t += 0.5
	ok(story.stage_id == "flowers", "после сценки поехали за цветами, сценка шла %.0f с" % t)
	await create_timer(1.0).timeout
	ok(story._dark.color.a < 0.05, "экран снова светлый")
	ok(game.sys("enter").car_of_player() != null, "игрок за рулём")
	quit(1 if bad else 0)

extends RefCounted
## Провалы в настоящей сцене: каждый этап главы 1 и миссий после каждого провала начинается заново сам, без ролика.
## Целиком главу и миссии через управление проходит робот: python tools/plan4_run.py plan4_play 640 chapter_one --long
## Долгий, поэтому только отдельно: python tools/godot.py test s4_chapter

const SCALE := 3.0

var tree: SceneTree
var game: Game
var story: Node


func test_failures(t: Object) -> void:
	if not OS.get_cmdline_user_args().has("s4_chapter"):
		print("      test_s4_chapter ПРОПУЩЕН: запускать отдельно (test s4_chapter)")
		t.ok(true, "пропущен")
		return
	tree = Engine.get_main_loop() as SceneTree
	await tree.process_frame
	Game.testing = true
	Game.quality = "phone"
	game = load("res://scenes/navoi.tscn").instantiate()
	tree.root.add_child(game)
	if not game.is_ready:
		await game.started
	story = game.sys("story")
	Engine.time_scale = SCALE
	Engine.physics_ticks_per_second = int(60 * SCALE)
	Engine.max_physics_steps_per_frame = 32
	await _wait(1.0)
	for id: String in story.chapters:
		for s: Dictionary in story.chapters[id].stages:
			for reason: String in s.get("fail", []):
				await _fail(t, id, s, reason)
	story.abort()
	Engine.time_scale = 1.0
	game.queue_free()


func _wait(seconds: float) -> void:
	await tree.create_timer(seconds).timeout


func _fail(t: Object, id: String, s: Dictionary, reason: String) -> void:
	story.abort()
	await _wait(0.5)
	game.sys("player").hp = 100.0
	story.begin(id)
	story.stage_id = s.id
	var waited := 0.0
	while waited < 10.0 and (story._attempt.is_empty() or story._attempt.ctx == null):
		waited += await _frame()
	await _wait(1.0)
	match reason:
		"car_destroyed":
			story._run.cars._damage("taxi", 1000.0)
		"knocked_out":
			game.sys("player").hurt(1000.0)
		_: # арест, время, упустил, пролил, проиграл гонку: решает сам этап, здесь важен повтор
			story._attempt.ctx.fail(reason)
	waited = 0.0
	while waited < 15.0 and not (story.busy() and story._run.try == 2 and not story._attempt.is_empty()):
		waited += await _frame()
	t.ok(waited < 15.0 and story.stage_id == s.id, "%s:%s провал %s повторяет только этап (сейчас %s)" % [id, s.id, reason, story.stage_id])


func _frame() -> float:
	var before := Time.get_ticks_usec()
	await tree.process_frame
	return (Time.get_ticks_usec() - before) / 1e6 * SCALE

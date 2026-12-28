extends RefCounted
## Каждый вариант полицейской задачи: бот доводит его до платы (а не до провала), после задачи не остаётся ни людей, ни машин, ни узлов.

const Engine_ := preload("res://tests/test_work_engine.gd")
const Work_ := preload("res://scripts/work/work.gd")
const DT := 0.1
const LONG := 600.0


func _run(t: Object, id: String) -> void:
	for row: Dictionary in Work_.read_jobs().police.tasks:
		if row.id == id:
			for v: Dictionary in row.variants:
				await _one(t, id, str(v.id))


func _one(t: Object, id: String, v: String) -> void:
	var game := await Engine_.new()._world(true)
	var work: Work = game._systems.work
	var people: Node = game._systems.people
	work.jobs.police.erase("car")
	work.begin_shift("police", false)
	var npcs: int = people.all().size()
	var cars := _cars(game)
	var nodes := work.get_child_count()
	var got := []
	work.task_ended.connect(func(_j: String, _t: String, ok: bool) -> void: got.append(ok))
	t.ok(work.give(id, v), "%s:%s началась" % [id, v])
	var time := 0.0
	var phase := ""
	while got.is_empty() and time < LONG:
		time += DT
		people._clock += DT
		for n: Variant in people.all():
			people._advance(n, DT)
		work.tick(DT)
		if work.task:
			phase = work.task.phase
			work.task.bot(["дошёл", "нажал", "победил"][int(time / DT) % 3])
	t.ok(got == [true], "%s:%s сделана, а вышло %s на шаге «%s» за %d с" % [id, v, got, phase, time])
	await (Engine.get_main_loop() as SceneTree).process_frame
	for i in 30: # уход людей и машин
		work.tick(DT)
	t.ok(_cars(game) <= cars, "%s:%s лишних машин %d" % [id, v, _cars(game) - cars])
	t.ok(people.all().filter(func(n: Variant) -> bool: return n.story).size() <= npcs, "%s:%s остались люди сюжета" % [id, v])
	t.ok(work.get_child_count() <= nodes + 1, "%s:%s остались узлы: %d было, %d стало" % [id, v, nodes, work.get_child_count()])
	Engine_.new()._close(game)


func _cars(game: Game) -> int:
	return game._systems.cars.get_children().filter(func(c: Node) -> bool: return c is Car and not c.is_queued_for_deletion()).size()


func test_debtor(t: Object) -> void:
	await _run(t, "debtor")


func test_shop_fight(t: Object) -> void:
	await _run(t, "shop_fight")


func test_pursuit(t: Object) -> void:
	await _run(t, "pursuit")


func test_radar(t: Object) -> void:
	await _run(t, "radar")


func test_pickpocket(t: Object) -> void:
	await _run(t, "pickpocket")


func test_lost_kid(t: Object) -> void:
	await _run(t, "lost_kid")


func test_escort(t: Object) -> void:
	await _run(t, "escort")


## у каждого шага есть строка и подсказка начальника; у обоих языков и с голосом
func test_step_lines(t: Object) -> void:
	var lines: Dictionary = Work_.read_jobs().police.lines
	var code := ""
	for f in DirAccess.get_files_at("res://scripts/work/police"):
		if f.ends_with(".gd"):
			code += FileAccess.get_file_as_string("res://scripts/work/police/" + f)
	var seen := {}
	for m in RegEx.create_from_string("(?:guide|step_to|drive_to|bring)\\([^\"\\n]*\"([a-z_]+)\"").search_all(code):
		seen[m.get_string(1)] = true
	t.ok(seen.size() >= 28, "шагов в коде %d" % seen.size())
	for key: String in seen:
		t.ok(lines.has(key), "нет строки шага " + key)
		var help: Dictionary = lines.get("help_" + key, {})
		t.ok(help.get("uz", "") != "" and help.get("ru", "") != "" and help.has("voice"), "нет подсказки help_" + key)

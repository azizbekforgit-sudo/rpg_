extends RefCounted
## Двигатель работы без окна: наём, порядок, мешок, звания, сторож, уборка, сохранение. Задачи из json ботом: test_work_tasks_<работа>.gd.

const Work_ := preload("res://scripts/work/work.gd")
const Fake := preload("res://tests/work_fake_task.gd")
const DT := 0.1


func _book() -> Dictionary:
	var tasks := []
	for i in 5:
		tasks.append({id = "t%d" % (i + 1), script = "res://tests/work_fake_task.gd", first = i + 1 if i < 3 else 0, rank = 2 if i == 4 else 1,
			pay = [50000.0, 90000.0], variants = [{id = "a"}, {id = "b"}, {id = "c"}]})
	return {id = "build", title = {uz = "Q", ru = "С"}, boss = {name = "Usta", look = "man_50", at = [0.0, 0.0, 2.0]}, dress = {top = "#ff0000", legs = "#0000ff", hat = "kaska"},
		tasks = tasks, lines = {hire_1 = {uz = "Salom", ru = "Привет"}, go = {uz = "Boring", ru = "Иди"}}}


func _world(real := false) -> Game:
	await (Engine.get_main_loop() as SceneTree).process_frame
	var game := Game.new()
	var root := Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(root)
	game.set_meta("root", root)
	for n: String in ["save", "people", "brain", "cars", "economy", "player", "things", "life", "work"]:
		var node: Node = load(Game.SYSTEMS[n]).new()
		if "game" in node:
			node.game = game
		game._systems[n] = node
	Game.testing = true
	game._systems.save.open()
	if not real:
		game._systems.work.jobs = {build = _book()}
	game._systems.work._places.build = Transform3D.IDENTITY
	for n: String in ["people", "cars", "player", "things", "life", "work"]:
		game._systems[n].process_mode = Node.PROCESS_MODE_DISABLED
		root.add_child(game._systems[n])
	game._focus = game._systems.player
	game._systems.brain.setup(game._systems.people)
	game._systems.player.global_position = Vector3.ZERO
	return game


func _close(game: Game) -> void:
	for n: String in ["save", "brain", "economy"]:
		game._systems[n].free()
	game.get_meta("root").free()
	game.free()
	Game.testing = false


func test_rules(t: Object) -> void:
	t.ok(Work_.rank_of(0, [0, 6, 18]) == 1 and Work_.rank_of(5, [0, 6, 18]) == 1 and Work_.rank_of(6, [0, 6, 18]) == 2 and Work_.rank_of(18, [0, 6, 18]) == 3, "звания 0, 6, 18")
	t.ok(Work_.wage([60000, 90000], 1, 1.0, 0.0) == 60000 and Work_.wage([60000, 90000], 3, 1.0, 1.0) == 135000, "плата по званию")
	t.ok(Work_.wage([60000, 90000], 2, 0.333, 0.5) % 1000 == 0 and Work_.wage([60000, 90000], 1, 0.0, 0.5) == 0, "плата до тысячи, без работы ноль")
	var tasks: Array = _book().tasks
	t.ok(Work_.choose(tasks, {}, 1, "") == "t1" and Work_.choose(tasks, {t1 = 1}, 1, "t1") == "t2" and Work_.choose(tasks, {t1 = 1, t2 = 1}, 1, "t2") == "t3", "первые три по порядку")
	var done := {t1 = 1, t2 = 1, t3 = 1}
	var last := "t3"
	for i in 60:
		var id: String = Work_.choose(tasks, done, 1, last)
		t.ok(id != last and id != "t5", "повтор подряд или рано по званию: " + id)
		last = id
	var bag := []
	var before := ""
	for round_ in 5:
		var seen := {}
		for i in 4:
			var v: String = Work_.draw(bag, ["a", "b", "c", "d"], before)
			t.ok(v != before, "вариант подряд на стыке мешков")
			before = v
			seen[v] = true
		t.ok(seen.size() == 4, "мешок раздал не все варианты")


func test_shift(t: Object) -> void:
	var game := await _world()
	var work: Work = game._systems.work
	var player: Node3D = game._systems.player
	var part: MeshInstance3D = WorkDress.mesh_part(player.person)
	var own := part.mesh
	t.ok(work.begin_shift("build"), "не взяли на работу")
	t.ok(work.on_shift() and part.mesh != own and work.dress.dressed(), "форма не надета")
	for i in 100:
		work.tick(DT)
	t.ok(work.task != null and work.task.id == "t1", "после речи нет первой задачи")
	if work.task == null:
		_close(game)
		return
	var money: int = game._systems.economy.money
	work.task.bot("победил")
	t.ok(work.task == null and work.count("build", "t1") == 1, "задача не засчитана")
	t.ok(game._systems.economy.money >= money + 50000, "денег не прибавилось")
	t.ok(work.give() and work.task.id == "t2", "вторая задача не t2")
	Fake.ended = 0
	var npc: int = work.task._npcs.keys()[0]
	game._systems.people.despawn(npc)
	work.task._check(1.0)
	t.ok(game._systems.people.get_npc(npc) != null and game._systems.people.get_npc(npc).id == npc, "пропавший человек не вернулся под своим номером")
	for i in 300: # никто ничего не делает
		if work.task == null:
			break
		work.tick(DT)
	t.ok(work.task == null and Fake.ended == 1, "сторож не кончил зависшую задачу: end %d" % Fake.ended)
	t.ok(work.on_shift(), "сторож выгнал из смены")
	t.ok(work.give(), "третья не началась")
	work.refuse()
	t.ok(work.task == null and work.refused == 1, "отказ не сработал")
	await (Engine.get_main_loop() as SceneTree).process_frame
	t.ok(work.get_children().filter(func(n: Node) -> bool: return n is WorkTask).is_empty(), "остались узлы задач")
	t.ok(game._systems.people.count() == 0, "остались люди задачи: %d" % game._systems.people.count())
	work.end_shift()
	t.ok(not work.on_shift() and part.mesh == own, "форма не снята")
	_close(game)


func test_save(t: Object) -> void:
	var game := await _world()
	var work: Work = game._systems.work
	work.begin_shift("build", false)
	work.give("t4")
	work.task.bot("победил")
	work.memo("house", 3)
	work.give("t4")
	var kept: Variant = JSON.parse_string(JSON.stringify(game._systems.save.take("work")))
	var again := Work_.new()
	again.game = game
	again.jobs = work.jobs
	game._systems.save.store("work", kept)
	again._load()
	t.ok(again.count("build", "t4") == 1 and int(again.memo("house")) == 3, "счётчики или память не вернулись")
	t.ok(not again.on_shift() and again.task == null, "после загрузки герой на смене")
	again.free()
	_close(game)

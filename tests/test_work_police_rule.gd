extends RefCounted
## Милиция не убивает задачу: ждёт, пока уйдёт; оштрафовали: минус 20 %. Полицейский, ударивший троих мирных, снят на 2 минуты.

const Engine_ := preload("res://tests/test_work_engine.gd")


class Law extends Node:
	signal busted(stars: int)
	var stars := 0


func _world() -> Array:
	var e := Engine_.new()
	var game: Game = await e._world()
	var law := Law.new()
	game.get_meta("root").add_child(law)
	game._systems.wanted = law
	return [e, game, law]


func _close(l: Array) -> void:
	l[1]._systems.erase("wanted")
	l[0]._close(l[1])


func test_task_waits(t: Object) -> void:
	var l := await _world()
	var work: Work = l[1]._systems.work
	work.begin_shift("build", false)
	work.give("t1")
	var task := work.task
	var npc: int = task._npcs.keys()[0]
	l[2].stars = 3
	for i in 300: # 30 с, а предел шага 5 с
		work.tick(0.1)
	t.ok(work.on_shift() and work.task == task and not task.over, "розыск убил задачу или смену")
	t.ok(work.task != null and work.task.stage_name == "go" and work.ui.text() == work.W.t("Сначала уйди от милиции"), "строка шага: " + work.ui.text())
	t.ok(l[1]._systems.people.get_npc(npc) != null and work.goal_at() != null, "люди или метка пропали")
	l[2].stars = 0
	work.tick(0.1)
	t.ok(work.task == task and not work.task.hiding and work.ui.text() != work.W.t("Сначала уйди от милиции"), "после розыска шаг не вернулся")
	_close(l)


func test_busted_costs(t: Object) -> void:
	var l := await _world()
	var work: Work = l[1]._systems.work
	work.begin_shift("build", false)
	var paid := []
	for fined: bool in [false, true]:
		seed(5)
		work.give("t1")
		var task := work.task
		if fined:
			work._busted()
			t.ok(work.task == task and work.on_shift(), "штраф убил задачу")
		var was: int = l[1]._systems.economy.money
		seed(5)
		work.task.bot("победил")
		paid.append(l[1]._systems.economy.money - was)
	t.ok(paid[0] > 0 and absf(float(paid[1]) / paid[0] - 0.8) < 0.03, "после штрафа плата не 80 %%: %s" % [paid])
	_close(l)


func test_three_peaceful(t: Object) -> void:
	var l := await _world()
	var work: Work = l[1]._systems.work
	var people: Node = l[1]._systems.people
	work.jobs = {police = Engine_.new()._book()}
	work._places.police = Transform3D.IDENTITY
	work.begin_shift("police", false)
	var ids := []
	for i in 4:
		ids.append(work.person("man_40", Vector3(20 + i * 3, 0, 0), {}))
	var hit := func(id: int) -> void: work._on_stimulus("hit", Vector3.ZERO, {source = {kind = "player"}, victim = {kind = "npc", id = id}})
	people.get_npc(ids[3]).stat = "criminal"
	hit.call(ids[3])
	hit.call(ids[0])
	hit.call(ids[0])
	t.ok(work.hits == 1 and is_equal_approx(work._cut, 0.2), "один прохожий посчитан %d раз" % work.hits)
	hit.call(ids[1])
	t.ok(work.on_shift(), "сняли раньше третьего")
	hit.call(ids[2])
	work.tick(0.1)
	t.ok(not work.on_shift() and work.why_not("police") == "rest" and work.ban_left("police") > 119.0, "после третьего не снят на 2 минуты")
	for i in 1210:
		work.tick(0.1)
	t.ok(work.ban_left("police") <= 0.0 and work.why_not("police") == "", "через 2 минуты не берут: " + work.why_not("police"))
	_close(l)

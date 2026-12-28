extends RefCounted
## Дом стройки: ступени по очкам, цвет, стенки, груз, раствор мимо досок, уборка. Без окна.

const Engine_ := preload("res://tests/test_work_engine.gd")
const DT := 0.1


func _start(task: String, variant: String, done := 0, points := 0) -> Array:
	var maker: Object = Engine_.new()
	var game: Game = await maker._world(true)
	var work: Work = game._systems.work
	work.jobs.build.erase("car")
	work._state.count.build = {haul = done}
	if points > 0:
		for i in 3:
			work.memo("house%d" % i, {pts = points, color = -1, wall = 0})
	work.begin_shift("build", false)
	work.give(task, variant)
	return [maker, game, work]


func _run(game: Game, work: Work, sec: float, actions := ["дошёл", "нажал", "победил"]) -> void:
	for i in int(sec / DT):
		if work.task == null:
			return
		game._systems.people._clock += DT
		for n: Variant in game._systems.people.all():
			game._systems.people._advance(n, DT)
		work.tick(DT)
		if work.task and not actions.is_empty():
			work.task.bot(actions[i % actions.size()])


func test_stages(t: Object) -> void:
	t.ok(BuildSite.stage_of(0) == 0 and BuildSite.stage_of(3) == 0 and BuildSite.stage_of(4) == 1, "4 очка на ступень")
	t.ok(BuildSite.stage_of(36) == 9 and BuildSite.stage_of(999) == 12, "потолок")
	var got := await _start("carry", "cement")
	var site: BuildSite = got[2].task.site
	for piece: Array in site.data.stages:
		for n: String in piece:
			t.ok(site.part(n) != null, "нет модели " + n)
	for i in 4:
		site.add(1)
	t.ok(site.stage(1) == 1 and site.stage(0) == 0, "вырос только свой дом")
	t.ok(site._sites[1].house.get_node_or_null("pit") != null, "котлован виден сразу")
	for i in 13 * 4:
		site.add(1)
	t.ok(site.stage(1) == 12 and site._sites[1].house.get_node_or_null("yard3") != null, "двор")
	got[0]._close(got[1])


func test_every_task(t: Object) -> void:
	for row: Dictionary in Work.read_jobs().build.tasks:
		for v: Dictionary in row.variants:
			var since := Time.get_ticks_msec()
			var got := await _start(row.id, v.id, 20, 33)
			var work: Work = got[2]
			var over := [false, false]
			work.task_ended.connect(func(_j: String, _t: String, ok: bool) -> void:
				over[0] = true
				over[1] = ok)
			var site: BuildSite = work.worlds.build
			var before := range(3).map(func(i: int) -> int: return int(site.house(i).pts))
			var task := work.task
			_run(got[1], work, 600.0)
			t.ok(over[0] and over[1], "%s:%s не сделана" % [row.id, v.id])
			var sum := 0
			for i in 3:
				sum += int(site.house(i).pts) - before[i]
			t.ok(sum == 1, "%s:%s очков дому %d" % [row.id, v.id, sum])
			await (Engine.get_main_loop() as SceneTree).process_frame
			t.ok(not is_instance_valid(task), "%s:%s задача осталась" % [row.id, v.id])
			t.ok(is_equal_approx(got[1]._systems.player.gun_pace, 1.0), "%s:%s шаг не вернулся" % [row.id, v.id])
			t.ok(got[1]._systems.things.hands.held == null, "%s:%s вещь осталась в руках" % [row.id, v.id])
			got[0]._close(got[1])
			print("      ", row.id, ":", v.id, " мс ", Time.get_ticks_msec() - since)


func test_cargo(t: Object) -> void:
	var got := await _start("haul", "brick")
	var task: Object = got[2].task
	_run(got[1], got[2], 8.0, [])
	t.ok(task.phase == "drive", "загрузили за 6 с")
	task._on_crash(task.truck, null, "", 5.0)
	t.near(task.cargo, 100.0, 0.01, "18 км/ч груз не роняет")
	task._on_crash(task.truck, null, "", 9.0)
	t.ok(task.cargo < 90.0 and task.cargo > 70.0, "32 км/ч роняет часть")
	for i in 6:
		if got[2].task:
			task.lose(20.0)
	t.ok(got[2].task == null, "без груза рейс провален")
	got[0]._close(got[1])


func test_wall_and_color(t: Object) -> void:
	var got := await _start("bricks", "wall1", 20, 33)
	_run(got[1], got[2], 300.0)
	var site: BuildSite = got[2].worlds.build
	t.ok(int(site.house(0).wall) == 36, "стенка осталась: %d" % int(site.house(0).wall))
	t.ok(site.to_paint() == 0, "дом с крышей ждёт цвета")
	site.set_color(0, 2)
	t.ok(site.to_paint() == 1, "покрашенный второй раз не предлагаем")
	got[0]._close(got[1])


func test_spill(t: Object) -> void:
	var got := await _start("mix", "home", 20)
	var task: Object = got[2].task
	task._grab()
	var player: Node3D = got[1]._systems.player
	player.global_position = task.at([12.0, 0.1, 12.5])
	_run(got[1], got[2], 1.0, [])
	t.near(task.amount, 1.0, 0.01, "по доскам не льётся")
	player.global_position = task.at([12.0, 0.1, 9.0])
	_run(got[1], got[2], 1.0, [])
	t.near(task.amount, 0.5, 0.01, "мимо досок половина")
	got[0]._close(got[1])


func test_lines(t: Object) -> void:
	var book: Dictionary = Work.read_jobs().build
	var spoken := 0
	for key: String in book.lines:
		var l: Dictionary = book.lines[key]
		t.ok(str(l.get("uz", "")) != "" and str(l.get("ru", "")) != "", key + ": нужны оба языка")
		if l.has("who"):
			spoken += 1
			t.ok(l.has("voice"), key + ": нет голоса")
	var scripts := ""
	for f in DirAccess.get_files_at("res://scripts/work/build"):
		if f.ends_with(".gd"):
			scripts += FileAccess.get_file_as_string("res://scripts/work/build/" + f)
	var mix: Dictionary = load("res://scripts/work/build/mix.gd").LINE
	var found := RegEx.create_from_string("step_to\\([^,]+, \"([a-z_]+)\"").search_all(scripts).map(func(m: RegExMatch) -> String: return m.get_string(1))
	t.ok(found.size() >= 12, "шагов в коде %d" % found.size())
	for key: String in found + mix.values():
		t.ok(book.lines.has(key), "нет строки шага " + key)
		t.ok(book.lines.has("help_" + key), "нет подсказки help_" + key)
	t.ok(spoken >= 50, "реплик %d" % spoken)
	for row: Dictionary in book.tasks:
		t.ok(row.variants.size() >= 4 and row.variants.size() <= 6, row.id + ": вариантов 4–6")
		t.ok(book.lines.has("brief_" + row.id), row.id + ": нет задания")

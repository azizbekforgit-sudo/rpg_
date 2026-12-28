extends RefCounted
## Задачи пожарных без окна: каждый вариант проходит робот, огонь гаснет, после задачи не остаётся узлов, людей и машин.

const Water := preload("res://scripts/work/fire/water.gd")
const Ladder := preload("res://scripts/work/fire/ladder.gd")
const DT := 0.1
const LONG := 400.0


func _world() -> Game:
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
	for n: String in ["people", "cars", "player", "things", "life", "work"]:
		game._systems[n].process_mode = Node.PROCESS_MODE_DISABLED
		root.add_child(game._systems[n])
	game._focus = game._systems.player
	game._systems.brain.setup(game._systems.people)
	return game


func _close(game: Game) -> void:
	for n: String in ["save", "brain", "economy"]:
		game._systems[n].free()
	game.get_meta("root").free()
	game.free()
	Game.testing = false


func _run(t: Object, task_id: String) -> void:
	var row: Dictionary = Work.read_jobs().fire.tasks.filter(func(r: Dictionary) -> bool: return r.id == task_id)[0]
	for v: Dictionary in row.variants:
		var name_ := "%s:%s" % [task_id, v.id]
		var game := await _world()
		var work: Work = game._systems.work
		work.begin_shift("fire", false)
		var over := [0, false]
		work.task_ended.connect(func(_j: String, _t: String, ok: bool) -> void:
			over[0] += 1
			over[1] = ok)
		var people: int = game._systems.people.count()
		var cars: int = game._systems.cars.all.size()
		t.ok(work.give(task_id, str(v.id)), name_ + ": не началась")
		var time := 0.0
		var water: Node3D = null
		var seen := {} ## шаг -> строка экрана
		while over[0] == 0 and time < LONG:
			time += DT
			game._systems.people._clock += DT
			for n: Variant in game._systems.people.all():
				game._systems.people._advance(n, DT)
			if work.task:
				var task: WorkTask = work.task
				water = task.water
				seen[task.step_no] = task.step_key
				t.ok(work.has_line(task.step_key), "%s: нет строки шага %s" % [name_, task.step_key])
				if task.ladder:
					task.ladder._physics_process(DT)
				task.bot("нажал")
			work.tick(DT)
		t.ok(over[0] == 1 and over[1], "%s: не пройдена за %d с, шаг %s" % [name_, LONG, work.task.act if work.task else "конец"])
		t.ok(time < 200.0, "%s: кончил сторож, а не игрок: %d с" % [name_, time])
		t.ok(seen.keys() == range(1, seen.size() + 1), "%s: шаги не по порядку: %s" % [name_, seen])
		t.ok(water == null or water.alive().is_empty(), name_ + ": огонь остался")
		await (Engine.get_main_loop() as SceneTree).process_frame
		t.ok(work.get_children().filter(func(n: Node) -> bool: return n is WorkTask).is_empty(), name_ + ": остались узлы")
		t.ok(game._systems.people.count() == people, "%s: остались люди: %d" % [name_, game._systems.people.count() - people])
		t.ok(game._systems.cars.all.size() == cars, name_ + ": остались машины")
		t.ok(is_equal_approx(game._systems.player.gun_pace, 1.0), name_ + ": шаг героя не вернулся")
		t.ok(work.car() == null or not work.car().has_meta("story_locked"), name_ + ": в машину больше не сесть")
		_close(game)


func test_fire_cat(t: Object) -> void:
	await _run(t, "cat")


func test_fire_school(t: Object) -> void:
	await _run(t, "school")


func test_fire_city(t: Object) -> void:
	await _run(t, "fire")


func test_fire_crash(t: Object) -> void:
	await _run(t, "crash")


func test_fire_grass(t: Object) -> void:
	await _run(t, "grass")


func test_fire_drill(t: Object) -> void:
	await _run(t, "drill")


func test_fire_wheel(t: Object) -> void:
	await _run(t, "wheel")


## одно E: герой сам подходит, лестница поднимается, он наверху; down() возвращает к борту; сесть в машину пока нельзя
func test_fire_ladder(t: Object) -> void:
	var game := await _world()
	var work: Work = game._systems.work
	var car: Car = game._systems.cars.spawn("fire", Vector3(0, 1, 0), 0.0)
	var l := Ladder.new()
	l.game = game
	l.work = work
	l.car = car
	l.target = Vector3(6, 9, -7)
	game.get_meta("root").add_child(l)
	l.set_physics_process(false)
	var player: Node3D = game._systems.player
	t.ok(l.roof() > 1.5, "лестница внутри кузова: крыша %.1f м" % l.roof())
	t.ok(l.reaches(), "машина рядом, а лестница не достаёт")
	player.global_position = l.panel() + Vector3(4, 0, 0)
	t.ok(l.ask(player.global_position).is_empty(), "подсказка вне круга")
	player.global_position = l.panel() + Vector3(1.2, 0, 0.3)
	var a: Dictionary = l.ask(player.global_position)
	t.ok(not a.is_empty() and not a.wait and a.get("task", false), "нет подсказки в круге")
	a.call.call()
	var time := 0.0
	var last := player.global_position
	while not l.top() and time < 40.0:
		l._physics_process(DT)
		time += DT
		t.ok(player.global_position.distance_to(last) <= Ladder.PACE * DT + 0.05 or l.phase == "climb" and l.s <= 0.3, "герой прыгнул")
		last = player.global_position
		t.ok(car.has_meta("story_locked"), "в машину можно сесть")
	t.ok(l.top() and time < 20.0, "наверх за %.0f с" % time)
	t.ok(player.global_position.distance_to(l.target) < 1.2, "наверху не у цели: %.1f м" % player.global_position.distance_to(l.target))
	t.ok(player.global_position.distance_to(l.rail[-1]) < 0.05, "герой сошёл с линии")
	t.ok(l.ask(player.global_position).is_empty(), "наверху лишняя подсказка")
	l.down()
	time = 0.0
	while l.phase != "" and time < 40.0:
		l._physics_process(DT)
		time += DT
	t.ok(player.global_position.distance_to(l.panel()) < 0.3, "не спустился к борту")
	l._physics_process(DT)
	t.ok(l.up() and not l.ask(player.global_position).is_empty(), "второй раз не подняться")
	l.fold()
	for i in 60:
		l._physics_process(DT)
	t.ok(l.k == 0.0 and not car.has_meta("story_locked"), "лестница не сложилась")
	car.global_position += Vector3(40, 0, 0)
	l.idle = false
	a = l.ask(l.panel())
	t.ok(not a.is_empty() and a.wait, "далеко, а подняться можно")
	l.close()
	_close(game)


## огонь: пушка гасит, забытый растёт, кнопка удара возвращается
func test_fire_water(t: Object) -> void:
	var game := await _world()
	var w := Water.new()
	w.game = game
	game.get_meta("root").add_child(w)
	var f: Dictionary = w.add(Vector3(0, 1, -10))
	w.grow(500.0)
	t.near(f.left, Water.BIG, 0.1, "огонь растёт без предела")
	t.ok(w.buttons().has("water"), "нет кнопки воды")
	var sec := 0.0
	while f.left > 0.0 and sec < 20.0:
		w.soak(f, Water.BY_CANNON * DT)
		sec += DT
	t.near(sec, Water.BIG / Water.BY_CANNON, 0.3, "сколько тушит пушка")
	t.ok(w.alive().is_empty() and w.buttons().is_empty(), "потушенный огонь ещё горит")
	w.close()
	_close(game)


## данные: у каждой реплики оба языка, живых реплик не меньше 50, все ключи из кода есть
func test_fire_book(t: Object) -> void:
	var book: Dictionary = Work.read_jobs().fire
	var voiced := 0
	for key: String in book.lines:
		var l: Dictionary = book.lines[key]
		t.ok(str(l.get("uz", "")) != "" and str(l.get("ru", "")) != "", "нет перевода: " + key)
		voiced += int(l.has("voice"))
	t.ok(voiced >= 50, "мало живых реплик: %d" % voiced)
	for key: String in book.lines: # подсказка по рации есть у каждого шага, и у каждой подсказки есть шаг
		if key.begins_with("help_"):
			t.ok(book.lines.has(key.trim_prefix("help_")), "подсказка без шага: " + key)
	for row: Dictionary in book.tasks:
		t.ok(book.lines.has("brief_" + row.id), "нет вводной " + row.id)
	var find := RegEx.create_from_string("\"((?:ask|cat|school|fire|crash|grass|drill|wheel|help)_[a-z0-9_]+)\"")
	for file: String in DirAccess.get_files_at("res://scripts/work/fire"):
		if not file.ends_with(".gd"):
			continue
		for m: RegExMatch in find.search_all(FileAccess.get_file_as_string("res://scripts/work/fire/" + file)):
			var key := m.get_string(1)
			t.ok(book.lines.has(key) or key.ends_with("_") or key in ["drill_best"], "%s: нет реплики %s" % [file, key])

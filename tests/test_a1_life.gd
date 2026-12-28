extends RefCounted
## Живой город: случай идёт по шагам, выбор ведёт в ветку, летопись помнит, режиссёр ставит вдали.

const Cases := preload("res://scripts/life/cases.gd")
const Run := preload("res://scripts/life/case_run.gd")
const Chronicle := preload("res://scripts/life/chronicle.gd")
const Save := preload("res://scripts/game/save.gd")
const BOOK := {id = "demo", mood = "kind", where = {type = "road_big"}, signs = ["smoke", "hazard_lights"],
	cast = {driver = {look = "man_40", name = "Akmal"}}, cars = {car = {model = "Nexia", state = "broken"}},
	steps = [
		{do = "put_car", who = "car", at = "spot"},
		{do = "put_person", who = "driver", at = "spot", offset = [2, 0], gesture = "scratch_head"},
		{do = "say", who = "driver", line = "ask_1", when = "near:25"},
		{do = "choice", text = "ask_help", options = [{text = "yes", goto = "help"}, {text = "rich", goto = "help", need = "money:900000000"}, {text = "no", goto = "leave"}]}],
	branches = {help = [{do = "pay", money = 1000, fail = "leave"}, {do = "walk_to", who = "driver", at = "car", offset = [2, 1]}, {do = "get", money = 20000}, {do = "remember", who = "driver", fact = "helped", good = true}],
		leave = [{do = "remember", who = "driver", fact = "passed_by", good = false}]},
	lines = {ask_1 = {uz = "Aka, yordam bering", ru = "Помогите"}}}


func _world() -> Game:
	await (Engine.get_main_loop() as SceneTree).process_frame # до первого кадра корень ещё не в дереве
	var game := Game.new()
	var root := Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(root)
	game.set_meta("root", root)
	for n: String in ["save", "people", "brain", "cars", "economy", "life"]:
		var node: Node = load(Game.SYSTEMS[n]).new()
		node.game = game
		game._systems[n] = node
	Game.testing = true
	game._systems.save.open()
	game._focus = Node3D.new()
	root.add_child(game._focus)
	for n: String in ["people", "cars", "life"]:
		game._systems[n].process_mode = Node.PROCESS_MODE_DISABLED
		root.add_child(game._systems[n])
	game._systems.brain.setup(game._systems.people)
	game._systems.life.chronicle = Chronicle.new(game._systems.save)
	return game


func _close(game: Game) -> void:
	for n: String in ["save", "brain", "economy"]:
		game._systems[n].free()
	game.get_meta("root").free()
	game.free()
	Game.testing = false


func _steps(game: Game, run: Run, sec: float) -> void:
	for i in int(sec * 20.0):
		game._systems.people._clock += 0.05
		for n: Variant in game._systems.people.all():
			game._systems.people._advance(n, 0.05)
		run.step(0.05)


func test_help(t: Object) -> void:
	var game: Game = await _world()
	var life: Node = game._systems.life
	game._focus.position = Vector3(0, 0, 100)
	var run: Run = life.begin(BOOK, Vector3.ZERO, 0.0)
	_steps(game, run, 1.0)
	t.ok(run.car("car") != null and run.car("car").has_meta("story_locked"), "машина стоит, угнать нельзя")
	t.ok(run.person("driver") != 0, "водитель стоит")
	t.ok(run.point("driver").distance_to(Vector3(2, 0, 0)) < 0.1, "справа от машины: %s" % run.point("driver"))
	t.ok(not run.asked, "издалека не просит")
	game._focus.position = Vector3(3, 0, 3)
	_steps(game, run, 5.0)
	t.ok(run.asked, "просьбу видно")
	t.ok(run.options().size() == 2, "дорогой ответ спрятан")
	var a: Dictionary = life.ask(game._focus.position)
	t.ok(not a.is_empty(), "подсказка E")
	var money: int = game._systems.economy.money
	run.pick(0)
	_steps(game, run, 25.0)
	t.ok(run.over, "случай кончился")
	t.ok(game._systems.economy.money == money + 19000, "заплатил и получил")
	t.ok(life.chronicle.has("demo", "helped"), "в летописи помощь")
	game._focus.position = Vector3(0, 0, 300)
	_steps(game, run, 9.0)
	t.ok(run.sweep(), "всё убрано")
	t.ok(game._systems.cars.all.is_empty() and game._systems.people.count() == 0, "никого не осталось")
	run.wipe()
	_close(game)


func test_pass(t: Object) -> void:
	var game: Game = await _world()
	var life: Node = game._systems.life
	game._focus.position = Vector3(0, 0, 200)
	var run: Run = life.begin(BOOK, Vector3.ZERO, 0.0)
	_steps(game, run, 1.0)
	run.cancel(true)
	t.ok(life.chronicle.rows.is_empty(), "просьбу не видел: записи нет")
	run.wipe()
	run = life.begin(BOOK, Vector3.ZERO, 0.0)
	game._focus.position = Vector3(0, 0, 20)
	_steps(game, run, 5.0)
	game._focus.position = Vector3(0, 0, 60)
	_steps(game, run, 9.0)
	t.ok(run.over and life.chronicle.has("demo", "passed_by"), "уехал молча: проехал мимо")
	t.ok(life.chronicle.rows.size() == 1, "одна запись")
	run.wipe()
	_close(game)


func test_director(t: Object) -> void:
	t.ok(Cases.fits({when = {hours = [7, 22]}}, 12.0, INF, INF), "днём можно")
	t.ok(not Cases.fits({when = {hours = [7, 22]}}, 23.0, INF, INF), "ночью нет")
	t.ok(Cases.fits({when = {hours = [20, 4]}}, 2.0, INF, INF), "через полночь")
	t.ok(not Cases.fits({}, 12.0, 300.0, INF) and not Cases.fits({}, 12.0, 700.0, 900.0), "повтор рано")
	t.ok(not Cases.hidden(Vector3.ZERO, Vector3(50, 0, 0)) and Cases.hidden(Vector3.ZERO, Vector3(50, 0, 50)), "не ближе 60 м")
	var G := preload("res://scripts/cars/road_graph.gd")
	var got := {road_big = 0, road_small = 0, crossing = 0}
	seed(7)
	for type: String in got:
		for i in 300:
			var l: Dictionary = G.links[randi_range(1, G.links.size() - 1)]
			var from: Vector3 = G.nodes[l.a].pos * U.STUD
			var at: Dictionary = Cases.road(from, G.nodes[l.b].pos - G.nodes[l.a].pos, randf_range(80, 200), type)
			if not at.is_empty():
				got[type] += 1
				t.ok(G.nearest_link(at.pos / U.STUD).dist * U.STUD < 14.0, "место на дороге")
	t.ok(got.road_big > 30 and got.road_small > 30 and got.crossing > 30, "места находятся: %s" % got)


func test_chronicle(t: Object) -> void:
	var c := Chronicle.new()
	for i in 205:
		c.add("a", "passed_by", "0:0", {key = "x"}, false)
	t.ok(c.rows.size() == Chronicle.MOST, "последние 200")
	t.ok(c.passed_row("0:0") == 200 and c.passed_row("1:0") == 0, "подряд мимо")
	c.add("a", "helped", "0:0", {key = "x"}, true)
	t.ok(c.passed_row("0:0") == 0, "помог: счёт заново")
	var d := Chronicle.new()
	d.read(JSON.parse_string(JSON.stringify({clock = 5.5, rows = c.rows, due = []})))
	t.ok(d.rows == c.rows and d.clock == 5.5, "пережила сохранение")
	d.read({rows = [5, {}, {what = "a"}], clock = "x"})
	t.ok(d.rows.is_empty() and d.clock == 0.0, "битое не роняет")


func test_looks(t: Object) -> void:
	var life: Node = Cases.new()
	for look: String in ["man_20", "man_40", "man_65", "woman_20", "woman_40", "woman_70", "boy", "girl", "Grandma Rose"]:
		t.ok(life.look_of(look).model > 0, look)
	t.ok(life.look_of("Grandma Rose").model == 28 and life.look_of("boy").child, "по имени и ребёнок")
	for m: String in Cases.MODELS:
		t.ok(Car.INFO.has(life.kind_of(m)), "машина " + m)
	life.free()


## окно ответов не налезает на кнопки телефона, карту и стрелку
func test_pick_place(t: Object) -> void:
	var Hud := preload("res://scripts/game/hud.gd")
	var Touch := preload("res://scripts/game/touch.gd")
	for v: Vector2 in [Vector2(640, 360), Vector2(740, 360), Vector2(800, 360), Vector2(915, 412)]:
		for r: Rect2 in Hud.pick_rects(v, true, 3):
			t.ok(Rect2(Vector2.ZERO, v).encloses(r) and r.size.x > 100.0, "на экране %s: %s" % [v, r])
			t.ok(not r.intersects(Hud.guide_rect(v, true)) and not r.intersects(Hud.map_rect(v, true)), "стрелка и карта %s" % v)
			for name_: String in Touch.ITEMS:
				t.ok(not r.intersects(Touch.rect(name_, v)), "кнопка %s на %s: %s" % [name_, v, r])
	for v: Vector2 in [Vector2(1152, 648), Vector2(1920, 1080)]:
		for r: Rect2 in Hud.pick_rects(v, false, 3):
			t.ok(not r.intersects(Hud.map_rect(v, false)) and not r.intersects(Hud.guide_rect(v, false)), "ПК %s" % v)


func test_window(t: Object) -> void:
	var game: Game = await _world()
	var life: Node = game._systems.life
	var hud: CanvasLayer = load(Game.SYSTEMS.hud).new()
	hud.game = game
	game._systems.hud = hud
	hud.process_mode = Node.PROCESS_MODE_DISABLED
	game.get_meta("root").add_child(hud)
	game._focus.position = Vector3(2, 0, 2)
	var run: Run = life.begin(BOOK, Vector3.ZERO, 0.0)
	_steps(game, run, 5.0)
	t.ok(life.signs().is_empty() or life.signs()[0].mood == "kind", "значок настроения")
	life.ask(game._focus.position).call.call()
	t.ok(hud.picking() and hud._pick.list.size() == 2, "окно открыто, дорогого ответа нет")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_2
	key.pressed = true
	hud._input(key)
	_steps(game, run, 0.2)
	t.ok(not hud.picking() and life.chronicle.has("demo", "passed_by"), "цифра 2: второй ответ")
	run.wipe()
	_close(game)

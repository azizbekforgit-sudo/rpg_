extends RefCounted
## Случаи двора, базара и парка: бот проходит каждую ветку на настоящем двигателе, без окна. Мир как в test_a1_life.gd.

const Cases := preload("res://scripts/life/cases.gd")
const Run := preload("res://scripts/life/case_run.gd")
const Chronicle := preload("res://scripts/life/chronicle.gd")
const Mini := preload("res://scripts/life/mini.gd")
const DT := 0.05
const LONG := 150.0 ## с игры на одну ветку


func _world() -> Game:
	await (Engine.get_main_loop() as SceneTree).process_frame
	var game := Game.new()
	var root := Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(root)
	game.set_meta("root", root)
	for n: String in ["save", "people", "brain", "cars", "economy", "player", "things", "life"]:
		var node: Node = load(Game.SYSTEMS[n]).new()
		node.game = game
		game._systems[n] = node
	Game.testing = true
	game._systems.save.open()
	for n: String in ["people", "cars", "player", "things", "life"]:
		game._systems[n].process_mode = Node.PROCESS_MODE_DISABLED
		root.add_child(game._systems[n])
	game._focus = game._systems.player
	game._systems.brain.setup(game._systems.people)
	game._systems.life.chronicle = Chronicle.new(game._systems.save)
	game._systems.life.remind()
	return game


func _close(game: Game) -> void:
	for n: String in ["save", "brain", "economy"]:
		game._systems[n].free()
	game.get_meta("root").free()
	game.free()
	Game.testing = false


## герой делает то, чего ждёт шаг. win: выигрывает маленькие игры
func _act(run: Run, player: Node3D, win: bool) -> void:
	var brick: Object = run._modules.get(run._now.get("do"))
	if brick == null or not run._begun:
		return
	match str(run._now.do):
		"carry":
			player.global_position = brick._goal() if brick._taken else run.prop(run._now.what).global_position
			var a: Dictionary = run.ask(player.global_position)
			if not a.is_empty():
				a.call.call()
		"sit":
			player.global_position = brick._seat_at() + Vector3(0.5, 0, 0)
			var a: Dictionary = run.ask(player.global_position)
			if not a.is_empty():
				a.call.call()
		"photo":
			brick._shoot()
		"mini":
			var p: Variant = brick._play
			if p is Mini.Tempo:
				p.at = p.middle if win else p.middle + p.zone
				p.press()
			elif p is Mini.Pick and not p._order.is_empty():
				var good: int = p._order.find(p.right)
				brick._panel.picked = good if win else (good + 1) % p._order.size()
			elif p is Mini.Prices:
				brick._panel.picked = 0 if win else 3
			elif p is Mini.Dice and p.key != "":
				p.press()


## пройти случай: way: номера ответов по порядку. Возвращает, сколько ответов было на последнем выборе
func _go(t: Object, game: Game, id: String, way: Array, win: bool) -> Array:
	var life: Node = game._systems.life
	var player: Node3D = game._systems.player
	var run: Run = life.begin(life.books[id], Vector3.ZERO, 0.4)
	player.global_position = Vector3(3, 0, 12)
	var more: Array = []
	var picks := 0
	var time := 0.0
	while not run.over and time < LONG:
		time += DT
		game._systems.people._clock += DT
		for n: Variant in game._systems.people.all():
			game._systems.people._advance(n, DT)
		run.step(DT)
		if run.over:
			break
		if run._now.get("do") == "choice":
			var list := run.options()
			if picks >= way.size():
				more = range(list.size())
				break
			run.pick(way[picks])
			picks += 1
		else:
			_act(run, player, win)
	t.ok(run.over or not more.is_empty(), "%s %s %s: встал на шаге %s" % [id, way, win, run._now])
	if run.over:
		t.ok(not run.facts.is_empty() or id in ["yard_tarozi", "yard_osh", "yard_somsa"], "%s %s %s: город ничего не запомнил" % [id, way, win])
	run.wipe()
	life.runs.clear()
	t.ok(not player.seated(), "%s %s %s: герой остался сидеть" % [id, way, win])
	t.ok(game._systems.things.hands.held == null, "%s %s %s: вещь осталась в руках" % [id, way, win])
	t.ok(game._systems.people.count() == 0 and game._systems.cars.all.is_empty(), "%s: остались люди или машины" % id)
	return more


func test_every_way(t: Object) -> void:
	var game: Game = await _world()
	var life: Node = game._systems.life
	life._scripts = Cases.BRICKS.filter(func(p: String) -> bool: return ResourceLoader.exists(p)).map(func(p: String) -> GDScript: return load(p))
	game._systems.economy.money = 5000000
	life.books = Cases.read_books()
	var mine: Array = life.books.keys().filter(func(k: String) -> bool: return k.begins_with("yard_"))
	t.ok(mine.size() == 9, "моих случаев %d" % mine.size())
	var ways := 0
	for id: String in mine:
		for win: bool in [true, false]:
			var queue: Array = [[]]
			while not queue.is_empty():
				var way: Array = queue.pop_front()
				ways += 1
				for i: int in _go(t, game, id, way, win):
					if way.size() < 3: # «полезть ещё раз» не бесконечно
						queue.append(way + [i])
	t.ok(ways > 50, "дорог пройдено %d" % ways)
	print("дорог пройдено: ", ways)
	_close(game)

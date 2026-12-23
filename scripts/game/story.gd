extends Node
## Ядро главы: порядок этапов, контекст, провал и повтор только этого этапа, награда. Старое: StoryService.
## Этап: scripts/game/stages/<type>.gd, на каждую попытку новый объект:
##   prepare(ctx)?  расставить мир (при начале видео перед этапом и перед повтором)
##   run(ctx)       начать; step(dt)? каждый кадр; cleanup()? убрать за собой; finish()? расстановка после главы
## go_to ещё умеет stand(story) / unstand() / ask(pos): профессор ждёт вне главы.

const ORDER_TYPES := ["go_to", "video", "drive_to", "escape", "chase", "police", "fight", "pickup"]
const RETRY := 2.0 ## с перед повтором этапа
const BROKEN := 1.5 ## с: этапа нет, идём дальше
const STAND_AGAIN := 60.0 ## с после конца главы профессор снова у start


class Ctx extends RefCounted:
	var story: Node
	var game: Game
	var data: Dictionary ## вся глава
	var stage: Dictionary
	var try_n := 1
	var crew: Object
	var cars: Object
	var places: Object
	var _attempt: Dictionary

	func alive() -> bool:
		return story._attempt == _attempt and not _attempt.closed

	func goal(text: String, at: Variant = null) -> void:
		if not alive():
			return
		story.target = at
		var hud := game.sys("hud")
		if hud:
			hud.marker(at)
			hud.goal(text)

	func say(ids: Array) -> void:
		if alive():
			story.say(ids)

	func done() -> void:
		story._finish(_attempt, "done", "")

	func fail(reason: String) -> void:
		story._finish(_attempt, "fail", reason)


var game: Game
var data := {} ## chapter_one.json
var target: Variant = null ## где цель этапа
var modules := {} ## type -> скрипт этапа
var stage_id := ""

var _by_id := {}
var _run := {} ## {try, errors, crew, cars, places, prepared}
var _attempt := {} ## {module, ctx, closed, result, reason}
var _stand: Object
var _later: Array = [] ## [[осталось, поколение, что]]
var _generation := 0


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func start() -> void:
	var chapter: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/chapter_one.json"))
	var found := {}
	for type: String in ORDER_TYPES:
		var path := "res://scripts/game/stages/%s.gd" % type
		if ResourceLoader.exists(path):
			found[type] = load(path)
	if chapter is Dictionary:
		init(chapter, found)
	var args := OS.get_cmdline_user_args()
	var at := args.find("--stage") # только для снимков: сразу нужный этап
	if game.testing and at >= 0 and at + 1 < args.size():
		if not game.is_ready:
			await game.started
		if begin():
			stage_id = args[at + 1]


func init(chapter: Dictionary, stage_modules: Dictionary) -> void:
	data = chapter
	modules = stage_modules
	_by_id = {}
	for stage: Dictionary in data.stages:
		_by_id[stage.id] = stage
	_stand_up()


func busy() -> bool:
	return not _run.is_empty()


## подсказка E у профессора (вне главы)
func ask(pos: Vector3) -> Dictionary:
	return _stand.ask(pos) if _stand and not busy() and _stand.has_method("ask") else {}


func say(ids: Array) -> void:
	var hud := game.sys("hud")
	if hud == null:
		return
	var lang := "ru"
	var save := game.sys("save")
	if save:
		lang = save.take("settings", {}).get("lang", "ru")
	for id: String in ids:
		var line: Dictionary = data.lines.get(id, {})
		if not line.is_empty():
			hud.say(line.who, line.get("uz" if lang == "uz" else "text", line.text))


## E «Поговорить» у профессора: первый этап пройден, дальше по next
func begin() -> bool:
	if busy() or data.is_empty() or not _by_id.has(data.stages[0].next):
		return false
	_unstand()
	_generation += 1
	_run = {try = 1, errors = 0, prepared = "", crew = _part("crew"), cars = _part("story_cars"), places = _part("places")}
	stage_id = data.stages[0].next
	var hud := game.sys("hud")
	if hud:
		hud.title("Глава 1. " + data.title, 3.0)
	_after(0.0, _play) # после ответа на E
	return true


## игрока вырубили (player.gd зовёт после смерти)
func player_down() -> void:
	if _attempt.is_empty() or _by_id[stage_id].type == "video":
		return
	_finish(_attempt, "fail", "knocked_out")


## выйти из главы
func abort() -> void:
	if not busy():
		return
	var run := _free()
	_clear_world(run)
	_screen_clear()
	_stand_up()


func _part(name_: String) -> Object:
	var path := "res://scripts/game/%s.gd" % name_
	if not ResourceLoader.exists(path):
		return null
	var part: Object = load(path).new()
	if "game" in part:
		part.game = game
	if part.has_method("init"):
		part.init(data)
	if part is Node:
		add_child(part as Node)
	return part


func _screen_clear() -> void:
	target = null
	var hud := game.sys("hud")
	if hud:
		hud.clear()


func _after(seconds: float, what: Callable) -> void:
	_later.append([seconds, _generation, what])


func _context(stage: Dictionary) -> Ctx:
	var ctx := Ctx.new()
	ctx.story = self
	ctx.game = game
	ctx.data = data
	ctx.stage = stage
	ctx.try_n = _run.try
	ctx.crew = _run.crew
	ctx.cars = _run.cars
	ctx.places = _run.places
	ctx._attempt = _attempt
	return ctx


func _play() -> void:
	if not busy():
		return
	var player := game.sys("player")
	if player and player.hp <= 0:
		_after(0.5, _play) # ждём живого персонажа
		return
	var stage: Dictionary = _by_id[stage_id]
	_attempt = {module = null, ctx = null, closed = false, result = "", reason = ""}
	if not modules.has(stage.type):
		push_warning("[story] нет этапа " + stage.type)
		_after(BROKEN, _finish.bind(_attempt, "done", ""))
		return
	var module: Object = modules[stage.type].new()
	_attempt.module = module
	_attempt.ctx = _context(stage)
	if stage.type != "video" and (_run.try > 1 or _run.prepared != stage.id) and module.has_method("prepare") and _run.try > 1:
		module.prepare(_attempt.ctx)
	var mine := _attempt
	module.run(_attempt.ctx)
	if stage.type == "video" and not mine.closed and mine.result == "":
		_prepare_next(stage)


## пока идёт ролик, игрок не видит мир: расставляем следующий этап
func _prepare_next(video: Dictionary) -> void:
	var next: Dictionary = _by_id.get(video.next, {})
	if next.is_empty() or not modules.has(next.type):
		return
	var module: Object = modules[next.type].new()
	if module.has_method("prepare"):
		var ctx := _context(next)
		module.prepare(ctx)
		_run.prepared = next.id


func _finish(attempt: Dictionary, result: String, reason: String) -> void:
	if attempt != _attempt or attempt.is_empty() or attempt.closed or attempt.result != "":
		return
	attempt.result = result
	attempt.reason = reason
	_after(0.0, _advance.bind(attempt))


func _close() -> void:
	if _attempt.is_empty():
		return
	var attempt := _attempt
	attempt.closed = true
	_attempt = {}
	if attempt.module and attempt.module.has_method("cleanup"):
		attempt.module.cleanup()


func _advance(attempt: Dictionary) -> void:
	if not busy() or attempt != _attempt or attempt.closed:
		return
	var result: String = attempt.result
	var reason: String = attempt.reason
	_close()
	if result == "done":
		_run.errors = 0
		_run.try = 1
		var next: String = _by_id[stage_id].next
		if not _by_id.has(next):
			_complete()
			return
		stage_id = next
		_play()
		return
	var hud := game.sys("hud")
	if hud:
		hud.fail(reason)
	_run.try += 1
	_after(RETRY, _play)


func _free() -> Dictionary:
	_close()
	var run := _run
	_run = {}
	stage_id = ""
	_generation += 1
	_later.clear()
	return run


func _clear_world(run: Dictionary) -> void:
	for part: String in ["crew", "cars"]:
		var node: Object = run.get(part)
		if node:
			node.clear()
			if node is Node:
				(node as Node).queue_free()


func _complete() -> void:
	var run := _free()
	var paid := 0
	var economy := game.sys("economy")
	if economy:
		paid = economy.chapter(data.id, int(data.reward))
	_screen_clear()
	var hud := game.sys("hud")
	if hud:
		hud.done(data.title, paid if paid > 0 else int(data.reward))
	if modules.has("go_to"):
		var ending: Object = modules.go_to.new()
		if ending.has_method("finish"):
			ending.finish(game, run)
	_after(STAND_AGAIN, _retire.bind(run))


## машины прошлой главы убираем, только когда игрок вышел из такси
func _retire(run: Dictionary) -> void:
	var cars: Object = run.get("cars")
	if cars and cars.has_method("player_in_taxi") and cars.player_in_taxi():
		_after(STAND_AGAIN, _retire.bind(run))
		return
	_clear_world(run)
	_stand_up()


func _stand_up() -> void:
	if _stand or busy() or not modules.has("go_to"):
		return
	var module: Object = modules.go_to.new()
	if module.has_method("stand"):
		module.stand(self)
		_stand = module


func _unstand() -> void:
	if _stand:
		_stand.unstand()
		_stand = null


func _process(dt: float) -> void:
	if get_tree() and get_tree().paused:
		var menu := game.sys("menu")
		if menu and menu.mode != "":
			if _attempt.get("module") and _attempt.module.has_method("hold"):
				_attempt.module.hold(true)
			return
	step(dt)


func step(dt: float) -> void:
	# сначала отложенное, потом этап
	var due := []
	for item: Array in _later.duplicate():
		item[0] -= dt
		if item[0] <= 0.0:
			_later.erase(item)
			due.append(item)
	for item: Array in due:
		if item[1] == _generation:
			item[2].call()
	if _stand and _stand.has_method("step"):
		_stand.step(dt)
	var module: Object = _attempt.get("module")
	if module and not _attempt.closed and module.has_method("step"):
		module.step(dt)

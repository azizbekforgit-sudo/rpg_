extends Node
## Ядро главы: порядок этапов, контекст, провал и повтор только этого этапа, награда. Старое: StoryService.
## Этап: scripts/game/stages/<type>.gd, на каждую попытку новый объект:
##   prepare(ctx)?  расставить мир (при начале видео перед этапом и перед повтором)
##   run(ctx)       начать; step(dt)? каждый кадр; cleanup()? убрать за собой; finish()? расстановка после главы
## go_to ещё умеет stand(story) / unstand() / ask(pos): профессор ждёт вне главы.

const ORDER_TYPES := ["go_to", "video", "drive_to", "escape", "chase", "police", "fight", "pickup",
	"scene", "talk", "choice", "race", "firefight"]
const SHOWS := ["video", "scene"] ## ролик и сценка: под ними расставляется следующий этап
const CONTENT := ["res://assets/data/chapter_one.json", "res://assets/data/missions.json"]
const RETRY := 2.0 ## с перед повтором этапа
const BROKEN := 1.5 ## с: этапа нет, идём дальше
const STAND_AGAIN := 12.0 ## с после конца главы на карте снова метки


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

	## next: другой следующий этап вместо записанного в данных
	func done(next := "") -> void:
		if next != "":
			_attempt.next = next
		story._finish(_attempt, "done", "")

	func fail(reason: String) -> void:
		story._finish(_attempt, "fail", reason)


var game: Game
var data := {} ## глава, которая идёт (или первая, пока никакая не идёт)
var chapters := {} ## id -> глава или миссия, по порядку показа
var facts := {} ## что случилось в этой главе: выборы, груз, время
var bonus := 0
var _speech: Array = [] ## [когда, id]
var _speech_now := 0.0
var _speech_free := 0.0
var _voice: AudioStreamPlayer
var _props: Array = [] ## лотки и дом текущих миссий
var target: Variant = null ## где цель этапа
var modules := {} ## type -> скрипт этапа
var stage_id := ""

var _by_id := {}
var _run := {} ## {try, errors, crew, cars, places, prepared}
var _attempt := {} ## {module, ctx, closed, result, reason}
var _stands: Array = [] ## ждут игрока вне главы: [модуль]
var _later: Array = [] ## [[осталось, поколение, что]]
var _generation := 0


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func start() -> void:
	var list := []
	for file: String in CONTENT:
		var got: Variant = JSON.parse_string(FileAccess.get_file_as_string(file)) if FileAccess.file_exists(file) else null
		list.append_array(got if got is Array else ([got] if got is Dictionary else []))
	var found := {}
	for type: String in ORDER_TYPES:
		var path := "res://scripts/game/stages/%s.gd" % type
		if ResourceLoader.exists(path):
			found[type] = load(path)
	if not list.is_empty():
		init(list[0], found, list)
	var args := OS.get_cmdline_user_args()
	var at := args.find("--stage") # только для снимков: сразу нужный этап
	if game.testing and at >= 0 and at + 1 < args.size():
		if not game.is_ready:
			await game.started
		var want := args[at + 1].split(":") # этап главы 1 или «миссия:этап»
		if begin(want[0] if want.size() > 1 else ""):
			stage_id = want[-1]


func init(chapter: Dictionary, stage_modules: Dictionary, all := []) -> void:
	modules = stage_modules
	chapters = {}
	for c: Dictionary in (all if not all.is_empty() else [chapter]):
		chapters[c.id] = c
	_choose(chapter)
	_stand_up()


func _choose(chapter: Dictionary) -> void:
	data = chapter
	_by_id = {}
	for stage: Dictionary in data.stages:
		_by_id[stage.id] = stage


## пройдена ли глава или миссия
func passed(id: String) -> bool:
	var economy := game.sys("economy") if game else null
	return economy != null and economy.chapter_done(id)


## миссии открывает глава 1 (в данных after)
func opened(chapter: Dictionary) -> bool:
	return not chapter.has("after") or passed(str(chapter.after))


func busy() -> bool:
	return not _run.is_empty()


## подсказка E у профессора (вне главы)
func ask(pos: Vector3) -> Dictionary:
	var best := {}
	if busy():
		var module: Object = _attempt.get("module")
		return module.ask(pos) if module and module.has_method("ask") else {}
	else:
		for s: Object in _stands:
			var a: Dictionary = s.ask(pos) if s.has_method("ask") else {}
			if not a.is_empty() and (best.is_empty() or a.dist < best.dist):
				best = a
	return best


## метки на мини-карте: где начинается сюжет и миссии
func map_marks() -> Array:
	var out := []
	if busy():
		var module: Object = _attempt.get("module")
		return module.map_marks() if module and module.has_method("map_marks") else out
	for s: Object in _stands:
		if s.has_method("mark"):
			out.append(s.mark())
	return out


## особые кнопки телефона, которые просит этап: {water = "ВОДА"}
func buttons() -> Dictionary:
	var module: Object = _attempt.get("module")
	return module.buttons() if module and module.has_method("buttons") else {}


func say(ids: Array) -> void:
	var hud := game.sys("hud")
	if hud == null:
		return
	for id: String in ids:
		var line: Dictionary = data.lines.get(id, {})
		if not line.is_empty():
			var sec := line_time(id)
			hud.say(line.who, line.get("uz" if lang() == "uz" else "text", line.text), sec)
			_speech_free = maxf(_speech_free, _speech_now)
			_speech.append([_speech_free, id])
			_speech_free += sec


func lang() -> String:
	var save := game.sys("save") if game else null
	return save.take("settings", {}).get("lang", "ru") if save else "ru"


## узбекский голос реплики миссии; у главы 1 голос только в ролике
func voice_of(id: String) -> AudioStream:
	var path := "res://assets/story/voice/%s_%s.mp3" % [data.get("id", ""), id]
	return load(path) if ResourceLoader.exists(path) else null


func line_time(id: String) -> float:
	var voice := voice_of(id)
	var read: float = preload("res://scripts/game/hud.gd").say_time(data.lines[id].text)
	return maxf(voice.get_length() + 0.25, 1.4) if voice else read


## голоса идут в том же порядке, что и строки на экране
func _speak(dt: float) -> void:
	_speech_now += dt
	if _speech.is_empty() or _speech[0][0] > _speech_now:
		return
	var id: String = _speech.pop_front()[1]
	var stream := voice_of(id)
	if stream == null:
		return
	if _voice == null:
		_voice = AudioStreamPlayer.new()
		add_child(_voice)
	_voice.stream = stream
	_voice.play()


func _hush() -> void:
	_speech = []
	_speech_free = 0.0
	if _voice:
		_voice.stop()


## середина правой полосы у места, studs от оси дороги
func lane_of(place: String) -> float:
	var all: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/story_places.json"))
	var half: float = all[place].get("half", 12.5) if all is Dictionary and all.has(place) else 12.5
	return half - 6.3


## сценка переставила машину и человека: следующий этап снова сажает игрока за руль
func after_scene() -> void:
	if busy():
		_run.fresh = true


## E «Начать сюжет» у такси или разговор с тем, кто даёт миссию: первый этап пройден, дальше по next
func begin(id := "") -> bool:
	if busy() or data.is_empty():
		return false
	_choose(chapters.get(id, chapters.values()[0]))
	if not _by_id.has(data.stages[0].next):
		return false
	_unstand()
	_generation += 1
	_run = {try = 1, errors = 0, prepared = "", crew = _part("crew"), cars = _part("story_cars"), places = _part("places")}
	stage_id = data.stages[0].next
	facts = {}
	bonus = 0
	var hud := game.sys("hud")
	if hud:
		if hud.has_method("cast"):
			hud.cast(data.get("cast", {}))
		hud.title(("Миссия. " if data.has("after") else "Глава 1. ") + data.title, 3.0)
	_after(0.0, _play) # после ответа на E
	return true


## игрока вырубили (player.gd зовёт после смерти)
func player_down() -> void:
	if _attempt.is_empty() or _by_id[stage_id].type in SHOWS:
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


func _part(name_: String, chapter: Dictionary = data) -> Object:
	var path := "res://scripts/game/%s.gd" % name_
	if not ResourceLoader.exists(path):
		return null
	var part: Object = load(path).new()
	if "game" in part:
		part.game = game
	if part.has_method("init"):
		part.init(chapter)
	if part is Node:
		add_child(part as Node)
	return part


func _screen_clear() -> void:
	target = null
	_hush()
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
	if stage.type not in SHOWS and module.has_method("prepare") and (_run.try > 1 or _run.get("fresh", false) and stage.type != "choice"):
		module.prepare(_attempt.ctx)
		_run.fresh = false
	var mine := _attempt
	module.run(_attempt.ctx)
	var camera := game.sys("camera")
	if camera and camera.has_method("snap") and stage.type not in SHOWS and stage.type != "choice" and _run.try > 1: # повтор: камера сразу за машиной
		camera.snap()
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
		var next: String = attempt.get("next", _by_id[stage_id].next)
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
	var sum := int(facts.get("reward", data.reward)) + bonus
	if economy:
		paid = economy.chapter(data.id, sum)
	_screen_clear()
	var hud := game.sys("hud")
	if hud:
		hud.done(data.title, paid if paid > 0 else sum)
	if data.has("after"):
		_remember_facts()
		if chapters.values().all(func(c: Dictionary) -> bool: return passed(c.id)):
			_after(7.0, _to_be_continued)
	if modules.has("go_to"):
		var ending: Object = modules.go_to.new()
		if ending.has_method("finish"):
			ending.finish(game, run)
	_after(STAND_AGAIN, _retire.bind(run))


## лотки, свадьба, радио и старый дом появляются, когда миссии открылись, и остаются в городе
func _build_props(chapter: Dictionary) -> void:
	if not chapter.has("props") or chapter.id in _props or get_tree() == null:
		return
	_props.append(chapter.id)
	var kit := preload("res://scripts/game/mission_props.gd")
	var places: Object = _part("places", chapter)
	var all: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/story_places.json"))
	for p: Array in chapter.props:
		var zero: Dictionary = places.get_place(p[1])
		if zero.is_empty():
			continue
		var node: Node3D = kit.build(p[0], p[2], p[3] if p.size() > 3 else "")
		add_child(node)
		var at := zero
		if p[0] != "home": # на тротуаре, лицом к дороге
			at = places.offset(zero, all[p[1]].half + {stall = 15.0, radio = 19.0, wedding = 17.0}[p[0]], -9.0, PI / 2)
		node.global_position = at.pos * U.STUD
		node.rotation.y = at.yaw


## глав 2-6 ещё нет: честно говорим об этом
func _to_be_continued() -> void:
	var hud := game.sys("hud")
	if hud:
		hud.title("Продолжение следует", 6.0, "Davomi bor")


## что миссия велит запомнить (щенок, помощники): лежит в сохранении
func _remember_facts() -> void:
	var save := game.sys("save")
	if save == null:
		return
	var flags: Dictionary = save.take("story_flags", {})
	for key: String in facts.get("remember", []):
		flags[key] = true
	save.store("story_flags", flags)


## машины прошлой главы убираем, только когда игрок вышел из такси
func _retire(run: Dictionary) -> void:
	var cars: Object = run.get("cars")
	if cars and cars.has_method("release") and (data.has("after") or cars.player_in_taxi()):
		cars.release("taxi") # игрок уехал на такси: оно теперь обычная машина
	_clear_world(run)
	_stand_up()


func _stand_up() -> void:
	if not _stands.is_empty() or busy() or not modules.has("go_to"):
		return
	for chapter: Dictionary in chapters.values():
		if not opened(chapter):
			continue
		_build_props(chapter)
		var module: Object = modules.go_to.new()
		if module.has_method("stand"):
			module.stand(self, chapter)
			_stands.append(module)


func _unstand() -> void:
	for s: Object in _stands:
		s.unstand()
	_stands = []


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
	_speak(dt)
	for s: Object in _stands:
		if s.has_method("step"):
			s.step(dt)
	var module: Object = _attempt.get("module")
	if module and not _attempt.closed and module.has_method("step"):
		module.step(dt)

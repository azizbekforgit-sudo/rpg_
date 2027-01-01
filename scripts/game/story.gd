extends Node
## Ядро главы: порядок этапов, контекст, провал и повтор только этого этапа, награда. Старое: StoryService.
## Этап: scripts/game/stages/<type>.gd, на каждую попытку новый объект. Порядок у всех один:
##   1. prepare(ctx)?  расставить мир: под роликом, после сценки, перед повтором и после загрузки сохранения
##   2. run(ctx)       начать; step(dt)? каждый кадр
##   3. ctx.done() или ctx.fail(причина): первый ответ главный. Мёртвый игрок этап не проходит
##   4. cleanup()?     этап убирает своё; за ним _restore() возвращает камеру, время, управление, поток, звёзды и экран
## Шаг 4 идёт всегда, через _close(): успех, провал, смерть, выход из миссии.
## Начало каждого этапа пишется в сохранение (checkpoint), resume() продолжает с него.
## go_to ещё умеет stand(story) / unstand() / ask(pos): профессор ждёт вне главы.

const Words := preload("res://scripts/game/words.gd")
const Places := preload("res://scripts/game/places.gd")
const Video := preload("res://scripts/game/stages/video.gd")
const Props := preload("res://scripts/game/mission_props.gd")
const Folk := preload("res://scripts/game/mission_people.gd")
const Drive := preload("res://scripts/game/stages/drive_to.gd")
const ORDER_TYPES := ["go_to", "video", "drive_to", "escape", "chase", "police", "fight", "pickup",
	"scene", "talk", "choice", "race", "firefight"]
const SHOWS := ["video", "scene"] ## ролик и сценка: под ними расставляется следующий этап
## главы и миссии по порядку показа, каждая в своём файле. Их же проверяет core/check.gd
const CONTENT := ["res://assets/data/chapter_one.json", "res://assets/data/missions/birthday.json",
	"res://assets/data/missions/osh.json", "res://assets/data/missions/race.json", "res://assets/data/missions/fire.json"]
const RETRY := 3.5 ## с перед повтором этапа: игрок читает, почему не вышло
const FILM_HOUR := 16.6 ## время суток в роликах: пока идёт глава с роликом, в городе столько же
const BROKEN := 1.5 ## с: этапа нет, идём дальше
const STAND_AGAIN := 6.0 ## с после конца главы: помогли, помахал и пошёл по своим делам
const RETIRE_EVERY := 2.0 ## с: люди и машины прошлой миссии уходят по одному, на виду никто не пропадает
const RIDE_OFF := 120.0 ## м: увёз человека из миссии, выйдет он на первой остановке дальше этого
const PARTY := 300.0 ## с: свадьба гуляет после миссии
const LEFT_CAR := 150.0 ## м: дальше такси бросили
const LEFT_FOR := 30.0 ## с: столько ждём, потом провал
const DRIVES := ["drive_to", "escape", "chase", "race"] ## этапы, где без такси делать нечего
const SILENT := 120.0 ## с: вышел из миссии, сама она столько не предлагается
const JUMP := 150.0 ## м: следующий этап начнётся дальше, значит говорим, что прошло время
const FOLK_GOODS := ["flowers", "cakes", "gifts"]
const GAP := 1.5 ## с: надпись на чёрном
const SEATS := 2 ## в машине меньше мест: миссия даёт такси
const OWN_NEAR := 70.0 ## м: ближе дорога уже твёрдая, такси не провалится
const HOW_FOR := 25.0 ## с: сколько под целью видно, как её сделать; при повторе весь этап
const SEAT_TIME := 1.5 ## с от начала этапа: игрока ещё сажают в машину
const GROUND_WAIT := 8.0 ## с: дольше не ждём землю после загрузки
const INVITE_NEAR := 50.0 ## м до кружка: предлагаем начать миссию
const INVITE_AGAIN := 70.0 ## м: отъехал дальше, предложение убираем
const DARK_IN := 0.35 ## с: экран темнеет перед миссией
const DARK_OUT := 0.6 ## с: и светлеет после смены места
const LEFT_FAR := 120.0 ## м: отсюда не видно, как убирают пожарную машину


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
		# вышел из машины посреди погони: цель сейчас одна, сесть обратно
		if stage.get("car", "") == "taxi" and _attempt.time > SEAT_TIME and cars and cars.health("taxi") > 0.0 and not cars.player_in_taxi():
			text = Words.t("Вернись в машину")
			at = cars.get_car("taxi").global_position
		story.target = at
		var hud := game.sys("hud")
		if hud:
			hud.marker(at)
			hud.goal(text)

	## слова этапа на языке игрока: goal, goal_late и так далее
	func text(key: String) -> String:
		return Words.of(stage, key)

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
var own: Object = null: ## машина игрока из гаража: на ней он ездит между миссиями, миссия берёт её же
	set(car):
		own = car
		var garage := game.sys("garage") if game and car else null
		if garage:
			garage.dress(car)
var _left_car: Object = null ## пожарная после миссии: уберём, когда игрок уедет
var _ended := {} ## прошлая миссия: её люди и чужие машины ещё в городе
var _look := 0.0 ## с до проверки своей машины
var _invite := {} ## {id, text}: предложение начать миссию
var _starting := false ## экран темнеет, миссия вот-вот начнётся
var _dark: ColorRect ## чёрный экран между миссией, сценкой и ездой
var _word: Label ## надпись на чёрном экране
var _folk: Node ## mission_people.gd: продавцы, гости, диктор
var _home: Node3D ## старый дом Зулфии-буви
var _kept: Array = [] ## вещи сценки, которые видны и на следующем этапе
var _pet: Node3D ## щенок, если его взяли
var _gone_for := 0.0 ## с: игрок далеко от такси
var _refused := {} ## миссия -> до какой секунды не предлагать
var _clock := 0.0
var _radio_was := "" ## что играло до «послушай радио»
var _stood_at := 1 ## при каком рейтинге расставлены миссии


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


## миссия открыта, когда пройдена та, что в after, и хватает рейтинга level; пройденная открыта всегда (старые сохранения)
func opened(chapter: Dictionary) -> bool:
	return passed(chapter.id) or _after_done(chapter) and _level() >= int(chapter.get("level", 1))


func _after_done(chapter: Dictionary) -> bool:
	return not chapter.has("after") or passed(str(chapter.after))


func _level() -> int:
	var economy := game.sys("economy") if game else null
	return economy.level() if economy and economy.has_method("level") else 1


## миссия, которой не хватает только рейтинга: {} если такой нет
func waiting() -> Dictionary:
	for chapter: Dictionary in chapters.values():
		if not passed(chapter.id) and _after_done(chapter) and not opened(chapter):
			return chapter
	return {}


## первая открытая и ещё не пройденная: {} если пройдено всё
func next_chapter() -> Dictionary:
	for chapter: Dictionary in chapters.values():
		if opened(chapter) and not passed(chapter.id):
			return chapter
	return {}


## куда вести игрока между миссиями: {pos (м), text}. Пешком сначала к своей машине
func next_goal() -> Dictionary:
	var next := next_chapter()
	if next.is_empty() or game == null or game.focus() == null:
		return {}
	for s: Object in _stands:
		if s.has_method("spot") and s._data.id == next.id:
			var at: Vector3 = s.spot()
			var me := game.focus().global_position
			var enter := game.sys("enter")
			var flying: bool = enter != null and enter.heli_of_player() != null
			var on_foot: bool = enter != null and enter.car_of_player() == null and not flying
			if not next.has("after") and own_car() == null:
				return {pos = at, text = Words.f("Сядь в жёлтое такси: подойди и нажми %s", [Keys.label("interact")])}
			if on_foot and own_car() and at.distance_to(me) > 60.0 and own.global_position.distance_to(me) < at.distance_to(me):
				return {pos = own.global_position, text = Words.t("Садись в своё такси")}
			if at.distance_to(me) < 25.0 and not on_foot and not flying:
				return {pos = at, text = Words.t("Въезжай в жёлтый кружок и остановись")}
			return {pos = at, text = Words.f("Следующая миссия: %s", [title_of(next)])}
	return {}


static func title_of(chapter: Dictionary) -> String:
	return Words.of(chapter, "title")


## машина игрока, если она ещё есть
func own_car() -> Object:
	if own != null and (not is_instance_valid(own) or own.is_queued_for_deletion()):
		own = null
	return own


## машина, в которой игрок сидит за рулём и которая годится миссии; иначе null
func driven() -> Object:
	var enter := game.sys("enter") if game else null
	var car: Object = enter.car_of_player() if enter else null
	return car if car and car.driver == "player" and car.seats.size() >= SEATS and not car.has_meta("story_locked") else null


## загрузил сохранение, а такси нет: ставим у дороги рядом с игроком
func _own_nearby() -> void:
	if not game.is_ready or own_car() or driven() or not passed("chapter_one"):
		return
	var menu := game.sys("menu")
	var garage := game.sys("garage")
	if game.sys("cars") == null or garage == null or menu and menu.mode != "":
		return
	var graph: Object = preload("res://scripts/game/pilot.gd").load_graph()
	var place: Dictionary = Places.pick(graph, game.focus().global_position / U.STUD, 0.66) if graph else {}
	if place.is_empty() or (place.pos * U.STUD).distance_to(game.focus().global_position) > OWN_NEAR:
		_look = -4.0 # дорога далеко: спросим позже
	else:
		own = garage.make(place.pos * U.STUD, place.yaw)


func busy() -> bool:
	return not _run.is_empty()


## подсказка E у профессора (вне главы)
func ask(pos: Vector3) -> Dictionary:
	var best := {}
	if busy():
		var module: Object = _attempt.get("module")
		return module.ask(pos) if module and module.has_method("ask") else {}
	else: # издалека миссию принимает кнопка согласия: её читает enter.gd
		for s: Object in _stands:
			var a: Dictionary = s.ask(pos) if s.has_method("ask") else {}
			if not a.is_empty() and (best.is_empty() or a.dist < best.dist):
				best = a
		if _folk and best.is_empty():
			best = _folk.ask(pos)
	return best


## тип этапа, который идёт сейчас: chase, escape, race...; "" вне миссии
func stage_type() -> String:
	var ctx: Object = _attempt.get("ctx")
	return str(ctx.stage.get("type", "")) if busy() and ctx else ""


## текст предложения начать миссию у кружка; "" если предлагать нечего
func invite() -> String:
	return _invite.text if not _invite.is_empty() and not _starting and not excusing() else ""


## кнопка согласия на предложение: экран темнеет, миссия начинается, доезжать до кружка не надо
func accept() -> void:
	if invite() == "":
		return
	var id: String = _invite.id
	_invite = {}
	var taxi := game.sys("taxi") # с пассажиром сначала прощание при светлом экране, темнота потом
	if not (taxi and taxi.excuse(id, _accept.bind(id))):
		_accept(id)


func _accept(id: String) -> void:
	_starting = true
	_shade(1.0, DARK_IN)
	_after(DARK_IN, func() -> void:
		_starting = false
		_shade(1.0, 0.0) # до первого кадра показа только чёрный экран
		if not begin(id, _show_of(id)):
			_shade(0.0, DARK_OUT))


func _look_invite() -> void:
	if _starting:
		return
	var work := game.sys("work")
	var enter := game.sys("enter")
	if work and work.busy() or enter and enter.heli_of_player(): # идёт рабочая задача или летит: миссию предложим потом
		_invite = {}
		return
	var next := next_chapter()
	if next.is_empty() or _invite.get("id", next.get("id", "")) != next.get("id", ""):
		_invite = {}
	if next.is_empty() or not next.has("after") or _clock < _refused.get(next.id, 0.0): # новичок сначала садится в такси, предложения ему нет
		_invite = {}
		return
	for s: Object in _stands:
		if s._data.id != next.id or not s.has_method("spot"):
			continue
		var far: float = s.spot().distance_to(game.focus().global_position)
		var wanted := game.sys("wanted")
		var taxi := game.sys("taxi")
		# не до миссии: предложим, когда освободится
		if far > INVITE_AGAIN or wanted and wanted.stars > 0 or taxi and not (taxi.order.is_empty() and taxi.offer.is_empty()):
			_invite = {}
		elif far <= INVITE_NEAR:
			_invite = {id = next.id, text = Words.f("Начать миссию «%s»?", [title_of(next)])}
		return


## этап, с которого начинает «да»: первый ролик или сценка, если до него только дорога; иначе с начала
func _show_of(id: String) -> String:
	var by_id := {}
	for stage: Dictionary in chapters[id].stages:
		by_id[stage.id] = stage
	var at: String = chapters[id].stages[0].next
	for i in by_id.size():
		var stage: Dictionary = by_id.get(at, {})
		if stage.get("type", "") in SHOWS:
			return at
		if stage.get("type", "") not in ["go_to", "drive_to"]:
			break
		at = str(stage.get("next", ""))
	return ""


## чёрный экран: to 1 темнеет, 0 светлеет; sec 0 сразу
func _shade(to: float, sec: float) -> void:
	if not is_inside_tree():
		return
	if _dark == null:
		var layer := CanvasLayer.new()
		layer.layer = 32 # выше сценки и ролика
		layer.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(layer)
		_dark = ColorRect.new()
		_dark.color = Color(0, 0, 0, 0)
		_dark.set_anchors_preset(Control.PRESET_FULL_RECT)
		_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(_dark)
	if _dark.has_meta("tween") and _dark.get_meta("tween").is_valid():
		_dark.get_meta("tween").kill()
	if sec <= 0.0:
		_dark.color.a = to
		return
	var tween := _dark.create_tween().set_ignore_time_scale(true)
	tween.tween_property(_dark, "color:a", to, sec)
	_dark.set_meta("tween", tween)


## сменилось место или вид: прячем скачок под чёрным и плавно открываем
func _open_eyes() -> void:
	_shade(1.0, 0.0)
	_shade(0.0, DARK_OUT)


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
	var film: String = data.get("lines", {}).get(id, {}).get("voice", "") # голос из ролика главы 1: нужен, когда самого ролика нет
	if film != "":
		path = "res://assets/story/voice/" + film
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
	var radio := game.sys("radio") if game else null
	if radio: # музыка стихает, пока говорят
		radio.quiet(stream.get_length() + 0.3)


## этап просит слушать радио: приёмник переходит на «Радио Навои», после миссии возвращается
func _tune(on: bool) -> void:
	var radio := game.sys("radio") if game else null
	if radio == null or not "station" in radio:
		return
	if on and radio.station != "navoiy_fm":
		_radio_was = radio.station
		radio.station = "navoiy_fm"
	elif not on and _radio_was != "":
		radio.station = _radio_was
		_radio_was = ""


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


## миссия ждёт, пока такси высадит пассажира
func excusing() -> bool:
	var taxi := game.sys("taxi") if game else null
	return taxi != null and taxi.has_method("excusing") and taxi.excusing()


## E «Начать сюжет» у такси или разговор с тем, кто даёт миссию: первый этап пройден, дальше по next
func begin(id := "", from := "") -> bool:
	if busy() or data.is_empty() or excusing():
		return false
	var wanted := game.sys("wanted") if game else null
	var screen := game.sys("hud") if game else null
	if wanted and wanted.stars > 0: # миссия начинается только без звёзд
		if screen:
			screen.toast(Words.t("Сначала уйди от полиции"))
		return false
	var chapter: Dictionary = chapters.get(id, chapters.values()[0])
	if not chapter.stages.any(func(stage: Dictionary) -> bool: return stage.id == chapter.stages[0].next):
		return false
	var taxi := game.sys("taxi") if game else null
	if taxi and taxi.has_method("excuse") and taxi.excuse(str(chapter.get("id", id)), begin.bind(id, from)):
		return true # миссия уже ждёт
	_open(chapter, from if from != "" else str(chapter.stages[0].next))
	_after(0.0, _play) # после ответа на E
	return true


## общее начало: глава с первого этапа и глава из сохранения
func _open(chapter: Dictionary, first: String) -> void:
	# заказ до миссии не дожил: пассажир выходит, экран чистый
	var taxi := game.sys("taxi") if game else null
	if taxi:
		taxi.drop()
	var jobs := game.sys("jobs") if game else null
	if jobs:
		jobs.drop("Заказ снят: началась глава")
	_invite = {}
	_choose(chapter)
	_build_props(chapter) # из сохранения миссия начинается и тогда, когда рейтинга на неё уже не хватает
	_retire(true)
	_unstand()
	_sweep(true)
	_generation += 1
	_run = {try = 1, errors = 0, prepared = "", crew = _part("crew"), cars = _part("story_cars"), places = _part("places")}
	if own_car() and own.seats.size() >= SEATS and _run.cars: # второе такси не появляется: этапы ставят и ведут эту
		_run.cars.adopt("taxi", own)
	_run.fresh = true # первый этап поставит машину на место и посадит игрока
	var wanted := game.sys("wanted") if game else null
	if wanted and wanted.has_signal("busted") and not wanted.busted.is_connected(_on_busted):
		wanted.busted.connect(_on_busted)
	var enter := game.sys("enter") if game else null
	if enter and enter.heli_of_player():
		enter.eject()
	if enter and enter.car_of_player() and enter.car_of_player() != own: # приехал на чужой: миссия на своей
		enter.eject()
	stage_id = first
	if first != str(chapter.stages[0].next): # из сохранения: вечер уже наступил. С начала главы он придёт под чёрным экраном первого ролика
		_film_light(data.stages.any(func(stage: Dictionary) -> bool: return stage.type == "video"))
	if _home and chapter.id == "fire":
		Props.burning(_home, true, false)
	facts = {}
	bonus = 0
	var hud := game.sys("hud")
	if hud:
		if hud.has_method("cast"):
			hud.cast(data.get("cast", {}))
		if Video.film_of(data.id, _by_id[stage_id]) == "": # в ролике название уже есть
			hud.title(Words.t("Миссия. " if data.has("after") else "Глава 1. ") + title_of(data), 3.0)


# ---------- сохранение этапа ----------

## арестовали за своё преступление посреди миссии: этап сначала
func _on_busted(_stars: int) -> void:
	if not _attempt.is_empty() and _by_id[stage_id].type not in SHOWS:
		_finish(_attempt, "fail", "busted")


## начало этапа: где такси и игрок, что уже случилось. Повтор его не трогает
func _checkpoint() -> void:
	var save := game.sys("save") if game else null
	var player: Node3D = game.sys("player") if game else null
	if save == null or player == null or _run.places == null:
		return
	var spots := {}
	for name_: String in _run.places._own:
		spots[name_] = _pack(_run.places._own[name_])
	var at := {chapter = data.id, stage = stage_id, facts = facts.duplicate(true), bonus = bonus, spots = spots,
		player = _pack({pos = player.global_position, yaw = player.global_rotation.y})}
	var taxi: Object = _run.cars.get_car("taxi") if _run.cars else null
	if taxi:
		at.taxi = _pack({pos = taxi.global_position / U.STUD - Vector3(0, taxi.height / U.STUD, 0), yaw = taxi.global_rotation.y})
	save.store("checkpoint", at)
	if not game.testing:
		save.flush()


## глава кончилась или игрок вышел из неё: продолжать нечего
func _forget_checkpoint() -> void:
	var save := game.sys("save") if game else null
	if save:
		save.store("checkpoint", {})
		if not game.testing:
			save.flush()


static func _pack(place: Dictionary) -> Array:
	return [place.pos.x, place.pos.y, place.pos.z, place.yaw]


## {} если в файле не место
static func _unpack(raw: Variant) -> Dictionary:
	if not raw is Array or raw.size() != 4 or raw.any(func(n: Variant) -> bool: return not (n is float or n is int)):
		return {}
	return {pos = Vector3(raw[0], raw[1], raw[2]), yaw = float(raw[3])}


## сохранённый этап: {} если его нет, он из другой версии игры или испорчен
func saved_stage() -> Dictionary:
	var save := game.sys("save") if game else null
	var at: Variant = save.take("checkpoint", {}) if save else {}
	if not at is Dictionary or not chapters.has(at.get("chapter")) or _unpack(at.get("player")).is_empty():
		return {}
	var here: Array = chapters[at.chapter].stages.filter(func(stage: Dictionary) -> bool: return stage.id == at.get("stage"))
	return at if not here.is_empty() and here[0].type != "go_to" else {}


## «Продолжить» в меню: с начала того этапа, на котором вышел
func resume() -> bool:
	var at := saved_stage()
	var player := game.sys("player") if game else null
	if at.is_empty() or busy() or player == null:
		return false
	at = at.duplicate(true)
	_open(chapters[at.chapter], at.stage)
	_run.fresh = true # мир пустой: этап расставит его сам
	facts = at.facts if at.get("facts") is Dictionary else {}
	bonus = int(at.get("bonus", 0))
	var spots: Dictionary = at.spots if at.get("spots") is Dictionary else {}
	for name_: String in spots:
		var spot := _unpack(spots[name_])
		if not spot.is_empty():
			_run.places.set_place(name_, spot)
	var hero := _unpack(at.player)
	player.teleport(hero.pos + Vector3.UP * 0.5, hero.yaw)
	player.set_physics_process(false) # земли под ногами ещё нет
	game.sys("state").hold("resume", "PLAY")
	_run.landing = true
	var mine := _generation
	var land := func() -> void: _land(mine, _unpack(at.get("taxi")))
	var city := game.sys("city")
	if city:
		city.jump()
		city.ready_around.connect(land, CONNECT_ONE_SHOT)
	_after(GROUND_WAIT if city else 0.0, land)
	return true


## земля загрузилась: ставим такси и начинаем этап
func _land(generation: int, taxi: Dictionary) -> void:
	if generation != _generation or not _run.get("landing", false):
		return
	_on_ground()
	if _run.cars and not taxi.is_empty():
		_run.cars.put("taxi", taxi)
	_play()


func _on_ground() -> void:
	if not _run.get("landing", false):
		return
	_run.landing = false
	game.sys("player").set_physics_process(true)
	game.sys("state").release("resume")


## игрока вырубили (player.gd зовёт после смерти)
func player_down() -> void:
	if _attempt.is_empty() or _by_id[stage_id].type in SHOWS:
		return
	_finish(_attempt, "fail", "knocked_out")


## выйти из главы (меню, «Выйти из миссии»)
func abort() -> void:
	if not busy():
		return
	_forget_checkpoint()
	_refused[data.id] = _clock + SILENT
	var run := _free()
	_take_car(run)
	_clear_world(run)
	_screen_clear()
	_shade(0.0, DARK_OUT)
	_stand_up()


## свет в городе как в ролике, иначе после вечернего кадра наступает ночь
func _film_light(on: bool) -> void:
	var night := game.sys("night") if game and not Game.testing else null
	if night:
		night.forced = FILM_HOUR if on else -1.0


## сценка или ролик начались: миссия с чистого листа
func opened_show(stage: Dictionary) -> void:
	if stage.get("reset", false):
		facts = {}
		bonus = 0


## сценка или ролик кончились: премия, своя награда и что запомнить
func closed_show(stage: Dictionary) -> void:
	bonus += int(stage.get("bonus", 0))
	if stage.has("reward"):
		facts.reward = int(stage.reward)
	if stage.has("remember"):
		facts.get_or_add("remember", []).append(stage.remember)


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
	if _run.try == 1:
		_checkpoint()
	_attempt = {module = null, ctx = null, closed = false, result = "", reason = "", time = 0.0}
	var acted: bool = stage.type == "video" and not ResourceLoader.exists(Video.path_of(stage.video)) # файла ролика нет
	if acted and stage.has("acted") and modules.has("scene"): # та же сцена людьми в городе
		stage = stage.duplicate()
		stage.merge(stage.acted, true)
		stage.acts = true
	elif acted and stage.get("spoken", false): # говорят уже за рулём: сразу следующий этап
		_run.fresh = true
		stage_id = stage.next
		say(stage.lines)
		_play()
		_open_eyes()
		return
	if not modules.has(stage.type):
		push_warning("[story] нет этапа " + stage.type)
		_after(BROKEN, _finish.bind(_attempt, "done", ""))
		return
	var module: Object = modules["scene" if stage.has("acts") else stage.type].new()
	_attempt.module = module
	_attempt.ctx = _context(stage)
	if stage.type not in SHOWS and module.has_method("prepare") and (_run.try > 1 or _run.get("fresh", false) and stage.type != "choice"):
		module.prepare(_attempt.ctx)
		_run.fresh = false
	var mine := _attempt
	if stage.type in SHOWS: # у ролика и сценки свои голоса
		_hush()
		if stage.type == "video": # темнота: можно менять время суток
			_film_light(true)
		if _folk:
			_folk.clear_bags() # покупки показывает сценка
	_gone_for = 0.0
	if stage.type != "choice":
		_drop_kept()
	if _folk:
		_folk.feast = data.id == "osh"
	_tune(stage.get("hear", false))
	module.run(_attempt.ctx)
	if stage.type in SHOWS or _run.try > 1 or _run.get("after_show", false):
		_open_eyes()
	_run.after_show = stage.type in SHOWS
	var hud := game.sys("hud")
	if hud and stage.has("how") and not mine.closed:
		hud.how(Words.of(stage, "how"), HOW_FOR if _run.try == 1 else INF)
		if _run.try == 1:
			hud.card(Words.of(stage, "goal"), Words.of(stage, "how"))
	var camera := game.sys("camera")
	if camera and camera.has_method("snap") and stage.type not in SHOWS and stage.type != "choice" and _run.try > 1: # повтор: камера сразу за машиной
		camera.snap()
	if stage.type == "video" and not stage.has("acts") and not mine.closed and mine.result == "":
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
		_run.fresh = false # уже расставлено, второй раз не надо


func _finish(attempt: Dictionary, result: String, reason: String) -> void:
	if attempt != _attempt or attempt.is_empty() or attempt.closed or attempt.result != "":
		return
	var player := game.sys("player") if game else null
	if result == "done" and player and player.hp <= 0 and _by_id[stage_id].type not in SHOWS:
		return # упал в последний миг: это провал, его пришлёт player_down()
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
	_restore()


## всё, что этап мог взять у города, возвращается, даже если его cleanup() сломался или забыл
func _restore() -> void:
	Engine.time_scale = 1.0
	if game == null:
		return
	var state := game.sys("state")
	if state:
		for why: String in ["video", "choice", "scene"]:
			state.release(why)
	var camera := game.sys("camera")
	if camera and camera.mode == "taken":
		camera.give_back()
	var combat := game.sys("combat")
	if combat:
		combat.set_process_unhandled_input(true)
	var traffic := game.sys("traffic")
	if traffic:
		traffic.quiet_off()
	var wanted := game.sys("wanted")
	if wanted and wanted.stars > 0 and _by_id.get(stage_id, {}).get("type", "") == "police": # звёзды за свои преступления остаются
		wanted.story({})
	target = null
	var hud := game.sys("hud")
	if hud:
		hud.stage_over()


func _advance(attempt: Dictionary) -> void:
	if not busy() or attempt != _attempt or attempt.closed:
		return
	var result: String = attempt.result
	var reason: String = attempt.reason
	_close()
	if result == "done":
		if _by_id[stage_id].type in SHOWS: # до следующего этапа кадр не мелькает
			_shade(1.0, 0.0)
		_run.errors = 0
		_run.try = 1
		_picked(attempt)
		var next: String = attempt.get("next", _by_id[stage_id].next)
		if not _by_id.has(next):
			_complete()
			return
		_send_off(_by_id[stage_id])
		stage_id = next
		if _jumps(_by_id[next]):
			_caption(Words.of(_by_id[next], "later"))
			_after(GAP, _play)
			return
		_play()
		return
	var hud := game.sys("hud")
	_hush()
	if hud:
		hud.fail(reason, _by_id[stage_id].type)
		hud.goal(Words.t("Сейчас повторим этот этап"))
	_run.try += 1
	_after(RETRY, _play)


## ролик играли люди: кого в его конце нет, тех убираем сами
func _send_off(stage: Dictionary) -> void:
	if stage.type != "video" or not stage.has("acted"):
		return
	for name_: String in stage.get("gone", []):
		if _run.crew:
			_run.crew.remove(name_)
		if _run.cars:
			_run.cars.remove(name_)


## ролик снят далеко от того места, где игрок сейчас: у этапа есть слова later («Через несколько минут…»)
func _jumps(stage: Dictionary) -> bool:
	if not stage.has("later") or _run.places == null or game == null or game.focus() == null:
		return false
	var at: Dictionary = _run.places.get_place(stage.place)
	return not at.is_empty() and (at.pos * U.STUD).distance_to(game.focus().global_position) > JUMP


func _caption(text: String) -> void:
	_shade(1.0, 0.0)
	if _dark == null:
		return
	if _word == null:
		_word = Label.new()
		_word.set_anchors_preset(Control.PRESET_FULL_RECT)
		_word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_word.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_word.add_theme_font_size_override("font_size", int(34 * maxf(1.0, get_viewport().get_visible_rect().size.y / 720.0)))
		_dark.get_parent().add_child(_word)
	_word.text = text
	_after(GAP, func() -> void: _word.text = "")


## вещи сценки остаются, пока игрок решает, что с ними делать (щенок)
func keep_props(list: Array) -> void:
	_drop_kept()
	_kept = list


func _drop_kept() -> void:
	for node: Variant in _kept:
		if is_instance_valid(node):
			node.queue_free()
	_kept = []


## игрок выбрал и купил: что именно, видно в финальной сценке; платит он сам, не хватило: сколько есть
func _picked(attempt: Dictionary) -> void:
	var stage: Dictionary = _by_id[stage_id]
	if stage.type != "choice" or attempt.module == null:
		return
	facts.get_or_add("picked", {})[stage_id] = attempt.module._picked
	var economy := game.sys("economy")
	if _folk and stage.has("goods") and _run.cars and _run.cars.get_car("taxi"):
		_folk.give(stage.goods, attempt.module._picked, _run.cars.get_car("taxi"))
	var price: int = mini(int(stage.get("price", 0)), economy.money) if economy else 0
	if price > 0 and economy.spend(price, "chapter"):
		var hud := game.sys("hud")
		if hud:
			hud.toast(Words.f("%s: %s сум", [Words.of(stage.options[attempt.module._picked], "uz" if Words.uz else "text"), economy.format_sum(price)]))


func _free() -> Dictionary:
	_close()
	_on_ground()
	_film_light(false)
	_tune(false)
	_drop_kept()
	if _folk:
		_folk.clear_bags()
		_folk.feast = false
	if _word: # вышел на чёрном экране с надписью
		_word.text = ""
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
	var last: Dictionary = _by_id[stage_id]
	var run := _free()
	_forget_checkpoint()
	var paid := 0
	var economy := game.sys("economy")
	var sum := int(facts.get("reward", data.reward)) + bonus
	if economy:
		paid = economy.chapter(data.id, sum)
	_screen_clear()
	_open_eyes()
	var hud := game.sys("hud")
	if hud and sum > 0:
		hud.done(title_of(data), paid if paid > 0 else sum)
	elif hud: # помог вместо победы: денег нет, но миссия пройдена
		hud.title(title_of(data), 6.0, Words.t("Миссия пройдена"))
	if data.has("after"):
		_remember_facts()
		if next_chapter().is_empty() and waiting().is_empty():
			_after(7.0, _to_be_continued)
	if modules.has("go_to"):
		var ending: Object = modules.go_to.new()
		if ending.has_method("finish"):
			ending.finish(game, run)
	_take_car(run)
	if _folk and data.id == "osh":
		_folk.party = PARTY
	_rest_home()
	_stand_up() # следующая миссия видна сразу
	_ended = run
	_ended.from = game.focus().global_position if game and game.focus() else Vector3.ZERO
	if "hero" in last.get("board", []) and own_car(): # сели и уезжают: игрок уже за рулём
		_after(0.1, func() -> void:
			var enter := game.sys("enter")
			if enter and own_car() and enter.car_of_player() == null:
				enter.put(own))
	elif run.get("crew"):
		for who: String in run.crew.members:
			run.crew.play(who, "wave")
	_after(STAND_AGAIN, _retire)


## машина миссии снова просто машина игрока. Чужую (пожарную, такси вместо купленной) не отдаём: своя ждёт или появится рядом
func _take_car(run: Dictionary) -> void:
	var cars: Object = run.get("cars")
	if cars == null or not cars.has_method("release"):
		return
	var car: Object = cars.get_car("taxi")
	cars.release("taxi")
	if car == null:
		return
	if cars.parked and is_instance_valid(cars.parked): # своё такси ждёт там, где его оставили; вернуться можно на этой же машине
		own = cars.parked
		cars.parked = null
		_left_car = car
		var hud := game.sys("hud")
		if hud:
			hud.toast(Words.t("Твоё такси ждёт там, где ты его оставил"), 4.0)
	elif own_car() == null and _is_mine(car):
		own = car
	elif car != own_car():
		_left_car = car
	if car.health <= 0.0: # вышел из миссии на разбитой
		car.repair()


## такая же, как текущая в гараже
func _is_mine(car: Object) -> bool:
	var garage := game.sys("garage")
	return garage == null or garage.list[garage.now].kind == car.kind


## пожарную убираем, когда игрок вышел и уехал; now: сразу, началась другая миссия
func _sweep(now := false) -> void:
	if _left_car == null:
		return
	if not is_instance_valid(_left_car):
		_left_car = null
		return
	var enter := game.sys("enter")
	if enter and enter.car_of_player() == _left_car:
		return
	if now or _left_car.global_position.distance_to(game.focus().global_position) > LEFT_FAR:
		game.sys("cars").remove(_left_car)
		_left_car = null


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
		if p[0] == "home":
			_home = node
			_rest_home()
			continue
		if _folk == null:
			_folk = Folk.new()
			_folk.game = game
			add_child(_folk)
		_folk.add(p[0] if p[0] != "stall" else str(p[3]) if p.size() > 3 and FOLK_GOODS.has(str(p[3])) else "osh", node)


## дом вне миссии: ещё не потушен, значит горит; потушен: в саже
func _rest_home() -> void:
	if _home:
		Props.burning(_home, not passed("fire"), passed("fire"))


## пожар идёт по-настоящему: огонь теперь ведёт этап
func fire_taken(won := false) -> void:
	if _home:
		Props.burning(_home, false, won)


## глав 2-6 ещё нет: честно говорим об этом
func _to_be_continued() -> void:
	var hud := game.sys("hud")
	if hud:
		hud.title("Продолжение следует", 6.0)


## что миссия велит запомнить (щенок, помощники): лежит в сохранении
func _remember_facts() -> void:
	var save := game.sys("save")
	if save == null:
		return
	var flags: Dictionary = save.take("story_flags", {})
	for key: String in facts.get("remember", []) + data.get("remember", []):
		flags[key] = true
	save.store("story_flags", flags)


## запомнила ли игра: "puppy", "helper_nilufar"...
func knows(flag: String) -> bool:
	var save := game.sys("save") if game else null
	return save != null and save.take("story_flags", {}).get(flag, false) == true


## люди и чужие машины прошлой главы: пешие снова живут сами, машины пропадают, когда их не видно.
## now: началась другая миссия, под чёрным экраном убираем всех
func _retire(now := false) -> void:
	var people := game.sys("people") if game else null
	var crew: Object = _ended.get("crew")
	var cars: Object = _ended.get("cars")
	if now or people == null or crew == null or cars == null:
		_clear_world(_ended)
		_ended = {}
		return
	var mine: Object = game.sys("enter").car_of_player() if game.sys("enter") else null
	for who: String in crew.members.keys():
		var id: int = crew.npc_id(who)
		var npc: Variant = people.get_npc(id) if id else null
		if npc == null:
			crew.members.erase(who)
			continue
		if npc.seat >= 0 and is_instance_valid(npc.ride):
			if cars.cars.values().any(func(c: Dictionary) -> bool: return is_same(c.car, npc.ride)): # уйдёт вместе со своей машиной
				continue
			if npc.ride == mine and (npc.ride.linear_velocity.length() > 1.0 or npc.ride.global_position.distance_to(_ended.from) < RIDE_OFF):
				continue
			var side := -1.0 if npc.ride.seats[npc.seat].pos.x < 0.0 else 1.0
			people.unseat(id, npc.ride.to_global(Vector3(side * (npc.ride.half.x + 0.7), -npc.ride.height, npc.ride.seats[npc.seat].pos.z)))
		crew.members.erase(who)
		Folk.let_go(game, id)
	for name_: String in cars.cars.keys():
		var car: Object = cars.get_car(name_)
		if car and people.watched(car.global_position) and car.global_position.distance_to(game.focus().global_position) < LEFT_FAR:
			continue
		for who: String in crew.members.keys():
			var npc: Variant = people.get_npc(crew.npc_id(who))
			if npc and car and npc.ride == car:
				crew.remove(who)
		cars.remove(name_)
	if crew.members.is_empty() and cars.cars.is_empty():
		_clear_world(_ended)
		_ended = {}
	else:
		_after(RETIRE_EVERY, _retire)


func _stand_up() -> void:
	if busy() or not modules.has("go_to"):
		return
	for chapter: Dictionary in chapters.values():
		if not opened(chapter) or _stands.any(func(s: Object) -> bool: return is_same(s.get("_data"), chapter)):
			continue
		_build_props(chapter)
		var module: Object = modules.go_to.new()
		if module.has_method("stand"):
			module.stand(self, chapter)
			if passed(chapter.id) and module.get("_crew"): # уже помог: человек живёт дальше, кружок остаётся для повтора
				module._crew.clear()
			_stands.append(module)


func _unstand() -> void:
	for s: Object in _stands:
		s.unstand()
	_stands.clear()


func _process(dt: float) -> void:
	if get_tree() and get_tree().paused:
		var menu := game.sys("menu")
		if menu and menu.mode != "" or game.sys("state").holds("map"):
			if _attempt.get("module") and _attempt.module.has_method("hold"):
				_attempt.module.hold(true)
			if _voice:
				_voice.stream_paused = true
			return
	step(dt)


func step(dt: float) -> void:
	if _voice:
		_voice.stream_paused = false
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
	_look += dt
	_clock += dt
	if _look > 1.0 and game and busy():
		_look = 0.0
		_step_pet()
		_watch_car(1.0)
	if _look > 1.0 and game and not busy():
		_look = 0.0
		_step_pet()
		_drop_stale()
		_sweep()
		_own_nearby()
		if _level() != _stood_at: # рейтинг вырос: открылась новая миссия
			_stood_at = _level()
			_stand_up()
	for s: Object in _stands.duplicate(): # въезд в кружок начинает миссию и убирает список
		if s in _stands and s.has_method("step"): # первый кружок мог начать миссию и убрать остальные
			s.step(dt)
	if game and game.is_ready and not busy() and game.focus():
		_look_invite()
	var module: Object = _attempt.get("module")
	if module and not _attempt.closed:
		_attempt.time += dt
		if module.has_method("step"):
			module.step(dt)


## брошенное такси: сначала зовём назад, потом провал с понятной причиной
func _watch_car(dt: float) -> void:
	var ctx: Object = _attempt.get("ctx")
	if ctx == null or _attempt.closed or ctx.stage.type not in DRIVES or ctx.cars == null or ctx.cars.get_car("taxi") == null or ctx.cars.player_in_taxi():
		_gone_for = 0.0
		return
	if ctx.cars.get_car("taxi").global_position.distance_to(game.focus().global_position) < LEFT_CAR:
		_gone_for = 0.0
		return
	if _gone_for == 0.0 and game.sys("hud"):
		game.sys("hud").toast(Words.f("Вернись к такси: ждём %d с", [int(LEFT_FOR)]), 5.0)
	_gone_for += dt
	if _gone_for >= LEFT_FOR:
		_gone_for = 0.0
		ctx.fail("left_car")


## игрок гуляет без миссии, значит в прошлый раз из неё вышли: «Продолжить» туда больше не ведёт
func _drop_stale() -> void:
	var menu := game.sys("menu")
	if not game.is_ready or menu == null or menu.mode != "":
		return
	var save := game.sys("save")
	var at: Variant = save.take("checkpoint", {}) if save else {}
	if at is Dictionary and not at.is_empty():
		_forget_checkpoint()


## щенок ездит в такси на месте рядом с водителем, а пока игрок дома без машины, ждёт у двери
func _step_pet() -> void:
	if not knows("puppy"):
		return
	var car := own_car() as Node3D
	var economy := game.sys("economy")
	var home: Vector3 = economy.home_spot() if economy and economy.has_method("home_spot") else Vector3.INF
	var me := game.focus()
	if me == null:
		return
	var at_home: bool = home != Vector3.INF and me.global_position.distance_to(home) < 40.0 and not (car and car.driver == "player")
	var to: Node = self if at_home else car
	if to == null:
		return
	if not is_instance_valid(_pet):
		_pet = Props.build("puppy")
		to.add_child(_pet)
	elif _pet.get_parent() != to:
		_pet.reparent(to, false)
	if at_home:
		_pet.global_position = home + Vector3(1.2, -1.0, 0.6)
		Props.wag(_pet, _clock * 3.0, 0.15)
		_pet.visible = true
		return
	var seat: int = Drive.seat_of(car, true)
	var people := game.sys("people")
	_pet.visible = seat >= 0 and not (people and people.seat_taken(car, seat))
	if seat >= 0:
		_pet.transform = Transform3D(Basis().scaled(Vector3.ONE * 0.5), car.seats[seat].pos - Vector3(0, 0.1, 0))

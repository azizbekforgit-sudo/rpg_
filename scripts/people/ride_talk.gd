extends Node
## Разговор с пассажиром такси (план 11, пункт 27): выбор ответа и оценка. Тексты: assets/data/ride_talks.json,
## разговоры по теме, приветствия и извинения (план 13): assets/data/ride_dialogs.json.
## passengers.gd только слушаем. Пока разговор идёт, его ворчание (удар, скорость, опоздание, болтовня)
## заменяют эти реплики с голосом: ride.said_at = INF. «Спасибо» и «больше не поеду» остаются его.

const Words := preload("res://scripts/game/words.gd")
const Talk := preload("res://scripts/people/npc_talk.gd")
const Sounds := preload("res://scripts/game/sounds.gd")
const Hud := preload("res://scripts/game/hud.gd")

# ===== что можно крутить =====
const FILE := "res://assets/data/ride_talks.json"
const SOUND := "res://assets/sounds/ride/%s_%d.ogg"
const DIALOGS := "res://assets/data/ride_dialogs.json"
const READY := "res://assets/sounds/ride/d_%s.ogg" ## записей пока нет: тогда только подпись
const THINK := 5.0 ## с на выбор
const START_IN := 1.0 ## с после посадки
const MIDDLE := 0.35 ## доля пути, где пассажир заводит тему
const LONG := 1500.0 ## м: поездка длиннее, и пассажир заводит вторую тему
const SECOND_AFTER := 20.0 ## с тишины перед ней
const TOPICS := ["topic", "topic2", "topic3"]
const GREETINGS := {polite = "hello", again = "again"} ## ключ фразы -> раздел добавки в ride_dialogs.json
const FRESH := 3 ## столько последних приветствий каждого не повторяются
const QUIET_NEAR := 100.0 ## м до места: новую тему уже не начинают
const GAP := 0.4 ## с между репликами
const HIT_FROM := 15.0 / 3.6 ## м/с, как в taxi.gd
const HIT_GAP := 1.5
const COMPLAIN_GAP := 4.0 ## с между жалобами голосом
const PROP_GAP := 3.0 ## с: сбитые предметы, не больше звезды за это время
const PROP_NEAR := 8.0 ## м от машины: значит, сбил игрок
const FAST := 110.0 / 3.6
const FAST_GAP := 20.0
const ROW := 38.0 ## высота строки выбора
const ROW_TOUCH := 44.0
const WIDE := 320.0
const EDGE := 20.0
const SIDE := 0.3 ## середина экрана между этой долей и 1 - она всегда свободна
const UNDER := 150.0 ## низ денег и звёзд, если hud его не говорит
const SLIDE := 0.25 ## с: блок выезжает и уезжает
const FLASH := 0.15 ## с: выбранная строка горит жёлтым
const DIGIT := 56 ## цифра отсчёта
const DIGIT_H := 64.0
const Touch := preload("res://scripts/game/touch.gd")
const YELLOW := Color(1.0, 0.77, 0.18)
# ==============================

## выбор: [подпись, слова героя (""= молчит), ответ пассажира]
const CHOICES := {
	start = [["Поздороваться", "polite", "polite"], ["Познакомиться", "meet", "meet"], ["Бросить: ну, куда?", "rude", "rude"], ["Молчать", "", "silent"]],
	middle = [["Поддержать", "support", "mid_support"], ["Пошутить", "joke", "mid_joke"], ["Давайте помолчим", "quiet", "mid_silent"]],
	end = [["Пожелать хорошего дня", "wish", "end_wish"], ["Попросить пять звёзд", "stars", "end_stars"], ["Молчать", "", "end_silent"]],
}
## что настроение любит: прибавка за ответ пассажиру (ключ его реплики). Чего нет, то 0
const LIKES := {
	chatty = {meet = 1, mid_support = 1, mid_joke = 1, mid_silent = -1},
	joker = {meet = 1, mid_joke = 1, mid_silent = -1},
	proud = {mid_support = 1, mid_silent = -1},
	sad = {mid_support = 1},
	quiet = {silent = 1, mid_silent = 1, end_silent = 1, mid_support = -1, mid_joke = -1},
}

static var _greeted := {} ## кто -> файлы последних приветствий; живёт до выхода из игры

var game: Game
var data := {}
var extra := {} ## ride_dialogs.json
var _list: Array = [] ## строки выбора на экране: [подпись, слова героя, ответ]
var _r := {} ## текущая (или только что законченная) поездка
var _queue: Array = [] ## [{at, who: "player"|"rider", key}] или готовая реплика [{at, who, line: {uz, ru}, file}]
var _clock := 0.0
var _busy_until := 0.0 ## пока звучит реплика
var _pick := "" ## какой выбор на экране
var _left := 0.0
var _age := 0.0 ## с как открыт выбор
var _out := {} ## уезжающий блок: {list, hit, t}
var _hit := -1 ## что нажали
var _voice: AudioStreamPlayer
var _ui: Control
var _car: Object = null
var _bothered := 0 ## звёзды за то, что пассажира задели ещё до посадки
var _last_topic := {} ## id клиента -> тема прошлой поездки с ним


func start() -> void:
	var got: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE)) if FileAccess.file_exists(FILE) else null
	data = got if got is Dictionary else {}
	var more: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIALOGS)) if FileAccess.file_exists(DIALOGS) else null
	extra = more if more is Dictionary else {}
	var crew := game.sys("passengers")
	if data.is_empty() or crew == null:
		return
	crew.seated.connect(_on_seated)
	crew.left.connect(_on_left)
	crew.ran_away.connect(_on_ran)
	crew.lost.connect(_on_lost)
	var people := game.sys("people")
	if people:
		people.stimulus.connect(_on_stimulus)
	var props := game.sys("props")
	if props:
		props.knocked.connect(_on_knocked)
	_voice = AudioStreamPlayer.new()
	add_child(_voice)
	var layer := CanvasLayer.new()
	layer.layer = 7
	add_child(layer)
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.draw.connect(_paint)
	layer.add_child(_ui)


# ---------- для других ----------

## идёт разговор (пассажир в машине)
func talking() -> bool:
	return not _r.is_empty() and not _r.done


## пассажира задели (толкнули, ударили) до посадки или в пути: столько звёзд уйдёт из оценки этой поездки
func bothered(stars: int) -> void:
	if talking():
		_r.bothered += stars
	else:
		_bothered += stars


## клиент говорит фразу call по телефону: голос и подпись; секунды, 0 если нет фразы
func phone_call(id: String) -> float:
	for p: Dictionary in data.get("passengers", []):
		if p.id == id and _voice != null:
			var sec := _say(id, _name(p), p.lines, "call")
			if sec > 0.0:
				_busy_until = _clock + sec + GAP
			return sec
	return 0.0


## машина на месте (зовёт taxi.gd): на пять звёзд сначала «great», потом выбор, что сказать на прощание.
## false: прощаться не с кем
func farewell() -> bool:
	if not talking():
		return false
	_close()
	_queue.clear()
	_r.ask = false
	_r.before = _r.stage
	_r.stage = "bye"
	if result().stars == 5:
		_queue.append({at = _clock, who = "rider", key = "great"})
	return true


## ещё прощаются
func parting() -> bool:
	return talking() and (_r.stage == "bye" or _pick != "" or not _queue.is_empty() or _clock < _busy_until)


## отъехал, не попрощавшись: поездка продолжается
func stay() -> void:
	if not talking() or not _r.has("before"):
		return
	_close()
	_queue.clear()
	_r.stage = _r.before


## миссия посреди поездки: разговор прервать
func hush() -> void:
	if _voice:
		_voice.stop()
	_busy_until = _clock
	if not talking():
		return
	_close()
	_queue.clear()
	_r.ask = false
	if _r.stage not in ["bye", "done"]:
		_r.before = _r.stage
	_r.stage = "done"


## кто сидит; звать, только пока talking()
func rider_id() -> String:
	return str(_r.p.id)


func rider_name() -> String:
	return _name(_r.p)


func has_sorry(mission: String) -> bool:
	return extra.get("sorry", {}).get("player", {}).has(mission)


func has_reply(who: String) -> bool:
	return extra.get("sorry", {}).has(who)


## случайная реплика извинения; mine: из sorry.player (по миссии), иначе раздел sorry. Секунды, 0 если нет
func sorry_say(part: String, speaker: String, mine: bool) -> float:
	var all: Dictionary = extra.get("sorry", {})
	var lines: Array = all.get("player", {}).get(part, []) if mine else all.get(part, [])
	if lines.is_empty() or _voice == null:
		return 0.0
	var n := randi() % lines.size()
	return _say_ready(speaker, lines[n], "sorry_%s_%d" % [part, n + 1])


## {passenger, name, stars, reason, comment: [ru, uz]}; {} если разговора не было
func result() -> Dictionary:
	if _r.is_empty():
		return {}
	var talk := -2 if _r.rude else clampi(_r.talk, -2, 1)
	var stars := clampi(5 - _r.hits * (2 if _r.kind == "drunk" else 1) - _r.person * 2 - _r.things - _r.bothered - (1 if _r.late else 0) - (1 if _r.fast > 0 else 0) - (1 if _r.fast >= 3 else 0) + talk, 1, 5)
	var reason := _reason(talk)
	if _r.comment.get("reason", "") != reason:
		var list: Array = data.comments[reason]
		var c: Dictionary = list.pick_random()
		_r.comment = {reason = reason, text = [c.ru, c.uz]}
	return {passenger = _r.p.id, name = _name(_r.p), stars = stars, reason = reason, comment = _r.comment.text}


func _reason(talk: int) -> String:
	if _r.rude:
		return "rude"
	if _r.hits > 0 or _r.person > 0 or _r.things > 0 or _r.bothered > 0:
		return "hit"
	if _r.late:
		return "late"
	if _r.fast > 0:
		return "fast"
	if talk < 0:
		return "much" if _r.p.mood == "quiet" else "little"
	if talk > 0:
		if _r.p.mood == "quiet":
			return "calm"
		return "fun" if _r.joked else "friendly"
	return "calm" if _r.p.mood == "quiet" else "quick"


# ---------- события поездки ----------

func _on_seated(id: int) -> void:
	_end()
	_r = {}
	var early := _bothered
	_bothered = 0
	var crew := game.sys("passengers")
	var ride: Variant = crew.get("_rides").get(id)
	var npc: Variant = game.sys("people").get_npc(id)
	if ride == null or npc == null or ride.kind == "follow": # за той машиной не до разговоров
		return
	var who := _ordered(id)
	var p := _passenger(who, npc)
	var clients := game.sys("clients")
	var known: bool = not who.is_empty() and p.get("id") == who and clients != null and clients.has_method("level") and clients.level(who) >= 1
	if p.is_empty():
		return
	ride.chat = INF
	ride.said_at = INF
	_r = {id = id, p = p, kind = ride.kind, talk = 0, rude = false, joked = false, hits = 0, person = 0, fast = 0, late = false,
		done = false, comment = {}, stage = "start", at = _clock + START_IN, second = true, quiet_from = -1.0, total = 0.0, hit_at = -INF, fast_at = -INF,
		things = 0, bothered = early, thing_at = -INF, complain_at = -INF, complaints = 0,
		known = known, topic = "topic"}
	if known:
		_r.topic = next_topic(clients.rides(who), _last_topic.get(who, "topic3"))
	elif clients and clients.has_method("rides"):
		_r.topic = stranger_topic(clients.rides(str(p.id)))
	_car = ride.car
	if _car:
		_car.crashed.connect(_on_crash)


## заказ с именем: кто именно должен сесть; "" кто угодно
func _ordered(id: int) -> String:
	var taxi := game.sys("taxi")
	return str(taxi.order.get("who", "")) if taxi and taxi.get("_id") == id else ""


## человек из ride_talks.json: по имени из заказа, иначе по модели
func _passenger(who: String, npc: Variant) -> Dictionary:
	for q: Dictionary in data.get("passengers", []):
		if q.id == who:
			return q
	return persona(data.get("passengers", []), npc.model, npc.stat)


## с этим пассажиром поздороваемся здесь: тогда passengers.gd при посадке молчит
func greets(id: int) -> bool:
	var crew := game.sys("passengers")
	if data.is_empty() or crew == null:
		return false
	var ride: Variant = crew.get("_rides").get(id)
	var npc: Variant = game.sys("people").get_npc(id)
	return ride != null and npc != null and ride.kind != "follow" and not _passenger(_ordered(id), npc).is_empty()


## тема знакомого по числу прошлых поездок: дальше случайно, но не та же, что в прошлый раз
static func next_topic(rides: int, last: String) -> String:
	if rides <= 2:
		return "topic2" if rides <= 1 else "topic3"
	return TOPICS.filter(func(k: String) -> bool: return k != last).pick_random()


## тема незнакомого по числу поездок с ним: по очереди, дальше случайно
static func stranger_topic(rides: int) -> String:
	return TOPICS[rides] if rides < TOPICS.size() else TOPICS.pick_random()


## пассажир по номеру модели; чужая модель: того же пола и возраста
static func persona(list: Array, model: int, stat: String) -> Dictionary:
	for p: Dictionary in list:
		if p.models.any(func(m: Variant) -> bool: return int(m) == model):
			return p
	var sex := Sounds.sex(model)
	var voices: Array = Sounds.VOICES[("old_" + sex) if stat == "old" else sex]
	var fit := list.filter(func(p: Dictionary) -> bool: return p.voice in voices)
	return {} if fit.is_empty() else fit[model % fit.size()]


func _on_left(id: int) -> void:
	if not talking() or id != _r.id:
		return
	_end()


func _on_ran(id: int) -> void:
	if talking() and id == _r.id:
		_end()


func _on_lost(id: int) -> void:
	if not _r.is_empty() and id == _r.id:
		_end()
		_queue.clear()
		_r = {}


## разговор кончен, данные остаются для result()
func _end() -> void:
	if is_instance_valid(_car) and _car.crashed.is_connected(_on_crash):
		_car.crashed.disconnect(_on_crash)
	_car = null
	_queue.clear()
	_close()
	if not _r.is_empty():
		_r.done = true


func _on_crash(_who: Object, _other: Object, _zone: String, dv: float) -> void:
	if not talking() or dv < HIT_FROM or _clock - _r.hit_at < HIT_GAP:
		return
	_r.hit_at = _clock
	_r.hits += 1
	_complain()


func _on_stimulus(kind: String, _pos: Vector3, got: Dictionary) -> void:
	if talking() and kind == "carHit" and got.get("source", {}).get("kind") == "player":
		_r.person += 1
		_complain()


## предмет не говорит, кто его сбил: считаем только рядом с нашей машиной на ходу
func _on_knocked(_kind: String, pos: Vector3, _kg: float, _speed: float) -> void:
	if not talking() or not is_instance_valid(_car) or _clock - _r.thing_at < PROP_GAP:
		return
	if _car.linear_velocity.length() < 1.0 or _car.global_position.distance_to(pos) > PROP_NEAR:
		return
	_r.thing_at = _clock
	_r.things += 1
	_complain()


## жалоба голосом: hit, hit2, по очереди; не чаще раза в COMPLAIN_GAP
func _complain() -> void:
	if _clock - _r.complain_at < COMPLAIN_GAP:
		return
	_r.complain_at = _clock
	_interrupt("hit" if _r.complaints % 2 == 0 else "hit2")
	_r.complaints += 1


## выбор убирается, очередь реплик тоже: пассажир сразу говорит своё. Это не минус
func _interrupt(key: String) -> void:
	_close()
	_queue.clear()
	_voice.stop()
	_busy_until = _clock
	_r.ask = false
	_queue.append({at = _clock, who = "rider", key = key})


# ---------- ход ----------

func _physics_process(dt: float) -> void:
	_clock += dt
	if _ui == null or not game.is_ready:
		return
	_age += dt
	if not _out.is_empty():
		_out.t += dt
		if _out.t >= FLASH + SLIDE:
			_out = {}
		_ui.queue_redraw()
	if _bothered > 0: # заказ сорвался до посадки: на следующего не переносим
		var taxi := game.sys("taxi")
		if taxi == null or taxi.state in ["off", "line", "done"]:
			_bothered = 0
	if not _queue.is_empty() and _clock >= _queue[0].at and _clock >= _busy_until:
		_speak(_queue.pop_front())
	if talking():
		_ride(dt)


func _ride(dt: float) -> void:
	var crew := game.sys("passengers")
	if not crew.get("_rides").has(_r.id) or not is_instance_valid(_car): # заказ сняли без сигнала
		_on_lost(_r.id)
		return
	var taxi := game.sys("taxi")
	if taxi == null or taxi.state not in ["drive", "bye"]:
		return
	_r.late = _r.late or bool(taxi.get("_late"))
	if _r.late and not _r.get("late_said", false):
		_r.late_said = true
		_queue.append({at = _clock, who = "rider", key = "late"}) # разговор не прерывает
	if _r.kind != "hurry" and _car.linear_velocity.length() > FAST and _clock - _r.fast_at >= FAST_GAP:
		_r.fast_at = _clock
		_r.fast += 1
		_queue.append({at = _clock, who = "rider", key = "fast"})
	var wanted := game.sys("wanted")
	if wanted and wanted.stars > 0: # погоня: не до разговоров
		_close()
		_r.ask = false
		if _r.stage == "bye":
			_r.stage = "done"
		_queue = _queue.filter(func(q: Dictionary) -> bool: return not q.has("line")) # остаток разговора снять
		return
	var to: Vector3 = taxi.order.to.stop
	var far := Vector2(_car.global_position.x - to.x, _car.global_position.z - to.z).length()
	_r.total = maxf(_r.total, far)
	if _pick != "":
		var state := game.sys("state")
		if state == null or state.playing():
			_left -= dt
		_ui.queue_redraw()
		if _left <= 0.0:
			choose(-1)
		return
	if not _queue.is_empty() or _clock < _busy_until:
		return
	if _r.stage == "bye":
		_r.stage = "done"
		_open("end")
	elif _r.stage == "start" and _clock >= _r.at:
		_r.stage = "middle"
		if _r.known: # знакомый здоровается сам, выбирать нечего
			_queue.append({at = _clock, who = "rider", key = "again"})
		else:
			_open("start")
	elif _r.stage == "middle" and far >= QUIET_NEAR and _r.total > 0.0 and 1.0 - far / _r.total >= MIDDLE:
		_r.stage = "wait"
		_queue.append({at = _clock, who = "rider", key = _r.topic})
		if _r.known:
			_last_topic[_r.p.id] = _r.topic
		_r.ask = true
	elif _r.stage == "wait" and _r.get("ask", false) and _clock >= _r.at:
		_r.ask = false
		_open("middle")
	elif _r.stage == "wait" and not _r.ask and _r.second and float(taxi.order.get("ride", 0.0)) > LONG:
		if _r.quiet_from < 0.0:
			_r.quiet_from = _clock
		elif _clock - _r.quiet_from >= SECOND_AFTER and far >= QUIET_NEAR:
			_second_topic()


## долгая поездка: ещё одна тема, не та, что уже была
func _second_topic() -> void:
	_r.second = false
	var fit := TOPICS.filter(func(k: String) -> bool: return k != _r.topic and _r.p.lines.any(func(l: Dictionary) -> bool: return l.key == k))
	if fit.is_empty():
		return
	_r.topic = fit.pick_random()
	_queue.append({at = _clock, who = "rider", key = _r.topic})
	_r.ask = true
	_r.at = _clock


## разговор по нынешней теме из ride_dialogs.json: {support, joke}; {} нет
func _topic_talk() -> Dictionary:
	var got: Dictionary = extra.get("topics", {}).get(_r.p.id, {}).get(_r.topic, {})
	return got if got.has("support") and got.has("joke") else {}


## строки выбора; в середине поездки подписи по теме пассажира
func _choices(what: String) -> Array:
	var talk := _topic_talk() if what == "middle" else {}
	if talk.is_empty():
		return CHOICES[what]
	var label := func(kind: String) -> String: return Talk.clean(talk[kind].label["uz" if Words.uz else "ru"])
	return [[label.call("support"), "support", "mid_support"], [label.call("joke"), "joke", "mid_joke"], CHOICES.middle[2]]


func _open(what: String) -> void:
	_pick = what
	_list = _choices(what)
	_left = THINK
	_age = 0.0
	_out = {}
	_ui.queue_redraw()


func _close() -> void:
	if _pick == "":
		return
	_out = {list = _list, hit = _hit, t = 0.0}
	_hit = -1
	_pick = ""
	_ui.queue_redraw()


## -1: не выбрал, это молчание (в середине «помолчим», только без слов)
func choose(i: int) -> void:
	if _pick == "":
		return
	var what := _pick
	var c: Array = _list[i if i >= 0 else _list.size() - 1]
	var hero: String = c[1] if i >= 0 else ""
	var reply: String = c[2]
	_hit = i
	_close()
	_r.talk += int(LIKES.get(_r.p.mood, {}).get(reply, 0))
	_r.rude = _r.rude or reply == "rude"
	_r.joked = _r.joked or reply == "mid_joke"
	if reply == "end_stars":
		_r.talk += 1 if _r.talk >= 0 and not _r.rude and _r.hits == 0 and _r.things == 0 and _r.fast == 0 and not _r.late else -1
	var talk := _topic_talk() if what == "middle" and hero in ["support", "joke"] else {}
	if not talk.is_empty(): # весь разговор по теме, по реплике
		var say: Array = talk[hero].say
		for n in say.size():
			_queue.append({at = _clock, who = say[n].who, line = say[n], file = "%s_%s_%s_%d" % [_r.p.id, _r.topic, hero, n + 1]})
		return
	if hero != "":
		_queue.append({at = _clock, who = "player", key = hero})
	_queue.append({at = _clock + GAP, who = "rider", key = reply})


# ---------- голос и подпись ----------

func _speak(q: Dictionary) -> void:
	if _r.is_empty():
		return
	var hero: bool = q.who == "player"
	var speaker: String = "player" if hero else _name(_r.p)
	var owner: String = "player" if hero else str(_r.p.id)
	var lines: Array = [] if q.has("line") else (data.player if hero else _r.p.lines)
	var sec := 0.0
	if q.has("line"):
		sec = _say_ready(speaker, q.line, q.file)
	elif GREETINGS.has(q.key):
		sec = _greet(owner, speaker, lines, q.key)
	else:
		sec = _say(owner, speaker, lines, q.key)
	if sec > 0.0:
		_busy_until = _clock + sec + GAP


static func _name(p: Dictionary) -> String:
	return p.name.uz if Words.uz else p.name.ru


## голос и подпись одной фразы с этим ключом; секунды, 0 если такой нет
func _say(owner: String, speaker: String, lines: Array, key: String) -> float:
	var fit := range(lines.size()).filter(func(i: int) -> bool: return lines[i].key == key)
	if fit.is_empty():
		return 0.0
	var n: int = fit.pick_random()
	return _voiced(speaker, lines[n], SOUND % [owner, n + 1])


## приветствие из старых фраз и новых вместе, без трёх последних
func _greet(owner: String, speaker: String, lines: Array, key: String) -> float:
	var pool: Array = [] ## [реплика, файл]
	for i in lines.size():
		if lines[i].key == key:
			pool.append([lines[i], SOUND % [owner, i + 1]])
	var section: String = GREETINGS[key]
	var more: Array = extra.get(section, {}).get(owner, [])
	for i in more.size():
		pool.append([more[i], READY % ("%s_%s_%d" % [owner, section, i + 1])])
	if pool.is_empty():
		return 0.0
	var last: Array = _greeted.get_or_add(owner, [])
	var fit := pool.filter(func(e: Array) -> bool: return e[1] not in last)
	var pick: Array = (pool if fit.is_empty() else fit).pick_random()
	last.append(pick[1])
	if last.size() > FRESH:
		last.pop_front()
	return _voiced(speaker, pick[0], pick[1])


## готовая реплика {uz, ru} из ride_dialogs.json; file без «d_» и расширения
func _say_ready(speaker: String, line: Dictionary, file: String) -> float:
	return _voiced(speaker, line, READY % file)


## голос (если записан), подпись и тише радио; сколько секунд звучит
func _voiced(speaker: String, line: Dictionary, path: String) -> float:
	var text: String = Talk.clean(line.uz if Words.uz else line.ru)
	var sec := Hud.say_time(text)
	_voice.stop()
	if ResourceLoader.exists(path):
		var stream: AudioStream = load(path)
		_voice.stream = stream
		if AudioServer.get_bus_index(&"Voice") >= 0:
			_voice.bus = &"Voice"
		_voice.play()
		sec = maxf(sec, stream.get_length())
	var hud := game.sys("hud")
	if hud:
		hud.say(speaker, text, sec)
	var radio := game.sys("radio")
	if radio:
		radio.set("_talk", sec) # радио тише, пока говорят
	return sec


# ---------- выбор на экране ----------

func _shown() -> bool:
	var state := game.sys("state")
	return _pick != "" and (state == null or state.playing())


func _phone_layout() -> bool:
	var touch := game.sys("touch")
	return Hud.phone_layout(game.quality, touch != null and touch.on)


## на телефоне рисуем в тех же dp, что и hud
func _scale() -> float:
	return Touch.dp_scale(_ui.size) if _phone_layout() else 1.0


## где стоят строки n вариантов (dp). На телефоне в две колонки: ниже кнопки езды
func _rects(n: int) -> Array:
	var s := _scale()
	var v := _ui.size / s
	var phone := _phone_layout()
	var row := ROW_TOUCH if phone else ROW
	var cols := 2 if phone else 1
	var width := minf(WIDE, v.x * SIDE - EDGE)
	var right := v.x - EDGE
	var held := game.sys("phone")
	if held and held.opened(): # левее телефона, а не влезает: по левую сторону от середины
		right = minf(right, held.rect().position.x / s - 10.0)
		if right - width < v.x * (1.0 - SIDE):
			right = v.x * SIDE
	var hud := game.sys("hud")
	var under: Variant = hud.get("status_bottom") if hud else null
	var top: float = (under if under is float else (0.0 if phone else UNDER)) + 6.0
	if phone:
		top = maxf(top, Hud.map_rect(v, true).end.y + 8.0)
	var cell := (width - (cols - 1) * 4.0) / cols
	return range(n).map(func(i: int) -> Rect2:
		return Rect2(right - width + (i % cols) * (cell + 4.0), top + floorf(i / float(cols)) * (row + 4.0), cell, row))


## весь блок с цифрой (в координатах hud): под ним ставить карточку заказа. Пустой: выбора нет
func choice_rect() -> Rect2:
	if not _shown():
		return Rect2()
	var rects := _rects(_list.size())
	var box: Rect2 = rects[0]
	for r: Rect2 in rects:
		box = box.merge(r)
	return box.grow_individual(0, 0, 0, 10.0 + DIGIT_H)


func _paint() -> void:
	var state := game.sys("state")
	if state and not state.playing() or _pick == "" and _out.is_empty():
		return
	var s := _scale()
	var list: Array = _list if _pick != "" else _out.list
	var rects := _rects(list.size())
	var k := clampf(_age / SLIDE, 0.0, 1.0) if _pick != "" else 1.0 - clampf((_out.t - FLASH) / SLIDE, 0.0, 1.0)
	var away: float = (1.0 - ease(k, 0.4)) * (_ui.size.x / s - rects[0].position.x)
	_ui.draw_set_transform(Vector2(away * s, 0), 0.0, Vector2(s, s))
	var font := ThemeDB.fallback_font
	var bottom := 0.0
	for i in list.size():
		var box: Rect2 = rects[i]
		bottom = maxf(bottom, box.end.y)
		var lit: bool = _pick == "" and _out.hit == i
		_ui.draw_rect(box, YELLOW if lit else Color(0.055, 0.067, 0.086, 0.88))
		var at := box.position + Vector2(10, box.size.y / 2.0 + 6.0)
		var text := Words.t(list[i][0])
		var fs := 17
		while fs > 9 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > box.size.x - 36.0:
			fs -= 1
		_ui.draw_string(font, at, str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color.BLACK if lit else YELLOW)
		_ui.draw_string(font, at + Vector2(18, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.BLACK if lit else Color.WHITE)
	if _pick == "":
		return
	var right: float = rects[1].end.x if _phone_layout() else rects[0].end.x
	var left: float = rects[0].position.x
	_ui.draw_rect(Rect2(left, bottom + 4.0, (right - left) * clampf(_left / THINK, 0.0, 1.0), 4.0), YELLOW)
	var middle := Vector2(right - 40.0 + away, bottom + 10.0 + DIGIT_H / 2.0)
	var n := ceili(_left)
	var since := n - _left # с как появилась эта цифра
	if n < int(THINK) and since < 0.4: # прошлая улетает вверх и тает
		var q := since / 0.4
		_digit(n + 1, middle - Vector2(0, 40.0 * q), 1.0 - 0.6 * q, 1.0 - q, s)
	if n >= 1:
		var q := clampf(since / 0.3, 0.0, 1.0)
		var grow := 1.0 + 2.7 * pow(q - 1.0, 3) + 1.7 * pow(q - 1.0, 2) # с отскоком
		_digit(n, middle, grow, 1.0, s)
	_ui.draw_set_transform(Vector2.ZERO)


func _digit(n: int, middle: Vector2, grow: float, alpha: float, s: float) -> void:
	if grow <= 0.01:
		return
	var font := ThemeDB.fallback_font
	var text := str(n)
	var at := Vector2(-font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, DIGIT).x / 2.0, DIGIT * 0.36)
	_ui.draw_set_transform(middle * s, 0.0, Vector2(s, s) * grow)
	_ui.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, DIGIT, 8, Color(0, 0, 0, 0.7 * alpha))
	_ui.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, DIGIT, Color(Color(1.0, 0.25, 0.2) if n <= 2 else Color.WHITE, alpha))


## цифры и палец раньше всех: оружие и камера их не получат. Мышь только когда виден курсор
func _input(event: InputEvent) -> void:
	if _ui == null or not _shown():
		return
	var i := -1
	var held := game.sys("phone")
	var cursor: bool = held != null and held.opened() or Input.mouse_mode == Input.MOUSE_MODE_VISIBLE
	if event is InputEventKey and event.pressed and not event.echo:
		i = event.physical_keycode - KEY_1
	elif event is InputEventScreenTouch and event.pressed or cursor and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and event.device != InputEvent.DEVICE_ID_EMULATION:
		var rects := _rects(_list.size())
		for k in rects.size():
			if rects[k].has_point(event.position / _scale()):
				i = k
	if i >= 0 and i < _list.size():
		get_viewport().set_input_as_handled()
		choose(i)

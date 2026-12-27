extends Node
## Разговор с пассажиром такси (план 11, пункт 27): выбор ответа и оценка. Тексты: assets/data/ride_talks.json.
## passengers.gd только слушаем. Пока разговор идёт, его ворчание (удар, скорость, опоздание, болтовня)
## заменяют эти реплики с голосом: ride.said_at = INF. «Спасибо» и «больше не поеду» остаются его.

const Words := preload("res://scripts/game/words.gd")
const Talk := preload("res://scripts/people/npc_talk.gd")
const Sounds := preload("res://scripts/game/sounds.gd")
const Hud := preload("res://scripts/game/hud.gd")

# ===== что можно крутить =====
const FILE := "res://assets/data/ride_talks.json"
const SOUND := "res://assets/sounds/ride/%s_%d.ogg"
const THINK := 5.0 ## с на выбор
const START_IN := 1.0 ## с после посадки
const MIDDLE := 0.35 ## доля пути, где пассажир заводит тему
const AGAIN := 15.0 ## с: поддержал, ещё один круг
const END_NEAR := 100.0 ## м до места
const GAP := 0.4 ## с между репликами
const HIT_FROM := 15.0 / 3.6 ## м/с, как в taxi.gd
const HIT_GAP := 1.5
const COMPLAIN_GAP := 4.0 ## с между жалобами голосом
const PROP_GAP := 3.0 ## с: сбитые предметы, не больше звезды за это время
const PROP_NEAR := 8.0 ## м от машины: значит, сбил игрок
const FAST := 110.0 / 3.6
const FAST_GAP := 20.0
const ROW := 46.0 ## высота строки выбора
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

var game: Game
var data := {}
var _r := {} ## текущая (или только что законченная) поездка
var _queue: Array = [] ## [{at, who: "player"|"rider", key}]
var _clock := 0.0
var _busy_until := 0.0 ## пока звучит реплика
var _pick := "" ## какой выбор на экране
var _left := 0.0
var _voice: AudioStreamPlayer
var _ui: Control
var _car: Object = null
var _bothered := 0 ## звёзды за то, что пассажира задели ещё до посадки


func start() -> void:
	var got: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE)) if FileAccess.file_exists(FILE) else null
	data = got if got is Dictionary else {}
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


## {passenger, name, stars, reason, comment: [ru, uz]}; {} если разговора не было
func result() -> Dictionary:
	if _r.is_empty():
		return {}
	var talk := -2 if _r.rude else clampi(_r.talk, -2, 1)
	var stars := clampi(5 - _r.hits * (2 if _r.kind == "drunk" else 1) - _r.person * 2 - _r.things - _r.bothered - (1 if _r.late else 0) + talk, 1, 5)
	var reason := _reason(talk)
	if _r.comment.get("reason", "") != reason:
		var list: Array = data.comments[reason]
		var c: Dictionary = list.pick_random()
		_r.comment = {reason = reason, text = [c.ru, c.uz]}
	return {passenger = _r.p.id, name = _r.p.name.uz if Words.uz else _r.p.name.ru, stars = stars, reason = reason, comment = _r.comment.text}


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
	var p := persona(data.passengers, npc.model, npc.stat)
	if p.is_empty():
		return
	ride.chat = INF
	ride.said_at = INF
	_r = {id = id, p = p, kind = ride.kind, talk = 0, rude = false, joked = false, hits = 0, person = 0, fast = 0, late = false,
		done = false, comment = {}, stage = "start", at = _clock + START_IN, again = false, total = 0.0, hit_at = -INF, fast_at = -INF,
		things = 0, bothered = early, thing_at = -INF, complain_at = -INF, complaints = 0}
	_car = ride.car
	if _car:
		_car.crashed.connect(_on_crash)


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
	if result().stars == 5:
		_queue.append({at = _clock, who = "rider", key = "great"})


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
	if taxi == null or taxi.state != "drive":
		return
	_r.late = _r.late or bool(taxi.get("_late"))
	if _r.late and not _r.get("late_said", false):
		_r.late_said = true
		_queue.append({at = _clock, who = "rider", key = "late"}) # разговор не прерывает
	if _car.linear_velocity.length() > FAST and _clock - _r.fast_at >= FAST_GAP:
		_r.fast_at = _clock
		_r.fast += 1
		_queue.append({at = _clock, who = "rider", key = "fast"})
	var wanted := game.sys("wanted")
	if wanted and wanted.stars > 0: # погоня: не до разговоров
		_close()
		_r.ask = false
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
	if far < END_NEAR and _r.stage in ["start", "middle", "wait"]:
		_r.stage = "done"
		_open("end")
	elif _r.stage == "start" and _clock >= _r.at:
		_r.stage = "middle"
		_open("start")
	elif _r.stage == "middle" and _r.total > 0.0 and 1.0 - far / _r.total >= MIDDLE:
		_r.stage = "wait"
		_queue.append({at = _clock, who = "rider", key = "topic"})
		_r.ask = true
	elif _r.stage == "wait" and _r.get("ask", false) and _clock >= _r.at:
		_r.ask = false
		_open("middle")


func _open(what: String) -> void:
	_pick = what
	_left = THINK
	_ui.queue_redraw()


func _close() -> void:
	if _pick == "":
		return
	_pick = ""
	_ui.queue_redraw()


## -1: не выбрал, это молчание (в середине «помолчим», только без слов)
func choose(i: int) -> void:
	if _pick == "":
		return
	var list: Array = CHOICES[_pick]
	var what := _pick
	var c: Array = list[i if i >= 0 else list.size() - 1]
	var hero: String = c[1] if i >= 0 else ""
	var reply: String = c[2]
	_close()
	_r.talk += int(LIKES.get(_r.p.mood, {}).get(reply, 0))
	_r.rude = _r.rude or reply == "rude"
	_r.joked = _r.joked or reply == "mid_joke"
	if reply == "end_stars":
		_r.talk += 1 if _r.talk >= 0 and not _r.rude and _r.hits == 0 and _r.things == 0 and not _r.late else -1
	if hero != "":
		_queue.append({at = _clock, who = "player", key = hero})
	_queue.append({at = _clock + GAP, who = "rider", key = reply})
	if what == "middle" and reply == "mid_support" and not _r.again: # ещё один такой же круг
		_r.again = true
		_r.ask = true
		_r.at = _clock + AGAIN


# ---------- голос и подпись ----------

func _speak(q: Dictionary) -> void:
	if _r.is_empty():
		return
	var owner := "player" if q.who == "player" else str(_r.p.id)
	var lines: Array = data.player if q.who == "player" else _r.p.lines
	var fit := range(lines.size()).filter(func(i: int) -> bool: return lines[i].key == q.key)
	if fit.is_empty():
		return
	var n: int = fit.pick_random()
	var line: Dictionary = lines[n]
	var text: String = Talk.clean(line.uz) if Words.uz else line.ru
	var sec := Hud.say_time(text)
	var path := SOUND % [owner, n + 1]
	if ResourceLoader.exists(path):
		var stream: AudioStream = load(path)
		_voice.stream = stream
		if AudioServer.get_bus_index(&"Voice") >= 0:
			_voice.bus = &"Voice"
		_voice.play()
		sec = maxf(sec, stream.get_length())
	_busy_until = _clock + sec + GAP
	var hud := game.sys("hud")
	if hud:
		hud.say("player" if q.who == "player" else (_r.p.name.uz if Words.uz else _r.p.name.ru), text, sec)
	var radio := game.sys("radio")
	if radio:
		radio.set("_talk", sec) # радио тише, пока говорят


# ---------- выбор на экране ----------

func _shown() -> bool:
	var state := game.sys("state")
	return _pick != "" and (state == null or state.playing())


func _rects() -> Array:
	var v := _ui.size
	var n: int = CHOICES[_pick].size()
	var width := minf(400.0, v.x - 32.0)
	var top := maxf(96.0, v.y * 0.66 - n * (ROW + 6.0))
	return range(n).map(func(i: int) -> Rect2: return Rect2((v.x - width) / 2.0, top + i * (ROW + 6.0), width, ROW))


func _paint() -> void:
	if not _shown():
		return
	var font := ThemeDB.fallback_font
	var list: Array = CHOICES[_pick]
	var rects := _rects()
	for i in list.size():
		var box: Rect2 = rects[i]
		_ui.draw_rect(box, Color(0.055, 0.067, 0.086, 0.88))
		var at := box.position + Vector2(16, box.size.y / 2.0 + 6.0)
		_ui.draw_string(font, at, str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1.0, 0.77, 0.18))
		_ui.draw_string(font, at + Vector2(28, 0), Words.t(list[i][0]), HORIZONTAL_ALIGNMENT_LEFT, box.size.x - 52.0, 18, Color.WHITE)
	var last: Rect2 = rects[-1]
	_ui.draw_rect(Rect2(last.position.x, last.end.y + 6.0, last.size.x * clampf(_left / THINK, 0.0, 1.0), 4.0), Color(1.0, 0.77, 0.18))


## цифры и палец раньше всех: оружие и камера их не получат
func _input(event: InputEvent) -> void:
	if _ui == null or not _shown():
		return
	var i := -1
	if event is InputEventKey and event.pressed and not event.echo:
		i = event.physical_keycode - KEY_1
	elif event is InputEventScreenTouch and event.pressed or event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and event.device != InputEvent.DEVICE_ID_EMULATION:
		var rects := _rects()
		for k in rects.size():
			if rects[k].has_point(event.position):
				i = k
	if i >= 0 and i < CHOICES[_pick].size():
		get_viewport().set_input_as_handled()
		choose(i)

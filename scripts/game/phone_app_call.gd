extends RefCounted
## «Телефон»: семья и друзья. Гудки 2–4 с, потом один из трёх голосовых ответов. Нет файла: «Не отвечает».
## Файлы: assets/sounds/phone/<id>_<1..3>.ogg. Подписи ответов (если есть): assets/data/ride_talks.json, family.<id>.lines. id как там: mom, dad, brother, friends.

const Words := preload("res://scripts/game/words.gd")
const TITLE := "Телефон"
const COLOR := Color(0.18, 0.62, 0.32)
const WHO := [["mom", "Мама"], ["dad", "Папа"], ["brother", "Мелкий"], ["friends", "Друзья"]]
const DIR := "res://assets/sounds/phone/"
const TALKS := "res://assets/data/ride_talks.json"
const NO_ANSWER := 2.5 ## с на экране «Не отвечает» и отбой
const AFTER := 0.8

var _who := "" ## кому звоним; "": список
var _name := ""
var _state := "" ## ring, talk, none
var _left := 0.0
var _text := ""
var _voice: AudioStreamPlayer
var _last := {} ## кому -> номер прошлого ответа: два раза подряд не повторяется


func icon(c: Control) -> void:
	c.draw_arc(Vector2(65, 65), 30.0, deg_to_rad(20), deg_to_rad(160), 16, Color.WHITE, 14.0, true)
	for x: float in [37.0, 93.0]:
		c.draw_circle(Vector2(x, 72), 12.0, Color.WHITE)


func badge(_phone: Node) -> int:
	return 0


func build(phone: Node, box: VBoxContainer) -> void:
	if _who == "":
		for row: Array in WHO:
			box.add_child(phone.button(Words.t(row[1]), _call.bind(phone, row[0], row[1])))
		return
	phone.label(box, Words.t(_name), 40, Color.WHITE, true)
	var state: String = {ring = "Гудки…", talk = "Разговор", none = "Не отвечает"}[_state]
	phone.label(box, Words.t(state), 24, Color(0.66, 0.70, 0.78), true)
	if _text != "":
		phone.label(phone.card(box), _text, 22)
	box.add_child(phone.button(Words.t("Отбой"), _hang.bind(phone), Color(0.78, 0.2, 0.2)))


func _call(phone: Node, who: String, name_: String) -> void:
	_who = who
	_name = name_
	_state = "ring"
	_text = ""
	_left = randf_range(2.0, 4.0)
	phone.sound("phone_dial") # 4 с гудков
	phone.refresh()


func _hang(phone: Node) -> void:
	closed(phone)
	phone.refresh()


func back(phone: Node) -> bool:
	if _who == "":
		return false
	closed(phone)
	return true


func closed(phone: Node) -> void:
	phone.hush("phone_dial")
	_who = ""
	_text = ""
	if is_instance_valid(_voice):
		_voice.stop()


func tick(phone: Node, dt: float) -> void:
	if _who == "":
		return
	_left -= dt
	var radio: Node = phone.game.sys("radio")
	if radio and _state != "none": # гудки и разговор: радио тише
		radio.quiet(0.2)
	if _state == "ring":
		if _left <= 0.0:
			_answer(phone)
	elif _left <= 0.0 and (_state == "none" or not is_instance_valid(_voice) or not _voice.playing):
		_hang(phone)


func _answer(phone: Node) -> void:
	phone.hush("phone_dial")
	var have := []
	for n in [1, 2, 3]:
		if ResourceLoader.exists(DIR + "%s_%d.ogg" % [_who, n]):
			have.append(n)
	if have.is_empty():
		_state = "none"
		_left = NO_ANSWER
		phone.refresh()
		return
	var fit := have.filter(func(n: int) -> bool: return n != _last.get(_who, 0))
	var pick: int = (have if fit.is_empty() else fit).pick_random()
	_last[_who] = pick
	if not is_instance_valid(_voice):
		_voice = AudioStreamPlayer.new()
		_voice.bus = &"Voice" if AudioServer.get_bus_index(&"Voice") >= 0 else &"Master"
		phone.add_child(_voice)
	_voice.stream = load(DIR + "%s_%d.ogg" % [_who, pick])
	_voice.pitch_scale = 1.2 if _who == "brother" else 1.0
	_voice.play()
	_state = "talk"
	_left = AFTER
	_text = _line(_who, pick - 1)
	phone.refresh()


## подпись ответа: family.<id>.lines[n] = {ru, uz}; пометки голоса [..] на экран не идут
static func _line(who: String, n: int) -> String:
	if not FileAccess.file_exists(TALKS):
		return ""
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(TALKS))
	var family: Variant = data.get("family") if data is Dictionary else null
	var one: Variant = family.get(who) if family is Dictionary else null
	var list: Variant = one.get("lines") if one is Dictionary else null
	if not list is Array or n >= list.size() or not list[n] is Dictionary:
		return ""
	var marks := RegEx.create_from_string("\\[[^\\]]*\\]\\s*")
	return marks.sub(str(list[n].get("uz" if Words.uz else "ru", "")), "", true)

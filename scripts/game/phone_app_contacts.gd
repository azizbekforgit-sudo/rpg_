extends RefCounted
## «Контакты» из assets/data/phone.json: отвечает сам контакт, подписью. Настоящий звонок не открываем.

const Words := preload("res://scripts/game/words.gd")
const TITLE := "Контакты"
const COLOR := Color(0.2, 0.45, 0.85)
const FILE := "res://assets/data/phone.json"
const ANSWERS := ["Алло, Азиз! Я сейчас занят, наберу вечером.", "Привет! Всё нормально. Как такси?", "Слушаю! Заезжай как-нибудь, посидим."]

const NILUFAR := "Нилуфар, Радио Навои"
const AGAIN := 300.0 ## с: объявляет не чаще

var _picked := ""
var _answer := -1
var _said := "" ## что ответила Нилуфар
var _asked := -INF ## с: когда объявляла


func icon(c: Control) -> void:
	c.draw_circle(Vector2(65, 46), 19.0, Color.WHITE)
	c.draw_arc(Vector2(65, 108), 28.0, PI, TAU, 16, Color.WHITE, 20.0, true)


func badge(_phone: Node) -> int:
	return 0


func tick(_phone: Node, _dt: float) -> void:
	pass


func closed(_phone: Node) -> void:
	_picked = ""


func back(_phone: Node) -> bool:
	if _picked == "":
		return false
	_picked = ""
	return true


## объявление по радио: заказ приходит сразу, если такси на линии
func _announce(phone: Node) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var taxi: Node = phone.game.sys("taxi")
	if now - _asked < AGAIN:
		_said = "Я только что объявляла, подожди немного."
	elif taxi and taxi.rush():
		_asked = now
		_said = "Объявляю по радио: жди заказ!"
	else:
		_said = "Выйди на такси на линию, тогда объявлю."
	_picked = NILUFAR
	phone.refresh()


func build(phone: Node, box: VBoxContainer) -> void:
	var story: Node = phone.game.sys("story")
	if story and story.has_method("knows") and story.knows("helper_nilufar"):
		var card: VBoxContainer = phone.card(box)
		phone.label(card, Words.t(NILUFAR), 26)
		card.add_child(phone.button(Words.t("Позвонить"), _announce.bind(phone), Color(0.18, 0.62, 0.32)))
		if _picked == NILUFAR:
			phone.label(card, Words.t(_said), 20, phone.ACCENT)
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE)) if FileAccess.file_exists(FILE) else null
	if not data is Dictionary:
		return
	for c: Dictionary in data.get("contacts", []):
		var column: VBoxContainer = phone.card(box)
		phone.label(column, str(c.name), 26)
		phone.label(column, str(c.phone), 20, Color(0.66, 0.70, 0.78))
		column.add_child(phone.button(Words.t("Позвонить"), func() -> void:
			_picked = str(c.name)
			_answer = (_answer + 1) % ANSWERS.size()
			phone.refresh(), Color(0.18, 0.62, 0.32)))
		if _picked == str(c.name):
			phone.label(column, "%s: %s" % [str(c.name), Words.t(ANSWERS[_answer])], 20, phone.ACCENT)

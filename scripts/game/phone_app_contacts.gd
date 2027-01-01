extends RefCounted
## «Контакты» из assets/data/phone.json: отвечает сам контакт, подписью. Настоящий звонок не открываем.

const Words := preload("res://scripts/game/words.gd")
const TITLE := "Контакты"
const COLOR := Color(0.2, 0.45, 0.85)
const FILE := "res://assets/data/phone.json"
const ANSWERS := ["Алло, Азиз! Я сейчас занят, наберу вечером.", "Привет! Всё нормально. Как такси?", "Слушаю! Заезжай как-нибудь, посидим."]

var _picked := ""
var _answer := -1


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


func build(phone: Node, box: VBoxContainer) -> void:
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

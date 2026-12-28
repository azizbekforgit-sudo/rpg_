class_name MapLock
extends CanvasLayer
## Пока карту собирают (tools/port/build_streets.py держит файл assets/BUILDING), играть нельзя:
## дома в это время без дверей. Закрывает экран надписью и ставит игру на паузу.

const FILE := "res://assets/BUILDING"
const EVERY := 2.0 ## с

var file := FILE ## тесты подставляют свой, настоящий замок сборки не трогают
var _since := 0.0
var _text: Label


static func busy(path := FILE) -> bool:
	return FileAccess.file_exists(path)


func _ready() -> void:
	layer = 128
	process_mode = Node.PROCESS_MODE_ALWAYS
	if busy(file):
		_show()


func _process(dt: float) -> void:
	_since += dt
	if _since < EVERY:
		return
	_since = 0.0
	if _text == null and busy(file):
		_show()
	elif _text and not busy(file):
		_text.text = "Карта готова.\nЗакрой игру и открой снова."


func _show() -> void:
	var back := ColorRect.new()
	back.color = Color(0.07, 0.08, 0.1)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	_text = Label.new()
	_text.text = "Карта сейчас собирается, это минут 15.\nПоиграй после надписи ГОТОВО в чёрном окне.\n\nЕсли чёрного окна нет, сборка оборвалась: запусти её ещё раз."
	_text.add_theme_font_size_override("font_size", 28)
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_text.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_text)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true

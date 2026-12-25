extends "res://scripts/game/meter.gd"
## Система "perf": счётчик по F3 плюс память и куски районов. На телефоне строка FPS и памяти вверху видна всегда,
## F3 или второе нажатие разворачивает подробности. Заменяет копию счётчика, которую добавляет hud.gd.

var _phone := false
var _full := false


func _ready() -> void:
	super()
	_phone = Game.quality == "phone"
	if _phone:
		_label.add_theme_font_size_override("font_size", 13)
		_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		_label.grow_horizontal = Control.GROW_DIRECTION_BOTH


func start() -> void:
	var hud := game.sys("hud")
	if hud:
		for child in hud.get_children():
			if child.get_script() == get_script().get_base_script(): # иначе два счётчика друг на друге
				child.queue_free()
	if _phone:
		super._show(true)


func _show(on: bool) -> void:
	if not _phone:
		super(on)
		return
	_full = not _full
	super(true)


## МБ: память самой игры (только в отладочной сборке, иначе 0) и видеопамять
static func memory() -> Array:
	return [int(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0),
		int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0)]


func _text() -> String:
	var used := memory()
	var line := "Память: игра %d МБ, видео %d МБ" % used
	if _phone and not _full:
		return "FPS %d · %s" % [roundi(Engine.get_frames_per_second()), line]
	var city: City = game.sys("city") if game else null
	if city:
		line += "\nКуски: всего %d, из них районов %d" % city.loaded()
	return super() + "\n" + line

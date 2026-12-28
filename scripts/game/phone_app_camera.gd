extends RefCounted
## «Камера»: вчера телефон разбили. Плашка с ошибкой и трещина в углу. Ниже альбом: снимки, которые прислали люди с улицы.

const Words := preload("res://scripts/game/words.gd")
const Album := preload("res://scripts/life/album.gd")
const TITLE := "Камера"
const COLOR := Color(0.35, 0.37, 0.42)
## трещина из правого верхнего угла: ломаные в точках поля 332x380
const CRACKS := [
	[Vector2(332, 0), Vector2(268, 42), Vector2(250, 96), Vector2(196, 128), Vector2(150, 188), Vector2(132, 260)],
	[Vector2(268, 42), Vector2(210, 30), Vector2(150, 56), Vector2(96, 44)],
	[Vector2(250, 96), Vector2(296, 150), Vector2(286, 222), Vector2(318, 300)],
	[Vector2(196, 128), Vector2(122, 118), Vector2(74, 142)],
]


func icon(c: Control) -> void:
	c.draw_rect(Rect2(28, 44, 74, 52), Color.WHITE, false, 6.0)
	c.draw_rect(Rect2(46, 32, 26, 12), Color.WHITE)
	c.draw_arc(Vector2(65, 70), 15.0, 0.0, TAU, 24, Color.WHITE, 6.0, true)


func badge(_phone: Node) -> int:
	return 0


func tick(_phone: Node, _dt: float) -> void:
	pass


func closed(_phone: Node) -> void:
	pass


func back(_phone: Node) -> bool:
	return false


func build(phone: Node, box: VBoxContainer) -> void:
	var view := Control.new()
	view.custom_minimum_size = Vector2(0, 380)
	view.draw.connect(func() -> void:
		view.draw_rect(Rect2(Vector2.ZERO, view.size), Color(0.02, 0.02, 0.03))
		for line: Array in CRACKS:
			view.draw_polyline(PackedVector2Array(line), Color(0.85, 0.9, 1.0, 0.75), 2.0, true))
	box.add_child(view)
	var column: VBoxContainer = phone.card(box)
	phone.label(column, Words.t("Камера не работает. Вчера вы разбили телефон"), 22, Color(1.0, 0.45, 0.4), true)
	var files := Album.files()
	if files.is_empty():
		return
	phone.label(column, "Albom: sizga yuborilgan suratlar" if Words.uz else "Альбом: снимки, которые вам прислали", 20, Color.WHITE, true)
	for file: String in files:
		var picture := Album.picture(file)
		if picture == null:
			continue
		var frame := TextureRect.new()
		frame.texture = picture
		frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		frame.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		frame.custom_minimum_size = Vector2(0, 190)
		frame.mouse_filter = Control.MOUSE_FILTER_PASS # список прокручивается пальцем
		box.add_child(frame)

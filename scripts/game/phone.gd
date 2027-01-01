extends CanvasLayer
## Телефон на P: одно окно с приложениями phone_app_*.gd. Игра не останавливается, мышь свободна.
## Приложение: const TITLE, COLOR; icon(control 130x130); badge(phone), build(phone, box), tick(phone, dt), back(phone) -> bool, closed(phone).

signal toggled(on: bool)

const Words := preload("res://scripts/game/words.gd")
## новое приложение: одна строка здесь
const APPS := [
	preload("res://scripts/game/phone_app_call.gd"),
	preload("res://scripts/game/phone_app_contacts.gd"),
	preload("res://scripts/game/phone_app_camera.gd"),
	preload("res://scripts/game/phone_app_taxi.gd"),
]
const SIZE := Vector2(360, 720) ## свои точки корпуса, на экране 62 % высоты
const HEIGHT := 0.62
const MARGIN := 14.0
const IN_TIME := 0.28
const OUT_TIME := 0.2
const BACK := Color(0.075, 0.085, 0.11)
const PANEL := Color(0.14, 0.16, 0.2)
const ACCENT := Color(1.0, 0.77, 0.18)

var game: Game
var app: RefCounted = null ## открытое приложение; null: экран значков

var _apps: Array = []
var _open := false
var _slide := 0.0 ## 0 убран, 1 на месте
var _tween: Tween
var _body: Panel
var _screen: Control
var _status: Control
var _scroll: ScrollContainer
var _box: VBoxContainer
var _back: Button
var _grab := false
var _dirty := false
var messages: Array[String] = [] ## последние сообщения такси, новые снизу
var unread := 0


func _ready() -> void:
	layer = 9
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a: GDScript in APPS:
		_apps.append(a.new())
	_body = Panel.new()
	_body.size = SIZE
	_body.add_theme_stylebox_override("panel", box(Color(0.015, 0.015, 0.02), 46))
	add_child(_body)
	_screen = Panel.new()
	_screen.position = Vector2(12, 12)
	_screen.size = SIZE - Vector2(24, 24)
	_screen.clip_contents = true
	_screen.add_theme_stylebox_override("panel", box(BACK, 36))
	_body.add_child(_screen)
	_status = Control.new()
	_status.size = Vector2(_screen.size.x, 40)
	_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status.draw.connect(_paint_status)
	_screen.add_child(_status)
	_scroll = ScrollContainer.new()
	_scroll.position = Vector2(14, 46)
	_scroll.size = Vector2(_screen.size.x - 28, _screen.size.y - 122)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_screen.add_child(_scroll)
	_box = VBoxContainer.new()
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.add_theme_constant_override("separation", 10)
	_scroll.add_child(_box)
	_back = button("‹", back)
	_back.position = Vector2(_screen.size.x / 2.0 - 70.0, _screen.size.y - 66.0)
	_back.size = Vector2(140, 52)
	_screen.add_child(_back)
	visible = false


## бег, удар, оружие и урон: герой сам убирает телефон (player.phone_closed)
func start() -> void:
	var player := game.sys("player")
	if player and player.has_signal("phone_closed"):
		player.phone_closed.connect(close_window)


func opened() -> bool:
	return _open


## можно ли достать: не в ролике, не в драке и не при аресте
func can_open() -> bool:
	if game == null or not game.is_ready:
		return false
	var state := game.sys("state")
	var combat := game.sys("combat")
	return state != null and state.playing() and not (combat and combat.fighting())


## P убирает телефон с первого раза; назад по приложению: кнопка «‹»
func toggle() -> void:
	if _open:
		close_window()
	else:
		open()


func open() -> void:
	if _open or not can_open():
		return
	_open = true
	var state := game.sys("state")
	_grab = state.get("_grab") == true
	state.grab_mouse(false)
	app = null
	visible = true
	refresh()
	_move(1.0, IN_TIME, Tween.TRANS_BACK, Tween.EASE_OUT)
	_hands(true)


func close_window() -> void:
	if not _open:
		return
	_open = false
	_leave()
	game.sys("state").grab_mouse(_grab)
	_move(0.0, OUT_TIME, Tween.TRANS_QUAD, Tween.EASE_IN)
	_tween.tween_callback(func() -> void: visible = false)
	_hands(false)


## сначала назад, потом убрать
func back() -> void:
	if app == null:
		close_window()
		return
	if app.back(self):
		refresh()
		return
	_leave()
	refresh()


func show_app(next: RefCounted) -> void:
	_leave()
	app = next
	refresh()


func _leave() -> void:
	if app != null:
		app.closed(self)
		app = null


func _move(to: float, time: float, trans: int, ease: int) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "_slide", to, time).set_trans(trans).set_ease(ease)
	_place()


func _hands(on: bool) -> void:
	toggled.emit(on)
	var player := game.sys("player")
	if player and player.has_method("phone"):
		player.phone(on)


func _place() -> void:
	var view := get_viewport().get_visible_rect().size
	var k := view.y * HEIGHT / SIZE.y
	_body.scale = Vector2(k, k)
	var up := view.y - SIZE.y * k - MARGIN
	_body.position = Vector2(view.x - SIZE.x * k - MARGIN, lerpf(view.y + 4.0, up, _slide))


## прямоугольник на экране: под ним кнопки телефона-сенсора не нажимаются
func rect() -> Rect2:
	return Rect2(_body.position, SIZE * _body.scale) if _open else Rect2()


## перерисовать страницу в следующем кадре (кнопку нельзя удалять из её же нажатия)
func refresh() -> void:
	_dirty = true


func _build() -> void:
	_dirty = false
	var kept := _scroll.scroll_vertical
	for old: Node in _box.get_children():
		_box.remove_child(old)
		old.queue_free()
	if app == null:
		_home()
	else:
		label(_box, Words.t(app.TITLE), 30, ACCENT)
		app.build(self, _box)
	_scroll.scroll_vertical = kept


func _home() -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 24)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_box.add_child(grid)
	for a: RefCounted in _apps:
		var cell := VBoxContainer.new()
		grid.add_child(cell)
		var icon := button("", show_app.bind(a), a.COLOR)
		icon.custom_minimum_size = Vector2(130, 130)
		icon.draw.connect(a.icon.bind(icon))
		cell.add_child(icon)
		var n: int = a.badge(self)
		if n > 0:
			var dot := Label.new()
			dot.text = str(n)
			dot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			dot.add_theme_stylebox_override("normal", box(Color(0.9, 0.2, 0.2), 17))
			dot.add_theme_font_size_override("font_size", 22)
			dot.position = Vector2(96, -6)
			dot.size = Vector2(40, 34)
			icon.add_child(dot)
		label(cell, Words.t(a.TITLE), 18, Color.WHITE, true)


# ---------- что берут приложения ----------

## сообщение такси: копится в телефоне; убран: строкой на экране
func message(text: String) -> void:
	messages.append(text)
	if messages.size() > 5:
		messages.pop_front()
	unread += 1
	sound("phone_msg")
	var hud := game.sys("hud")
	if not _open and hud:
		hud.toast(text, 4.0)
	refresh()


func hush(name_: String) -> void:
	var sounds := game.sys("sounds") if game else null
	if sounds and sounds.has_method("hush"):
		sounds.hush(name_)

static func box(color: Color, radius: int, pad := 0.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	if pad > 0.0:
		s.set_content_margin_all(pad)
	return s


func button(text: String, call: Callable, color := PANEL) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE # иначе пробел в машине жмёт кнопку
	b.custom_minimum_size = Vector2(0, 58)
	b.clip_text = true
	b.add_theme_stylebox_override("normal", box(color, 16, 8))
	b.add_theme_stylebox_override("hover", box(color.lightened(0.12), 16, 8))
	b.add_theme_stylebox_override("pressed", box(color.lightened(0.2), 16, 8))
	b.add_theme_font_size_override("font_size", 22)
	if color.get_luminance() > 0.55:
		for c: String in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(c, Color(0.08, 0.08, 0.1))
	b.pressed.connect(call)
	return b


func label(to: Control, text: String, size := 20, color := Color.WHITE, center := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if center:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	to.add_child(l)
	return l


## тёмная плашка внутри страницы; возвращает столбик для строк
func card(to: Control) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", box(PANEL, 18, 14))
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	to.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	return column


func sound(name_: String) -> void:
	var sounds := game.sys("sounds") if game else null
	if sounds and sounds.has_method("screen"):
		sounds.screen(name_, 0.6)


# ---------- ход ----------

func _process(dt: float) -> void:
	if game == null:
		return
	if game.is_ready and Input.is_action_just_pressed("phone"):
		var state := game.sys("state")
		if state.playing():
			toggle()
	for a: RefCounted in _apps: # звонок и заказ идут, даже если открыт другой экран
		a.tick(self, dt)
	if not visible:
		return
	if _open and not can_open():
		close_window()
	if _dirty and _open:
		_build()
	_place()
	_status.queue_redraw()


## мышь мимо телефона не крутит камеру: курсор сейчас на экране
func _unhandled_input(event: InputEvent) -> void:
	if _open and event is InputEventMouseMotion:
		get_viewport().set_input_as_handled()


func _paint_status() -> void:
	var font := ThemeDB.fallback_font
	var w := _status.size.x
	var people := game.sys("people")
	var hour: float = people.hour() if people and people.has_method("hour") else 12.0
	var time := "%02d:%02d" % [int(hour) % 24, int(fmod(hour, 1.0) * 60.0)]
	_status.draw_string(font, Vector2(28, 28), time, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.WHITE)
	for i in 4: # сеть
		_status.draw_rect(Rect2(w - 110 + i * 9, 27 - 5 - i * 4, 6, 5 + i * 4), Color.WHITE)
	_status.draw_rect(Rect2(w - 62, 13, 34, 16), Color.WHITE, false, 2.0)
	_status.draw_rect(Rect2(w - 59, 16, 22, 10), Color.WHITE)
	_status.draw_rect(Rect2(w - 28, 18, 3, 6), Color.WHITE)

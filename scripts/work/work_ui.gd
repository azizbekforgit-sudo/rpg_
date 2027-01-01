extends Node
## Панель смены слева сверху: значок, цель, счётчик, время, «Отказаться». Рисует hud.gd своими кистями: зовёт paint.
## Отказ: палец по кнопке; на ПК та же клавиша, что отказ от заказа такси (taxi_no), держать 1 с.
## Задачи нет: та же кнопка уводит со смены, откуда угодно.

const Words := preload("res://scripts/game/words.gd")
const W := preload("res://scripts/work/work_words.gd")
const HOLD := 1.0 ## с
const COLORS := {build = Color("ffb02e"), police = Color("5b9bff"), fire = Color("ff6a3d")}

var work: Work
var game: Game

var _button := Rect2() ## в единицах экрана hud
var _held := 0.0
var ground: Node3D ## круг, столб и прямоугольник на земле


func _ready() -> void:
	ground = preload("res://scripts/work/work_ground.gd").new()
	ground.work = work
	add_child(ground)


func _process(dt: float) -> void:
	if game == null or work == null or work.job == "":
		_held = 0.0
		return
	var state := game.sys("state")
	var on: bool = Input.is_action_pressed("taxi_no") and (state == null or state.playing())
	if on and _held >= 0.0:
		_held += dt
		if _held >= HOLD:
			_held = -1.0 # до отпускания второй раз не сработает
			_no()
	elif not on:
		_held = 0.0


func _input(event: InputEvent) -> void:
	if not _button.has_area() or not event is InputEventScreenTouch or not event.pressed or game == null:
		return
	var hud := game.sys("hud")
	var state := game.sys("state")
	if hud and hud.visible and (state == null or state.playing()) and _button.grow(6.0).has_point(event.position / hud.scale.x):
		get_viewport().set_input_as_handled()
		_no()


func _no() -> void:
	if work.busy():
		work.refuse()
	else:
		work.end_shift()


## строка задачи со счётчиком
func text() -> String:
	var g: Array = work.line_goal
	var out := str(g[0])
	if work.task and work.task.hiding:
		return W.t("Сначала уйди от милиции")
	if work.task and work.task.without_car():
		return W.t("Садись в служебную машину")
	if out == "" and not work.busy():
		out = W.t("Жди вызова по рации") if work._next >= 0.0 else W.t("На смене: работу даёт начальник")
	if g[1] >= 0:
		out += ": " + (W.f("%d из %d", [g[1], g[2]]) if g[2] >= 0 else str(g[1]))
	if work.task and work.task.steps_of > 0 and work.task.step_no > 0 and out != "":
		out = W.f("%d из %d · %s", [work.task.step_no, work.task.steps_of, out])
	return out


## кольцо удержания вокруг кнопки: на телефоне вокруг большой E, на компьютере над подсказкой
func paint_ring(hud: CanvasLayer, v: Vector2, phone: bool) -> void:
	if work.task == null or work.task.ring_k < 0.0:
		return
	var ui: Control = hud._ui
	var c := Vector2(v.x / 2.0, v.y * 0.7)
	var r := 26.0
	var touch := game.sys("touch")
	if phone and touch:
		var box: Rect2 = touch.rect("steal", v)
		c = box.get_center()
		r = box.size.x / 2.0 + 6.0
	else:
		ui.draw_circle(c, r, hud.BG)
		hud._text(c + Vector2(0, 8), Keys.label("interact"), 22, Color.WHITE, 0)
	ui.draw_arc(c, r, 0.0, TAU, 40, Color(1, 1, 1, 0.25), 5.0, true)
	ui.draw_arc(c, r, -PI / 2.0, -PI / 2.0 + TAU * maxf(0.02, work.task.ring_k), 40, COLORS.get(work.job, Color.WHITE), 6.0, true)


static func time_text(sec: float) -> String:
	var s := int(ceilf(sec))
	return "%d:%02d" % [s / 60, s % 60]


## top: где кончилась плашка цели сюжета. Возвращает свой низ
func paint(hud: CanvasLayer, v: Vector2, phone: bool, top: float) -> float:
	_button = Rect2()
	if work.job == "":
		return top
	var ui: Control = hud._ui
	var fs := 13 if phone else 17
	var line := text()
	var room: float = hud.goal_width(v, phone) - 26.0
	var h: float = hud._font.get_multiline_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, room, fs).y
	var wide: float = minf(room, hud._font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	var x: float = hud.GOAL_LEFT
	var y := maxf(16.0, top + 6.0)
	if phone and y + h + 14.0 > hud.PAUSE_AREA.position.y and y < hud.PAUSE_AREA.end.y: # не под кнопкой паузы
		x = hud.PAUSE_AREA.end.x
	var color: Color = COLORS.get(work.job, hud.ACCENT)
	hud._box(Rect2(x, y, wide + 54.0, h + 14.0))
	_icon(ui, Vector2(x + 20.0, y + 7.0 + h / 2.0), 9.0, work.job, color)
	ui.draw_multiline_string(hud._font, Vector2(x + 40.0, y + 7.0 + hud._font.get_ascent(fs)), line, HORIZONTAL_ALIGNMENT_LEFT, room, fs)
	y += h + 18.0
	if work.clock_left > 0.0:
		var t := time_text(work.clock_left)
		hud._box(Rect2(x, y, 78, fs + 12))
		hud._text(Vector2(x + 39, y + fs + 3), t, fs + 2, hud.RED if work.clock_left < 15.0 else Color.WHITE, 0)
	if work.job != "":
		var no := W.t("Отказаться") if phone else W.f("%s держать: отказаться", [Keys.label("taxi_no")])
		if not work.busy():
			no = W.t("Уйти со смены") if phone else W.f("%s держать: уйти со смены", [Keys.label("taxi_no")])
		var small := fs - 3
		var w: float = hud._font.get_string_size(no, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x + 20.0
		var nx := x + (86.0 if work.clock_left > 0.0 else 0.0)
		_button = Rect2(nx, y, w, fs + 12)
		if phone: # кнопка под строкой: внизу там руки
			hud._box(_button, hud.BG)
		else: # мелко в самом низу, под подсказкой E
			_button = Rect2(v.x / 2.0 - w / 2.0, v.y - 22.0, w, 20.0)
		if _held > 0.0:
			hud._box(Rect2(_button.position, Vector2(w * clampf(_held / HOLD, 0.05, 1.0), _button.size.y)), Color(hud.RED, 0.6))
		hud._text(_button.position + Vector2(10, fs + 1 if phone else 15), no, small, hud.DIM)
		if not phone:
			return y + fs + 14.0 if work.clock_left > 0.0 else y - 4.0
	return y + fs + 14.0


## каска, звезда, пламя: рисуем сами, в шрифте их нет
static func _icon(on: Control, c: Vector2, r: float, job: String, color: Color) -> void:
	match job:
		"build":
			var pts := PackedVector2Array()
			for i in 11:
				pts.append(c + Vector2(0, r * 0.35) + Vector2.from_angle(PI + PI * i / 10.0) * r)
			on.draw_colored_polygon(pts, color)
			on.draw_line(c + Vector2(-r * 1.3, r * 0.45), c + Vector2(r * 1.3, r * 0.45), color, r * 0.32)
		"police":
			var pts := PackedVector2Array()
			for i in 10:
				pts.append(c + Vector2.from_angle(-PI / 2 + i * PI / 5) * (r * 1.15 if i % 2 == 0 else r * 0.5))
			on.draw_colored_polygon(pts, color)
		_:
			on.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -1.3) * r, c + Vector2(0.55, -0.4) * r, c + Vector2(0.85, 0.3) * r,
				c + Vector2(0.5, 1.0) * r, c + Vector2(-0.5, 1.0) * r, c + Vector2(-0.85, 0.3) * r, c + Vector2(-0.45, -0.3) * r]), color)
			on.draw_circle(c + Vector2(0, 0.45) * r, r * 0.35, Color(1, 0.9, 0.5, color.a))


## для карты M и мини-карты
static func icon(on: Control, c: Vector2, r: float, job: String, wait := 0.0) -> void:
	on.draw_circle(c, r, Color(0.055, 0.067, 0.086, 0.95))
	var color: Color = COLORS.get(job, Color("ffc42e"))
	on.draw_arc(c, r, 0, TAU, 28, color, 2.0, true)
	if job in ["car", "mine"]: # машинка сбоку
		on.draw_rect(Rect2(c + Vector2(-0.62, -0.1) * r, Vector2(1.24, 0.38) * r), color)
		on.draw_rect(Rect2(c + Vector2(-0.35, -0.42) * r, Vector2(0.7, 0.34) * r), color)
		on.draw_circle(c + Vector2(-0.35, 0.32) * r, r * 0.17, color)
		on.draw_circle(c + Vector2(0.35, 0.32) * r, r * 0.17, color)
		return
	_icon(on, c, r * 0.6, job, color)
	if wait > 0.0: # сняли со смены: сколько ждать
		on.draw_circle(c, r, Color(0, 0, 0, 0.55))
		on.draw_string_outline(ThemeDB.fallback_font, c + Vector2(-30, r + 14), time_text(wait), HORIZONTAL_ALIGNMENT_CENTER, 60, 13, 5, Color(0, 0, 0, 0.8))
		on.draw_string(ThemeDB.fallback_font, c + Vector2(-30, r + 14), time_text(wait), HORIZONTAL_ALIGNMENT_CENTER, 60, 13)

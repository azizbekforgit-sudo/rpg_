extends CanvasLayer
## Окошко маленьких игр: заголовок, строка пояснения, рисунок и ответы 1-4. Мир не на паузе.
## Выбор: цифра или палец (мышь, когда виден курсор). Сами игры ниже: у каждой tick(dt) -> "" | "ok" | "fail" и ask() для кнопки E.

const Touch := preload("res://scripts/game/touch.gd")
const Hud := preload("res://scripts/game/hud.gd")
const Words := preload("res://scripts/game/words.gd")
# ===== что можно крутить =====
const WIDE := 340.0 ## ширина окошка, dp
const ROW := 38.0
const HEAD := 22
const TEXT := 17
const BACK := Color(0.06, 0.07, 0.09, 0.78)
const ROW_BACK := Color(0.16, 0.18, 0.22, 0.9)
const ACCENT := Color(1.0, 0.77, 0.18)
const GOOD := Color(0.4, 0.85, 0.45)
# ==============================

var game: Game
var title := ""
var note := ""
var rows: Array = [] ## подписи ответов
var picked := -1 ## что выбрали; забрать: take()
var paint := Callable() ## (ui, Rect2) рисунок игры
var tall := 0.0 ## высота рисунка
var _ui := Control.new()
var _font: Font = ThemeDB.fallback_font


static func t(ru: String, uz: String) -> String:
	return uz if Words.uz else ru


func _ready() -> void:
	layer = 7
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.draw.connect(_draw_all)
	add_child(_ui)


func open(title_: String, note_ := "", rows_: Array = []) -> void:
	title = title_
	note = note_
	rows = rows_
	picked = -1


func close() -> void:
	open("")
	paint = Callable()
	tall = 0.0


## выбранный ответ (с нуля) или -1; второй раз тот же не отдаёт
func take() -> int:
	var i := picked
	picked = -1
	return i


func _process(_dt: float) -> void:
	_ui.queue_redraw()


func shown() -> bool:
	var state := game.sys("state") if game else null
	return title != "" and (state == null or state.playing())


func _scale() -> float:
	var touch := game.sys("touch") if game else null
	var phone := game != null and Hud.phone_layout(game.quality, touch != null and touch.on)
	return Touch.dp_scale(_ui.size) if phone else maxf(1.0, _ui.size.y / 720.0)


## [всё окошко, место рисунка, строки ответов] в dp
func _rects() -> Array:
	var v := _ui.size / _scale()
	var x := (v.x - WIDE) / 2.0
	var y := v.y * 0.24
	var top := y
	y += HEAD + 18.0
	if note != "":
		y += TEXT + 8.0
	var picture := Rect2(x + 12.0, y, WIDE - 24.0, tall)
	y += tall + (8.0 if tall > 0.0 else 0.0)
	var list: Array = []
	for i in rows.size():
		list.append(Rect2(x + 8.0, y, WIDE - 16.0, ROW))
		y += ROW + 4.0
	return [Rect2(x, top, WIDE, y - top + 6.0), picture, list]


func _draw_all() -> void:
	if not shown():
		return
	var s := _scale()
	_ui.draw_set_transform(Vector2.ZERO, 0.0, Vector2(s, s))
	var r := _rects()
	var box: Rect2 = r[0]
	_ui.draw_rect(box, BACK)
	_line(title, box.position + Vector2(0, HEAD + 6.0), HEAD, ACCENT)
	if note != "":
		_line(note, box.position + Vector2(0, HEAD + TEXT + 16.0), TEXT, Color.WHITE)
	if paint.is_valid():
		paint.call(_ui, r[1])
	for i in rows.size():
		var row: Rect2 = r[2][i]
		_ui.draw_rect(row, ROW_BACK)
		_ui.draw_string(_font, row.position + Vector2(12, ROW / 2.0 + 6.0), "%d.  %s" % [i + 1, rows[i]], HORIZONTAL_ALIGNMENT_LEFT, WIDE - 40.0, TEXT)


func _line(text: String, at: Vector2, size: int, color: Color) -> void:
	while size > 11 and _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > WIDE - 16.0:
		size -= 1
	_ui.draw_string(_font, at, text, HORIZONTAL_ALIGNMENT_CENTER, WIDE, size, color)


## раньше оружия и камеры: цифра 1 пешком достаёт пистолет
func _input(event: InputEvent) -> void:
	if rows.is_empty() or not shown():
		return
	var i := -1
	if event is InputEventKey and event.pressed and not event.echo:
		i = event.physical_keycode - KEY_1
	elif event is InputEventScreenTouch and event.pressed or event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
			and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and event.device != InputEvent.DEVICE_ID_EMULATION:
		var list: Array = _rects()[2]
		for k in list.size():
			if list[k].has_point(event.position / _scale()):
				i = k
	if i >= 0 and i < rows.size():
		picked = i
		get_viewport().set_input_as_handled()


# ---------- игры ----------

## общее: панель и ответ на E. key: подпись кнопки E, "" кнопки нет
class Play:
	var panel: Object ## это окошко
	var key := ""

	static func t(ru: String, uz: String) -> String:
		return uz if Words.uz else ru

	func press() -> void:
		pass

	func tick(_dt: float) -> String:
		return ""


## «держи темп»: бегунок ходит туда-сюда, нажать E, пока он в зелёном. hits попаданий, misses промахов
class Tempo extends Play:
	signal beat(good: bool)
	var hits := 4
	var misses := 3
	var zone := 0.26 ## доля полоски
	var speed := 0.75 ## проходов в секунду
	var at := 0.0 ## где бегунок, 0..1
	var middle := 0.5 ## где середина зелёного
	var got := 0
	var bad := 0
	var _time := 0.0
	var _flash := 0.0
	var _good := false

	static func place(passes: float) -> float:
		return pingpong(passes, 1.0)

	func inside() -> bool:
		return absf(at - middle) <= zone / 2.0

	func press() -> void:
		_good = inside()
		_flash = 0.25
		if _good:
			got += 1
			middle = randf_range(zone / 2.0, 1.0 - zone / 2.0)
			speed *= 1.06
		else:
			bad += 1
		beat.emit(_good)

	func tick(dt: float) -> String:
		_time += dt * speed
		_flash -= dt
		at = place(_time)
		if panel:
			panel.tall = 26.0
			panel.paint = _paint
			panel.note = "%d / %d" % [got, hits] + ("" if bad == 0 else "    ✕ %d / %d" % [bad, misses])
		return "ok" if got >= hits else ("fail" if bad >= misses else "")

	func _paint(ui: Control, r: Rect2) -> void:
		ui.draw_rect(r, Color(0.2, 0.22, 0.26))
		ui.draw_rect(Rect2(r.position.x + (middle - zone / 2.0) * r.size.x, r.position.y, zone * r.size.x, r.size.y), GOOD)
		ui.draw_rect(Rect2(r.position.x + at * r.size.x - 3.0, r.position.y - 4.0, 6.0, r.size.y + 8.0), Color.WHITE)
		if _flash > 0.0:
			ui.draw_rect(r, GOOD if _good else Color(0.95, 0.3, 0.25), false, 3.0)


## нарды: три броска, у кого сумма больше. E: бросить
class Dice extends Play:
	const THROWS := 3
	const ROLL := 0.8 ## с крутятся кости
	var mine := 0
	var his := 0
	var faces := [1, 1, 1, 1] ## две мои, две его
	var n := 0
	var _roll := 0.0
	var _end := 0.0

	func press() -> void:
		if _roll <= 0.0 and _end <= 0.0:
			_roll = ROLL

	func tick(dt: float) -> String:
		if _roll > 0.0:
			_roll -= dt
			for i in 4:
				faces[i] = randi_range(1, 6)
			if _roll <= 0.0:
				score()
		key = "" if _roll > 0.0 or _end > 0.0 else panel_text()
		if panel:
			panel.tall = 58.0
			panel.paint = _paint
		if _end > 0.0:
			_end -= dt
			if _end <= 0.0:
				return "ok" if mine > his else "fail"
		return ""

	static func panel_text() -> String:
		return t("Бросить кости", "Zar tashlash")

	func score() -> void:
		n += 1
		mine += faces[0] + faces[1]
		his += faces[2] + faces[3]
		if n >= THROWS and mine != his: # поровну: ещё бросок
			_end = 1.6

	func _paint(ui: Control, r: Rect2) -> void:
		for i in 4:
			var x := r.position.x + (14.0 + i * 46.0 if i < 2 else r.size.x - 100.0 + (i - 2) * 46.0)
			var d := Rect2(x, r.position.y + 6.0, 40.0, 40.0)
			ui.draw_rect(d, Color(0.96, 0.94, 0.88) if i < 2 else Color(0.8, 0.5, 0.28))
			for p: Vector2 in pips(faces[i]):
				ui.draw_circle(d.position + Vector2(20, 20) + p * 11.0, 3.6, Color(0.1, 0.1, 0.12))
		ui.draw_string(ThemeDB.fallback_font, r.position + Vector2(0, 36), "%d : %d" % [mine, his], HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 22)

	static func pips(f: int) -> Array:
		var out: Array = [Vector2.ZERO] if f % 2 == 1 else []
		if f >= 2:
			out.append_array([Vector2(-1, -1), Vector2(1, 1)])
		if f >= 4:
			out.append_array([Vector2(1, -1), Vector2(-1, 1)])
		if f == 6:
			out.append_array([Vector2(-1, 0), Vector2(1, 0)])
		return out


## угадай стакан: шарик показали, стаканы переставили, выбрать 1-3
class Cups extends Play:
	const SHOW := 1.4
	const END := 1.4
	var swaps := 6
	var swap_time := 0.38
	var order := [0, 1, 2] ## место -> стакан; шарик под стаканом 1
	var _t := 0.0
	var _made := 0
	var _pair := [0, 1]
	var _pick := -1
	var _end := 0.0

	func ball() -> int:
		return order.find(1)

	func tick(dt: float) -> String:
		_t += dt
		if panel:
			panel.tall = 84.0
			panel.paint = _paint
		if _made < swaps:
			if _t >= SHOW + (_made + 1) * swap_time:
				var a: int = order[_pair[0]]
				order[_pair[0]] = order[_pair[1]]
				order[_pair[1]] = a
				_made += 1
				_pair = [[0, 1], [1, 2], [0, 2]].pick_random()
			if _made == swaps and panel:
				panel.open(panel.title, "", ["1", "2", "3"].map(func(x: String) -> String: return t("Стакан %s", "%s-stakan") % x))
			return ""
		if _pick < 0:
			_pick = panel.take() if panel else 0
			if _pick >= 0:
				_end = END
				if panel:
					panel.rows = []
			return ""
		_end -= dt
		return "" if _end > 0.0 else ("ok" if _pick == ball() else "fail")

	func _paint(ui: Control, r: Rect2) -> void:
		var step := r.size.x / 3.0
		var k := clampf((_t - SHOW - _made * swap_time) / swap_time, 0.0, 1.0) if _t > SHOW and _made < swaps else 0.0
		var up := _t < SHOW * 0.8 or _pick >= 0
		for i in 3:
			var x := float(i)
			var lift := 0.0
			if k > 0.0 and i in _pair:
				var to: int = _pair[1] if i == _pair[0] else _pair[0]
				x = lerpf(i, to, smoothstep(0.0, 1.0, k))
				lift = sin(k * PI) * (14.0 if i == _pair[0] else -8.0)
			var c := Vector2(r.position.x + (x + 0.5) * step, r.position.y + 56.0 - lift)
			if up and order[i] == 1:
				ui.draw_circle(c + Vector2(0, 14), 9.0, Color(0.95, 0.3, 0.2))
			if up:
				c.y -= 26.0
			ui.draw_colored_polygon(PackedVector2Array([c + Vector2(-16, -26), c + Vector2(16, -26), c + Vector2(24, 24), c + Vector2(-24, 24)]), Color(0.3, 0.6, 0.85))


## «три цены»: запросил, назвал свою. ask_price: сколько просят. Согласился: price, иначе tries раз торгуемся
class Prices extends Play:
	signal answer(yes: bool)
	const SHARE := [1.0, 0.75, 0.5]
	const YES := [1.0, 0.6, 0.25] ## согласится с такой вероятностью
	const DROP := 0.9 ## после отказа сам уступает
	var ask_price := 30000
	var tries := 2
	var kind := 0.0 ## прибавка к согласию (помнят добро)
	var price := 0
	var money: Callable ## (сумма) -> строка

	static func step1000(n: float) -> int:
		return maxi(1000, roundi(n / 1000.0) * 1000)

	func offers() -> Array:
		return SHARE.map(func(k: float) -> int: return step1000(ask_price * k))

	func show_rows() -> void:
		var out: Array = offers().map(func(n: int) -> String: return money.call(n) if money.is_valid() else str(n))
		out.append(t("Не надо", "Kerak emas"))
		panel.open(panel.title, t("Просит %s", "%s so'rayapti") % str(out[0]), out)

	## что ответил продавец на строку i: "ok", "fail" или "" торгуемся дальше
	func offer(i: int, luck: float) -> String:
		if i >= SHARE.size():
			return "fail"
		if i == 0 or luck < YES[i] + kind:
			price = offers()[i]
			answer.emit(true)
			return "ok"
		tries -= 1
		answer.emit(false)
		if tries <= 0:
			return "fail"
		ask_price = step1000(ask_price * DROP)
		return ""

	func tick(_dt: float) -> String:
		if panel.rows.is_empty():
			show_rows()
		var i: int = panel.take()
		if i < 0:
			return ""
		var got := offer(i, randf())
		if got == "":
			show_rows()
		return got


## один из нескольких: нужный ключ, гиря, ответ. right: номер верного в names
class Pick extends Play:
	var names: Array = []
	var right := 0
	var tries := 2
	var _order: Array = []

	func tick(_dt: float) -> String:
		if _order.is_empty():
			_order = range(names.size())
			_order.shuffle()
			panel.open(panel.title, panel.note, _order.map(func(i: int) -> String: return names[i]))
		var i: int = panel.take()
		if i < 0:
			return ""
		if _order[i] == right:
			return "ok"
		tries -= 1
		if tries <= 0:
			return "fail"
		_order.remove_at(i)
		panel.open(panel.title, t("Не тот. Ещё раз", "Bu emas. Yana bir bor"), _order.map(func(k: int) -> String: return names[k]))
		return ""

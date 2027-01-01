extends CanvasLayer
## Большая карта на M (на телефоне: нажать на мини-карту). Мир стоит. Север сверху, колесо приближает, мышь тянет.
## Сама ничего не хранит: дороги, линию пути и метки берёт у hud.gd, заказы у taxi.gd и jobs.gd, места у rooms.gd и economy.gd.
## Esc закрывает через menu.gd (группа windows).

const Words := preload("res://scripts/game/words.gd")
const Graph := preload("res://scripts/cars/road_graph.gd")
const SNAP := 40.0 ## м: ближе этого точка встаёт на дорогу
const TAP_MOVE := 6.0 ## пикселей на высоте 720: дальше это уже перетаскивание
const TAP_TIME := 300 ## мс
const NEAR := 0.45 ## пикселей на метр при открытии (на экране высотой 720)
const FAR := 0.11 ## самый общий вид: весь город
const CLOSE := 2.0 ## самый крупный вид
const ZOOM := 1.25 ## шаг колеса и кнопок
const MOVE := 900.0 ## пикселей в секунду: карту двигают клавиши ходьбы или стик
const EDGE := 3600.0 ## м от середины города: дальше карту не утащить
const BACK := Color(0.09, 0.105, 0.125)
const ROAD := Color(0.40, 0.42, 0.45)
const MAIN := Color(0.80, 0.80, 0.80)
const YELLOW := Color(1.0, 0.77, 0.18)
const REPAIR := Color(0.36, 0.78, 0.92)
const GARAGE := Color(0.98, 0.55, 0.25)
const SHOP := Color(0.62, 0.80, 0.42)
const ORDER := Color(0.35, 0.86, 0.47)
## подписи списка слева: метка -> [по-русски, по-узбекски]
const NAMES := {
	"!": ["Цель", "Manzil"], "1": ["Миссии", "Missiyalar"], "Т": ["Такси: пассажир", "Taksi: yo'lovchi"], "К": ["Курьер: заказы", "Kuryer: buyurtmalar"],
	"Я": ["Твоё такси", "Taksingiz"], "Б": ["Мой транспорт", "Mening ulovim"], "Р": ["Ремонт и мойка", "Ta'mir va moyka"], "Г": ["Автосалон и гараж", "Avtosalon va garaj"], "М": ["Магазины", "Do'konlar"],
	"П": ["Полиция", "Politsiya"], "Д": ["Двор: спрятаться", "Hovli: yashirinish"], "С": ["Сад: сюда людей", "Bog': odamlar shu yerga"],
	"w:build": ["Работа: стройка", "Ish: qurilish"], "w:police": ["Работа: полиция", "Ish: politsiya"], "w:fire": ["Работа: пожарные", "Ish: o't o'chirish"],
	"w:car": ["Служебная машина", "Xizmat mashinasi"], "w:mine": ["Моя машина", "Mening mashinam"],
	"В": ["Вокзал", "Vokzal"], "Вт": ["Вертолёт", "Vertolyot"], "Х": ["Хокимият", "Hokimiyat"],
}

var game: Game

var _root: Control
var _roads: Control
var _top: Control
var _font: FontVariation
var _lines := {} ## [главная, ширина м] -> PackedVector2Array отрезков, метры
var _marks: Array = [] ## [метка, место м, цвет, радиус]; мелкие раньше, важные сверху
var _areas: Array = [] ## [название, середина м] новых районов (assets/districts)
var _at := Vector2.ZERO ## м: что в середине экрана
var _k := NEAR ## пикселей на метр
var _drawn := 0.0 ## при каком _k нарисованы дороги
var _press := Vector2.INF ## где нажали; INF: это уже не щелчок
var _pressed_at := 0
var _remove: Button
var _list_box := Rect2()
var _card_box := Rect2()


func _ready() -> void:
	layer = 35
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	add_to_group("windows")
	_font = FontVariation.new()
	_font.base_font = ThemeDB.fallback_font
	_font.variation_embolden = 0.6
	_root = ColorRect.new()
	_root.color = BACK
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.clip_contents = true
	_root.gui_input.connect(_on_input)
	add_child(_root)
	for i in 2:
		var c := Control.new()
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_root.add_child(c)
		if i == 0:
			_roads = c
			c.draw.connect(_paint_roads)
		else:
			_top = c
			c.set_anchors_preset(Control.PRESET_FULL_RECT)
			c.draw.connect(_paint_top)
	_remove = Button.new()
	_remove.focus_mode = Control.FOCUS_NONE
	_remove.visible = false
	_remove.pressed.connect(_drop_way)
	_root.add_child(_remove)


# ---------- открыть и закрыть ----------

func opened() -> bool:
	return visible


func toggle() -> void:
	if visible:
		close_window()
	else:
		open()


func open() -> void:
	var state := game.sys("state")
	var hud := game.sys("hud")
	if visible or not game.is_ready or hud == null or state.mode() != "PLAY":
		return
	if _lines.is_empty():
		_take_roads(hud)
		_take_areas()
	_marks = _collect(hud)
	var me := _me()
	var goal: Variant = hud._where()
	_at = me
	_k = NEAR * _unit()
	if goal != null: # видно и себя, и цель, и весь остаток пути
		var seen := Rect2(me, Vector2.ZERO).expand(Vector2(goal.x, goal.z))
		if not hud._guide.direct:
			for p: Vector2 in hud._guide.path:
				seen = seen.expand(p)
		_at = seen.get_center()
		_k = fit(maxf(seen.size.x, seen.size.y), _size(), _unit())
	_press = Vector2.INF
	visible = true
	state.hold("map", "MENU", true)
	_buttons()
	_place()


## зовёт и menu.gd по Esc
func close_window() -> void:
	if not visible:
		return
	visible = false
	game.sys("state").release("map")


## пикселей на метр, чтобы две точки поместились с запасом
static func fit(metres: float, size: Vector2, unit: float) -> float:
	return clampf(minf(size.x, size.y) * 0.7 / maxf(metres, 1.0), FAR * unit, NEAR * unit)


func _me() -> Vector2:
	var p := game.focus().global_position
	return Vector2(p.x, p.z)


func _size() -> Vector2:
	return get_viewport().get_visible_rect().size


## во сколько раз экран выше 720
func _unit() -> float:
	return maxf(0.6, _size().y / 720.0)


# ---------- что показать ----------

func _take_roads(hud: Node) -> void:
	var seen := {}
	for cell: Array in hud._grid.values():
		for seg: Array in cell: # длинная дорога лежит в нескольких клетках
			var id := [seg[0], seg[1]]
			if seen.has(id):
				continue
			seen[id] = true
			var key := [seg[3], roundf(maxf(seg[2], 4.0))]
			(_lines.get_or_add(key, []) as Array).append_array([seg[0], seg[1]])
	for key: Array in _lines:
		_lines[key] = PackedVector2Array(_lines[key])


## подписи районов; папки районов может не быть (не собрана districts.py)
func _take_areas() -> void:
	var file := "res://assets/districts/districts.json"
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(file)) if FileAccess.file_exists(file) else null
	_areas = []
	if data is Array:
		for d: Dictionary in data:
			var box: Array = d.box
			_areas.append([(d.name as String).get_slice(" (", 0), Vector2(box[0] + box[2], box[1] + box[3]) / 2.0])


func _collect(hud: Node) -> Array:
	var out := []
	var economy := game.sys("economy")
	if economy:
		for at: Vector3 in economy._shops:
			out.append(["М", Vector2(at.x, at.z), SHOP, 6.0])
	var market := game.sys("shop") # супермаркет: значок у ступеней, туда и ведёт путь
	if market and not market.data.is_empty():
		var door: Array = market.data.nodes.street
		var at: Vector3 = market.at([door[0], 0.0, door[1]])
		out.append(["М", Vector2(at.x, at.z), SHOP, 11.0])
	var story := game.sys("story")
	var busy: bool = story != null and story.busy()
	var taxi := game.sys("taxi")
	var jobs := game.sys("jobs")
	if jobs and jobs.job.is_empty() and not busy and not (taxi and taxi.working()): # в миссии и на линии курьером не взять
		for door: Dictionary in jobs._doors:
			out.append(["К", Vector2(door.pos.x, door.pos.z) * U.STUD, ORDER.darkened(0.25), 6.0])
	var rooms := game.sys("rooms")
	if rooms:
		for p: Dictionary in rooms.places:
			if p.kind == "CarWash":
				out.append(["Р", Vector2(p.x, p.z) * U.STUD, REPAIR, 11.0])
			elif p.kind == "CarShowroom":
				out.append(["Г", Vector2(p.x, p.z) * U.STUD, GARAGE, 11.0])
	var own: Object = story.own_car() if story else null
	var enter := game.sys("enter")
	if own and not (enter and enter.car_of_player() == own):
		out.append(["Я", Vector2(own.global_position.x, own.global_position.z), YELLOW, 10.0])
	var ride: Node3D = hud.my_ride.parked() if hud.my_ride else null
	if ride:
		out.append(["Б", Vector2(ride.global_position.x, ride.global_position.z), YELLOW, 10.0])
	if taxi and not taxi.offer.is_empty(): # предложен, но ещё не взят
		var stop: Vector3 = taxi.offer.from.stop
		out.append(["Т", Vector2(stop.x, stop.z), YELLOW, 11.0])
	for m: Array in hud._map_marks():
		out.append([m[0], m[1], m[2], 11.0])
	return out


# ---------- управление ----------

func _process(dt: float) -> void:
	if game == null:
		return
	if Input.is_action_just_pressed("map"):
		toggle()
	if not visible:
		return
	var hud := game.sys("hud")
	if get_tree().paused: # hud стоит вместе с миром, а путь к новой точке нужен сразу
		hud._lead(dt)
	_top.queue_redraw()
	var way := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if way != Vector2.ZERO:
		_at += way * MOVE * dt / _k
		_place()


## палец по мини-карте
func _input(event: InputEvent) -> void:
	if visible or not event is InputEventScreenTouch or not event.pressed or game == null:
		return
	var hud := game.sys("hud")
	if hud == null or not hud.visible or game.sys("state").mode() != "PLAY":
		return
	var s: float = hud.scale.x
	var r: Rect2 = hud.map_rect(_size() / s, hud._phone())
	if r.has_point(event.position / s):
		get_viewport().set_input_as_handled()
		open.call_deferred() # этим же касанием карту не сдвинуть


func _on_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press = event.position
			_pressed_at = Time.get_ticks_msec()
		elif _press != Vector2.INF and Time.get_ticks_msec() - _pressed_at < TAP_TIME:
			_tap(event.position)
			_press = Vector2.INF
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		_drop_way()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom(ZOOM, event.position)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom(1.0 / ZOOM, event.position)
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		if _press != Vector2.INF and event.position.distance_to(_press) >= TAP_MOVE * _unit():
			_press = Vector2.INF
		_at -= event.relative / _k
		_place()


## щелчок или короткое касание: поставить или убрать свою точку
func _tap(at: Vector2) -> void:
	if _list_box.has_point(at) or _card_box.has_point(at):
		return
	var hud := game.sys("hud")
	var u := _unit()
	if hud.way != null:
		var tip := _screen(Vector2(hud.way.x, hud.way.z))
		if at.distance_to(tip) < 14.0 * u or at.distance_to(tip + Vector2(0, -16) * u) < 16.0 * u:
			_drop_way()
			return
	var best := INF
	var spot := Vector2.ZERO
	var key := ""
	for m: Array in _marks:
		var d := at.distance_to(_screen(m[1]))
		if d < (m[3] + 8.0) * u and d < best:
			best = d
			spot = m[1]
			key = "1" if (m[0] as String).is_valid_int() else m[0]
	if best == INF:
		spot = snap(_at + (at - _size() / 2.0) / _k)
	hud.set_way(Vector3(spot.x, Graph.y * U.STUD, spot.y), key)
	_marks = _collect(hud)
	_top.queue_redraw()


## м: ближайшее место на дороге, если она не дальше SNAP
static func snap(p: Vector2) -> Vector2:
	var near := Graph.nearest_link(Vector3(p.x, 0, p.y) / U.STUD)
	if near.is_empty() or near.dist * U.STUD > SNAP:
		return p
	var l: Dictionary = Graph.links[near.link]
	var on: Vector3 = (Graph.nodes[l.a].pos as Vector3).lerp(Graph.nodes[l.b].pos, near.t) * U.STUD
	return Vector2(on.x, on.z)


func _drop_way() -> void:
	var hud := game.sys("hud")
	if hud.way == null:
		return
	hud.clear_way()
	_marks = _collect(hud)
	_top.queue_redraw()


## point: пиксель, который остаётся на месте
func zoom(times: float, point: Vector2) -> void:
	var from := point - _size() / 2.0
	var next := clampf(_k * times, FAR * _unit(), CLOSE * _unit())
	_at += from / _k - from / next
	_k = next
	_place()


func _to_me() -> void:
	_at = _me()
	_place()


func _buttons() -> void:
	for old: Node in _root.get_children():
		if old is VBoxContainer:
			old.queue_free()
	var u := _unit()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", int(8 * u))
	for row: Array in [["×", close_window], ["+", _zoom_middle.bind(ZOOM)], ["−", _zoom_middle.bind(1.0 / ZOOM)], ["◎", _to_me]]:
		var b := Button.new()
		b.text = row[0]
		b.focus_mode = Control.FOCUS_NONE # иначе пробел и стрелки жмут кнопку
		b.custom_minimum_size = Vector2(52, 52) * u
		b.add_theme_font_size_override("font_size", int(26 * u))
		b.pressed.connect(row[1])
		box.add_child(b)
	_root.add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, int(16 * u))
	box.grow_horizontal = Control.GROW_DIRECTION_BEGIN


func _zoom_middle(times: float) -> void:
	zoom(times, _size() / 2.0)


# ---------- рисование ----------

## дороги рисуются один раз в метрах, дальше лист только двигается; заново лишь при новом масштабе
func _place() -> void:
	_at = _at.clamp(Vector2(-EDGE, -EDGE), Vector2(EDGE, EDGE))
	_roads.scale = Vector2(_k, _k)
	_roads.position = _size() / 2.0 - _at * _k
	if _drawn != _k:
		_drawn = _k
		_roads.queue_redraw()
	_top.queue_redraw()


func _paint_roads() -> void:
	# у листа нет своего размера, и Godot прятал все дороги, как только середина города уходила за край экрана.
	# Control сбрасывает этот размер перед каждым рисованием, поэтому ставим его здесь
	RenderingServer.canvas_item_set_custom_rect(_roads.get_canvas_item(), true, Rect2(-2.0 * EDGE, -2.0 * EDGE, 4.0 * EDGE, 4.0 * EDGE))
	for main: bool in [false, true]: # проспекты поверх улиц
		for key: Array in _lines:
			if key[0] == main:
				_roads.draw_multiline(_lines[key], MAIN if main else ROAD, maxf(key[1], (2.6 if main else 1.2) * _unit() / _k))


func _screen(p: Vector2) -> Vector2:
	return (p - _at) * _k + _size() / 2.0


func _text(c: Control, pos: Vector2, text: String, size: int, color: Color, middle := false) -> void:
	var x := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x / 2.0 if middle else 0.0
	c.draw_string(_font, pos - Vector2(x, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _dot(at: Vector2, mark: String, color: Color, r: float) -> void:
	if mark.begins_with("w:"): # каска, звезда, пламя, машинка
		game.sys("work").ui.icon(_top, at, r, mark.substr(2), game.sys("work").ban_left(mark.substr(2)))
		return
	_top.draw_circle(at, r + 1.5, Color(0, 0, 0, 0.6))
	_top.draw_circle(at, r, color)
	if r >= 8.0 * _unit(): # на мелкой точке букву не прочесть
		_text(_top, at + Vector2(0, r * 0.5), mark, int(r * 1.3), Color(0.06, 0.06, 0.08), true)


func _paint_top() -> void:
	if not visible or game == null:
		return
	var u := _unit()
	var hud := game.sys("hud")
	var path: PackedVector2Array = hud._guide.path
	if not hud._guide.direct and path.size() > 1:
		var line := PackedVector2Array()
		for p: Vector2 in path:
			line.append(_screen(p))
		_top.draw_polyline(line, hud.OWN if hud.own_goal() else hud.LINE, 5.0 * u, true)
	var frame := Rect2(Vector2.ZERO, _size()).grow(20.0)
	var close_up := _k >= NEAR * u * 0.9
	for a: Array in _areas:
		var mid := _screen(a[1])
		if frame.has_point(mid):
			_text(_top, mid, a[0], int(13 * u), Color(0.66, 0.70, 0.78), true)
	for m: Array in _marks:
		var at := _screen(m[1])
		if frame.has_point(at):
			_dot(at, m[0], m[2], (m[3] + (3.0 if close_up and m[3] < 8.0 else 0.0)) * u)
	if hud.way != null:
		hud.pin(_top, _screen(Vector2(hud.way.x, hud.way.z)), 10.0 * u)
	var cam := get_viewport().get_camera_3d()
	var look := -cam.global_basis.z if cam else Vector3.FORWARD
	var turn := atan2(look.x, -look.z)
	var arrow := PackedVector2Array()
	for p: Vector2 in [Vector2(0, -15), Vector2(11, 12), Vector2(0, 6), Vector2(-11, 12)]:
		arrow.append(_screen(_me()) + p.rotated(turn) * u)
	_top.draw_colored_polygon(arrow, Color.WHITE)
	arrow.append(arrow[0])
	_top.draw_polyline(arrow, Color.BLACK, 1.5 * u, true)
	_paint_list(u)
	_paint_card(u, hud)


## внизу: сколько до своей точки и кнопка «Убрать точку»
func _paint_card(u: float, hud: Node) -> void:
	_remove.visible = hud.way != null
	_card_box = Rect2()
	if hud.way == null:
		return
	var metres: float = hud._guide.left if hud.own_goal() else _me().distance_to(Vector2(hud.way.x, hud.way.z))
	var enter := game.sys("enter")
	var speed := 40.0 if enter and enter.heli_of_player() else (10.0 if enter and enter.car_of_player() else 3.0) # м/с: по воздуху, в машине и бегом
	var text := Words.f("%s, около %d мин", [hud._far(metres), maxi(1, int(ceil(metres / speed / 60.0)))])
	var name_: String = NAMES[hud.way_name][1 if Words.uz else 0] if NAMES.has(hud.way_name) else ""
	if not hud.own_goal(): # линия сейчас ведёт по делу, и без этих слов кажется, что точка не встала
		name_ = ["Поведёт, когда закончишь дело", "Ishni tugatgach, shu yerga olib boradi"][1 if Words.uz else 0]
	_remove.text = Words.t("Убрать точку")
	_remove.add_theme_font_size_override("font_size", int(16 * u))
	_remove.size = Vector2.ZERO
	var button := _remove.get_combined_minimum_size().max(Vector2(160, 40) * u)
	var wide := maxf(280.0 * u, button.x + 32.0 * u)
	var tall := (70.0 if name_ == "" else 92.0) * u + button.y
	_card_box = Rect2((_size().x - wide) / 2.0, _size().y - tall - 40.0 * u, wide, tall)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.055, 0.063, 0.078, 0.92)
	box.set_corner_radius_all(int(12 * u))
	_top.draw_style_box(box, _card_box)
	var x := _card_box.get_center().x
	var y := _card_box.position.y + 32.0 * u
	if name_ != "":
		_text(_top, Vector2(x, y - 4.0 * u), name_, int(15 * u), Color(0.66, 0.70, 0.78), true)
		y += 22.0 * u
	_text(_top, Vector2(x, y), text, int(22 * u), Color.WHITE, true)
	_remove.size = button
	_remove.position = Vector2(x - button.x / 2.0, _card_box.end.y - button.y - 14.0 * u)


## список слева: только то, что сейчас есть на карте
func _paint_list(u: float) -> void:
	var rows := {}
	for m: Array in _marks:
		var key: String = "1" if (m[0] as String).is_valid_int() else m[0]
		if NAMES.has(key) and (not rows.has(key) or m[3] > 8.0):
			rows[key] = m[2]
	var step := 27.0 * u
	var fs := int(16 * u)
	var lang := 1 if Words.uz else 0
	var help: String = ["Щелчок: своя точка. Колесо: ближе и дальше. Тяни мышью. Закрыть: %s", "Bosish: o'z nuqtangiz. G'ildirak: yaqin va uzoq. Sichqoncha bilan torting. Yopish: %s"][lang] % Keys.label("map")
	if game.sys("touch") and game.sys("touch").on:
		help = ["Коснись: своя точка. Тяни пальцем", "Teging: o'z nuqtangiz. Barmoq bilan torting"][lang]
	var at := Vector2(16, 16) * u
	var tall := (rows.size() + 1) * step + 14.0 * u
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.055, 0.063, 0.078, 0.88)
	box.set_corner_radius_all(int(10 * u))
	_list_box = Rect2(at, Vector2(250 * u, tall))
	_top.draw_style_box(box, _list_box)
	_text(_top, at + Vector2(14, 25) * u, ["Карта", "Xarita"][lang], int(20 * u), YELLOW)
	var y := at.y + step * 1.5 + 6.0 * u
	for key: String in NAMES: # всегда в одном порядке
		if not rows.has(key):
			continue
		_dot(Vector2(at.x + 24 * u, y), key, rows[key], 10.0 * u)
		_text(_top, Vector2(at.x + 44 * u, y + 5 * u), NAMES[key][lang], fs, Color.WHITE)
		y += step
	_text(_top, Vector2(_size().x / 2.0, _size().y - 16 * u), help, fs, Color(0.75, 0.78, 0.83), true)

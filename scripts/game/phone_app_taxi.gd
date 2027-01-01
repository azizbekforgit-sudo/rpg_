extends RefCounted
## «Taksichi.uz»: экран готового taxi.gd. Вкладки: заказы, карта, профиль, клиенты.

const Words := preload("res://scripts/game/words.gd")
const Economy := preload("res://scripts/game/economy.gd")
const TITLE := "Taksichi.uz"
const COLOR := Color(1.0, 0.77, 0.18)
const TABS := ["Заказы", "Карта", "Профиль", "Клиенты"]
const GREY := Color(0.66, 0.70, 0.78)
const GREEN := Color(0.18, 0.62, 0.32)
const RED := Color(0.78, 0.2, 0.2)
const SHOWN := 20 ## поездок в профиле
const MAP_HALF := 250.0 ## м: столько видно от себя, пока цели нет

var _tab := 0
var _seen := "" ## по чему понятно, что страницу пора перерисовать
var _bar: ProgressBar
var _way: Label ## сколько сейчас до пассажира
var _map: Control
var _redraw := 0.0


func icon(c: Control) -> void:
	var ink := Color(0.08, 0.08, 0.1)
	c.draw_rect(Rect2(50, 34, 30, 12), ink)
	c.draw_colored_polygon(PackedVector2Array([Vector2(40, 66), Vector2(50, 48), Vector2(80, 48), Vector2(90, 66)]), ink)
	c.draw_rect(Rect2(26, 66, 78, 22), ink)
	for x: float in [43.0, 87.0]:
		c.draw_circle(Vector2(x, 90), 10.0, ink)


func badge(phone: Node) -> int:
	return phone.unread


func closed(_phone: Node) -> void:
	_bar = null
	_way = null
	_map = null


func back(_phone: Node) -> bool:
	if _tab == 0:
		return false
	_tab = 0
	return true


func _taxi(phone: Node) -> Node:
	return phone.game.sys("taxi")


func tick(phone: Node, dt: float) -> void:
	var taxi := _taxi(phone)
	if taxi == null:
		return
	var now := "%s %s %s" % [taxi.state, taxi.offer.get("from", {}).get("stop", ""), phone.messages.size()]
	if now != _seen:
		_seen = now
		# взял заказ: сразу карта с маршрутом
		if taxi.state == "pickup" and phone.app == self:
			_tab = 1
		if phone.app == self or phone.app == null:
			phone.refresh()
	if is_instance_valid(_bar):
		_bar.value = taxi.answer_left()
	if is_instance_valid(_way) and not taxi.offer.is_empty():
		_way.text = _way_text(taxi)
	_redraw -= dt
	if is_instance_valid(_map) and _redraw <= 0.0:
		_redraw = 0.2
		_map.queue_redraw()


func build(phone: Node, box: VBoxContainer) -> void:
	_bar = null
	_way = null
	_map = null
	phone.unread = 0
	var taxi := _taxi(phone)
	if taxi == null:
		return
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 3)
	box.add_child(tabs)
	for i in TABS.size():
		var b: Button = phone.button(Words.t(TABS[i]), func() -> void:
			_tab = i
			phone.refresh(), COLOR if i == _tab else phone.PANEL)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 14)
		b.clip_text = false # ширина по слову: четыре вкладки должны читаться целиком
		tabs.add_child(b)
	match _tab:
		0: _orders(phone, box, taxi)
		1: _draw_map(phone, box, taxi)
		2: _profile(phone, box, taxi)
		3: _known(phone, box, taxi)


func _orders(phone: Node, box: VBoxContainer, taxi: Node) -> void:
	if taxi.state == "off" and taxi.offer.is_empty():
		box.add_child(phone.button(Words.t("На линии"), func() -> void:
			taxi.press_yes()
			phone.refresh(), GREEN))
		phone.label(box, Words.t("Не на линии: заказы не приходят"), 18, GREY, true)
	elif taxi.state == "line" and taxi.offer.is_empty():
		phone.label(box, Words.t("Ты на линии: жди заказ"), 22, phone.ACCENT, true)
		box.add_child(phone.button(Words.t("Уйти с линии"), func() -> void:
			taxi.press_no()
			phone.refresh()))
	if not taxi.offer.is_empty():
		_offer_card(phone, box, taxi)
	elif taxi.state in ["pickup", "board", "drive", "bye"]:
		var column: VBoxContainer = phone.card(box)
		phone.label(column, taxi.name_of(taxi.order), 26)
		phone.label(column, Words.f("Отвези пассажира: %s", [Words.t(taxi.order.title)]), 20, GREY)
		box.add_child(phone.button(Words.t("Отменить заказ"), taxi.press_no, RED))
	for i in range(phone.messages.size() - 1, -1, -1):
		phone.label(phone.card(box), phone.messages[i], 18)


func _way_text(taxi: Node) -> String:
	return Words.f("Забрать: %s", [Words.far(taxi.offer.get("now", taxi.offer.way))])


func _offer_card(phone: Node, box: VBoxContainer, taxi: Node) -> void:
	var got: Dictionary = taxi.offer
	var column: VBoxContainer = phone.card(box)
	var call: bool = got.get("call", false)
	phone.label(column, Words.f("Звонит %s", [taxi.name_of(got)]) if call else taxi.name_of(got), 26)
	phone.label(column, Words.t(taxi.LEVELS.get(taxi._level(got.who), taxi.LEVELS[1]) if call else taxi.KINDS[got.kind].title), 18, phone.ACCENT)
	phone.label(column, Words.f("Откуда: %s", [Words.t(got.from.name)]), 20)
	_way = phone.label(column, _way_text(taxi), 20)
	if got.kind != "follow":
		phone.label(column, Words.f("Куда: %s", [Words.t(got.title)]), 20)
		phone.label(column, taxi._clock_text(taxi.time_for(got.ride, got.kind)), 20, GREY)
	var sum := "%s %s" % [Economy.format_sum(taxi.price(got)), Words.t("сум")]
	if got.kind != "follow":
		sum += " · " + Words.far(got.ride)
	phone.label(column, sum, 30, Color(0.4, 0.9, 0.5))
	if got.kind != "follow" and got.ride >= taxi.FAR_FROM:
		phone.label(column, Words.t("Далеко, хорошая цена"), 20, phone.ACCENT)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.max_value = 1.0
	_bar.step = 0.001
	_bar.value = taxi.answer_left()
	_bar.custom_minimum_size = Vector2(0, 8)
	column.add_child(_bar)
	var row := HBoxContainer.new()
	column.add_child(row)
	for pair: Array in [["Ответить" if call else "Взять", taxi.press_yes, GREEN], ["Сбросить" if call else "Отказаться", taxi.press_no, RED]]:
		var press: Callable = pair[1]
		var b: Button = phone.button(Words.t(pair[0]), func() -> void:
			press.call()
			phone.refresh(), pair[2])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)


func _draw_map(phone: Node, box: VBoxContainer, taxi: Node) -> void:
	_map = Control.new()
	_map.custom_minimum_size = Vector2(0, 440)
	_map.clip_contents = true
	_map.draw.connect(_paint_map.bind(phone, _map))
	box.add_child(_map)
	if not taxi.working():
		phone.label(box, Words.t("Сейчас заказа нет"), 18, GREY, true)


## дороги из сетки hud, путь от guide и я посередине; север сверху
func _paint_map(phone: Node, view: Control) -> void:
	view.draw_rect(Rect2(Vector2.ZERO, view.size), Color(0.1, 0.12, 0.16))
	var hud: Node = phone.game.sys("hud")
	var focus: Node3D = phone.game.focus()
	if hud == null or focus == null:
		return
	var me := Vector2(focus.global_position.x, focus.global_position.z)
	var half := MAP_HALF
	var goal: Variant = hud._where()
	if goal != null:
		half = clampf(maxf(absf(goal.x - me.x), absf(goal.z - me.y)) * 1.15, MAP_HALF, 1500.0)
	var k := minf(view.size.x, view.size.y) / 2.0 / half
	var mid := view.size / 2.0
	var seen := Rect2(me - view.size / 2.0 / k, view.size / k).grow(60.0)
	var lines := PackedVector2Array()
	for cell: Array in hud._grid.values():
		for seg: Array in cell:
			if seen.has_point(seg[0]) or seen.has_point(seg[1]):
				lines.append((seg[0] - me) * k + mid)
				lines.append((seg[1] - me) * k + mid)
	if not lines.is_empty():
		view.draw_multiline(lines, Color(0.45, 0.48, 0.56), 2.0)
	if goal != null:
		var path: PackedVector2Array = hud._guide.path
		if not hud._guide.direct and path.size() > 1:
			var route := PackedVector2Array()
			for p: Vector2 in path:
				route.append((p - me) * k + mid)
			view.draw_polyline(route, hud.goal_color(), 5.0, true)
		view.draw_circle((Vector2(goal.x, goal.z) - me) * k + mid, 9.0, hud.goal_color())
	var look := -focus.global_basis.z
	var turn := atan2(look.x, -look.z)
	var arrow := PackedVector2Array()
	for p: Vector2 in [Vector2(0, -15), Vector2(11, 12), Vector2(0, 6), Vector2(-11, 12)]:
		arrow.append(mid + p.rotated(turn))
	view.draw_colored_polygon(arrow, Color.WHITE)


## кто сохранил номер: самые близкие первыми
func _known(phone: Node, box: VBoxContainer, taxi: Node) -> void:
	var clients: Node = phone.game.sys("clients")
	var list: Array = clients.known() if clients and clients.has_method("known") else []
	if list.is_empty():
		phone.label(box, Words.t("Пока никого. Довези пассажира на пять звёзд, и он сохранит твой номер"), 20, GREY, true)
		return
	for one: Dictionary in list:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		phone.card(box).add_child(row)
		var name_ := str(one.name.get("uz" if Words.uz else "ru", ""))
		var face := Label.new()
		face.text = name_.left(1)
		face.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		face.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		face.custom_minimum_size = Vector2(52, 52)
		face.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		face.add_theme_stylebox_override("normal", phone.box(COLOR, 26))
		face.add_theme_color_override("font_color", Color(0.08, 0.08, 0.1))
		face.add_theme_font_size_override("font_size", 26)
		row.add_child(face)
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(column)
		phone.label(column, name_, 20)
		phone.label(column, Words.t(taxi.LEVELS.get(int(one.level), taxi.LEVELS[1])), 16, phone.ACCENT)
		var love := clampi(int(one.love), 0, 6)
		phone.label(column, "♥".repeat(love) + "♡".repeat(6 - love), 20, Color(1.0, 0.4, 0.45))
		phone.label(column, Words.f("Поездок: %d", [int(one.rides)]), 16, GREY)


func _profile(phone: Node, box: VBoxContainer, taxi: Node) -> void:
	var p: Dictionary = taxi.profile()
	var column: VBoxContainer = phone.card(box)
	phone.label(column, Words.t("Азиз"), 30)
	if p.list.is_empty():
		phone.label(column, Words.t("Пока нет оценок"), 22, GREY)
		return
	phone.label(column, Words.f("Оценка %s ★", ["%.1f" % p.avg]), 40, phone.ACCENT)
	phone.label(column, Words.f("Поездок: %d", [p.count]), 20)
	phone.label(column, Words.f("Заработано: %s сум", [Economy.format_sum(p.earned)]), 20)
	for i in range(p.list.size() - 1, maxi(-1, p.list.size() - 1 - SHOWN), -1):
		var ride: Dictionary = p.list[i]
		var row: VBoxContainer = phone.card(box)
		phone.label(row, "%s   %s" % [str(ride.get("name", "")), "★".repeat(int(ride.get("stars", 0)))], 20)
		var words_ := str(ride.get("uz" if Words.uz else "ru", ""))
		if words_ != "":
			phone.label(row, words_, 18, GREY)

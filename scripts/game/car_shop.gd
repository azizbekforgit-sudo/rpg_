class_name CarShop
extends CanvasLayer
## Окно автосалона: купить машину, улучшить, покрасить, сменить гудок, выкатить свою из гаража.
## Деньги у economy.gd, машины и ступени хранит garage.gd, здесь только цены и кнопки. Открывает rooms.gd.

# ===== цены, сум. Расчёт в docs/plan7/PRICES.md =====
## level: с какого рейтинга таксиста продают
const SALE := [
	{kind = "gentra", title = "Gentra", price = 900000, level = 1},
	{kind = "xetchbek", title = "Хэтчбек", price = 950000, level = 1},
	{kind = "miniven", title = "Минивэн", price = 1100000, level = 2},
	{kind = "krossover", title = "Кроссовер", price = 1300000, level = 2},
	{kind = "biznes_sedan", title = "Бизнес-седан", price = 1600000, level = 3},
	{kind = "beach", title = "Кабриолет", price = 1900000, level = 4},
	{kind = "oila_jipi", title = "Семейный джип", price = 2200000, level = 4},
	{kind = "kupe_krossover", title = "Купе-кроссовер", price = 2800000, level = 5},
	{kind = "elektro", title = "Электромобиль", price = 3400000, level = 6},
	{kind = "coupe", title = "Купе", price = 4500000, level = 7},
	{kind = "sport_sedan", title = "Спорт-седан", price = 5500000, level = 8},
	{kind = "supercar", title = "Суперкар", price = 8000000, level = 10},
]
const PARTS := [
	{id = "engine", title = "Мотор", what = "быстрее разгон", prices = [150000, 350000, 800000]},
	{id = "brakes", title = "Тормоза", what = "короче путь до остановки", prices = [150000, 300000, 600000]},
	{id = "tyres", title = "Шины", what = "быстрее в повороте", prices = [150000, 300000, 600000]},
]
const PAINT := 50000
const HORN := 40000
const COLORS := [["Белый", "f2f2f0"], ["Чёрный", "17181b"], ["Серебро", "a9adb3"], ["Красный", "b81f24"], ["Синий", "1f4fa8"],
	["Голубой", "58a6d6"], ["Зелёный", "2c6e49"], ["Жёлтый", "f0b91e"], ["Оранжевый", "dd6b20"], ["Фиолетовый", "6b3fa0"],
	["Бежевый", "cdbb98"], ["Бордовый", "6a1b2d"]]
# ====================================================
const PAGES := [["buy", "КУПИТЬ"], ["tune", "УЛУЧШИТЬ"], ["garage", "ГАРАЖ"]]
const FAR := 26.0 ## м от середины салона: ушёл, окно закрылось
const Words := preload("res://scripts/game/words.gd")
const Taxi := preload("res://scripts/game/taxi.gd")

var game: Game
var _page := "buy"
var _front := Vector3.ZERO ## м: перед входом, сюда выкатывают машину
var _middle := Vector3.ZERO
var _center: CenterContainer
var _head: Label
var _tabs := {}
var _close: Button
var _scroll: ScrollContainer
var _list: VBoxContainer


func _ready() -> void:
	layer = 25
	add_to_group("windows") # menu.gd закрывает по Esc
	_center = CenterContainer.new()
	_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center.visible = false
	add_child(_center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _back(Color(0.055, 0.063, 0.078, 0.92)))
	_center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	_head = Label.new()
	_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_head.add_theme_font_size_override("font_size", 18)
	box.add_child(_head)
	var tabs := HBoxContainer.new()
	box.add_child(tabs)
	for p: Array in PAGES:
		var b := _button(p[1], _show.bind(p[0]))
		b.custom_minimum_size.x = 180
		tabs.add_child(b)
		_tabs[p[0]] = b
	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(560, 400)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	box.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_list)
	_close = _button("", close_window)
	box.add_child(_close)


static func _back(color: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(10)
	s.set_content_margin_all(10)
	return s


func _button(text: String, call_: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 44)
	b.add_theme_font_size_override("font_size", 17)
	b.add_theme_stylebox_override("normal", _back(Color(0.11, 0.12, 0.15, 0.95)))
	b.add_theme_stylebox_override("pressed", _back(Color(0.11, 0.12, 0.15, 0.95)))
	b.add_theme_stylebox_override("disabled", _back(Color(0.08, 0.085, 0.1, 0.8)))
	b.add_theme_stylebox_override("hover", _back(Color(0.2, 0.22, 0.27, 0.98)))
	b.pressed.connect(call_)
	return b


## front: место перед входом, middle: середина салона, метры
func open(page: String, front: Vector3, middle: Vector3) -> void:
	var state: Node = game.sys("state")
	if state.mode() != "PLAY":
		return
	_front = front
	_middle = middle
	state.hold("car_shop", "SHOP")
	_center.visible = true
	_show(page)
	if not Input.get_connected_joypads().is_empty():
		(_tabs[page] as Button).grab_focus()


func close_window() -> void:
	if _center.visible:
		_center.visible = false
		game.sys("state").release("car_shop")


func _process(_dt: float) -> void:
	if _center.visible and game.focus().global_position.distance_to(_middle) > FAR:
		close_window()


static func _sum(n: int) -> String:
	return preload("res://scripts/game/economy.gd").format_sum(n) + " " + Words.t("сум")


func _note(text: String) -> void:
	var hud: Node = game.sys("hud")
	if hud:
		hud.toast(text)


static func title_of(kind: String) -> String:
	for s: Dictionary in SALE:
		if s.kind == kind:
			return Words.t(s.title)
	return Words.t("Такси" if kind == "taxi" else str(Car.INFO.get(kind, {}).get("title", kind)))


## запись своей текущей машины или {}
func _mine() -> Dictionary:
	var garage: Node = game.sys("garage")
	return garage.list[garage.now] if garage and garage.now >= 0 and garage.now < garage.list.size() else {}


func _show(page: String) -> void:
	var top := _scroll.scroll_vertical if page == _page else 0
	_page = page
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	var economy: Node = game.sys("economy")
	_head.text = Words.f("Наличные %s · Уровень %d", [_sum(economy.money), economy.level()])
	for p: Array in PAGES:
		(_tabs[p[0]] as Button).text = Words.t(p[1])
	_close.text = Words.t("ЗАКРЫТЬ")
	for p: String in _tabs:
		(_tabs[p] as Button).modulate = Color(1.0, 0.82, 0.35) if p == page else Color.WHITE
	match page:
		"buy":
			_page_buy(economy)
		"tune":
			_page_tune()
		"garage":
			_page_garage()
	_scroll.set_deferred("scroll_vertical", top)


func _line(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 17)
	_list.add_child(l)


# ---------- купить ----------

func _page_buy(economy: Node) -> void:
	var have: Array = game.sys("garage").list.map(func(c: Dictionary) -> String: return c.kind)
	for s: Dictionary in SALE:
		var right := _sum(s.price)
		if s.kind in have:
			right = Words.t("уже ваша")
		elif economy.level() < s.level:
			right = Words.f("%s · с уровня %d", [_sum(s.price), s.level])
		var b := _button("%s · %s · %s" % [Words.t(s.title), right, Words.f("заказы такси ×%s", [str(Taxi.car_k(s.kind)).replace(".", ",")])], _buy.bind(s))
		b.disabled = s.kind in have or economy.level() < s.level
		_list.add_child(b)


## в миссии и на заказе машину под игроком не меняем
func _busy() -> bool:
	var story: Node = game.sys("story")
	return story != null and story.busy()


func _pay(price: int) -> bool:
	var economy: Node = game.sys("economy")
	if economy.spend(price, "car"):
		return true
	_note(Words.f("Не хватает %s", [_sum(price - economy.money)]))
	return false


func _buy(s: Dictionary) -> void:
	if _busy():
		_note(Words.t("Сначала закончите миссию"))
		return
	if not _pay(s.price):
		return
	_roll_out(game.sys("garage").add(s.kind), Words.f("Куплено: %s", [Words.t(s.title)]))


## выкатить машину из гаража на дорогу перед салоном
func _roll_out(i: int, text: String) -> void:
	var garage: Node = game.sys("garage")
	var at: Dictionary = game.sys("cars").road_spot(_front, garage.list[i].kind)
	if at.is_empty():
		_note(Words.f("%s. Дорога занята, выкатите её на странице «Гараж»", [text]))
		_show("garage")
		return
	garage.pick(i, at.pos, at.yaw)
	_note(Words.f("%s. Стоит у входа", [text]))
	close_window()


# ---------- улучшить ----------

func _page_tune() -> void:
	var mine := _mine()
	if mine.is_empty():
		_line(Words.t("Своей машины нет"))
		return
	var garage: Node = game.sys("garage")
	_line(Words.f("Машина: %s", [title_of(mine.kind)]))
	for p: Dictionary in PARTS:
		var level: int = garage.level(p.id)
		var full: bool = level >= CarPhysics.MOST
		var b := _button(Words.f("%s %d из %d · %s · %s", [Words.t(p.title), level, CarPhysics.MOST, Words.t(p.what), Words.t("готово") if full else _sum(p.prices[level])]), _upgrade.bind(p))
		b.disabled = full
		_list.add_child(b)
	_line(Words.f("Цвет, %s", [_sum(PAINT)]))
	var colors := GridContainer.new()
	colors.columns = 4
	_list.add_child(colors)
	for c: Array in COLORS:
		var b := _button(Words.t(c[0]), _paint.bind(c))
		b.custom_minimum_size.x = 134
		var dark := Color(c[1]).get_luminance() < 0.4
		b.add_theme_stylebox_override("normal", _back(Color(c[1])))
		b.add_theme_color_override("font_color", Color.WHITE if dark else Color.BLACK)
		colors.add_child(b)
	_line(Words.f("Гудок, %s", [_sum(HORN)]))
	for i in CarExtras.HORNS.size():
		var now: bool = int(mine.get("horn", 0)) == i
		var b := _button(Words.t(CarExtras.HORNS[i][0]) + (Words.t(" · стоит") if now else ""), _horn.bind(i))
		b.disabled = now
		_list.add_child(b)


func _upgrade(p: Dictionary) -> void:
	var garage: Node = game.sys("garage")
	var level: int = garage.level(p.id)
	if level >= CarPhysics.MOST or not _pay(p.prices[level]):
		return
	garage.upgrade(p.id)
	_note(Words.f("%s: ступень %d", [Words.t(p.title), level + 1]))
	_show("tune")


func _paint(c: Array) -> void:
	if _pay(PAINT):
		game.sys("garage").paint(c[1])
		_note(Words.f("Цвет: %s", [Words.t(c[0])]))
		_show("tune")


func _horn(i: int) -> void:
	if _pay(HORN):
		game.sys("garage").set_horn(i)
		_note(Words.f("Гудок: %s", [Words.t(CarExtras.HORNS[i][0])]))
		_show("tune")


# ---------- гараж ----------

func _page_garage() -> void:
	var garage: Node = game.sys("garage")
	for i: int in garage.list.size():
		var out: bool = i == garage.now and garage.car() != null
		var b := _button(title_of(garage.list[i].kind) + Words.t(" · на улице, подогнать к салону" if out else " · выкатить"), _take.bind(i))
		_list.add_child(b)
	_line(Words.t("Угнанные машины в гараж не ставят"))


func _take(i: int) -> void:
	if _busy():
		_note(Words.t("Сначала закончите миссию"))
		return
	_roll_out(i, title_of(game.sys("garage").list[i].kind))

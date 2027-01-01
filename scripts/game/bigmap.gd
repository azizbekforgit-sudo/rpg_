extends CanvasLayer
## Большая карта на M (на телефоне: нажать на мини-карту). Мир стоит. Север сверху, колесо приближает, мышь тянет.
## Сама ничего не хранит: дороги, линию пути и метки берёт у hud.gd, заказы у taxi.gd и jobs.gd, места у rooms.gd и economy.gd.
## Esc закрывает через menu.gd (группа windows).

const Words := preload("res://scripts/game/words.gd")
const Graph := preload("res://scripts/cars/road_graph.gd")
const Icons := preload("res://scripts/game/map_icons.gd")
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
const SMALL_FROM := 0.6 ## пикселей на метр: ближе этого видны магазины, курьер и дворы
const SMALL := ["shop", "courier", "yard"]
## что важнее: эти значки стоят на месте, остальные расходятся вокруг них
const FIRST := ["goal", "case", "story", "osh", "race", "fire", "birthday", "fare", "taxi", "ride"]
## подписи списка слева: рисунок -> [по-русски, по-узбекски]
const NAMES := {
	"goal": ["Цель", "Manzil"], "case": ["Нужна помощь", "Yordam kerak"], "fare": ["Такси: пассажир", "Taksi: yo'lovchi"], "courier": ["Курьер: заказы", "Kuryer: buyurtmalar"],
	"taxi": ["Твоё такси", "Taksingiz"], "ride": ["Мой транспорт", "Mening ulovim"], "repair": ["Ремонт и мойка", "Ta'mir va moyka"], "showroom": ["Автосалон и гараж", "Avtosalon va garaj"],
	"shop": ["Магазины", "Do'konlar"], "market": ["Базар и ЦУМ", "Bozor va TSUM"],
	"police": ["Полиция", "Politsiya"], "yard": ["Двор: спрятаться", "Hovli: yashirinish"], "garden": ["Сад: сюда людей", "Bog': odamlar shu yerga"],
	"w:build": ["Работа: стройка", "Ish: qurilish"], "w:police": ["Работа: полиция", "Ish: politsiya"], "w:fire": ["Работа: пожарные", "Ish: o't o'chirish"],
	"w:car": ["Служебная машина", "Xizmat mashinasi"], "w:mine": ["Моя машина", "Mening mashinam"],
	"station": ["Вокзал", "Vokzal"], "heli": ["Вертолёт", "Vertolyot"], "hokim": ["Хокимият", "Hokimiyat"], "place": ["Известное место", "Mashhur joy"],
}
## известные места: [по-русски, по-узбекски, id из places.json или имя из npc_poi.json, рисунок]
const KNOWN := [
	["ЦУМ", "TSUM", "tsum", "market"], ["Центральный базар", "Markaziy bozor", "new_markaziy_bozor", "market"], ["Рынок «Гулистан»", "«Guliston» bozori", "Рынок \"Гулистан\"", "market"],
	["Восход", "Vosxod", "new_vosxod_savdo_markazi", "place"], ["Парк", "Park", "new_park_majmua", "place"], ["Мечеть", "Masjid", "new_masjid_hovlisi", "place"],
	["Дворец «Фарход»", "«Farhod» saroyi", "farhod", "place"], ["Стадион", "Stadion", "new_sogdiyona_stadioni", "place"],
	["Горный университет", "Konchilik universiteti", "new_kon_universiteti", "place"], ["Детский театр", "Bolalar teatri", "new_bolalar_teatri", "place"],
	["Гостиница «Навои»", "«Navoiy» mehmonxonasi", "new_navoiy_mehmonxonasi_maydoni", "place"], ["Церковь", "Cherkov", "new_sergiy_ibodatxonasi", "place"],
	["Бассейн «Дельфин»", "«Delfin» basseyni", "Бассейн «Дельфин»", "place"],
]
## короткие имена районов вместо рабочих из districts.json
const AREAS := {
	mikro5 = ["5-й микрорайон", "5-mikrorayon"], mikro8 = ["8-й микрорайон", "8-mikrorayon"], amir = ["Управление комбината", "Kombinat boshqarmasi"],
	bsh = ["Северная сторона базара", "Bozorning shimoli"], kino = ["Кинотеатр O'zbekiston", "O'zbekiston kinoteatri"], mikro7 = ["Дома у стадиона", "Stadion yonidagi uylar"],
	gum = ["ГУМ и гостиница Yoshlik", "GUM va Yoshlik mehmonxonasi"], inst = ["Институты у озера", "Ko'l bo'yidagi institutlar"], yosh = ["Стадион Yoshlar", "Yoshlar stadioni"],
	shifo = ["Больничный городок", "Shifoxonalar"], dacha = ["Садовые дома", "Bog' uylari"], jshoh = ["Проспект Галаба", "G'alaba shohko'chasi"],
	ped = ["Педагогический институт", "Pedagogika instituti"], bank = ["Государственный университет", "Davlat universiteti"], vyol = ["Дорога к вокзалу", "Vokzal yo'li"],
	bogj = ["Дома у парка", "Park yonidagi uylar"], sohil = ["Горный колледж", "Konchilik kolleji"], vatan = ["Махалля Ватан", "Vatan mahallasi"],
	depo = ["Гаражи и автобаза", "Garajlar va avtobaza"], buny = ["Бунёдкор", "Bunyodkor"], orzu = ["Махалля Орзу", "Orzu mahallasi"],
	maktab16 = ["Школа № 16", "16-maktab"], farhyo = ["Сквер «Три сестры»", "«Uch opa-singil» xiyoboni"], mx18 = ["Дома у мечети", "Masjid yonidagi uylar"],
	uni = ["Молодой сад", "Yosh bog'"], mak4 = ["Школа № 4", "4-maktab"], zavod = ["Заводы и склады", "Zavodlar va omborlar"], chinor = ["9-й и 10-й районы", "9 va 10-mavzelar"],
}
## улицы, имя которых записано у заведений (places.json, street): кусок имени -> подпись
const STREETS := {"Ислама Каримова": ["проспект Ислама Каримова", "Islom Karimov shohko'chasi"], "Амира Тимура": ["улица Амира Тимура", "Amir Temur ko'chasi"], "Толстого": ["улица Толстого", "Tolstoy ko'chasi"]}

var game: Game

var _root: Control
var _roads: Control
var _top: Control
var _font: FontVariation
var _lines := {} ## [главная, ширина м] -> PackedVector2Array отрезков, метры
var _marks: Array = [] ## метки map_icons.gd
var _shown: Array = [] ## что на экране при этом масштабе: {m, off: px от места, n: сколько значков в одном}
var _shown_k := 0.0 ## при каком _k разложены
var _areas: Array = [] ## [[по-русски, по-узбекски], середина м]
var _known: Array = [] ## известные места: метки map_icons.gd
var _streets: Array = [] ## [[по-русски, по-узбекски], место м, наклон]
var _rows: Array = [] ## список миссий: [прямоугольник, метка]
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


## подписи районов, известные места и улицы; папки районов может не быть (не собрана districts.py)
func _take_areas() -> void:
	var file := "res://assets/districts/districts.json"
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(file)) if FileAccess.file_exists(file) else null
	_areas = []
	if data is Array:
		for d: Dictionary in data:
			var box: Array = d.box
			var plain := (d.name as String).get_slice(" (", 0).get_slice(":", 0).get_slice(",", 0)
			_areas.append([AREAS.get(d.id, [plain, plain]), Vector2(box[0] + box[2], box[1] + box[3]) / 2.0])
	var at := {} # id или имя -> место
	var rooms := game.sys("rooms")
	for p: Dictionary in rooms.places if rooms else []:
		at[p.get("id", "")] = Vector2(p.x, p.z) * U.STUD
		for key: String in STREETS:
			if key in str(p.get("street", "")):
				_street(STREETS[key], Vector2(p.x, p.z) * U.STUD)
	var poi: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/npc_poi.json"))
	for p: Dictionary in poi if poi is Array else []:
		if p.get("name") is String and not at.has(p.name):
			at[p.name] = Vector2(p.x, p.z) * U.STUD
	_known = []
	for k: Array in KNOWN:
		if at.has(k[2]):
			_known.append(Icons.make(k[3], at[k[2]], 11.0, {name = k[int(Words.uz)]}))


## подпись улицы вдоль дороги, на которую смотрит заведение
func _street(names: Array, by: Vector2) -> void:
	var near := Graph.nearest_link(Vector3(by.x, 0, by.y) / U.STUD)
	if near.is_empty():
		return
	var l: Dictionary = Graph.links[near.link]
	var a: Vector3 = Graph.nodes[l.a].pos * U.STUD
	var b: Vector3 = Graph.nodes[l.b].pos * U.STUD
	var along := Vector2(b.x - a.x, b.z - a.z)
	if along.x < 0.0: # буквы не вверх ногами
		along = -along
	_streets.append([names, Vector2(lerpf(a.x, b.x, near.t), lerpf(a.z, b.z, near.t)), along.angle()])


func _collect(hud: Node) -> Array:
	var out := []
	_shown_k = 0.0 # разложить заново
	var economy := game.sys("economy")
	if economy:
		for at: Vector3 in economy._shops:
			out.append(Icons.make("shop", Vector2(at.x, at.z), 8.0, {small = true}))
	var market := game.sys("shop") # супермаркет: значок у ступеней, туда и ведёт путь
	if market and not market.data.is_empty():
		var door: Array = market.data.nodes.street
		var at: Vector3 = market.at([door[0], 0.0, door[1]])
		out.append(Icons.make("shop", Vector2(at.x, at.z), 11.0, {name = ["Супермаркет", "Supermarket"][int(Words.uz)]}))
	var story := game.sys("story")
	var busy: bool = story != null and story.busy()
	var taxi := game.sys("taxi")
	var jobs := game.sys("jobs")
	if jobs and jobs.job.is_empty() and not busy and not (taxi and taxi.working()): # в миссии и на линии курьером не взять
		for door: Dictionary in jobs._doors:
			out.append(Icons.make("courier", Vector2(door.pos.x, door.pos.z) * U.STUD, 8.0, {small = true}))
	var rooms := game.sys("rooms")
	if rooms:
		for p: Dictionary in rooms.places:
			if p.kind == "CarWash":
				out.append(Icons.make("repair", Vector2(p.x, p.z) * U.STUD, 11.0))
			elif p.kind == "CarShowroom":
				out.append(Icons.make("showroom", Vector2(p.x, p.z) * U.STUD, 11.0))
	var own: Object = story.own_car() if story else null
	var enter := game.sys("enter")
	if own and not (enter and enter.car_of_player() == own):
		out.append(Icons.make("taxi", Vector2(own.global_position.x, own.global_position.z), 11.0))
	var ride: Node3D = hud.my_ride.parked() if hud.my_ride else null
	if ride:
		out.append(Icons.make("ride", Vector2(ride.global_position.x, ride.global_position.z), 11.0))
	if taxi and not taxi.offer.is_empty(): # предложен, но ещё не взят
		var stop: Vector3 = taxi.offer.from.stop
		out.append(Icons.make("fare", Vector2(stop.x, stop.z), 11.0))
	out.append_array(_known)
	for m: Dictionary in hud._map_marks():
		m.r = 12.0
		if m.icon in ["station", "hokim"]: # их знает весь город: подпись под значком
			m.name = NAMES[m.icon][int(Words.uz)]
		m.small = m.icon in SMALL and not busy # в миссии двор это место, где спрятаться
		out.append(m)
	return out


## какие значки видны при этом масштабе и где: соседние расходятся, а не влезло - собираются в один с числом
func _spread() -> void:
	if _shown_k == _k:
		return
	_shown_k = _k
	_shown = []
	var u := _unit()
	var near := _k >= SMALL_FROM * u
	var list := _marks.filter(func(m: Dictionary) -> bool: return near or not m.small)
	var rank := func(m: Dictionary) -> int:
		return 3 if m.small else (0 if m.icon in FIRST else (2 if m.icon == "place" else 1))
	var order := range(list.size())
	order.sort_custom(func(a: int, b: int) -> bool:
		var ra: int = rank.call(list[a])
		var rb: int = rank.call(list[b])
		return ra < rb or ra == rb and a < b)
	for i: int in order:
		var m: Dictionary = list[i]
		var p: Vector2 = m.pos * _k
		var hit := _touching(p, m.r * u)
		if hit.is_empty():
			_shown.append({m = m, off = Vector2.ZERO, n = 1})
			continue
		if m.small and hit.m.icon == m.icon:
			hit.n += 1
			continue
		var placed := false
		for ring in 2:
			for k in 8:
				var off: Vector2 = Vector2.from_angle(k * TAU / 8.0) * (m.r + 14.0) * (ring + 1.0) * u
				if _touching(p + off, m.r * u).is_empty():
					_shown.append({m = m, off = off, n = 1})
					placed = true
					break
			if placed:
				break
		if not placed:
			hit.n += 1


## уже разложенный значок, на который ложится круг r в p (пиксели от начала карты)
func _touching(p: Vector2, r: float) -> Dictionary:
	for s: Dictionary in _shown:
		if (s.m.pos * _k + s.off).distance_to(p) < r + (s.m.r + 2.0) * _unit():
			return s
	return {}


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
	if _card_box.has_point(at):
		return
	var hud := game.sys("hud")
	var u := _unit()
	if hud.way != null:
		var tip := _screen(Vector2(hud.way.x, hud.way.z))
		if at.distance_to(tip) < 14.0 * u or at.distance_to(tip + Vector2(0, -16) * u) < 16.0 * u:
			_drop_way()
			return
	for row: Array in _rows: # список миссий слева
		if row[0].has_point(at):
			_aim_at(row[1])
			return
	if _list_box.has_point(at):
		return
	var best := INF
	var hit := {}
	for s: Dictionary in _shown:
		var d := at.distance_to(_screen(s.m.pos) + s.off)
		if d < (s.m.r + 6.0) * u and d < best:
			best = d
			hit = s.m
	if not hit.is_empty():
		_aim_at(hit)
		return
	var spot := snap(_at + (at - _size() / 2.0) / _k)
	hud.set_way(Vector3(spot.x, Graph.y * U.STUD, spot.y))
	_refresh()


func _aim_at(m: Dictionary) -> void:
	game.sys("hud").set_way(Vector3(m.pos.x, Graph.y * U.STUD, m.pos.y), m.name if m.name != "" else m.icon)
	_refresh()


func _refresh() -> void:
	_marks = _collect(game.sys("hud"))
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
	_refresh()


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


func _dot(at: Vector2, m: Dictionary, r: float) -> void:
	game.sys("hud").draw_mark(_top, at, r, m)


## подпись, если место под неё свободно; taken: что уже занято
func _label(taken: Array, mid: Vector2, text: String, size: int, color: Color, angle := 0.0) -> void:
	var wide := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var half := Vector2(absf(cos(angle)) * wide + absf(sin(angle)) * size, absf(sin(angle)) * wide + absf(cos(angle)) * size) / 2.0
	var box := Rect2(mid - half, half * 2.0).grow(2.0)
	if taken.any(func(r: Rect2) -> bool: return r.intersects(box)):
		return
	taken.append(box)
	_top.draw_set_transform(mid, angle)
	var from := Vector2(-wide / 2.0, size * 0.36)
	_top.draw_string_outline(_font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, int(size * 0.35), Color(BACK, 0.9))
	_top.draw_string(_font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
	_top.draw_set_transform(Vector2.ZERO)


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
		var line_color: Color = hud.OWN if hud.own_goal() else hud.LINE
		_top.draw_polyline(line, line_color, 5.0 * u, true)
		var goal: Variant = hud._where()
		if goal != null and hud._guide.rest > 5.0: # от обочины пешком
			_top.draw_dashed_line(line[line.size() - 1], _screen(Vector2(goal.x, goal.z)), line_color, 2.5 * u, 7.0 * u)
	var frame := Rect2(Vector2.ZERO, _size()).grow(20.0)
	_spread()
	var lang := int(Words.uz)
	var taken := [_list_box, Rect2(0, _size().y - 36.0 * u, _size().x, 36.0 * u)]
	if hud.way != null:
		taken.append(_card_box)
	for s: Dictionary in _shown:
		var at: Vector2 = _screen(s.m.pos) + s.off
		if not frame.has_point(at):
			continue
		if s.off != Vector2.ZERO: # сдвинут: ниточка к настоящему месту
			_top.draw_line(_screen(s.m.pos), at, Color(1, 1, 1, 0.45), 1.5 * u, true)
		_dot(at, s.m, s.m.r * u)
		taken.append(Rect2(at - Vector2(s.m.r, s.m.r) * u, Vector2(s.m.r, s.m.r) * 2.0 * u))
		if s.n > 1:
			var c: Vector2 = at + Vector2(s.m.r, -s.m.r) * 0.8 * u
			_top.draw_circle(c, 8.0 * u, Color.WHITE)
			_text(_top, c + Vector2(0, 4.0 * u), str(s.n), int(11 * u), Color.BLACK, true)
	for s: Dictionary in _shown: # сначала имена мест, потом улицы, потом районы
		if s.m.name != "" and not s.m.small:
			_label(taken, _screen(s.m.pos) + s.off + Vector2(0, s.m.r + 9.0) * u, s.m.name, int(14 * u), Color.WHITE)
	for st: Array in _streets:
		_label(taken, _screen(st[1]), st[0][lang], int(12 * u), Color(0.98, 0.86, 0.55), st[2])
	for a: Array in _areas:
		_label(taken, _screen(a[1]), a[0][lang], int(13 * u), Color(0.66, 0.70, 0.78))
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
	var name_: String = NAMES[hud.way_name][1 if Words.uz else 0] if NAMES.has(hud.way_name) else (hud.way_name if hud.way_name.length() > 2 else "") # буква: из старого сохранения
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


## список слева: миссии (щелчок ставит точку), под ними какие значки сейчас на карте
func _paint_list(u: float) -> void:
	var lang := int(Words.uz)
	var missions := _marks.filter(func(m: Dictionary) -> bool: return m.id != "")
	var kinds := {}
	for s: Dictionary in _shown:
		if s.m.id == "" and NAMES.has(s.m.icon) and not kinds.has(s.m.icon):
			kinds[s.m.icon] = s.m
	var help: String = ["Щелчок: своя точка. Колесо: ближе и дальше. Тяни мышью. Закрыть: %s", "Bosish: o'z nuqtangiz. G'ildirak: yaqin va uzoq. Sichqoncha bilan torting. Yopish: %s"][lang] % Keys.label("map")
	if game.sys("touch") and game.sys("touch").on:
		help = ["Коснись: своя точка. Тяни пальцем", "Teging: o'z nuqtangiz. Barmoq bilan torting"][lang]
	var lines := kinds.size() + 1 + (missions.size() + 1 if not missions.is_empty() else 0)
	var step := minf(27.0 * u, (_size().y - 80.0 * u) / lines)
	var fs := int(minf(16.0 * u, step * 0.62))
	var at := Vector2(16, 16) * u
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.055, 0.063, 0.078, 0.88)
	box.set_corner_radius_all(int(10 * u))
	_list_box = Rect2(at, Vector2(250 * u, lines * step + 14.0 * u))
	_top.draw_style_box(box, _list_box)
	var y := at.y + 7.0 * u + step / 2.0
	_rows = []
	if not missions.is_empty():
		_text(_top, Vector2(at.x + 14 * u, y + fs * 0.4), ["Миссии", "Missiyalar"][lang], int(fs * 1.2), YELLOW)
		y += step
		for m: Dictionary in missions:
			var row := Rect2(at.x + 4.0 * u, y - step / 2.0, _list_box.size.x - 8.0 * u, step)
			if row.has_point(_top.get_local_mouse_position()):
				_top.draw_rect(row, Color(1, 1, 1, 0.10))
			_rows.append([row, m])
			_dot(Vector2(at.x + 24 * u, y), m, step * 0.37)
			_top.draw_string(_font, Vector2(at.x + 44 * u, y + fs * 0.35), m.name, HORIZONTAL_ALIGNMENT_LEFT, 200.0 * u, fs, Icons.DONE if m.done else Color.WHITE)
			y += step
	_text(_top, Vector2(at.x + 14 * u, y + fs * 0.4), ["Карта", "Xarita"][lang], int(fs * 1.2), YELLOW)
	y += step
	for key: String in NAMES: # всегда в одном порядке
		if not kinds.has(key):
			continue
		_dot(Vector2(at.x + 24 * u, y), kinds[key], step * 0.37)
		_text(_top, Vector2(at.x + 44 * u, y + fs * 0.35), NAMES[key][lang], fs, Color.WHITE)
		y += step
	_text(_top, Vector2(_size().x / 2.0, _size().y - 16 * u), help, int(16 * u), Color(0.75, 0.78, 0.83), true)

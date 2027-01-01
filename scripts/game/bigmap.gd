extends CanvasLayer
## Большая карта на M (на телефоне: нажать на мини-карту). Мир стоит. Север сверху, колесо приближает, мышь тянет.
## Сама ничего не хранит: дороги, линию пути и метки берёт у hud.gd, заказы у taxi.gd и jobs.gd, места у rooms.gd и economy.gd.
## Esc закрывает через menu.gd (группа windows).

const Words := preload("res://scripts/game/words.gd")
const Graph := preload("res://scripts/cars/road_graph.gd")
const Icons := preload("res://scripts/game/map_icons.gd")
const Zones := preload("res://scripts/people/npc_zones.gd")
const INK := UiColors.INK
const SNAP := 40.0 ## м: ближе этого точка встаёт на дорогу
const TAP_MOVE := 6.0 ## пикселей на высоте 720: дальше это уже перетаскивание
const TAP_TIME := 300 ## мс
const NEAR := 0.45 ## пикселей на метр при открытии (на экране высотой 720)
const FAR := 0.11 ## самый общий вид: весь город
const CLOSE := 2.0 ## самый крупный вид
const ZOOM := 1.25 ## шаг колеса и кнопок
const MOVE := 900.0 ## пикселей в секунду: карту двигают клавиши ходьбы или стик
const EDGE := 3600.0 ## м от середины города: дальше карту не утащить
const HOUSES_FROM := 0.3 ## пикселей на метр (на высоте 720): на более общем виде домов нет
const SMALL_FROM := 0.6 ## ближе этого видны курьер и дворы
const SMALL := ["courier", "yard"]
const SAME := 80.0 ## м: соседние ларьки это один значок
const GLIDE := 7.0 ## как быстро карта подъезжает к выбранному
const SHEET := 1080.0 ## образец нарисован на этой высоте: отступы и буквы ниже в его пикселях
const SIDE := 56.0 ## поля экрана
const LIST_WIDE := 330.0
const ROW := 38.0
const BIG := ["goal", "case", "story", "osh", "race", "fire", "birthday", "fare"] ## значок крупнее и никогда не прячется
const NO_ICON := ["place", "hokim", "station"] ## место: только подпись
const ORDER := ["lawn", "walk", "water", "bld", "road", "main"] ## слои снизу вверх
const ROADS := {"road": UiColors.ROAD, "main": UiColors.ROAD_MAIN}
## виды меток в том порядке, как в списке: рисунок -> [по-русски, по-узбекски]
const NAMES := {
	"goal": ["Цель", "Manzil"], "case": ["Человеку нужна помощь", "Odamga yordam kerak"], "fare": ["Пассажир", "Yo'lovchi"],
	"garden": ["Сад: сюда людей", "Bog': odamlar shu yerga"], "yard": ["Двор: спрятаться", "Hovli: yashirinish"],
	"shop": ["Магазины", "Do'konlar"], "cafe": ["Кафе", "Kafe"], "market": ["Базар и ЦУМ", "Bozor va TSUM"],
	"repair": ["Ремонт и мойка", "Ta'mir va moyka"], "showroom": ["Автосалон", "Avtosalon"],
	"w:build": ["Работа: стройка", "Ish: qurilish"], "w:police": ["Работа: милиция", "Ish: militsiya"], "w:fire": ["Работа: пожарные", "Ish: o't o'chirish"],
	"courier": ["Курьер: заказы", "Kuryer: buyurtmalar"], "police": ["Милиция", "Militsiya"],
	"taxi": ["Твоё такси", "Taksingiz"], "ride": ["Мой транспорт", "Mening ulovim"], "w:mine": ["Моя машина", "Mening mashinam"], "w:car": ["Служебная машина", "Xizmat mashinasi"],
	"heli": ["Вертолёт", "Vertolyot"], "station": ["Вокзал", "Vokzal"], "hokim": ["Хокимият", "Hokimiyat"], "place": ["Известное место", "Mashhur joy"],
}
## одно место этого вида: в карточке выбранного
const ONE := {"shop": ["Магазин", "Do'kon"], "market": ["Базар", "Bozor"], "courier": ["Заказ курьеру", "Kuryerga buyurtma"]}
## известные места: [по-русски, по-узбекски, id из places.json или имя из npc_poi.json, рисунок]
const KNOWN := [
	["ЦУМ", "TSUM", "tsum", "market"], ["Центральный базар", "Markaziy bozor", "new_markaziy_bozor", "market"], ["Рынок «Гулистан»", "«Guliston» bozori", "Рынок \"Гулистан\"", "market"],
	["Цветочный рынок", "Gul bozori", "Цветочный рынок", "place"], ["Дворец спорта", "Sport saroyi", "sport", "place"],
	["Восход", "Vosxod", "new_vosxod_savdo_markazi", "place"], ["Парк", "Park", "new_park_majmua", "place"], ["Мечеть", "Masjid", "new_masjid_hovlisi", "place"],
	["Дворец «Фарход»", "«Farhod» saroyi", "farhod", "place"], ["Стадион «Согдиана»", "«So'g'diyona» stadioni", "new_sogdiyona_stadioni", "place"],
	["Горный университет", "Konchilik universiteti", "new_kon_universiteti", "place"], ["Детский театр", "Bolalar teatri", "new_bolalar_teatri", "place"],
	["Гостиница «Навои»", "«Navoiy» mehmonxonasi", "new_navoiy_mehmonxonasi_maydoni", "place"], ["Церковь", "Cherkov", "new_sergiy_ibodatxonasi", "place"],
	["Бассейн «Дельфин»", "«Delfin» basseyni", "Бассейн «Дельфин»", "place"],
]
## вкладки паузы: [id, по-русски, по-узбекски, нажимается]. Открыта всегда «Карта»
const TABS := [["map", "Карта", "Xarita", true], ["tasks", "Задания", "Topshiriqlar", false], ["phone", "Телефон", "Telefon", false],
	["stats", "Статистика", "Statistika", false], ["settings", "Настройки", "Sozlamalar", true]]
const DAYS := [["Понедельник", "Dushanba"], ["Вторник", "Seshanba"], ["Среда", "Chorshanba"], ["Четверг", "Payshanba"], ["Пятница", "Juma"], ["Суббота", "Shanba"], ["Воскресенье", "Yakshanba"]]
const FIRST_DAY := 2 ## игра начинается в среду
const AREA_LONG := 16 ## знаков: длиннее уже служебное имя, его не пишем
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

var game: Game

var _root: Control
var _roads: Control
var _top: Control
var _font: FontVariation
var _caps: FontVariation ## вкладки: буквы чуть шире
var _wide: FontVariation ## районы: вразрядку
var _lines := {} ## [главная, ширина м] -> PackedVector2Array отрезков, метры
var _mesh := {} ## слой -> ArrayMesh в метрах
var _task := -1 ## слои собираются в другом потоке
var _made := {} ## что он собрал: слой -> MapShapes.Pack
var _marks: Array = [] ## метки map_icons.gd
var _shown: Array = [] ## какие значки видны при этом масштабе
var _shown_k := 0.0 ## при каком _k отобраны
var _areas: Array = [] ## [[по-русски, по-узбекски], середина м]
var _known: Array = [] ## известные места: метки map_icons.gd
var _items: Array = [] ## строки списка справа: {m, text, all: метки этого вида}
var _list_open := false ## на телефоне список свёрнут в кнопку
var _at := Vector2.ZERO ## м: что в середине экрана
var _to: Variant = null ## м: куда карта плавно едет
var _k := NEAR ## пикселей на метр
var _drawn := 0.0 ## при каком _k нарисован лист
var _press := Vector2.INF ## где нажали; INF: это уже не щелчок
var _pressed_at := 0
var _on_plate := false ## нажали на шапку, список или карточку: карту не тянуть
# что где нарисовано в этом кадре, px: по этому ищем щелчок
var _tabs: Array = [] ## [прямоугольник, id]
var _rows: Array = [] ## [прямоугольник, строка из _items]
var _names: Array = [] ## подписи мест: [прямоугольник, метка]
var _plates: Array = [] ## всё, под чем карты не видно
var _drop_box := Rect2() ## крестик карточки
var _list_button := Rect2()


func _ready() -> void:
	layer = 35
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	add_to_group("windows")
	_font = FontVariation.new()
	_font.base_font = ThemeDB.fallback_font
	_font.variation_embolden = 0.6
	_wide = _font.duplicate()
	_caps = _font.duplicate()
	_root = ColorRect.new()
	_root.color = UiColors.LAND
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


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)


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
	_bake()
	_refresh()
	_wide.spacing_glyph = roundi(7.0 * _sign())
	_caps.spacing_glyph = maxi(1, roundi(1.5 * _px()))
	_list_open = not _touch()
	_to = null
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


func _touch() -> bool:
	var touch := game.sys("touch")
	return touch != null and touch.on


## пиксель образца для шапки, списка и карточки. На телефоне крупнее, чтобы попасть пальцем; в маленьком окне, чтобы прочесть
func _px() -> float:
	var s := _size().y / SHEET
	return s * (1.5 if _touch() else clampf(SHEET / maxf(1.0, get_window().size.y), 1.0, 1.25))


## то же для значков и подписей на карте
func _sign() -> float:
	return _size().y / SHEET * 1.25 if _touch() else _px()


static func _say(pair: Array) -> String:
	return pair[int(Words.uz)]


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


## слои собираются один раз в другом потоке: дороги сразу, дома, газоны и вода, когда MapShapes прочитает файл
func _bake() -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		for layer: String in _made:
			var mesh := ArrayMesh.new()
			if not _made[layer].index.is_empty():
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _made[layer].done().arrays)
			_mesh[layer] = mesh
		_made = {}
		_roads.queue_redraw()
	var packs := {}
	if not _mesh.has("bld") and MapShapes.ready():
		for layer: String in ["lawn", "walk", "water", "bld"]:
			packs[layer] = MapShapes.packs(layer)
	var lines := {} if _mesh.has("main") else _lines
	if not packs.is_empty() or not lines.is_empty():
		_task = WorkerThreadPool.add_task(_build.bind(packs, lines, _made))


## out: слой -> MapShapes.Pack на весь город
static func _build(packs: Dictionary, lines: Dictionary, out: Dictionary) -> void:
	for layer: String in packs:
		var all := MapShapes.Pack.new()
		for part: Dictionary in packs[layer].values(): # клетки в одну сетку: один вызов рисования на слой
			var from := all.points.size()
			all.points.append_array(part.arrays[Mesh.ARRAY_VERTEX])
			all.colors.append_array(part.arrays[Mesh.ARRAY_COLOR])
			for i: int in part.arrays[Mesh.ARRAY_INDEX]:
				all.index.append(from + i)
		out[layer] = all
	if lines.is_empty():
		return
	for layer: String in ROADS:
		var color: Color = ROADS[layer]
		var clear := Color(color, 0.0)
		var all := MapShapes.Pack.new()
		var round_at := {} # на стыке кусков круг: без него на повороте щель
		for key: Array in lines:
			if key[0] != (layer == "main"):
				continue
			var half: float = key[1] / 2.0
			var line: PackedVector2Array = lines[key]
			for i in range(0, line.size(), 2):
				var a := line[i]
				var b := line[i + 1]
				var side := (b - a).normalized().orthogonal()
				var near := side * half
				var far := side * (half + MapShapes.EDGE)
				var ids: Array[int] = []
				for p: Vector2 in [a + near, b + near, a - near, b - near]:
					ids.append(all.add(p, color))
				for p: Vector2 in [a + far, b + far, a - far, b - far]:
					ids.append(all.add(p, clear))
				all.quad(ids[0], ids[1], ids[3], ids[2])
				all.quad(ids[0], ids[1], ids[5], ids[4]) # мягкая кромка
				all.quad(ids[2], ids[3], ids[7], ids[6])
				for end: Vector2 in [a, b]:
					round_at[end] = maxf(half, round_at.get(end, 0.0))
		for at: Vector2 in round_at:
			var from := all.points.size()
			for i in 12:
				var way := Vector2.from_angle(i * TAU / 12.0)
				all.add(at + way * round_at[at], color)
				all.add(at + way * (round_at[at] + MapShapes.EDGE), clear)
			for i in 12:
				var n := from + i * 2
				var k := from + (i + 1) % 12 * 2
				all.quad(n, k, k + 1, n + 1)
				if i > 0 and i < 11:
					all.index.append_array(PackedInt32Array([from, n, k]))
		out[layer] = all


## подписи районов и известные места; папки районов может не быть (не собрана districts.py)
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
	var poi: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/npc_poi.json"))
	for p: Dictionary in poi if poi is Array else []:
		if p.get("name") is String and not at.has(p.name):
			at[p.name] = Vector2(p.x, p.z) * U.STUD
	_known = []
	for k: Array in KNOWN:
		if at.has(k[2]):
			_known.append([k, at[k[2]]])


## значок места, если рядом ещё нет такого же
func _add_place(out: Array, icon: String, at: Vector2, name_ := "") -> void:
	if not out.any(func(m: Dictionary) -> bool: return m.icon == icon and m.pos.distance_to(at) < SAME):
		out.append(Icons.make(icon, at, 12.5, {name = name_}))


func _collect(hud: Node) -> Array:
	var out := []
	_shown_k = 0.0 # отобрать заново
	var market := game.sys("shop") # супермаркет: значок у ступеней, туда и ведёт путь
	if market and not market.data.is_empty():
		var door: Array = market.data.nodes.street
		var at: Vector3 = market.at([door[0], 0.0, door[1]])
		_add_place(out, "shop", Vector2(at.x, at.z), _say(["Супермаркет", "Supermarket"]))
	var rooms := game.sys("rooms")
	if rooms:
		for p: Dictionary in rooms.places:
			var icon: String = {"CarWash": "repair", "CarShowroom": "showroom", "Cafe": "cafe", "FoodShop": "shop"}.get(p.kind, "")
			if icon != "":
				_add_place(out, icon, Vector2(p.x, p.z) * U.STUD, "«%s»" % p.name if p.get("name") is String else "")
	var economy := game.sys("economy")
	if economy:
		for at: Vector3 in economy._shops:
			_add_place(out, "shop", Vector2(at.x, at.z))
	var story := game.sys("story")
	var busy: bool = story != null and story.busy()
	var taxi := game.sys("taxi")
	var jobs := game.sys("jobs")
	if jobs and jobs.job.is_empty() and not busy and not (taxi and taxi.working()): # в миссии и на линии курьером не взять
		for door: Dictionary in jobs._doors:
			out.append(Icons.make("courier", Vector2(door.pos.x, door.pos.z) * U.STUD, 12.5, {small = true}))
	var own: Object = story.own_car() if story else null
	var enter := game.sys("enter")
	if own and not (enter and enter.car_of_player() == own):
		out.append(Icons.make("taxi", Vector2(own.global_position.x, own.global_position.z), 12.5))
	var ride: Node3D = hud.my_ride.parked() if hud.my_ride else null
	if ride:
		out.append(Icons.make("ride", Vector2(ride.global_position.x, ride.global_position.z), 12.5))
	if taxi and not taxi.offer.is_empty(): # предложен, но ещё не взят
		var stop: Vector3 = taxi.offer.from.stop
		out.append(Icons.make("fare", Vector2(stop.x, stop.z), 15.0))
	for k: Array in _known:
		out.append(Icons.make(k[0][3], k[1], 12.5, {name = _say(k[0]), label = true}))
	var work := game.sys("work")
	for m: Dictionary in hud._map_marks():
		m.r = 15.0 if m.icon in BIG else 12.5
		if m.icon in NO_ICON: # их знает весь город: подпись
			m.name = _say(NAMES[m.icon])
			m.label = true
		elif m.icon == "goal":
			m.color = hud.goal_color()
		elif m.icon.begins_with("w:") and work:
			m.shut = work.ban_left(m.icon.substr(2)) > 0.0
		m.small = m.icon in SMALL and not busy # в миссии двор это место, где спрятаться
		out.append(m)
	return out


## строки списка справа: миссии поимённо, потом случаи, потом места по видам
func _listed() -> Array:
	var out := []
	for m: Dictionary in _marks:
		if m.id != "":
			out.append({m = m, text = _say(["Сюжет: %s", "Syujet: %s"]) % m.name if m.id.begins_with("chapter") else m.name, all = [m]})
	for icon: String in NAMES: # всегда в одном порядке
		var all := _marks.filter(func(m: Dictionary) -> bool: return m.icon == icon and m.id == "")
		if not all.is_empty() and icon not in NO_ICON:
			out.append({m = all[0], text = _say(NAMES[icon]), all = all})
	return out


## какие значки видны при этом масштабе: важные всегда, остальные, если не ложатся на соседний
func _spread() -> void:
	if _shown_k == _k:
		return
	_shown_k = _k
	_shown = []
	var s := _sign()
	var near := _k >= SMALL_FROM * _unit()
	for must: bool in [true, false]:
		for m: Dictionary in _marks:
			if (m.icon in BIG) != must or m.icon in NO_ICON or m.small and not near:
				continue
			if must or not _shown.any(func(o: Dictionary) -> bool:
					return o.pos.distance_to(m.pos) * _k < (o.r + m.r) * s * (0.9 if o.icon == m.icon else 0.5)):
				_shown.append(m)


## метка, на которой стоит своя точка; {}: точка просто на дороге или её нет
func _chosen(hud: Node) -> Dictionary:
	if hud.way == null:
		return {}
	var at := Vector2(hud.way.x, hud.way.z)
	var here := _marks.filter(func(m: Dictionary) -> bool: return m.pos.distance_to(at) < 1.0)
	for m: Dictionary in here:
		if hud.way_name in [m.name, m.icon]:
			return m
	return here[0] if not here.is_empty() else {}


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
	_bake()
	_top.queue_redraw()
	var way := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if way != Vector2.ZERO:
		_to = null
		_at += way * MOVE * dt / _k
		_place()
	elif _to != null:
		_at = _at.lerp(_to, 1.0 - exp(-GLIDE * dt))
		if _at.distance_to(_to) * _k < 0.5:
			_at = _to
			_to = null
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
			_on_plate = _over_plate(event.position)
		elif _press != Vector2.INF:
			_press = Vector2.INF
			if _on_plate:
				_tap_plate(event.position)
			elif Time.get_ticks_msec() - _pressed_at < TAP_TIME:
				_tap(event.position)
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
		if not _on_plate:
			_to = null
			_at -= event.relative / _k
			_place()


func _over_plate(at: Vector2) -> bool:
	return _plates.any(func(r: Rect2) -> bool: return r.has_point(at))


## щелчок по шапке, списку или карточке
func _tap_plate(at: Vector2) -> void:
	for tab: Array in _tabs:
		if tab[0].has_point(at) and tab[1] == "settings":
			_settings()
			return
	if _list_button.has_point(at):
		_list_open = not _list_open
	elif _drop_box.has_point(at):
		_drop_way()
	for row: Array in _rows:
		if row[0].has_point(at):
			var me := _me()
			var best: Dictionary = row[1].all.reduce(func(a: Dictionary, b: Dictionary) -> Dictionary:
				return b if me.distance_squared_to(b.pos) < me.distance_squared_to(a.pos) else a)
			_aim_at(best)
			_to = best.pos + (Vector2(LIST_WIDE / 2.0 * _px() / _k, 0.0) if not _touch() else Vector2.ZERO) # посередине того, что не закрыто списком
			if _touch():
				_list_open = false
			return


## щелчок или короткое касание карты: поставить или убрать свою точку
func _tap(at: Vector2) -> void:
	var hud := game.sys("hud")
	var s := _sign()
	if hud.way != null and at.distance_to(_screen(Vector2(hud.way.x, hud.way.z))) < 20.0 * s:
		_drop_way()
		return
	var best := INF
	var hit := {}
	for m: Dictionary in _shown:
		var d := at.distance_to(_screen(m.pos))
		if d < (m.r + 8.0) * s and d < best:
			best = d
			hit = m
	if hit.is_empty():
		for one: Array in _names:
			if one[0].has_point(at):
				hit = one[1]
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
	_items = _listed()
	_top.queue_redraw()


## вкладка «Настройки»: та же страница, что в паузе по Esc
func _settings() -> void:
	var menu := game.sys("menu")
	if menu == null:
		return
	menu.open_pause()
	menu._show_settings(true)
	close_window()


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
	_to = null
	var from := point - _size() / 2.0
	var next := clampf(_k * times, FAR * _unit(), CLOSE * _unit())
	_at += from / _k - from / next
	_k = next
	_place()


func _to_me() -> void:
	_to = _me()


## кнопки справа внизу: только на сенсорном экране, на ПК это колесо и клавиши
func _buttons() -> void:
	for old: Node in _root.get_children():
		if old is HBoxContainer:
			old.queue_free()
	if not _touch():
		return
	var p := _px()
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", int(8 * p))
	for row: Array in [["◎", _to_me], ["−", _zoom_middle.bind(1.0 / ZOOM)], ["+", _zoom_middle.bind(ZOOM)], ["×", close_window]]:
		var b := Button.new()
		b.text = row[0]
		b.focus_mode = Control.FOCUS_NONE # иначе пробел и стрелки жмут кнопку
		b.custom_minimum_size = Vector2(52, 52) * p
		b.add_theme_font_size_override("font_size", int(26 * p))
		for look: String in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(look, _plate(Color.WHITE if look == "pressed" else UiColors.PLATE, 8.0 * p))
		b.add_theme_color_override("font_pressed_color", INK)
		b.pressed.connect(row[1])
		box.add_child(b)
	_root.add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, int(24 * p))
	box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN


func _zoom_middle(times: float) -> void:
	zoom(times, _size() / 2.0)


# ---------- рисование ----------

## лист города рисуется один раз в метрах, дальше только двигается; заново лишь при новом масштабе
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
	for layer: String in ORDER:
		if layer == "bld" and _k < HOUSES_FROM * _unit():
			continue
		if _mesh.has(layer):
			_roads.draw_mesh(_mesh[layer], null)
		if ROADS.has(layer): # на общем виде дорога тоньше пикселя: рисуем её не уже этого
			var least := (3.0 if layer == "main" else 1.2) * _unit() / _k
			for key: Array in _lines:
				if key[0] == (layer == "main") and (key[1] < least or not _mesh.has(layer)):
					_roads.draw_multiline(_lines[key], ROADS[layer], maxf(key[1], least))


func _screen(p: Vector2) -> Vector2:
	return (p - _at) * _k + _size() / 2.0


static func _plate(color: Color, radius := 0.0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(int(radius))
	return box


func _wide_of(text: String, size: int, font: Font) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


## строка, у которой at это середина высоты; align: 0 слева, 0.5 по центру, 1 справа. Возвращает ширину
func _text(at: Vector2, text: String, size: int, color: Color, align := 0.0, font: Font = _font) -> float:
	var wide := _wide_of(text, size, font)
	_top.draw_string(font, at + Vector2(-wide * align, size * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
	return wide


## место подписи с серединой mid или пусто, если оно занято; taken: что уже занято
func _room(taken: Array, mid: Vector2, text: String, size: int, font: Font) -> Rect2:
	var half := Vector2(_wide_of(text, size, font), size * 1.1) / 2.0
	var box := Rect2(mid - half, half * 2.0).grow(2.0)
	if not Rect2(Vector2.ZERO, _size()).intersects(box) or taken.any(func(r: Rect2) -> bool: return r.intersects(box)):
		return Rect2()
	taken.append(box)
	return box


## прямоугольник, который плавно темнеет: a и b цвет двух его сторон
func _shade(r: Rect2, a: Color, b: Color, down := true) -> void:
	_top.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([a, a, b, b] if down else [a, b, b, a]))


func _paint_top() -> void:
	if not visible or game == null:
		return
	var s := _sign()
	var hud := game.sys("hud")
	var chosen := _chosen(hud)
	_lay_out(hud)
	_spread()
	_paint_map_names(s, hud, chosen)
	var v := _size()
	var p := _px()
	_shade(Rect2(0, 0, v.x * 0.16, v.y), Color(INK, 0.28), Color(INK, 0.0), false)
	_shade(Rect2(v.x * 0.84, 0, v.x * 0.16, v.y), Color(INK, 0.0), Color(INK, 0.28), false)
	_shade(Rect2(0, 0, v.x, 200.0 * p), Color(INK, 0.88), Color(INK, 0.0))
	_shade(Rect2(0, v.y - 200.0 * p, v.x, 200.0 * p), Color(INK, 0.0), Color(INK, 0.82))
	_paint_arrow(s)
	_paint_head(p)
	_paint_list(p, chosen)
	_paint_card(p, hud, chosen)
	_paint_keys(p)


## где стоят шапка, список и карточка: значков и подписей под ними нет, щелчок по ним не по карте
func _lay_out(hud: Node) -> void:
	var v := _size()
	var p := _px()
	var wide := v.x - 2.0 * SIDE * p
	var tabs := TABS.filter(func(t: Array) -> bool: return t[3] or not _touch())
	var one := (wide - 4.0 * p * (tabs.size() - 1)) / tabs.size()
	_tabs = []
	for i in tabs.size():
		_tabs.append([Rect2(SIDE * p + i * (one + 4.0 * p), 86.0 * p, one, 40.0 * p), tabs[i][0], tabs[i]])
	_plates = [Rect2(0, 0, v.x, 130.0 * p)]
	_rows = []
	_list_button = Rect2()
	var top := 150.0 * p
	if _touch():
		_list_button = Rect2(v.x - (SIDE + 130.0) * p, 138.0 * p, 130.0 * p, 44.0 * p)
		_plates.append(_list_button)
		top = 190.0 * p
	if _list_open and not _items.is_empty():
		var room := v.y - top - 96.0 * p
		var rows := _items.size()
		var cols := 1
		if room / rows < 30.0 * p: # не влезло в один столбец
			cols = 2
			rows = ceili(rows / 2.0)
		var step := minf(ROW * p, room / rows)
		var box := Vector2(LIST_WIDE * p, step)
		var left := v.x - SIDE * p - box.x * cols
		for i in _items.size():
			_rows.append([Rect2(Vector2(left + (i / rows) * box.x, top + (i % rows) * step), box), _items[i]])
		_plates.append(Rect2(left, top, box.x * cols, step * rows))
	_drop_box = Rect2()
	if hud.way != null:
		var card := Rect2(SIDE * p, v.y - 189.0 * p, 380.0 * p, 105.0 * p)
		_plates.append(card)
		_drop_box = Rect2(card.end.x - 44.0 * p, card.position.y, 44.0 * p, 44.0 * p)


## всё, что лежит на самой карте: районы, путь, значки, подписи
func _paint_map_names(s: float, hud: Node, chosen: Dictionary) -> void:
	var icons := _shown.filter(func(m: Dictionary) -> bool:
		var at := _screen(m.pos)
		return Rect2(Vector2.ZERO, _size()).grow(20.0).has_point(at) and not _over_plate(at))
	if not chosen.is_empty() and chosen not in icons and chosen.icon not in NO_ICON and not _over_plate(_screen(chosen.pos)):
		icons.append(chosen)
	var taken := _plates.duplicate()
	for m: Dictionary in icons:
		taken.append(Rect2(_screen(m.pos) - Vector2(m.r, m.r) * s, Vector2(m.r, m.r) * 2.0 * s))
	var fs := roundi(15.0 * s)
	_names = []
	for m: Dictionary in _marks:
		if m.get("label", false):
			var lift: float = 16.0 if m.icon in NO_ICON else m.r + 14.0
			if m == chosen: # место под кольцо
				lift = 34.0
			var box := _room(taken, _screen(m.pos) - Vector2(0, lift * s), m.name.to_upper(), fs, _font)
			if box.has_area():
				_names.append([box, m])
	var busy := _plates.duplicate() # район может лечь под значок, но не под другие слова
	busy.append_array(_names.map(func(one: Array) -> Rect2: return one[0]))
	for a: Array in _areas:
		var text := _say(a[0])
		var big := roundi(25.0 * s)
		if text.length() <= AREA_LONG:
			var box := _room(busy, _screen(a[1]), text.to_upper(), big, _wide)
			if box.has_area():
				_text(box.get_center(), text.to_upper(), big, Color(1, 1, 1, 0.3), 0.5, _wide)
	_paint_way(s, hud)
	icons.reverse() # важные стоят первыми, а лежать должны сверху
	for m: Dictionary in icons:
		Icons.draw(_top, _screen(m.pos), m.r * s, m)
	if hud.way != null and not _over_plate(_screen(Vector2(hud.way.x, hud.way.z))):
		var at := _screen(Vector2(hud.way.x, hud.way.z))
		if chosen.is_empty() or chosen.icon in NO_ICON:
			Icons.draw(_top, at, 15.0 * s, Icons.make("own", Vector2.ZERO, 15.0))
		_top.draw_arc(at, 21.0 * s, 0, TAU, 40, Color.WHITE, 2.5 * s, true)
	for one: Array in _names:
		var text: String = one[1].name.to_upper()
		var from: Vector2 = one[0].get_center() + Vector2(-_wide_of(text, fs, _font) / 2.0, fs * 0.36)
		_top.draw_string_outline(_font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, roundi(5.0 * s), Color(INK, 0.9))
		_top.draw_string(_font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)


## линия пути цветом дела; от обочины до самой цели пешком пунктир
func _paint_way(s: float, hud: Node) -> void:
	var path: PackedVector2Array = hud._guide.path
	if hud._guide.direct or path.size() < 2:
		return
	var line := PackedVector2Array()
	for p: Vector2 in path:
		line.append(_screen(p))
	var color: Color = hud.goal_color()
	var last := line[line.size() - 1]
	var goal: Variant = hud._where()
	if goal != null and hud._guide.rest > 5.0:
		_top.draw_dashed_line(last, _screen(Vector2(goal.x, goal.z)), color, 3.0 * s, 8.0 * s)
	for pass_: Array in [[INK, 11.0], [color, 6.5]]:
		_top.draw_polyline(line, pass_[0], pass_[1] * s, true)
		for end: Vector2 in [line[0], last]:
			_top.draw_circle(end, pass_[1] * s / 2.0, pass_[0], true, -1.0, true)


func _paint_arrow(s: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var look := -cam.global_basis.z if cam else Vector3.FORWARD
	var turn := atan2(look.x, -look.z)
	var at := _screen(_me())
	if _over_plate(at):
		return
	var arrow := PackedVector2Array()
	for q: Vector2 in [Vector2(0, -19), Vector2(14, 16), Vector2(0, 8), Vector2(-14, 16)]:
		arrow.append(at + q.rotated(turn) * s)
	_top.draw_colored_polygon(arrow, Color.WHITE)
	arrow.append(arrow[0])
	_top.draw_polyline(arrow, INK, 2.5 * s, true)


## город, игрок, время и деньги, под ними вкладки
func _paint_head(p: float) -> void:
	var right := _size().x - SIDE * p
	_text(Vector2(SIDE * p, 57.0 * p), _say(["НАВОИ", "NAVOIY"]), roundi(38.0 * p), Color.WHITE)
	var fs := roundi(17.0 * p)
	var economy := game.sys("economy")
	if economy:
		_text(Vector2(right, 41.0 * p), _say(["Азиз · такси, рейтинг %d", "Aziz · taksi, reyting %d"]) % economy.level(), fs, Color.WHITE, 1.0)
		right -= _text(Vector2(right, 64.0 * p), "%s %s" % [game.sys("hud").money_text(economy.money), Words.t("сум")], fs, UiColors.FARE, 1.0)
	var people := game.sys("people")
	if people:
		var hours: float = Zones.START + people._clock / Zones.DAY * 24.0
		var day := _say(DAYS[posmod(FIRST_DAY + floori(hours / 24.0), 7)])
		var hour: float = people.hour()
		_text(Vector2(right, 64.0 * p), "%s %02d:%02d%s" % [day, int(hour) % 24, int(fmod(hour, 1.0) * 60.0), " · " if economy else ""], fs, Color.WHITE, 1.0)
	var mouse := _top.get_local_mouse_position()
	for tab: Array in _tabs:
		var now: bool = tab[1] == "map"
		var color := INK if now else (Color(1, 1, 1, 0.8 if tab[2][3] else 0.45))
		_top.draw_rect(tab[0], Color.WHITE if now else UiColors.PLATE)
		if not now and tab[2][3] and not _touch() and tab[0].has_point(mouse):
			_top.draw_rect(tab[0], Color(1, 1, 1, 0.14))
		_text(tab[0].get_center(), _say([tab[2][1], tab[2][2]]).to_upper(), roundi(15.0 * p), color, 0.5, _caps)


func _paint_list(p: float, chosen: Dictionary) -> void:
	if _touch():
		_top.draw_style_box(_plate(Color.WHITE if _list_open else UiColors.PLATE, 6.0 * p), _list_button)
		_text(_list_button.get_center(), _say(["Список", "Ro'yxat"]), roundi(16.0 * p), INK if _list_open else Color.WHITE, 0.5)
	var mouse := _top.get_local_mouse_position()
	var fs := roundi(16.0 * p)
	for row: Array in _rows:
		var r: Rect2 = row[0]
		var item: Dictionary = row[1]
		var on: bool = not chosen.is_empty() and chosen in item.all
		var y := r.get_center().y
		_top.draw_rect(r, Color.WHITE if on else UiColors.PLATE)
		if not on:
			_top.draw_rect(Rect2(r.position.x, r.end.y - 1.0, r.size.x, 1.0), Color(1, 1, 1, 0.06))
			if not _touch() and r.has_point(mouse):
				_top.draw_rect(r, Color(1, 1, 1, 0.12))
		Icons.draw(_top, Vector2(r.position.x + 21.0 * p, y), minf(10.0 * p, r.size.y * 0.3), item.m)
		var color := INK if on else (Icons.DONE if item.m.done else Color.WHITE)
		_top.draw_string(_font, Vector2(r.position.x + 44.0 * p, y + fs * 0.36), item.text, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 84.0 * p, fs, color)
		if item.all.size() > 1:
			_text(Vector2(r.end.x - 12.0 * p, y), str(item.all.size()), fs, Color(color, 0.6), 1.0)


## что это за место: вторая строка карточки
func _about(m: Dictionary) -> String:
	if m.is_empty():
		return ""
	if m.id != "":
		var story := game.sys("story")
		var chapter: Dictionary = story.chapters.get(m.id, {}) if story else {}
		var stages: Array = chapter.get("stages", [])
		var who: Dictionary = chapter.get("cast", {}).get(stages[0].get("who", ""), {}) if not stages.is_empty() else {}
		if not who.is_empty():
			return _say(["Ждёт %s", "%s kutmoqda"]) % str(who.get("uz", who.name) if Words.uz else who.name)
		return _say(["Сюжет", "Syujet"])
	if m.get("shut", false):
		var left: float = game.sys("work").ban_left(m.icon.substr(2))
		return _say(["Пустят через %d мин", "%d daqiqadan keyin"]) % ceili(left / 60.0)
	return _kind(m.icon) if m.name != "" and not m.icon in NO_ICON and m.icon not in ["case", "market"] else ""


func _kind(icon: String) -> String:
	return _say(ONE.get(icon, NAMES.get(icon, ["", ""])))


## слева внизу: что выбрано и сколько до него ехать
func _paint_card(p: float, hud: Node, chosen: Dictionary) -> void:
	if hud.way == null:
		return
	var box := Rect2(SIDE * p, _size().y - 189.0 * p, 380.0 * p, 105.0 * p)
	_top.draw_rect(box, UiColors.PLATE)
	var x := box.position.x + 18.0 * p
	var color: Color = UiColors.OWN if chosen.is_empty() or chosen.icon in NO_ICON else Icons.COLORS.get(chosen.icon, chosen.color)
	_text(Vector2(x, box.position.y + 24.0 * p), _say(["ВЫБРАНО", "TANLANGAN"]), roundi(13.0 * p), color, 0.0, _caps)
	var head := _say(["Своя точка", "O'z nuqtangiz"])
	if not chosen.is_empty():
		head = chosen.name if chosen.name != "" else _kind(chosen.icon)
	var fs := roundi(23.0 * p)
	_top.draw_string(_font, Vector2(x, box.position.y + 50.0 * p + fs * 0.36), head, HORIZONTAL_ALIGNMENT_LEFT, box.size.x - 36.0 * p, fs, Color.WHITE)
	var parts := PackedStringArray()
	if not hud.own_goal(): # линия сейчас ведёт по делу, и без этих слов кажется, что точка не встала
		parts.append(_say(["Поведёт, когда закончишь дело", "Ishni tugatgach olib boradi"]))
	else:
		var about := _about(chosen)
		if about != "":
			parts.append(about)
		var by_road: bool = not hud._guide.direct and hud._guide.path.size() > 1
		var metres: float = hud._guide.left if by_road else _me().distance_to(Vector2(hud.way.x, hud.way.z))
		parts.append(Words.far(metres) + (_say([" по дороге", " yo'l bo'ylab"]) if by_road else _say([" напрямик", " to'g'ri chiziqda"])))
	var small := roundi(15.0 * p)
	_top.draw_string(ThemeDB.fallback_font, Vector2(x, box.position.y + 80.0 * p + small * 0.36), " · ".join(parts), HORIZONTAL_ALIGNMENT_LEFT, box.size.x - 36.0 * p, small, Color(1, 1, 1, 0.72))
	var hot := not _touch() and _drop_box.has_point(_top.get_local_mouse_position())
	_text(_drop_box.get_center(), "×", roundi(22.0 * p), Color(1, 1, 1, 1.0 if hot else 0.5), 0.5)


## справа внизу: три клавиши в белых квадратиках. На телефоне вместо них кнопки
func _paint_keys(p: float) -> void:
	if _touch():
		return
	var x := _size().x - SIDE * p
	var y := _size().y - 42.0 * p
	var fs := roundi(16.0 * p)
	var small := roundi(14.0 * p)
	for row: Array in [[["Esc", "Esc"], ["Назад", "Orqaga"]], [["Колесо", "G'ildirak"], ["Масштаб", "Masshtab"]], [["ЛКМ", "Chap tugma"], ["Поставить точку", "Nuqta qo'yish"]]]:
		x -= _text(Vector2(x, y), _say(row[1]), fs, Color.WHITE, 1.0) + 8.0 * p
		var wide := _wide_of(_say(row[0]), small, _font) + 14.0 * p
		var box := Rect2(x - wide, y - 13.0 * p, wide, 26.0 * p)
		_top.draw_style_box(_plate(Color.WHITE, 5.0 * p), box)
		_text(box.get_center(), _say(row[0]), small, INK, 0.5)
		x = box.position.x - 22.0 * p

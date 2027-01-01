extends CanvasLayer
## Экран игры: цель, метка, деньги, здоровье, звёзды, спидометр, мини-карта, реплики.
## Всё рисуется в одном Control._draw. Старое: Hud.client, StoryScreen.client, StoryLayout.

const Words := preload("res://scripts/game/words.gd")
const Guide := preload("res://scripts/game/guide.gd")
const Meter := preload("res://scripts/game/meter.gd")
const MyRide := preload("res://scripts/game/my_ride.gd")
const Weapons := preload("res://scripts/weapons/weapons.gd")
const Icons := preload("res://scripts/game/map_icons.gd")
const CARD_TIME := 5.0 ## с: сколько висит подсказка в начале этапа
const LEVEL_TIME := 6.0 ## с: сколько видно, что рейтинг вырос
const RATING_TIME := 4.0 ## с: столько виден рейтинг после изменения
const FAIL_TIME := 4.0 ## с: сколько видно, почему провал и что попробовать
const READ := 12.0 ## знаков в секунду: быстрее сообщение не прочесть
const FAST := 20.0 ## км/ч: быстрее крупная плашка закрывает дорогу, вместо неё строка сверху
const HINTS_FOR := 15.0 ## с после посадки: столько виден список клавиш машины
const HINTS_SHORT := 5 ## строк в коротком списке, остальное по H
const HINTS_FIRST := ["move_forward", "move_left", "handbrake", "interact", "boost", "map", "horn"] ## что важнее, по первому действию строки
const LINE := Color(0.72, 0.36, 1.0) ## линия маршрута на мини-карте
const BG := Color(0.055, 0.063, 0.078, 0.74)
const ACCENT := Color(1.0, 0.77, 0.18)
const RED := Color(0.9, 0.31, 0.235)
const GREEN := Color(0.47, 0.86, 0.51)
const DIM := Color(0.63, 0.67, 0.73)
const NAMES_COLOR := {
	"player": "#7fd4ff", "aziz": "#ffc42e", "karim": "#8fe08a", "soya": "#ff6a5a",
	"scarf_1": "#c9b6ff", "scarf_2": "#c9b6ff", "scarf_3": "#c9b6ff", "boss": "#d0d4dc", "radio": "#6fa8ff",
}
const FAIL_TEXT := {
	"left_car": "Ты бросил такси", "hit_by_car": "Тебя сбила машина", "crashed": "Ты разбился на машине", "fell": "Ты упал с высоты",
	"car_destroyed": "Машина разбита", "knocked_out": "Тебя вырубили", "hurt": "Ты сильно ушибся", "busted": "Тебя поймали",
	"time": "Время вышло", "target_lost": "Упустили", "cargo_lost": "Плов пролился", "race_lost": "Тебя обогнали",
}
const MARKS := {station = Vector2(1905, 4879), hokim = Vector2(-17, 8)} ## studs
const CASE_SEE := 150.0 ## м: ближе значок случая виден и на краю мини-карты
const NITRO := 1.25 ## во столько раз быстрее на нитро (car_physics.gd)
const PAUSE_AREA := Rect2(12, 84, 52, 48) ## px: кнопка паузы на телефоне (touch.gd, pause)
const SAY_SIDES := 250.0 ## px: по бокам от реплик на телефоне кнопки «БЕГ» и «ОРУЖИЕ» (touch.gd)
const GOAL_LEFT := 16.0 ## px: плашка цели от края
const VIEW_MIN := 90.0 ## м: радиус карты пешком
const VIEW_MAX := 150.0
const CELL := 200.0 ## м: ячейка поиска дорог
const PAIR_GAP := 10.0 ## м: щель между двумя сторонами одной улицы на карте не шире этого
const ARRIVE := 15.0 ## м: у своей точки
const GO_NEAR := 5.0 ## м: у первого такси уже видна подсказка «сесть» (go_to.gd NEAR)
const OWN := Color("4c9bff") ## цвет стрелки и линии: своя точка
const TAXI := Color("ffc42e")
const MISSION := Color("ff8c33")
const CASE := Color("ff9a2e") ## уличный случай
const PLATE := Color(0.055, 0.067, 0.086, 0.88) ## #0E1116, плашка стрелки
const PLATE_LIT := Color(0.2, 0.25, 0.33, 0.94)
const FLASH := 0.8 ## с: плашка светлеет перед поворотом
const RADIO_TIME := 3.0 ## с: станция и песня слева снизу
const RADIO_LOW := 72.0 ## px: на телефоне ниже этого слева кнопки (touch.gd, taxi_yes)
const TALK_FAR := 40.0 ## м: дальше подписи реплик не видно
const TALKS := 3 ## подписей сразу
# окно ответов случая (scripts/life)
const PICK_ROW := [40.0, 36.0] ## px: высота ответа на ПК и на телефоне, влезают две строки
const PICK_WIDE := 420.0
const PICK_UP := [70.0, 40.0] ## px: низ окна ответов над краем экрана, пока внизу только строка подсказки
const FOOT_FIRST := 10.0 ## с: в новой игре столько виден короткий список клавиш пешком
const NEAR_FOOT := 3.0 ## м: пешком «на месте» отсюда
const OWN_FOOT := 6.0 ## м: пешком у своей точки

var game: Game

var _ui: Control
var _font: FontVariation
var _cast := {}
var _grid := {} ## Vector2i -> [[a, b, ширина, главная]]
var _goal := ""
var _marker: Variant = null
var _guide: Node
var _next := {} ## самый первый шаг игры, «Сядь в такси»: {pos, text}
var _case := ["", null] ## цель и место уличного случая: главнее своей точки, но не миссии, работы и заказа
var way: Variant = null ## своя точка на карте, м; ставит bigmap.gd
var way_name := "" ## метка места из bigmap.NAMES, если точка на нём
var my_ride: Node ## свой велик или скейт; читает bigmap.gd
var _angle := 0.0 ## стрелка сверху, рад: плавно идёт к нужному
var _flash := 0.0
var _flashed := false
var _how := ["", 0.0] ## как сделать, строкой под целью; осталось секунд
var _goal_bottom := 0.0 ## px: полоски машин рисуются ниже цели
var _bars_bottom := 0.0 ## px: список клавиш не выше этого
var _card := ["", "", 0.0] ## что сделать, как, осталось секунд
var _beam: MeshInstance3D
var _queue: Array = [] ## [имя, цвет, текст, секунды]
var _say: Array = []
var _say_left := 0.0
var _prompt := ""
var _title := ["", "", Color.WHITE, 0.0] ## крупно, мелко, цвет, осталось секунд
var _busted := 0.0
var _toast := ""
var _info := ""
var _toast_left := 0.0
var _toasts: Array = [] ## ждут своей очереди: [текст, секунды]
var _bars: Array = [] ## [{name, k, own}]
var _money := -1
var status_bottom := 0.0 ## низ денег, звёзд, рейтинга и полосок (dp): под ним встаёт выбор ответа пассажиру
var _gain := 0
var _gain_left := 0.0
var _rating: Array = [] ## [уровень, очки] в прошлый кадр; пусто: игра только началась
var _rating_left := 0.0
var _view := VIEW_MIN
var _kmh := 0.0
var _hints_on := true
var _hints_all := false ## открыт весь список клавиш, а не только главные
var _hints_was := false
var _hint_time := 0.0
var _redraw := 0.0
var _demo := ""
var _radio := ["", "", 0.0] ## станция, песня, осталось секунд
var _talks: Array = [] ## [{id, text, shout, left}]
var _pick := {} ## окно ответов случая: {owner, head, list: [текст], call: (номер)}
var _pick_wait: Array = [] ## окна других хозяев: ждут, пока закроют это
var _pick_low := INF ## px: низ окна ответов. Пока окно открыто, может только подняться: строка не уедет из-под пальца
var _foot_hints := false ## клавиши пешехода по H
var _foot_first := 0.0 ## с: новая игра, короткий список клавиш пешком


# ---------- чистые функции ----------

static func say_time(text: String) -> float:
	return clampf(text.length() / 16.0, 2.0, 5.0)


static func money_text(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = " " + s.right(3) + out
		s = s.left(-3)
	return ("-" if n < 0 else "") + s + out


## отрезок внутри круга радиуса r с центром в нуле; [] если мимо
static func clip(a: Vector2, b: Vector2, r: float) -> PackedVector2Array:
	var d := b - a
	var qa := d.dot(d)
	var qb := 2.0 * a.dot(d)
	var disc := qb * qb - 4.0 * qa * (a.dot(a) - r * r)
	if qa < 1e-6 or disc <= 0.0:
		return PackedVector2Array()
	var root := sqrt(disc)
	var t0 := maxf(0.0, (-qb - root) / (2.0 * qa))
	var t1 := minf(1.0, (-qb + root) / (2.0 * qa))
	if t0 >= t1:
		return PackedVector2Array()
	return PackedVector2Array([a + d * t0, a + d * t1])


# ---------- договор ----------

## who = "case": цель уличного случая, она лежит отдельно и чужую не стирает
func goal(text: String, who := "") -> void:
	if who == "case":
		_case[0] = text
	else:
		_goal = text


## pos: Vector3 в метрах или null
func marker(pos: Variant, who := "") -> void:
	if who == "case":
		_case[1] = pos
	else:
		_marker = pos


## who: ключ из cast главы или готовое имя. Реплики идут по очереди
func say(who: String, text: String, sec: float = 0.0) -> void:
	var entry: Dictionary = _cast.get(who, {})
	var name_text: String = "Вы" if who == "player" else str(entry.get("uz" if Words.uz and entry.has("uz") else "name", who))
	var color := Color.html(NAMES_COLOR.get(who, "#ffc42e"))
	_queue.append([name_text, color, text, sec if sec > 0.0 else say_time(text)])


## имена людей текущей главы или миссии
func cast(list: Dictionary) -> void:
	_cast = list


func hush() -> void:
	_queue.clear()
	_say = []


func prompt(text: String) -> void:
	_prompt = text


func title(text: String, sec: float, sub: String = "", color: Color = ACCENT) -> void:
	_title = [text, sub, color, sec]


## stage: тип этапа, у некоторых свой совет
func fail(reason: String, stage := "") -> void:
	hush()
	_card[2] = 0.0
	var why := Words.t(FAIL_TEXT.get(reason, "Не вышло"))
	title(why, FAIL_TIME, Words.keys(Words.tip(reason, stage), _phone()), RED)


## крупная подсказка в начале этапа: что сделать и как. {gas} и другие метки станут кнопками игрока
func card(what: String, how: String) -> void:
	_card = [Words.t(what), Words.keys(Words.t(how), _phone()), CARD_TIME]


## то же «как», мелко под целью: крупная подсказка уже ушла, а игрок забыл
func how(text: String, sec: float) -> void:
	_how = [Words.keys(Words.t(text), _phone()), sec]


## этап кончился: его цель, полоски и счётчик больше не нужны. Реплики договариваются
func stage_over() -> void:
	_goal = ""
	_marker = null
	_bars = []
	_info = ""
	_how[1] = 0.0


func done(head: String, reward: int) -> void:
	clear()
	title(head, 6.0, money_text(reward) + " " + Words.t("сум"))


func busted() -> void:
	_busted = 3.0


## короткое сообщение сверху (банк, магазин, заказ). По одному, по очереди; такое же второй раз не встаёт
func toast(text: String, sec := 2.0) -> void:
	sec = maxf(sec, text.length() / READ)
	if _toast_left <= 0.0:
		_toast = text
		_toast_left = sec
	elif text == _toast:
		_toast_left = maxf(_toast_left, sec)
	elif not _toasts.any(func(t: Array) -> bool: return t[0] == text):
		_toasts.append([text, sec])


## рейтинг такси вырос: что теперь можно
func _level_up(n: int) -> void:
	var open := []
	var kinds: Dictionary = preload("res://scripts/game/taxi.gd").KINDS
	for k: String in kinds:
		if kinds[k].level == n:
			open.append(Words.f("заказы «%s»", [Words.t(kinds[k].title)]))
	var story := game.sys("story")
	if story:
		for c: Dictionary in story.chapters.values():
			if int(c.get("level", 1)) == n:
				open.append(Words.f("миссия «%s»", [story.title_of(c)]))
	if CarShop.SALE.any(func(s: Dictionary) -> bool: return s.level == n):
		open.append(Words.t("новая машина в автосалоне"))
	var text := Words.f("Уровень %d из 10!", [n])
	toast(text + ("" if open.is_empty() else " " + Words.t("Открыто") + ": " + ", ".join(PackedStringArray(open))), LEVEL_TIME)


## карточка радио: станция и песня
func radio(head: String, sub: String) -> void:
	_radio = [head, sub, RADIO_TIME]


## подпись новой реплики: над головой, у водителя над машиной. line: {uz, ru, file, n}
func _on_spoke(id: int, line: Dictionary) -> void:
	var text := str(line.get("uz" if Words.uz else "ru", ""))
	var marks := RegEx.create_from_string("\\[[^\\]]*\\]\\s*") # пометки голоса на экран не идут
	text = marks.sub(text, "", true).strip_edges()
	if text == "":
		return
	_talks = _talks.filter(func(t: Dictionary) -> bool: return t.id != id)
	_talks.append({id = id, text = text, shout = "crash_shout" in str(line.get("file", "")), left = clampf(text.length() / 14.0, 2.0, 4.5)})
	if _talks.size() > TALKS:
		_talks.pop_front()


## строка под деньгами (заказ курьера); "" убрать
func info(text: String) -> void:
	_info = text


## полоски здоровья такси и врагов: [{name, k 0..1, own}]
func bars(list: Array) -> void:
	_bars = list


func clear() -> void:
	hush()
	stage_over()
	_title[3] = 0.0
	_card[2] = 0.0


func visible_all(on: bool) -> void:
	visible = on
	if _beam:
		_beam.visible = on and _where() != null


func set_way(pos: Vector3, name_ := "") -> void:
	way = pos
	way_name = name_
	if _guide:
		_guide.aim(null) # точку могли сдвинуть меньше, чем guide замечает сам
	_store_way()


func clear_way() -> void:
	way = null
	way_name = ""
	if _guide:
		_guide.aim(null)
	_store_way()


## игрок занят: миссия, задача на работе, пассажир, посылка или уличный случай. Своя точка ждёт, пока он не кончит
func _deal() -> bool:
	var story := game.sys("story")
	var work := game.sys("work")
	var taxi := game.sys("taxi")
	var jobs := game.sys("jobs")
	var life := game.sys("life")
	return story != null and story.has_method("busy") and story.busy() or work != null and work.busy() \
			or taxi != null and taxi.state not in ["off", "line"] or jobs != null and not jobs.job.is_empty() \
			or _case[0] != "" or _case[1] != null or life != null and life.has_method("helping") and life.helping()


## стрелка и линия ведут к своей точке: другого дела сейчас нет
func own_goal() -> bool:
	return way != null and _marker == null and not _deal()


## новый игрок ещё ни разу не сел в такси: единственный раз, когда игра ведёт сама
func _first_seat() -> Dictionary:
	var story := game.sys("story")
	if way != null or _marker != null or story == null or not story.has_method("next_goal") or _deal():
		return {}
	if story.own_car() != null or story.passed("chapter_one"):
		return {}
	var taxi := game.sys("taxi")
	var work := game.sys("work")
	var car := _car() as Car
	if taxi and taxi.working() or work and work.job != "" or car and car.kind == "taxi":
		return {}
	return story.next_goal()


func goal_color() -> Color:
	if own_goal():
		return OWN
	if _marker == null and _case[1] != null:
		return CASE
	var taxi := game.sys("taxi")
	var story := game.sys("story")
	if taxi and taxi.working() and not (story and story.busy()):
		return TAXI
	return MISSION


func _store_way() -> void:
	var save := game.sys("save") if game else null
	if save:
		save.store("way", [] if way == null else [way.x, way.y, way.z, way_name])


func _take_way() -> void:
	var save := game.sys("save")
	var kept: Variant = save.take("way") if save else null
	if kept is Array and kept.size() == 4 and kept[0] is float and kept[1] is float and kept[2] is float:
		way = Vector3(kept[0], kept[1], kept[2])
		way_name = str(kept[3])


func _arrive() -> void:
	var me := game.focus()
	if way == null or not game.is_ready or me == null or not me.is_inside_tree() or not own_goal(): # занят делом: точка подождёт
		return
	if Vector2(me.global_position.x - way.x, me.global_position.z - way.z).length() > (ARRIVE if _driving() else OWN_FOOT):
		return
	clear_way()
	toast(Words.t("Ты на месте"))
	var sounds := game.sys("sounds")
	if sounds and sounds.has_method("screen"):
		sounds.screen("ui_click", 0.5)


# ---------- ответы случая ----------

## окно с ответами: игра не стоит, машина едет. Звать можно каждый кадр: сменит то, что показано
## Открыто окно другого хозяина: это встанет, когда то закроют
func choose(owner: Object, head: String, list: Array, call: Callable) -> void:
	var it := {owner = owner, head = head, list = list, call = call}
	if _pick.is_empty() or not is_instance_valid(_pick.owner) or _pick.owner == owner:
		_pick = it
		return
	for i in _pick_wait.size():
		if is_instance_valid(_pick_wait[i].owner) and _pick_wait[i].owner == owner:
			_pick_wait[i] = it
			return
	_pick_wait.append(it)


func choose_off(owner: Object) -> void:
	_pick_wait = _pick_wait.filter(func(it: Dictionary) -> bool: return is_instance_valid(it.owner) and it.owner != owner)
	if not _pick.is_empty() and (not is_instance_valid(_pick.owner) or _pick.owner == owner):
		_pick = _pick_wait.pop_front() if not _pick_wait.is_empty() else {}


## окно видно: идёт игра, на экране нет выбора пассажиру и телефона в руке
func picking() -> bool:
	if _pick.is_empty() or _pick.list.is_empty():
		return false
	var state := game.sys("state")
	var talk := game.sys("ride_talk")
	return (state == null or state.playing()) and not (talk != null and talk._shown())


## где строки ответов (в единицах экрана hud): по центру внизу, одна колонка не шире 40 % экрана.
## low: низ окна, отдаёт pick_low()
static func pick_rects(v: Vector2, phone: bool, n: int, low := INF) -> Array:
	var width := minf(PICK_WIDE, v.x * 0.4)
	if phone: # по бокам кнопки
		width = minf(width, v.x - SAY_SIDES * 2.0)
	var row: float = PICK_ROW[int(phone)]
	var step := row + 4.0
	var top: float = minf(low, v.y - PICK_UP[int(phone)]) - n * step
	return range(n).map(func(i: int) -> Rect2: return Rect2((v.x - width) / 2.0, top + i * step, width, row))


## низ окна ответов: сразу над репликой и строкой подсказки
func pick_low() -> float:
	return _pick_low


## цифры 1–3 и палец. Мышь только когда виден курсор
func _input(event: InputEvent) -> void:
	if game == null or not picking():
		return
	var i := -1
	if event is InputEventKey and event.pressed and not event.echo:
		i = event.physical_keycode - KEY_1
	elif event is InputEventScreenTouch and event.pressed or event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
			and event.device != InputEvent.DEVICE_ID_EMULATION and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		var rects := pick_rects(_ui.size / scale.x, _phone(), _pick.list.size(), _pick_low)
		for k in rects.size():
			if rects[k].has_point(event.position / scale.x):
				i = k
	if i < 0 or i >= _pick.list.size():
		return
	get_viewport().set_input_as_handled()
	var sounds := game.sys("sounds")
	if sounds:
		sounds.screen("ui_click", 0.6)
	_pick.call.call(i)


func _paint_pick(v: Vector2, phone: bool) -> void:
	if not picking():
		return
	var rects := pick_rects(v, phone, _pick.list.size(), _pick_low)
	var fs := 15 if phone else 18
	_text(Vector2(v.x / 2, rects[0].position.y - 10.0), _pick.head, fs + 1, ACCENT, 0, true)
	for i in rects.size():
		var box: Rect2 = rects[i]
		_box(box, PLATE)
		var size := fs
		var room := box.size.x - 48.0
		while size > 11 and _font.get_multiline_string_size(_pick.list[i], HORIZONTAL_ALIGNMENT_LEFT, room, size).y > box.size.y - 2.0: # длинный ответ идёт в две строки
			size -= 1
		var h := _font.get_multiline_string_size(_pick.list[i], HORIZONTAL_ALIGNMENT_LEFT, room, size).y
		_text(Vector2(box.position.x + 14, box.get_center().y + 6.0), str(i + 1), fs, ACCENT)
		_ui.draw_multiline_string(_font, Vector2(box.position.x + 36, box.get_center().y - h / 2.0 + _font.get_ascent(size)), _pick.list[i], HORIZONTAL_ALIGNMENT_LEFT, room, size)


## знак над человеком, которому нужна помощь: «!» в оранжевом круге, как на карте
func _paint_signs() -> void:
	var life := game.sys("life")
	var cam := get_viewport().get_camera_3d()
	if life == null or cam == null:
		return
	for s: Dictionary in life.signs():
		if cam.is_position_behind(s.pos):
			continue
		var p := cam.unproject_position(s.pos) / scale.x
		var r := 11.0 if _phone() else 15.0
		Icons.draw(_ui, p, r * (0.5 + 0.5 * s.k), Icons.make("case", Vector2.ZERO, r)) # издали растёт, а не мигает


# ---------- сборка ----------

func _ready() -> void:
	layer = 5
	_font = FontVariation.new()
	_font.base_font = ThemeDB.fallback_font
	_font.variation_embolden = 0.6
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.draw.connect(_paint)
	add_child(_ui)
	var chapter: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/chapter_one.json"))
	if chapter is Dictionary:
		_cast = chapter.get("cast", {})
	_load_roads()
	var meter := Meter.new() # счётчик по F3
	meter.game = game
	add_child(meter)
	_guide = Guide.new()
	add_child(_guide)


func start() -> void:
	_beam = _make_beam()
	game.add_child(_beam)
	_take_way()
	var save := game.sys("save")
	_foot_first = FOOT_FIRST if save and not save.existed else 0.0
	my_ride = MyRide.new()
	my_ride.game = game
	add_child(my_ride)
	my_ride.restore()
	var people := game.sys("people")
	if people and people.has_signal("spoke"):
		people.spoke.connect(_on_spoke)
	var economy := game.sys("economy")
	if economy:
		economy.level_up.connect(_level_up)
	var args := OS.get_cmdline_user_args()
	var at := args.find("--hud")
	if game.testing and at >= 0 and at + 1 < args.size():
		_demo = args[at + 1]
		_show_demo()


func _load_roads() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/road_graph.json"))
	if not data is Dictionary:
		return
	var nodes: Array = data.nodes
	var sides := [] # односторонние куски, a→b по ходу
	for l: Array in data.links:
		var a := Vector2(nodes[int(l[0]) - 1][0], nodes[int(l[0]) - 1][1]) * U.STUD
		var b := Vector2(nodes[int(l[1]) - 1][0], nodes[int(l[1]) - 1][1]) * U.STUD
		var width: float = ((l[2] + l[3]) * l[4] + l[5]) * U.STUD
		var seg := [a, b, width, str(l[9]) in ["trunk", "primary", "secondary"]]
		_put(_grid, seg)
		if int(l[3]) == 0:
			sides.append(seg)
		elif int(l[2]) == 0:
			sides.append([b, a, width, seg[3]])
	for seg: Array in joins(sides): # bigmap.gd берёт дороги из _grid, щель закрыта и там
		_put(_grid, seg)


static func _put(grid: Dictionary, seg: Array) -> void:
	var a: Vector2 = seg[0]
	var b: Vector2 = seg[1]
	var lo := Vector2i((a.min(b) / CELL).floor())
	var hi := Vector2i((a.max(b) / CELL).floor())
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			(grid.get_or_add(Vector2i(x, y), []) as Array).append(seg)


## две стороны широкой улицы лежат в графе отдельно, и на карте это две полоски.
## sides: односторонние куски [a, b, ширина, главная], a→b по ходу. Ответ: куски, которые заливают щель
## от своей оси до оси встречной стороны (движение правое, встречная слева)
static func joins(sides: Array) -> Array:
	var grid := {}
	for seg: Array in sides:
		_put(grid, seg)
	var out := []
	for seg: Array in sides:
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var along := a.direction_to(b)
		var left := Vector2(along.y, -along.x)
		var mid := (a + b) / 2.0
		var best := INF
		var lo := Vector2i(((mid - Vector2(40, 40)) / CELL).floor())
		var hi := Vector2i(((mid + Vector2(40, 40)) / CELL).floor())
		for x in range(lo.x, hi.x + 1):
			for y in range(lo.y, hi.y + 1):
				for other: Array in grid.get(Vector2i(x, y), []):
					var c: Vector2 = other[0]
					var e: Vector2 = other[1]
					var back := c.direction_to(e)
					if other[3] != seg[3] or along.dot(back) > -0.95:
						continue
					var t := (mid - c).dot(back)
					if t < 0.0 or t > c.distance_to(e):
						continue
					var side := (c + back * t - mid).dot(left)
					if side > 0.0 and side < best and side - (seg[2] + other[2]) / 2.0 <= PAIR_GAP:
						best = side
		if best < INF:
			out.append([a + left * best / 2.0, b + left * best / 2.0, best, seg[3]])
	return out


static func _make_beam() -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 3.0
	mesh.bottom_radius = 3.0
	mesh.height = 4.0
	mesh.cap_top = false
	mesh.cap_bottom = false
	var shader := Shader.new()
	shader.code = "shader_type spatial;\nrender_mode unshaded, blend_mix, cull_disabled, shadows_disabled, depth_draw_never;\nvoid fragment(){ ALBEDO = vec3(1.0, 0.72, 0.12); ALPHA = clamp(UV.y * 2.0, 0.0, 1.0) * 0.55; }"
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mesh.material = mat
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = false
	return node


# ---------- ход ----------

func _car() -> Node3D:
	var enter := game.sys("enter") if game else null
	return enter.car_of_player() as Node3D if enter and enter.has_method("car_of_player") else null


func _heli() -> Heli:
	var enter := game.sys("enter") if game else null
	return enter.heli_of_player() if enter and enter.has_method("heli_of_player") else null


func _value(system: String, key: String, fallback: Variant) -> Variant:
	var node := game.sys(system) if game else null
	var v: Variant = node.get(key) if node else null
	return fallback if v == null else v


func _process(dt: float) -> void:
	if game == null:
		return
	var hints_down := Input.is_action_pressed("hints")
	if hints_down and not _hints_was:
		if not _driving():
			_foot_hints = not _foot_hints and _foot_first <= 0.0 # короткий список открыт: H его прячет
			_foot_first = 0.0
		elif _hints_on and _hint_time >= HINTS_FOR: # спрятался сам: показать снова
			_hints_all = false
		elif not _hints_on:
			_hints_on = true
		elif not _hints_all: # главные -> все -> спрятать
			_hints_all = true
		else:
			_hints_on = false
			_hints_all = false
		_hint_time = 0.0
	_hints_was = hints_down
	_say_left -= dt
	if _say.is_empty() or _say_left <= 0.0:
		_say = _queue.pop_front() if not _queue.is_empty() else []
		if not _say.is_empty():
			_say_left = _say[3]
	if visible: # экран отдан сценке: название и подсказка ждут, пока их увидят
		if _title[3] > 0.0: # сначала название, потом что делать
			_title[3] = maxf(0.0, _title[3] - dt)
		else:
			_card[2] = maxf(0.0, _card[2] - dt)
	_how[1] = maxf(0.0, _how[1] - dt)
	_busted = maxf(0.0, _busted - dt)
	if not _toast_waits():
		_toast_left = maxf(0.0, _toast_left - dt)
	if _toast_left <= 0.0 and not _toasts.is_empty():
		var waiting: Array = _toasts.pop_front()
		_toast = waiting[0]
		_toast_left = waiting[1]
	_gain_left = maxf(0.0, _gain_left - dt)
	_radio[2] = maxf(0.0, _radio[2] - dt)
	for t: Dictionary in _talks:
		t.left -= dt
	_talks = _talks.filter(func(t: Dictionary) -> bool: return t.left > 0.0)
	var money: int = _value("economy", "money", -1)
	if money != _money:
		if _money >= 0 and money > _money and _title[3] <= 0.0 and not (_toast_left > 0.0 and money_text(money - _money) in _toast): # сумму уже показала плашка
			_gain = money - _money
			_gain_left = 2.0
		_money = money
	_watch_rating(dt)
	var car := _car()
	if car == null:
		car = MyRide.of(game)
	if car == null:
		car = _heli()
	var speed := 0.0
	if car:
		speed = absf(float(car.get("speed"))) if car.get("speed") != null else 0.0
	_kmh += (speed * 3.6 - _kmh) * (1.0 - exp(-12.0 * dt))
	_view += (lerpf(VIEW_MIN, VIEW_MAX, clampf(speed / (160.0 * U.STUD), 0.0, 1.0)) - _view) * (1.0 - exp(-2.0 * dt))
	_hint_time = _hint_time + dt if car else 0.0
	if car == null:
		_hints_all = false
	if _demo == "car":
		_kmh = 66.0
	if visible and game.is_ready:
		_foot_first = maxf(0.0, _foot_first - dt)
	_arrive()
	_lead(dt)
	_turn_arrow(dt)
	var goal_at: Variant = _where()
	if _beam:
		# вблизи луч закрывает обзор: внутри него прячем
		var work := game.sys("work")
		var own: bool = work != null and work.task != null and work.task.ground_zone.get("kind") == "walk" and goal_at != null and work.task.near(goal_at, 40.0) # у круга свой столб, но низкий: издали виден общий
		var taxi := game.sys("taxi")
		var stopping: bool = taxi != null and taxi.state not in ["off", "line"] and car is Car and speed > 1.0 # место высадки видно, пока не встал
		_beam.visible = visible and not own and goal_at != null and (stopping or game.focus().global_position.distance_to(goal_at) > 9.0)
		if goal_at != null:
			_beam.global_position = (goal_at as Vector3) + Vector3.UP * 2.0
	_redraw += dt
	if _redraw >= 1.0 / 30.0:
		_redraw = 0.0
		_ui.queue_redraw()


## цель сейчас: миссии, работы или заказа, потом случая, потом своя точка. Больше навигатор никуда не ведёт
func _where() -> Variant:
	if _marker != null:
		return _marker
	if _case[1] != null:
		return _case[1]
	return way if own_goal() else _next.get("pos")


func _lead(dt: float) -> void:
	_next = _first_seat()
	var me := game.focus()
	if me == null or not me.is_inside_tree():
		return
	_guide.aim(_where())
	_guide.step(dt, me.global_position, -me.global_basis.z, _driving())


# ---------- рисование ----------

## пока на экране кнопки телефона, раскладка телефонная при любом качестве
func _phone() -> bool:
	var touch := game.sys("touch")
	return phone_layout(game.quality, touch != null and touch.on)


static func phone_layout(quality: String, buttons: bool) -> bool:
	return buttons or quality == "phone"


## мини-карта: на телефоне вверху справа, слева внизу там джойстик
static func map_rect(v: Vector2, phone: bool) -> Rect2:
	var radius := 56.0 if phone else 96.0
	var c := Vector2(v.x - 64, 64) if phone else Vector2(radius + 18, v.y - radius - 18)
	return Rect2(c - Vector2(radius, radius), Vector2(radius, radius) * 2.0)


## стрелка поворота: сверху посередине, на телефоне под спидометром
static func guide_rect(v: Vector2, phone: bool) -> Rect2:
	var size := Vector2(236, 52) if phone else Vector2(300, 64)
	return Rect2(Vector2((v.x - size.x) / 2, 112.0 if phone else 14.0), size)


## ширина текста цели: плашка (поля по 14) кончается, не доходя до стрелки поворота. Длинная цель идёт в две строки
static func goal_width(v: Vector2, phone: bool) -> float:
	return minf(228.0 if phone else 420.0, guide_rect(v, phone).position.x - GOAL_LEFT - 28.0 - 8.0)


## шаг строк списка клавиш: не влезает под цель, строки плотнее
static func hint_step(room: float, rows: int) -> float:
	return clampf(room / maxi(1, rows), 17.0, 24.0)


## предел шкалы спидометра: свой у каждой машины, до следующих 20 км/ч
static func speed_top(fastest: float) -> float:
	return ceilf(fastest / 20.0) * 20.0


func _box(r: Rect2, color: Color = BG, radius: float = 10.0) -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(int(radius))
	_ui.draw_style_box(s, r)


## текст по центру/краю точки; align -1 слева, 0 по центру, 1 справа. y это базовая линия
func _text(pos: Vector2, text: String, size: int, color: Color = Color.WHITE, align: int = -1, outline: bool = false) -> float:
	var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var at := pos - Vector2(w * (align + 1) * 0.5, 0)
	if outline:
		_ui.draw_string_outline(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 6, Color(0, 0, 0, 0.7))
	_ui.draw_string(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
	return w


func _paint() -> void:
	if game == null:
		return
	var phone := _phone()
	var s: float = preload("res://scripts/game/touch.gd").dp_scale(_ui.size) if phone else 1.0
	scale = Vector2(s, s)
	var v := _ui.size / s
	var car := _car()
	if car == null:
		car = MyRide.of(game)
	if car == null:
		car = _heli()
	var driving := car != null or _demo == "car"
	_paint_signs()
	_paint_talks()
	var failing := _failing()
	_goal_bottom = 0.0
	if not failing:
		_paint_goal(v, phone)
	var work := game.sys("work")
	if work and work.ui: # панель смены под целью
		_goal_bottom = work.ui.paint(self, v, phone, _goal_bottom)
	if not failing:
		_paint_marker(v)
		_paint_guide(v, phone)
	_paint_status(v, phone)
	_paint_bars(phone)
	_paint_order(v, phone)
	_paint_map(v, phone)
	if driving:
		_paint_speed(v, phone, car)
		if not phone and _hints_on and _hint_time < HINTS_FOR:
			var rows := _car_hints(car)
			_paint_hints(v, rows if _hints_all or car is Heli else short_hints(rows, car is Car and (car as Car).kind == "taxi"))
	elif not phone and _foot_hints:
		_paint_hints(v, Keys.TABLE.foot)
	elif not phone and _hints_on and _fighting():
		_paint_hints(v, Keys.TABLE.fight)
	elif not phone and _foot_first > 0.0:
		_paint_hints(v, Keys.foot_short())
	_paint_bottom(v, phone)
	if work and work.ui:
		work.ui.paint_ring(self, v, phone)
	_paint_pick(v, phone)
	_paint_radio(v, phone)
	_paint_center(v)


func _paint_goal(v: Vector2, phone: bool) -> void:
	var text := Words.t(_goal if _goal != "" else _case[0])
	if text == "" and not _next.is_empty() and _guide.left > GO_NEAR:
		text = "%s, %s" % [_next.text, _far(_guide.left)]
	_goal_bottom = 0.0
	if text == "":
		return
	var size := 15 if phone else 19
	var width := goal_width(v, phone)
	var h := _font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, width, size).y
	var w := minf(width, _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)
	var at := Vector2(GOAL_LEFT, 16)
	_box(Rect2(at, Vector2(w + 28, h + 18)))
	_ui.draw_multiline_string(_font, at + Vector2(14, 9 + _font.get_ascent(size)), text, HORIZONTAL_ALIGNMENT_LEFT, width, size)
	_goal_bottom = at.y + h + 18
	if _how[1] <= 0.0 or _how[0] == "" or _card[2] > 0.0 or _title[3] > 0.0: # крупная подсказка говорит то же самое
		return
	var small := 11 if phone else 14
	if phone and _goal_bottom < PAUSE_AREA.end.y: # рядом с кнопкой паузы, а не под ней
		width -= PAUSE_AREA.end.x - at.x
		at.x = PAUSE_AREA.end.x
	var box := _font.get_multiline_string_size(_how[0], HORIZONTAL_ALIGNMENT_LEFT, width, small)
	_box(Rect2(at.x, _goal_bottom + 4, minf(width, box.x) + 28, box.y + 12))
	_ui.draw_multiline_string(_font, Vector2(at.x + 14, _goal_bottom + 10 + _font.get_ascent(small)), _how[0], HORIZONTAL_ALIGNMENT_LEFT, width, small, -1, DIM)
	_goal_bottom += box.y + 16


## что на плашке: {angle: куда стрелка, big: крупно, small: мелко, here: уже на месте}
func _guide_info() -> Dictionary:
	var to: Variant = _where()
	var cam := get_viewport().get_camera_3d()
	if to == null or cam == null:
		return {}
	var total := Words.f("до цели %s", [_far(_guide.left)])
	if _guide.direct:
		var local: Vector3 = cam.global_basis.inverse() * ((to as Vector3) - game.focus().global_position)
		var here: bool = _guide.left < (ARRIVE if _driving() else NEAR_FOOT)
		var work := game.sys("work")
		if here and work and work.busy() or _at_first_taxi(): # дальше ведут круг на земле и строка шага
			return {}
		return {angle = atan2(local.x, -local.z), big = Words.t("Ты на месте") if here else _far(_guide.left),
			small = Words.t("Цель рядом") if _guide.left < Guide.DIRECT else total, here = here, lost = _guide.lost and _guide.left >= Guide.DIRECT}
	var turn: Dictionary = _guide.turn
	if turn.is_empty():
		return {angle = 0.0, big = Words.t("Прямо"), small = total, here = false}
	var angle: float = {slight_left = -PI / 4, slight_right = PI / 4, left = -PI / 2, right = PI / 2, back = PI}[turn.kind]
	var big := _far(turn.dist)
	if turn.dist <= 12.0:
		big = Words.t({slight_left = "Левее", slight_right = "Правее", left = "Налево", right = "Направо", back = "Развернись"}[turn.kind])
	return {angle = angle, big = big, small = total, here = false}


## новый игрок у своего такси: говорит одна подсказка на E, плашка и метка поверх неё не нужны
func _at_first_taxi() -> bool:
	return not _next.is_empty() and _where() == _next.pos and _guide.left < ARRIVE


static func _far(metres: float) -> String:
	return Words.far(metres).replace(".", ",")


## стрелка доворачивает за 0,2 с; за 60 м до поворота плашка один раз светлеет
func _turn_arrow(dt: float) -> void:
	_flash = maxf(0.0, _flash - dt)
	var info := _guide_info()
	if not info.is_empty():
		_angle = lerp_angle(_angle, info.angle, 1.0 - exp(-15.0 * dt))
	var turn: Dictionary = _guide.turn
	if turn.is_empty() or turn.dist > 75.0:
		_flashed = false
	elif turn.dist <= 60.0 and not _flashed:
		_flashed = true
		_flash = FLASH


## стрелка к следующему повороту и метры; рядом с целью стрелка смотрит прямо на неё
func _paint_guide(v: Vector2, phone: bool) -> void:
	if v.y < 500.0 and (_busted > 0.0 or (_title[3] > 0.0 or _card[2] > 0.0) and not _strips()): # на телефоне плашка на том же месте
		return
	var info := _guide_info()
	if info.is_empty():
		return
	var box := guide_rect(v, phone)
	_box(box, PLATE.lerp(PLATE_LIT, sin(PI * _flash / FLASH)), 14)
	var side := 44.0
	var square := Rect2(box.position + Vector2(1, 1) * (box.size.y - side) / 2.0, Vector2(side, side))
	var job := game.sys("work")
	var lit: bool = job != null and job.blink > 0.0 and fmod(job.blink, 0.5) > 0.25 # подсказка: стрелка мигает
	_box(square, RED if lit else goal_color(), 10)
	_arrow(square.get_center(), side * 0.36, _angle, info.here)
	var x := square.end.x + 12.0
	var room := box.end.x - x - 10.0
	var fs := 19 if phone else 22
	while fs > 12 and _font.get_string_size(info.big, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > room: # по-узбекски длиннее
		fs -= 1
	if info.get("lost", false): # молча вести сквозь дома нельзя
		_text(Vector2(x, box.position.y + box.size.y * 0.34), info.big, 15 if phone else 18)
		var fine := 10 if phone else 12
		_ui.draw_multiline_string(_font, Vector2(x, box.position.y + box.size.y * 0.4 + _font.get_ascent(fine)), Words.t("Дороги туда нет, держи направление"), HORIZONTAL_ALIGNMENT_LEFT, room, fine, 2, Color("a9b2bf"))
		return
	_text(Vector2(x, box.position.y + box.size.y * 0.48), info.big, fs)
	_text(Vector2(x, box.position.y + box.size.y * 0.82), info.small, 12 if phone else 13, Color("a9b2bf"))


## белая стрелка навигатора. angle: 0 вверх, по часовой стрелке; here: кружок «на месте»
func _arrow(c: Vector2, r: float, angle: float, here := false) -> void:
	var thick := r * 0.3
	if here:
		_ui.draw_arc(c, r * 0.75, 0, TAU, 32, Color.WHITE, thick * 0.7, true)
		_ui.draw_circle(c, r * 0.3, Color.WHITE)
		return
	var line: PackedVector2Array
	var dir := Vector2.UP.rotated(angle)
	if absf(angle) > 2.4: # разворот: вверх, дугой и обратно вниз
		var side := 1.0 if angle > 0.0 else -1.0
		line = PackedVector2Array([Vector2(-0.45 * side, 1.0) * r])
		for i in 9:
			line.append((Vector2(0, -0.35) + Vector2.from_angle(PI + i * PI / 8) * 0.45 * Vector2(side, 1)) * r)
		line.append(Vector2(0.45 * side, 0.15) * r)
		dir = Vector2.DOWN
	else: # ножка снизу и плечо в сторону поворота
		line = PackedVector2Array([Vector2(0, r), Vector2(0, r * 0.15), Vector2(0, r * 0.15) + dir * r * 0.65])
	for i in line.size():
		line[i] += c
	_ui.draw_polyline(line, Color.WHITE, thick, true)
	var tip: Vector2 = line[line.size() - 1]
	var wing := dir.orthogonal() * r * 0.45
	_ui.draw_colored_polygon(PackedVector2Array([tip + dir * r * 0.5, tip + wing, tip - wing]), Color.WHITE)


func _paint_marker(v: Vector2) -> void:
	var cam := get_viewport().get_camera_3d()
	if _where() == null or cam == null or _at_first_taxi():
		return
	var phone := _phone()
	var target: Vector3 = _where()
	var world := target + Vector3.UP * 4.5
	var p := cam.unproject_position(world) / scale.x
	var behind := cam.is_position_behind(world)
	var edge := Rect2(Vector2(40, 60), v - Vector2(80, 130))
	if behind or not edge.has_point(p):
		if not _guide.direct: # за краем экрана дорогу показывает стрелка сверху
			return
		var local := cam.global_transform.affine_inverse() * world
		var dir := Vector2(local.x, -local.y)
		if dir.length() < 0.01:
			dir = Vector2.DOWN
		dir = dir.normalized()
		var half := edge.size / 2.0
		var k := minf(half.x / maxf(absf(dir.x), 0.001), half.y / maxf(absf(dir.y), 0.001))
		p = edge.get_center() + dir * k
	var plates: Array[Rect2] = [guide_rect(v, phone), Rect2(GOAL_LEFT, 16.0, goal_width(v, phone) + 28.0, maxf(0.0, _goal_bottom - 16.0))]
	if plates.any(func(r: Rect2) -> bool: return r.grow(16.0).has_point(p)): # из-под плашки метка не выглядывает
		return
	var from: Node3D = game.focus()
	var color := goal_color()
	_text(p + Vector2(0, -12), _far(from.global_position.distance_to(target) if from else 0.0), 17, color, 0, true)
	var tri := PackedVector2Array([p + Vector2(-10, -6), p + Vector2(10, -6), p + Vector2(0, 8)])
	_ui.draw_colored_polygon(tri, color)
	tri.append(tri[0])
	_ui.draw_polyline(tri, Color(0, 0, 0, 0.6), 1.5, true)


func _star(c: Vector2, r: float, full: bool) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		pts.append(c + Vector2.from_angle(-PI / 2 + i * PI / 5) * (r if i % 2 == 0 else r * 0.45))
	if full:
		_ui.draw_colored_polygon(pts, ACCENT)
	pts.append(pts[0])
	_ui.draw_polyline(pts, ACCENT if full else Color(1, 1, 1, 0.5), 1.5, true)


func _paint_status(v: Vector2, phone: bool) -> void:
	var right := v.x - (136.0 if phone else 20.0)
	var y := 14.0
	var stars := clampi(_value("wanted", "stars", 0), 0, 5)
	if _demo != "" and _demo != "foot":
		stars = 3
	if stars > 0:
		var r := 9.0 if phone else 13.0
		for i in 5:
			_star(Vector2(right - r - (4 - i) * r * 2.3, y + r), r, i < stars)
		y += r * 2 + 8
	var money := _money if _demo == "" else 100000
	if money >= 0:
		var size := 17 if phone else 27
		_text(Vector2(right, y + size), money_text(money) + " " + Words.t("сум"), size, GREEN, 1, true)
		y += size + 10
		if _gain_left > 0.0:
			_text(Vector2(right, y + size * 0.7), "+" + money_text(_gain), int(size * 0.8), ACCENT, 1, true)
			y += size
	var taxi := game.sys("taxi")
	if _info != "" and not (taxi and taxi.state == "line" and not taxi.card().is_empty()): # карточка заказа уже висит: «жду заказ» не нужно
		var fs := 14 if phone else 20
		_text(Vector2(right, y + fs), _info, fs, Color.WHITE, 1, true)
		y += fs + 8
	y = _paint_level(right, y, phone)
	var hp: float = _value("player", "hp", 100.0)
	var max_hp: float = _value("player", "max_hp", 100.0)
	var w := 110.0 if phone else 190.0
	var vest: float = _value("player", "vest", 0.0)
	# полоски: здоровье, под ним жилет (пока есть, видны обе), силы
	for row: Array in [[hp / maxf(max_hp, 1.0), RED, vest > 0.0], [vest / Weapons.VEST.extra if vest > 0.0 else -1.0, Color(0.6, 0.95, 1.0), vest > 0.0],
			[_value("player", "stamina", -1.0) / 100.0, Color(0.35, 0.7, 1.0), false]]:
		var k: float = row[0]
		if k < 0.0 or k >= 0.999 and not row[2]:
			continue
		_box(Rect2(right - w, y, w, 9), BG, 4)
		if k > 0.02:
			_box(Rect2(right - w, y, w * k, 9), row[1], 4)
		y += 15
	status_bottom = y


## рейтинг изменился: показать на RATING_TIME. В миссии время не идёт, чтобы награду было видно после неё
func _watch_rating(dt: float) -> void:
	var economy := game.sys("economy")
	if not game.is_ready or economy == null or not economy.has_method("progress"):
		return
	var story := game.sys("story")
	if not (story and story.busy()):
		_rating_left = maxf(0.0, _rating_left - dt)
	var now := [economy.level(), economy.progress().have]
	if not _rating.is_empty() and now != _rating:
		_rating_left = RATING_TIME
	_rating = now


## рейтинг такси: полоска до следующего и миссия, которая его ждёт. В миссии не мешает. Возвращает новый y
func _paint_level(right: float, y: float, phone: bool) -> float:
	var economy := game.sys("economy")
	var story := game.sys("story")
	if economy == null or not economy.has_method("progress") or story and story.busy():
		return y
	var taxi := game.sys("taxi")
	if _rating_left <= 0.0 and not (taxi and taxi.working()):
		return y
	var p: Dictionary = economy.progress()
	var fs := 11 if phone else 15
	var text := Words.f("Уровень %d из 10", [economy.level()])
	if p.need > 0:
		text += " · " + Words.f("до следующего %d", [p.need - p.have])
	_text(Vector2(right, y + fs), text, fs, Color.WHITE, 1, true)
	y += fs + 5
	if p.need > 0:
		var w := 110.0 if phone else 190.0
		_box(Rect2(right - w, y, w, 6), BG, 3)
		if p.have > 0:
			_box(Rect2(right - w, y, maxf(6.0, w * p.have / p.need), 6), ACCENT, 3)
		y += 12
	var wait: Dictionary = story.waiting() if story and _next.is_empty() else {}
	if not wait.is_empty():
		_text(Vector2(right, y + fs), Words.f("Миссия «%s»: с уровня %d", [story.title_of(wait), int(wait.level)]), fs, DIM, 1, true)
		y += fs + 6
	return y


func _paint_bars(phone: bool) -> void:
	var y := maxf(PAUSE_AREA.end.y + 10.0 if phone else 76.0, _goal_bottom + 8.0)
	for bar: Dictionary in _bars:
		var w := 130.0 if phone else 240.0
		var name_ := Words.t(bar.name)
		_text(Vector2(18, y + 13), name_, 13 if phone else 16, Color.WHITE, -1, true)
		var x := 18.0 + maxf(w * 0.5, _font.get_string_size(name_, 0, -1, 13 if phone else 16).x + 8.0)
		_box(Rect2(x, y + 3, w * 0.64, 10), BG, 4)
		if bar.k > 0.02:
			_box(Rect2(x, y + 3, w * 0.64 * clampf(bar.k, 0.0, 1.0), 10), ACCENT if bar.own else RED, 4)
		y += 20
	_bars_bottom = y if not _bars.is_empty() else 0.0


## предложенный заказ такси: справа, на телефоне посередине. Полоска: сколько осталось подумать
func _paint_order(v: Vector2, phone: bool) -> void:
	var taxi := game.sys("taxi")
	var held := game.sys("phone")
	var card_: Dictionary = taxi.card() if taxi and not (held and held.opened()) else {}
	if card_.is_empty() or phone and (_choosing() or picking()): # выбор ответа короткий, заказ подождёт
		return
	var fs := 12 if phone else 17
	var width := 240.0 if phone else 330.0
	var rows: Array = card_.lines.slice(0, 3) if phone else card_.lines # у телефона свои кнопки
	var h := fs * 2.6 + rows.size() * fs * 1.45 + 14.0
	var at := Vector2((v.x - width) / 2, 212.0 if _toast_left > 0.0 and _driving() else 170.0) if phone else Vector2(v.x - width - 20, v.y * 0.3)
	_box(Rect2(at, Vector2(width, h)))
	_text(at + Vector2(14, fs * 1.9), card_.head, int(fs * 1.4), GREEN)
	for i in rows.size():
		var text: String = rows[i]
		var size := fs
		while size > 9 and _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width - 28:
			size -= 1
		_text(at + Vector2(14, fs * 2.2 + (i + 1) * fs * 1.45), text, size, Color.WHITE if phone or i < rows.size() - 1 else ACCENT)
	_box(Rect2(at + Vector2(14, h - 9), Vector2((width - 28) * clampf(card_.k, 0.0, 1.0), 4)), ACCENT, 2)


func _map_marks() -> Array: ## метки map_icons.gd
	var out := []
	for icon: String in MARKS:
		out.append(Icons.make(icon, MARKS[icon] * U.STUD, 9.0))
	var story := game.sys("story")
	var busy: bool = story != null and story.has_method("busy") and story.busy()
	for source: String in (["story", "wanted"] if busy else ["story", "jobs", "taxi", "street_fare", "life", "wanted"]):
		var node := game.sys(source)
		if node and node.has_method("map_marks"):
			for m: Dictionary in node.map_marks():
				var mark := Icons.take(m)
				mark.stick = busy and source == "story" or source in ["jobs", "taxi"] # активное дело видно и на краю круга
				out.append(mark)
	var work := game.sys("work")
	if work: # места работы, служебная и своя машина
		for m: Array in work.marks():
			out.append(Icons.make(m[0], m[1], m[3], {color = m[2]}))
	var helis := game.sys("helis")
	var parked: Variant = helis.mark() if helis else null
	if parked != null: # пустой вертолёт
		out.append(Icons.make("heli", Vector2(parked.x, parked.z), 9.0))
	var to: Variant = _where()
	if to != null and not own_goal():
		var at := Vector2(to.x, to.z)
		var known := false
		for mark: Dictionary in out:
			if mark.pos.distance_to(at) < 2.0:
				mark.stick = true
				known = true
		if not known:
			out.append(Icons.make("goal", at, 10.0, {stick = true}))
	return out


## значок любого вида; у работ свои рисунки: каска, звезда, пламя, машинка
func draw_mark(on: Control, at: Vector2, r: float, m: Dictionary) -> void:
	if m.icon.begins_with("w:"):
		var work := game.sys("work")
		var id: String = m.icon.substr(2)
		work.ui.icon(on, at, r, id, work.ban_left(id))
	else:
		Icons.draw(on, at, r, m)


func _paint_map(v: Vector2, phone: bool) -> void:
	var focus: Node3D = game.focus()
	var cam := get_viewport().get_camera_3d()
	if focus == null or cam == null:
		return
	var radius := map_rect(v, phone).size.x / 2.0
	var c := map_rect(v, phone).get_center()
	var me := Vector2(focus.global_position.x, focus.global_position.z)
	var look := -cam.global_basis.z
	var turn := -atan2(look.x, -look.z)
	var scale_px := radius / _view
	_ui.draw_circle(c, radius, BG)
	var lo := Vector2i(((me - Vector2(_view, _view)) / CELL).floor())
	var hi := Vector2i(((me + Vector2(_view, _view)) / CELL).floor())
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for seg: Array in _grid.get(Vector2i(x, y), []):
				var width := maxf(2.0, seg[2] * scale_px)
				var part := clip((seg[0] - me).rotated(turn) * scale_px, (seg[1] - me).rotated(turn) * scale_px, maxf(10.0, radius - width / 2.0))
				if part.size() == 2:
					_ui.draw_line(c + part[0], c + part[1], Color(0.92, 0.92, 0.92) if seg[3] else Color(0.47, 0.49, 0.51), width, true)
	var line: PackedVector2Array = _guide.path
	var line_color := OWN if own_goal() else LINE
	if not _guide.direct:
		for i in line.size() - 1:
			var part := clip((line[i] - me).rotated(turn) * scale_px, (line[i + 1] - me).rotated(turn) * scale_px, radius - 4.0)
			if part.size() == 2:
				_ui.draw_line(c + part[0], c + part[1], line_color, 4.0 if phone else 6.0, true)
				_ui.draw_circle(c + part[1], 2.0 if phone else 3.0, line_color)
	_ui.draw_arc(c, radius, 0, TAU, 64, Color(0.9, 0.9, 0.9), 2.0, true)
	var north := c + Vector2(0, -1).rotated(turn) * (radius - 11)
	_ui.draw_circle(north, 10, BG)
	_text(north + Vector2(0, 5), "N", 13, Color.WHITE, 0)
	for m: Dictionary in _map_marks():
		var q: Vector2 = (m.pos - me).rotated(turn) * scale_px
		if q.length() > radius - 10: # на краю только активное дело и случай рядом, остальное за кругом не видно
			if not m.stick and not (m.icon == "case" and m.pos.distance_to(me) < CASE_SEE):
				continue
			q = q.normalized() * (radius - 10)
		draw_mark(_ui, c + q, m.r * (0.8 if phone else 1.0), m)
	if way != null:
		var q := (Vector2(way.x, way.z) - me).rotated(turn) * scale_px
		if q.length() > radius - 10:
			q = q.normalized() * (radius - 10)
		pin(_ui, c + q, 7.0 if phone else 9.0)
	var arrow := PackedVector2Array([c + Vector2(0, -9), c + Vector2(7, 8), c + Vector2(0, 4), c + Vector2(-7, 8)]) # игрок поверх всех значков
	_ui.draw_colored_polygon(arrow, ACCENT)
	arrow.append(arrow[0])
	_ui.draw_polyline(arrow, Color(0, 0, 0, 0.8), 1.5, true)


## булавка своей точки: остриё в at
static func pin(on: Control, at: Vector2, r: float) -> void:
	var head := at + Vector2(0, -r * 1.7)
	on.draw_circle(head, r + 1.5, Color(0, 0, 0, 0.6))
	on.draw_colored_polygon(PackedVector2Array([at, head + Vector2(-r * 0.8, r * 0.6), head + Vector2(r * 0.8, r * 0.6)]), OWN)
	on.draw_circle(head, r, OWN)
	on.draw_circle(head, r * 0.4, Color.WHITE)


func _paint_speed(v: Vector2, phone: bool, car: Node3D) -> void:
	var r := 48.0 if phone else 92.0
	var c := Vector2(v.x / 2, 56) if phone else Vector2(v.x - r - 18, v.y - r - 14)
	var held := game.sys("phone")
	if not phone and held and held.opened():
		c.x = minf(c.x, held.rect().position.x - r - 10.0)
	_ui.draw_circle(c, r, BG)
	var top := 180.0
	if car is Bike:
		top = speed_top(Bike.CFG[(car as Bike).kind].sprint)
	elif car is Heli:
		top = speed_top(Heli.TOP * 3.6)
	elif car is Car:
		top = speed_top((car as Car).max_speed * 3.6 * (NITRO if Car.INFO[car.kind].get("boost", false) else 1.0))
	var lit := int(roundf(clampf(_kmh / top, 0.0, 1.0) * 36))
	for i in 37:
		var dir := Vector2.from_angle(deg_to_rad(-210.0 + i * 240.0 / 36.0))
		_ui.draw_line(c + dir * r * 0.8, c + dir * r * 0.94, ACCENT if i <= lit and _kmh > 1.0 else Color(0.27, 0.29, 0.33), 2.0 if phone else 3.5, true)
	var size := 30 if phone else 56
	_text(c + Vector2(0, size * 0.34), str(int(roundf(_kmh))), size, Color.WHITE, 0)
	_text(c + Vector2(0, r * 0.62), Words.t("км/ч"), 11 if phone else 15, DIM, 0)
	if car == null:
		return
	if car is Heli: # высота, а пока винт не раскрутился, его обороты; внизу целость
		var heli := car as Heli
		var ready_: bool = heli.power >= Heli.FLY_POWER or not heli.grounded
		_text(c + Vector2(0, -r * 0.4), Words.f("высота %d м", [int(heli.height_above)]) if ready_ else Words.f("винт %d%%", [int(heli.power * 100.0)]), 10 if phone else 14, Color.WHITE, 0)
		var bar := Rect2(c + Vector2(-r * 0.4, r * 0.74), Vector2(r * 0.8, 5.0 if phone else 8.0))
		_box(bar, Color(0.27, 0.29, 0.33), 3)
		if heli.hp > 0.0:
			_box(Rect2(bar.position, Vector2(maxf(4.0, bar.size.x * heli.hp / 100.0), bar.size.y)), ACCENT if heli.hp >= Heli.SMOKE_HP else RED, 3)
		return
	if car is Bike: # коробки передач нет, только отдых после спринта
		if (car as Bike).tired > 0.0:
			_text(c + Vector2(0, -r * 0.4), Words.t("ОТДЫХ"), 10 if phone else 14, DIM, 0)
		return
	var forward := 0.0
	if car is RigidBody3D:
		forward = (car as RigidBody3D).linear_velocity.dot(-car.global_basis.z)
	var status := "R" if forward < -0.3 else ("D" if forward > 0.3 else "N")
	if car.get("lights") == true:
		status += "  " + Words.t("ФАРЫ")
	if Input.is_action_pressed("handbrake"):
		status += "  (P)"
	_text(c + Vector2(0, -r * 0.4), status, 10 if phone else 14, Color.WHITE, 0)


func _driving() -> bool:
	return _car() != null or MyRide.of(game) != null or _heli() != null


## на экране выбор ответа пассажиру (ride_talk.gd)
func _choosing() -> bool:
	var talk := game.sys("ride_talk")
	return talk != null and talk.has_method("_shown") and talk._shown()


func _fighting() -> bool:
	var combat := game.sys("combat")
	return combat != null and combat.fighting()


## кнопки этой машины: нитро, занос и сирену показываем только там, где они есть
func _car_hints(car: Node3D) -> Array:
	if car is Heli:
		return Keys.TABLE.heli
	if car is Bike:
		return Keys.TABLE[(car as Bike).kind]
	var kind: String = car.kind if car else "gentra"
	var rows: Array = Keys.TABLE.car.filter(func(row: Array) -> bool:
		return row[2] == "" or (kind in ["police", "fire"] if row[2] == "siren" else Car.INFO[kind].get(row[2], false)))
	if not Car.INFO[kind].get("drift", false): # грузовик и пожарная не заносят: пробел с поворотом тоже стоп
		return rows.map(func(row: Array) -> Array: return [row[0], "стоп", ""] if row[0][0] == "handbrake" else row)
	return rows


## HINTS_SHORT самых нужных строк в порядке таблицы и строка про остальные
static func short_hints(rows: Array, taxi := false) -> Array:
	if rows.size() <= HINTS_SHORT:
		return rows
	var keep := []
	for action: String in (["taxi_yes"] if taxi else []) + HINTS_FIRST:
		for row: Array in rows:
			if row[0][0] == action and keep.size() < HINTS_SHORT:
				keep.append(row)
	var out := rows.filter(func(row: Array) -> bool: return row in keep)
	if taxi and not out.is_empty(): # в такси сначала то, чем зарабатывают
		out.sort_custom(func(a: Array, b: Array) -> bool: return a[0][0] == "taxi_yes" and b[0][0] != "taxi_yes")
	out.append([["hints"], "все кнопки", ""])
	return out


func _paint_hints(v: Vector2, rows: Array) -> void:
	var alpha := 0.45 if _hint_time > 12.0 else 1.0
	var bottom := v.y - 236.0 - (50.0 if _radio[2] > 0.0 else 0.0) # снизу карточка радио
	var step := hint_step(bottom - maxf(_goal_bottom, _bars_bottom) - 8.0, rows.size())
	var y := bottom - rows.size() * step
	for row: Array in rows:
		_box(Rect2(18, y, 66, step - 3.0), Color(BG, 0.7 * alpha), 6)
		_text(Vector2(51, y + step / 2.0 + 3.0), Words.t(Keys.labels(row[0], " / ")), 12, Color(ACCENT, alpha), 0)
		_text(Vector2(92, y + step / 2.0 + 3.0), Words.t(row[1]), 13, Color(1, 1, 1, alpha), -1, alpha > 0.9)
		y += step


## слева снизу над мини-картой; на телефоне там кнопки, поэтому слева сверху, а если там цель, то под стрелкой
func _paint_radio(v: Vector2, phone: bool) -> void:
	if _radio[2] <= 0.0:
		return
	var fs := 12 if phone else 15
	var at := Vector2(GOAL_LEFT, maxf(16.0, _goal_bottom + 4.0)) if phone else Vector2(18, v.y - 262.0)
	var room := guide_rect(v, phone).position.x - at.x - 8.0 if phone else 420.0
	var sub := str(_radio[1])
	while sub.length() > 4 and _font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 2).x > room - 24.0:
		sub = sub.left(-4) + "..."
	var w := maxf(_font.get_string_size(_radio[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, _font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 2).x) + 24.0
	var h := fs * 2.0 + (16.0 if sub != "" else 2.0)
	if phone and at.y + h > RADIO_LOW: # ниже пауза и кнопки такси
		at = Vector2((v.x - w) / 2.0, guide_rect(v, true).end.y + 8.0 + (40.0 if _toast_left > 0.0 else 0.0))
	_box(Rect2(at, Vector2(w, h)))
	_text(at + Vector2(12, fs + 6), _radio[0], fs, ACCENT)
	if sub != "":
		_text(at + Vector2(12, fs * 2.0 + 8), sub, fs - 2)


## реплики жителей: над головой или над машиной водителя, крик крупнее
func _paint_talks() -> void:
	var people := game.sys("people")
	var cam := get_viewport().get_camera_3d()
	var me := game.focus()
	if _talks.is_empty() or people == null or cam == null or me == null:
		return
	for t: Dictionary in _talks:
		var npc: Variant = people.get_npc(t.id)
		if npc == null:
			continue
		var at: Vector3 = npc.pos + Vector3.UP * 2.25
		if npc.seat >= 0 and is_instance_valid(npc.ride):
			at = (npc.ride as Node3D).global_position + Vector3.UP * 2.4
		if me.global_position.distance_to(at) > TALK_FAR or cam.is_position_behind(at):
			continue
		var p := cam.unproject_position(at) / scale.x
		var size := (18 if t.shout else 13) if _phone() else (24 if t.shout else 16)
		var width := 220.0 if _phone() else 300.0
		var box := _font.get_multiline_string_size(t.text, HORIZONTAL_ALIGNMENT_CENTER, width, size)
		var top := p - Vector2(width / 2.0, box.y)
		var base := top + Vector2(0, _font.get_ascent(size))
		_ui.draw_multiline_string_outline(_font, base, t.text, HORIZONTAL_ALIGNMENT_CENTER, width, size, -1, 6, Color(0, 0, 0, 0.8))
		_ui.draw_multiline_string(_font, base, t.text, HORIZONTAL_ALIGNMENT_CENTER, width, size, -1, ACCENT if t.shout else Color.WHITE)


func _paint_bottom(v: Vector2, phone: bool) -> void:
	var width := minf(420.0, v.x - SAY_SIDES * 2.0) if phone else minf(620.0, v.x * 0.46)
	var bottom := v.y - (16.0 if phone else 24.0)
	if not _say.is_empty():
		var size := 15 if phone else 20
		var h := _font.get_multiline_string_size(_say[2], HORIZONTAL_ALIGNMENT_CENTER, width - 28, size).y
		var box := Rect2((v.x - width) / 2, bottom - h - size - 26, width, h + size + 26)
		_box(box)
		_text(Vector2(v.x / 2, box.position.y + size + 6), Words.t(_say[0]), size, _say[1], 0)
		_ui.draw_multiline_string(_font, Vector2(box.position.x + 14, box.position.y + size + 14 + _font.get_ascent(size)), _say[2], HORIZONTAL_ALIGNMENT_CENTER, width - 28, size)
		bottom = box.position.y - 10
	var story := game.sys("story")
	var invite: String = story.invite() if story and story.has_method("invite") else ""
	var offered := invite != "" and _prompt.contains(invite) # строка внизу про то же, что и панель
	if invite != "" and _busted <= 0.0 and not _failing():
		bottom = _paint_invite(v, phone, invite, bottom)
	if _prompt != "" and not offered and not phone and _busted <= 0.0 and not _failing(): # под BUSTED подсказку прячем
		var prompt_ := Words.t(_prompt)
		var w := _font.get_string_size(prompt_, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
		_box(Rect2((v.x - w) / 2 - 16, bottom - 34, w + 32, 34))
		_text(Vector2(v.x / 2, bottom - 11), prompt_, 17, Color.WHITE, 0)
		bottom -= 34.0
	_pick_low = minf(_pick_low, bottom - 8.0) if picking() or _choosing() else bottom - 8.0


## предложение миссии: крупная панель по центру внизу и кнопка согласия
func _paint_invite(v: Vector2, phone: bool, text: String, bottom: float) -> float:
	var size := 26
	while size > 14 and _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > v.x * 0.7:
		size -= 1
	var w := maxf(_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x, 160.0) + 48.0
	var h := size + 58.0
	var box := Rect2((v.x - w) / 2, bottom - h, w, h)
	_box(box)
	_text(Vector2(v.x / 2, box.position.y + size + 10.0), text, size, ACCENT, 0)
	_text(Vector2(v.x / 2, box.end.y - 14.0), Words.f("%s: да", [Words.t(Keys.label("accept"))]), 20, Color.WHITE, 0)
	return box.position.y - (8.0 if phone else 10.0)


## на ходу вместо крупной плашки строка сверху: дорогу не закрывает. Почему провал, видно крупно всегда
func _strips() -> bool:
	return _driving() and _kmh > FAST and not (_title[3] > 0.0 and _title[2] == RED)


## на телефоне за рулём открыт выбор ответа: сообщению некуда встать, оно подождёт
func _toast_waits() -> bool:
	return _failing() or _phone() and _driving() and (_choosing() or picking())


## только что очнулся: на экране одна плашка, почему упал. Цель, предложение и сообщения после неё
func _failing() -> bool:
	var story := game.sys("story")
	return _title[3] > 0.0 and _title[2] == RED and not (story and story.has_method("busy") and story.busy())


func _paint_center(v: Vector2) -> void:
	var phone := _phone()
	var top := maxf(v.y * 0.12, guide_rect(v, false).end.y + 8.0)
	if phone: # за рулём сверху спидометр и стрелка
		top = v.y * 0.12 if not _driving() else guide_rect(v, true).end.y + 8.0
	if _busted > 0.0:
		_text(Vector2(v.x / 2, v.y * 0.38), Words.t("ПОЙМАЛИ"), 72, Color(0.35, 0.59, 1.0), 0, true)
	var strip := _strips()
	if _title[3] > 0.0:
		if strip:
			top = _strip(v, top, Words.t(_title[0]) + ("" if _title[1] == "" else " · " + _title[1]), _title[2]) + 6.0
		else:
			_plate(v, Words.t(_title[0]), _title[1], _title[2])
	elif _card[2] > 0.0:
		if strip:
			top = _strip(v, top, _card[0], ACCENT) + 6.0
		else:
			_plate(v, _card[0], _card[1], ACCENT)
	if _toast_left > 0.0 and not _toast_waits():
		_strip(v, top, _toast, Color.WHITE)


## строка сверху по центру; длинная переносится и за край не уходит. Возвращает свой низ
func _strip(v: Vector2, top: float, text: String, color: Color) -> float:
	var room := minf(620.0, v.x * 0.6)
	var size := 15 if _phone() else 18
	var box := _font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, room, size)
	var w := minf(room, box.x)
	_box(Rect2((v.x - w) / 2 - 16, top, w + 32, box.y + 12))
	_ui.draw_multiline_string(_font, Vector2((v.x - room) / 2, top + 6 + _font.get_ascent(size)), text, HORIZONTAL_ALIGNMENT_CENTER, room, size, -1, color)
	return top + box.y + 12


## крупная плашка: строка и пояснение, длинное переносится
func _plate(v: Vector2, head: String, sub: String, color: Color) -> void:
	var small := v.y < 500.0
	var width := v.x * (0.56 if small else 0.6)
	var big := 24 if small else 44
	while big > 14 and _font.get_string_size(head, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x > width - 28:
		big -= 2
	var fs := 15 if small else 25
	var h := _font.get_multiline_string_size(sub, HORIZONTAL_ALIGNMENT_CENTER, width - 36, fs).y if sub != "" else 0.0
	var box := Rect2((v.x - width) / 2, v.y * (0.3 if small else 0.24), width, big * 1.4 + h + (26 if small else 40))
	_box(box)
	_text(Vector2(v.x / 2, box.position.y + big * 1.25), head, big, color, 0)
	if sub != "":
		_ui.draw_multiline_string(_font, Vector2(box.position.x + 18, box.position.y + big * 1.5 + 10 + _font.get_ascent(fs)), sub, HORIZONTAL_ALIGNMENT_CENTER, width - 36, fs)


# ---------- только для снимков: --hud foot|car|goal [--size 1600x720] ----------

func _show_demo() -> void:
	var args := OS.get_cmdline_user_args()
	var at := args.find("--size")
	if at >= 0 and at + 1 < args.size():
		var p := args[at + 1].split("x")
		DisplayServer.window_set_size(Vector2i(p[0].to_int(), p[1].to_int()))
	if _demo == "busted":
		prompt("E — поговорить")
		_busted = 60.0
		return
	if _demo == "foot":
		prompt("E — поговорить")
		marker(game.spawn_point() + Vector3(6, -1, -14))
		return
	goal("Отвези профессора на встречу")
	marker(game.spawn_point() + Vector3(18, 0, -70))
	say("aziz", "Поехали, быстрее! Только без вопросов, ладно? ў қ ғ ҳ", 60)
	bars([{name = "Такси", k = 0.74, own = true}, {name = "Враг", k = 0.4, own = false}])

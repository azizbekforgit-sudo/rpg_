extends CanvasLayer
## Экран игры: цель, метка, деньги, здоровье, звёзды, спидометр, мини-карта, реплики.
## Всё рисуется в одном Control._draw. Старое: Hud.client, StoryScreen.client, StoryLayout.

const Words := preload("res://scripts/game/words.gd")
const Guide := preload("res://scripts/game/guide.gd")
const Meter := preload("res://scripts/game/meter.gd")
const CARD_TIME := 5.0 ## с: сколько висит подсказка в начале этапа
const LEVEL_TIME := 6.0 ## с: сколько видно, что рейтинг вырос
const RATING_TIME := 4.0 ## с: столько виден рейтинг после изменения
const FAIL_TIME := 4.0 ## с: сколько видно, почему провал и что попробовать
const HINTS_FOR := 15.0 ## с после посадки: столько виден список клавиш машины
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
	"car_destroyed": "Машина разбита", "knocked_out": "Вас вырубили", "hurt": "Вы сильно ушиблись", "busted": "Вас поймали",
	"time": "Время вышло", "target_lost": "Упустили", "cargo_lost": "Плов пролился", "race_lost": "Вас обогнали",
}
const MARKS := [["В", Vector2(1905, 4879)], ["Х", Vector2(-17, 8)]] ## studs
const NITRO := 1.25 ## во столько раз быстрее на нитро (car_physics.gd)
const PAUSE_AREA := Rect2(12, 84, 52, 48) ## px: кнопка паузы на телефоне (touch.gd, pause)
const SAY_SIDES := 250.0 ## px: по бокам от реплик на телефоне кнопки «БЕГ» и «ОРУЖИЕ» (touch.gd)
const GOAL_LEFT := 16.0 ## px: плашка цели от края
const VIEW_MIN := 90.0 ## м: радиус карты пешком
const VIEW_MAX := 150.0
const CELL := 200.0 ## м: ячейка поиска дорог

var game: Game

var _ui: Control
var _font: FontVariation
var _cast := {}
var _grid := {} ## Vector2i -> [[a, b, ширина, главная]]
var _goal := ""
var _marker: Variant = null
var _guide: Node
var _next := {} ## куда ехать, пока миссии нет: {pos, text}
var _how := ["", 0.0] ## как сделать, строкой под целью; осталось секунд
var _goal_bottom := 0.0 ## px: полоски машин рисуются ниже цели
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
var _bars: Array = [] ## [{name, k, own}]
var _money := -1
var _gain := 0
var _gain_left := 0.0
var _rating: Array = [] ## [уровень, очки] в прошлый кадр; пусто: игра только началась
var _rating_left := 0.0
var _view := VIEW_MIN
var _kmh := 0.0
var _hints_on := true
var _hints_was := false
var _hint_time := 0.0
var _redraw := 0.0
var _demo := ""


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

func goal(text: String) -> void:
	_goal = text


## pos: Vector3 в метрах или null
func marker(pos: Variant) -> void:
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


## короткое сообщение сверху (банк, магазин, заказ)
func toast(text: String, sec := 2.0) -> void:
	_toast = text
	_toast_left = sec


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
	var text := Words.f("Рейтинг %d из 10!", [n])
	toast(text + ("" if open.is_empty() else " " + Words.t("Открыто") + ": " + ", ".join(PackedStringArray(open))), LEVEL_TIME)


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
	for l: Array in data.links:
		var a := Vector2(nodes[int(l[0]) - 1][0], nodes[int(l[0]) - 1][1]) * U.STUD
		var b := Vector2(nodes[int(l[1]) - 1][0], nodes[int(l[1]) - 1][1]) * U.STUD
		var width: float = ((l[2] + l[3]) * l[4] + l[5]) * U.STUD
		var seg := [a, b, width, str(l[9]) in ["trunk", "primary", "secondary"]]
		var lo := Vector2i((a.min(b) / CELL).floor())
		var hi := Vector2i((a.max(b) / CELL).floor())
		for x in range(lo.x, hi.x + 1):
			for y in range(lo.y, hi.y + 1):
				var key := Vector2i(x, y)
				if not _grid.has(key):
					_grid[key] = []
				_grid[key].append(seg)


func _make_beam() -> MeshInstance3D:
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


func _value(system: String, key: String, fallback: Variant) -> Variant:
	var node := game.sys(system) if game else null
	var v: Variant = node.get(key) if node else null
	return fallback if v == null else v


func _process(dt: float) -> void:
	if game == null:
		return
	var hints_down := Input.is_action_pressed("hints")
	if hints_down and not _hints_was:
		if _hints_on and _hint_time >= HINTS_FOR: # спрятался сам: показать снова
			_hint_time = 0.0
		else:
			_hints_on = not _hints_on
			_hint_time = 0.0
	_hints_was = hints_down
	_say_left -= dt
	if _say.is_empty() or _say_left <= 0.0:
		_say = _queue.pop_front() if not _queue.is_empty() else []
		if not _say.is_empty():
			_say_left = _say[3]
	_title[3] = maxf(0.0, _title[3] - dt)
	_card[2] = maxf(0.0, _card[2] - dt)
	_how[1] = maxf(0.0, _how[1] - dt)
	_busted = maxf(0.0, _busted - dt)
	_toast_left = maxf(0.0, _toast_left - dt)
	_gain_left = maxf(0.0, _gain_left - dt)
	var money: int = _value("economy", "money", -1)
	if money != _money:
		if _money >= 0 and money > _money:
			_gain = money - _money
			_gain_left = 2.0
		_money = money
	_watch_rating(dt)
	var car := _car()
	var speed := 0.0
	if car:
		speed = absf(float(car.get("speed"))) if car.get("speed") != null else 0.0
	_kmh += (speed * 3.6 - _kmh) * (1.0 - exp(-12.0 * dt))
	_view += (lerpf(VIEW_MIN, VIEW_MAX, clampf(speed / (160.0 * U.STUD), 0.0, 1.0)) - _view) * (1.0 - exp(-2.0 * dt))
	_hint_time = _hint_time + dt if car else 0.0
	if _demo == "car":
		_kmh = 66.0
	_lead(dt)
	var goal_at: Variant = _where()
	if _beam:
		# вблизи луч закрывает обзор: внутри него прячем
		_beam.visible = visible and goal_at != null and game.focus().global_position.distance_to(goal_at) > 9.0
		if goal_at != null:
			_beam.global_position = (goal_at as Vector3) + Vector3.UP * 2.0
	_redraw += dt
	if _redraw >= 1.0 / 30.0:
		_redraw = 0.0
		_ui.queue_redraw()


## цель сейчас: этапа, заказа или начало следующей миссии
func _where() -> Variant:
	return _marker if _marker != null else _next.get("pos")


func _lead(dt: float) -> void:
	var story := game.sys("story")
	_next = {}
	if _marker == null and story and story.has_method("next_goal") and not story.busy():
		_next = story.next_goal()
	var me := game.focus()
	if me == null or not me.is_inside_tree():
		return
	_guide.aim(_where())
	_guide.step(dt, me.global_position, -me.global_basis.z)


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
	var size := Vector2(210, 44) if phone else Vector2(330, 66)
	return Rect2(Vector2((v.x - size.x) / 2, 112.0 if phone else 14.0), size)


## ширина текста цели: плашка (поля по 14) кончается, не доходя до стрелки поворота. Длинная цель идёт в две строки
static func goal_width(v: Vector2, phone: bool) -> float:
	return minf(228.0 if phone else 420.0, guide_rect(v, phone).position.x - GOAL_LEFT - 28.0 - 10.0)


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
	var driving := car != null or _demo == "car"
	_paint_goal(v, phone)
	_paint_marker(v)
	_paint_guide(v, phone)
	_paint_status(v, phone)
	_paint_bars(phone)
	_paint_order(v, phone)
	_paint_map(v, phone)
	if driving:
		_paint_speed(v, phone, car)
		if not phone and _hints_on and _hint_time < HINTS_FOR:
			_paint_hints(v, _car_hints(car))
	elif not phone and _hints_on and _fighting():
		_paint_hints(v, Keys.TABLE.fight)
	_paint_bottom(v, phone)
	_paint_center(v)


func _paint_goal(v: Vector2, phone: bool) -> void:
	var text := Words.t(_goal)
	if text == "" and not _next.is_empty():
		text = "%s, %s" % [_next.text, Words.far(_guide.left)]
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


## стрелка к следующему повороту и метры; рядом с целью стрелка смотрит прямо на неё
func _paint_guide(v: Vector2, phone: bool) -> void:
	var to: Variant = _where()
	var cam := get_viewport().get_camera_3d()
	if to == null or cam == null:
		return
	if v.y < 500.0 and (_title[3] > 0.0 or _card[2] > 0.0 or _busted > 0.0): # на телефоне плашка на том же месте
		return
	var turn: Dictionary = _guide.turn
	var angle := 0.0
	var head := "Прямо"
	var sub := Words.f("до цели %s", [Words.far(_guide.left)])
	if _guide.direct:
		var local: Vector3 = cam.global_basis.inverse() * ((to as Vector3) - game.focus().global_position)
		angle = atan2(local.x, -local.z)
		head = "Цель рядом" if _guide.left < Guide.DIRECT else sub
		sub = Words.far(_guide.left) if _guide.left < Guide.DIRECT else ""
	elif not turn.is_empty():
		angle = {left = -PI / 2, right = PI / 2, back = PI}[turn.kind]
		head = Words.t({left = "Налево", right = "Направо", back = "Развернись"}[turn.kind])
		if turn.dist > 12.0:
			head += " " + Words.f("через %d м", [int(ceilf(turn.dist / 10.0)) * 10])
	var box := guide_rect(v, phone)
	var size := box.size
	var at := box.position
	_box(box)
	_arrow(at + Vector2(size.y / 2 + 4, size.y / 2), size.y * 0.36, angle)
	var fs := 15 if phone else 22
	while fs > 10 and _font.get_string_size(Words.t(head), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > size.x - size.y - 22: # по-узбекски длиннее
		fs -= 1
	_text(at + Vector2(size.y + 12, size.y * (0.46 if sub != "" else 0.62)), Words.t(head), fs)
	if sub != "":
		_text(at + Vector2(size.y + 12, size.y * 0.85), sub, 11 if phone else 16, DIM)


## angle: 0 вверх, по часовой стрелке
func _arrow(c: Vector2, r: float, angle: float) -> void:
	var head := PackedVector2Array([Vector2(0, -r), Vector2(r * 0.85, -r * 0.05), Vector2(-r * 0.85, -r * 0.05)])
	var tail := PackedVector2Array([Vector2(-r * 0.32, -r * 0.1), Vector2(r * 0.32, -r * 0.1), Vector2(r * 0.32, r), Vector2(-r * 0.32, r)])
	for part: PackedVector2Array in [head, tail]:
		for i in part.size():
			part[i] = c + part[i].rotated(angle)
		_ui.draw_colored_polygon(part, ACCENT)


func _paint_marker(v: Vector2) -> void:
	var cam := get_viewport().get_camera_3d()
	if _where() == null or cam == null:
		return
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
	var from: Node3D = game.focus()
	var metres := int(from.global_position.distance_to(target)) if from else 0
	_text(p + Vector2(0, -12), Words.f("%d м", [metres]), 17, ACCENT, 0, true)
	var tri := PackedVector2Array([p + Vector2(-10, -6), p + Vector2(10, -6), p + Vector2(0, 8)])
	_ui.draw_colored_polygon(tri, ACCENT)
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
	if _info != "":
		var fs := 14 if phone else 20
		_text(Vector2(right, y + fs), _info, fs, Color.WHITE, 1, true)
		y += fs + 8
	y = _paint_level(right, y, phone)
	var hp: float = _value("player", "hp", 100.0)
	var max_hp: float = _value("player", "max_hp", 100.0)
	var w := 110.0 if phone else 190.0
	for row: Array in [[hp / maxf(max_hp, 1.0), RED], [_value("player", "stamina", -1.0) / 100.0, Color(0.35, 0.7, 1.0)]]:
		var k: float = row[0]
		if k < 0.0 or k >= 0.999:
			continue
		_box(Rect2(right - w, y, w, 9), BG, 4)
		if k > 0.02:
			_box(Rect2(right - w, y, w * k, 9), row[1], 4)
		y += 15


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
	var text := Words.f("Рейтинг %d из 10", [economy.level()])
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
		_text(Vector2(right, y + fs), Words.f("Миссия «%s»: с рейтинга %d", [story.title_of(wait), int(wait.level)]), fs, DIM, 1, true)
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


## предложенный заказ такси: справа, на телефоне посередине. Полоска: сколько осталось подумать
func _paint_order(v: Vector2, phone: bool) -> void:
	var taxi := game.sys("taxi")
	var card_: Dictionary = taxi.card() if taxi else {}
	if card_.is_empty():
		return
	var fs := 12 if phone else 17
	var width := 240.0 if phone else 330.0
	var rows: Array = card_.lines.slice(0, 3) if phone else card_.lines # у телефона свои кнопки
	var h := fs * 2.6 + rows.size() * fs * 1.45 + 14.0
	var at := Vector2((v.x - width) / 2, 162.0) if phone else Vector2(v.x - width - 20, v.y * 0.3)
	_box(Rect2(at, Vector2(width, h)))
	_text(at + Vector2(14, fs * 1.9), card_.head, int(fs * 1.4), GREEN)
	for i in rows.size():
		var text: String = rows[i]
		var size := fs
		while size > 9 and _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width - 28:
			size -= 1
		_text(at + Vector2(14, fs * 2.2 + (i + 1) * fs * 1.45), text, size, Color.WHITE if i < 3 else ACCENT)
	_box(Rect2(at + Vector2(14, h - 9), Vector2((width - 28) * clampf(card_.k, 0.0, 1.0), 4)), ACCENT, 2)


func _map_marks() -> Array: ## [текст, позиция в метрах (x, z), цвет, радиус]
	var out := []
	for m: Array in MARKS:
		out.append([m[0], m[1] * U.STUD, ACCENT, 9.0])
	var story := game.sys("story")
	var busy: bool = story != null and story.has_method("busy") and story.busy()
	for source: String in (["story", "wanted"] if busy else ["story", "jobs", "taxi", "wanted"]):
		var node := game.sys(source)
		if node and node.has_method("map_marks"):
			for m: Dictionary in node.map_marks():
				out.append([m.text, Vector2(m.pos.x, m.pos.z), m.color, 8.0])
	var to: Variant = _where()
	var at := Vector2(to.x, to.z) if to != null else Vector2.INF
	if to != null and not out.any(func(m: Array) -> bool: return m[1].distance_to(at) < 2.0):
		out.append(["!", at, Color(1.0, 0.31, 0.63), 10.0])
	return out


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
	if not _guide.direct:
		for i in line.size() - 1:
			var part := clip((line[i] - me).rotated(turn) * scale_px, (line[i + 1] - me).rotated(turn) * scale_px, radius - 4.0)
			if part.size() == 2:
				_ui.draw_line(c + part[0], c + part[1], LINE, 4.0 if phone else 6.0, true)
				_ui.draw_circle(c + part[1], 2.0 if phone else 3.0, LINE)
	_ui.draw_arc(c, radius, 0, TAU, 64, Color(0.9, 0.9, 0.9), 2.0, true)
	_ui.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -9), c + Vector2(7, 8), c + Vector2(0, 4), c + Vector2(-7, 8)]), ACCENT)
	var north := c + Vector2(0, -1).rotated(turn) * (radius - 11)
	_ui.draw_circle(north, 10, BG)
	_text(north + Vector2(0, 5), "N", 13, Color.WHITE, 0)
	for m: Array in _map_marks():
		var q: Vector2 = (m[1] - me).rotated(turn) * scale_px
		if q.length() > radius - 10:
			q = q.normalized() * (radius - 10)
		_ui.draw_circle(c + q, m[3], m[2])
		_text(c + q + Vector2(0, m[3] * 0.55), m[0], int(m[3] * 1.4), BG, 0)


func _paint_speed(v: Vector2, phone: bool, car: Node3D) -> void:
	var r := 48.0 if phone else 92.0
	var c := Vector2(v.x / 2, 56) if phone else Vector2(v.x - r - 18, v.y - r - 14)
	_ui.draw_circle(c, r, BG)
	var top := 180.0
	if car is Car:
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
	var forward := 0.0
	if car is RigidBody3D:
		forward = (car as RigidBody3D).linear_velocity.dot(-car.global_basis.z)
	var status := "R" if forward < -0.3 else ("D" if forward > 0.3 else "N")
	if car.get("lights") == true:
		status += "  " + Words.t("ФАРЫ")
	if Input.is_action_pressed("handbrake"):
		status += "  (P)"
	_text(c + Vector2(0, -r * 0.4), status, 10 if phone else 14, Color.WHITE, 0)


func _fighting() -> bool:
	var combat := game.sys("combat")
	return combat != null and combat.fighting()


## кнопки этой машины: нитро, занос и сирену показываем только там, где они есть
func _car_hints(car: Node3D) -> Array:
	var kind: String = car.kind if car else "gentra"
	return Keys.TABLE.car.filter(func(row: Array) -> bool:
		return row[2] == "" or (kind in ["police", "fire"] if row[2] == "siren" else Car.INFO[kind].get(row[2], false)))


func _paint_hints(v: Vector2, rows: Array) -> void:
	var alpha := 0.45 if _hint_time > 12.0 else 1.0
	var y := v.y - 236.0 - rows.size() * 24.0
	for row: Array in rows:
		_box(Rect2(18, y, 66, 21), Color(BG, 0.7 * alpha), 6)
		_text(Vector2(51, y + 15), Words.t(Keys.labels(row[0], " / ")), 12, Color(ACCENT, alpha), 0)
		_text(Vector2(92, y + 15), Words.t(row[1]), 13, Color(1, 1, 1, alpha), -1, alpha > 0.9)
		y += 24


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
	if invite != "" and _busted <= 0.0:
		bottom = _paint_invite(v, phone, invite, bottom, not phone and (_prompt == "" or offered))
	if _prompt != "" and not offered and not phone and _busted <= 0.0: # под BUSTED подсказку прячем
		var prompt_ := Words.t(_prompt)
		var w := _font.get_string_size(prompt_, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
		_box(Rect2((v.x - w) / 2 - 16, bottom - 34, w + 32, 34))
		_text(Vector2(v.x / 2, bottom - 11), prompt_, 17, Color.WHITE, 0)


## предложение миссии: крупная панель по центру внизу. yes: E сейчас свободна для «да»
func _paint_invite(v: Vector2, phone: bool, text: String, bottom: float, yes: bool) -> float:
	var size := 26
	while size > 14 and _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > v.x * 0.7:
		size -= 1
	var w := maxf(_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x, 160.0) + 48.0
	var h := size + 28.0 + (30.0 if yes else 0.0)
	var box := Rect2((v.x - w) / 2, bottom - h, w, h)
	_box(box)
	_text(Vector2(v.x / 2, box.position.y + size + 10.0), text, size, ACCENT, 0)
	if yes:
		_text(Vector2(v.x / 2, box.end.y - 14.0), Words.f("%s: да", [Keys.label("interact")]), 20, Color.WHITE, 0)
	return box.position.y - (8.0 if phone else 10.0)


func _paint_center(v: Vector2) -> void:
	if _toast_left > 0.0:
		var w := _font.get_string_size(_toast, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		_box(Rect2((v.x - w) / 2 - 16, v.y * 0.12, w + 32, 34))
		_text(Vector2(v.x / 2, v.y * 0.12 + 23), _toast, 18, Color.WHITE, 0)
	if _busted > 0.0:
		_text(Vector2(v.x / 2, v.y * 0.38), Words.t("ПОЙМАЛИ"), 72, Color(0.35, 0.59, 1.0), 0, true)
	if _card[2] > 0.0: # подсказка этапа важнее остальных надписей
		_plate(v, _card[0], _card[1], ACCENT)
	elif _title[3] > 0.0:
		_plate(v, Words.t(_title[0]), _title[1], _title[2])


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

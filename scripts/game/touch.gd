extends CanvasLayer
## Кнопки телефона: езда, ходьба (джойстик), бой. Старое: TouchControls, TouchLayout (dp).
## Кнопка жмёт обычное действие управления. Камеру пальцем крутит game_camera (правая половина).
## visible снаружи выключают меню и ролик.

const MyRide := preload("res://scripts/game/my_ride.gd")
const DP_HEIGHT := 400.0 ## высота экрана телефона в dp
const STICK := 60.0
const SIDES := 250.0 ## dp: столько по бокам занимают кнопки, как SAY_SIDES в hud.gd
## имя: [ax, ay, dx, dy, размер, действие, подпись, режим]. Середина экрана (30 % ширины) всегда свободна,
## поэтому часть мест сдвинута к краям против старой таблицы.
## Верх экрана занят (план 23): слева мини-карта с полосками до y 134, справа деньги и карточка ленты до y 150,
## рядом с мини-картой (x 206…350) поворот, скорость и полоски работ до y 170.
const ITEMS := {
	left = [0, 1, 62, -70, 84, "move_left", "◄", "car"], right = [0, 1, 160, -70, 84, "move_right", "►", "car"],
	gas = [1, 1, -62, -74, 92, "move_forward", "ГАЗ", "car"], brake = [1, 1, -160, -60, 80, "move_back", "ТОРМ", "car"],
	hand = [1, 1, -62, -156, 68, "handbrake", "СТОП", "car"], camera = [1, 1, -140, -150, 64, "camera", "КАМЕРА", "car"],
	exit = [1, 1, -138, -216, 64, "interact", "ВЫЙТИ", "car"], nitro = [1, 1, -212, -136, 68, "boost", "НИТРО", "car"],
	drift = [0, 1, 112, -132, 60, "drift", "ЗАНОС", "car"], hop = [1, 1, -212, -214, 64, "hop", "ПРЫЖОК", "car"],
	lights = [0, 1, 90, -236, 48, "lights", "ФАРЫ", "car"], roof = [0, 1, 136, -236, 48, "roof", "КРЫША", "car"],
	siren = [0, 1, 180, -236, 48, "siren", "СИРЕНА", "car"], flip = [0, 1, 214, -186, 56, "flip", "НА КОЛЁСА", "car"],
	jump = [1, 1, -62, -74, 92, "jump", "ПРЫЖОК", "foot"], punch = [1, 1, -158, -68, 68, "attack", "УДАР", "foot"],
	dodge = [1, 1, -158, -152, 64, "dodge", "УКЛОН", "foot"], block = [1, 1, -148, -216, 64, "block", "БЛОК", "foot"],
	steal = [1, 1, -62, -168, 72, "interact", "ОК", "foot"], talk = [1, 1, -218, -152, 56, "talk", "ГОВОРИТЬ", "foot"], # над steal строка: что она сделает
	ride = [0, 1, 154, -186, 56, "passenger", "РЯДОМ", "foot"], # сесть пассажиром
	run = [0, 1, 206, -70, 64, "sprint", "БЕГ", "foot"],
	gun = [1, 1, -220, -68, 52, "gun", "ОРУЖИЕ", "foot"], # в руке: удар, блок и уклон становятся огнём, прицелом и зарядом
	water = [1, 1, -62, -218, 60, "attack", "ВОДА", "car"], # пушка пожарной: только когда просит этап
	taxi_yes = [0, 1, 94, -186, 56, "taxi_yes", "ТАКСИ", "car"], # подписи и показ решает taxi.gd, buttons(); согласие на миссию и пешком
	taxi_no = [0, 1, 154, -186, 56, "taxi_no", "ОТМЕНА", "car"],
	radio = [1, 1, -220, -28, 56, "radio_next", "РАДИО", "car"],
	pedal = [0, 1, 194, -132, 60, "sprint", "СПРИНТ", "car"], bell = [0, 1, 40, -134, 56, "horn", "ЗВОНОК", "car"], # в машине и на скутере гудок
	up = [1, 1, -62, -168, 68, "handbrake", "ВВЕРХ", "heli"], down = [1, 1, -212, -136, 68, "sprint", "ВНИЗ", "heli"], # только вертолёт
	pause = [0, 0, 36, 162, 48, "pause", "II", "any"], # под мини-картой: на телефоне нет клавиши Esc
	phone = [0, 0, 36, 214, 48, "phone", "ТЕЛ", "any"],
}

var game: Game
var _ui := Control.new()
var _font: Font = ThemeDB.fallback_font
var _shown := {} ## имя -> подпись
var _fingers := {} ## палец -> имя кнопки
var _stick_finger := -1
var on := false ## кнопки телефона в этой игре есть (меню их только прячет)
var _stick_from := Vector2.ZERO
var _stick := Vector2.ZERO


static func dp_scale(screen: Vector2) -> float:
	return maxf(1.0, screen.y / DP_HEIGHT)


## прямоугольник кнопки на экране size (dp)
static func rect(name_: String, size: Vector2) -> Rect2:
	var i: Array = ITEMS[name_]
	var side: float = i[4]
	return Rect2(Vector2(i[0] * size.x + i[2], i[1] * size.y + i[3]) - Vector2(side, side) / 2.0, Vector2(side, side))


func _ready() -> void:
	layer = 8
	process_mode = Node.PROCESS_MODE_ALWAYS # на паузе надо отпустить кнопки: палец снимут, когда игра стоит
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.draw.connect(_paint)
	add_child(_ui)


## где нарисован джойстик, пока палец не на нём
static func stick_base(size: Vector2) -> Vector2:
	return Vector2(100, size.y - 100)


func start() -> void:
	on = game.quality == "phone" or DisplayServer.is_touchscreen_available()
	visible = on
	_name_keys()


## подсказки всей игры называют кнопки экрана, а не клавиши
func _name_keys() -> void:
	Keys.buttons = {}
	if not on:
		return
	for name_: String in ITEMS:
		if not Keys.buttons.has(ITEMS[name_][5]):
			Keys.buttons[ITEMS[name_][5]] = ITEMS[name_][6]
	Keys.buttons.interact = "СЕСТЬ"
	Keys.buttons.taxi_yes = "ВЗЯТЬ"
	Keys.buttons.taxi_no = "НЕТ"
	for name_: String in _shown:
		Keys.buttons[ITEMS[name_][5]] = _shown[name_]


func _size() -> Vector2:
	return get_viewport().get_visible_rect().size / scale.x


func _send(action: String, strength: float) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = strength > 0.0
	e.strength = strength
	Input.parse_input_event(e)


## что остаётся от кнопок езды на велике, по видам
const BIKE := {
	bike = ["left", "right", "gas", "brake", "camera", "exit", "pause", "phone", "pedal", "bell"],
	moped = ["left", "right", "gas", "brake", "camera", "exit", "pause", "phone", "bell", "radio", "lights"],
	kick = ["left", "right", "gas", "brake", "camera", "exit", "pause", "phone"],
	skate = ["left", "right", "gas", "brake", "camera", "exit", "pause", "phone", "hand"],
}


const HELI := ["left", "right", "gas", "brake", "up", "down", "camera", "exit", "pause", "phone", "lights"]


## какие кнопки сейчас на экране
func _current() -> Dictionary:
	var out := {}
	var player := game.sys("player")
	var enter := game.sys("enter")
	var car: Object = enter.car_of_player() if enter else null
	var heli: Heli = enter.heli_of_player() if enter else null
	if heli:
		for name_: String in HELI:
			if name_ != "exit" or heli.parked(): # в воздухе не выйти
				out[name_] = "СВЕТ" if name_ == "lights" else ITEMS[name_][6]
		return out
	var bike: Bike = MyRide.of(game) if car == null else null
	var hud := game.sys("hud")
	var prompt: String = hud.get("_prompt") if hud else ""
	var story := game.sys("story")
	var taxi := game.sys("taxi")
	var taxi_: Dictionary = taxi.buttons() if taxi and car else {}
	var wanted_: Dictionary = story.buttons() if story and story.has_method("buttons") else {}
	var work := game.sys("work")
	if work: # вода пожарному
		wanted_ = wanted_.merged(work.buttons())
	var fight_ := game.sys("combat")
	var armed: bool = car == null and fight_ != null and fight_.weapons != null and fight_.weapons.armed
	var mission: bool = story != null and story.has_method("invite") and story.invite() != "" and not (taxi and not taxi.offer.is_empty())
	if mission:
		out.taxi_yes = "НАЧАТЬ"
	for name_: String in ITEMS:
		var i: Array = ITEMS[name_]
		if i[7] != "any" and i[7] != ("car" if car or bike else "foot"):
			continue
		if name_ == "taxi_yes" and mission:
			continue
		var label: String = i[6]
		if bike:
			if name_ in BIKE[bike.kind]:
				if name_ == "exit":
					label = "СЛЕЗТЬ"
				elif name_ == "hand":
					label = "ПРЫЖОК"
				elif name_ == "bell" and bike.kind == "moped":
					label = "ГУДОК"
				out[name_] = label
			continue
		if name_ == "pedal":
			continue
		if name_ == "water" and not wanted_.has("water"):
			continue
		if name_ == "punch" and wanted_.has("water"): # пешком огнетушитель на месте удара
			label = "ВОДА"
		if car:
			var info: Dictionary = Car.INFO[car.kind]
			var driver: bool = car.seats[enter.get("_seat")].driver
			if name_ not in ["camera", "exit", "pause", "water", "radio", "phone"] and not driver:
				continue
			if name_ == "bell":
				label = "ГУДОК"
			if name_ in ["taxi_yes", "taxi_no"]:
				if not taxi_.has(name_):
					continue
				label = taxi_[name_]
			if name_ == "nitro" and not info.get("boost", false) or name_ == "drift" and not info.get("drift", false) \
					or name_ == "hop" and not info.get("hop", false) or name_ == "roof" and not info.get("roof", false) \
					or name_ == "siren" and car.kind not in ["police", "fire"] or name_ == "flip" and car.global_basis.y.y >= 0.5 and not enter.jammed():
				continue
			if name_ == "flip" and car.global_basis.y.y >= 0.5:
				label = "НА ДОРОГУ"
		elif name_ == "steal":
			if prompt == "" or enter and enter.waiting(): # нажимать нечего, видна только строка
				continue
			var low := prompt.to_lower()
			if "поговорить" in low or "пройти ещё" in low:
				label = "ГОВОРИТЬ"
			elif "начать" in low or "помочь" in low or "boshlash" in low or "yordam" in low:
				label = "НАЧАТЬ"
			elif "вывести" in low or "кота" in low or "olib chiqish" in low or "mushuk" in low:
				label = "ЗАБРАТЬ"
			elif "заказ" in low:
				label = "ЗАКАЗ"
			elif "сесть" in low or "угнать" in low or "o'tirish ·" in low or "olib qochish" in low:
				label = "СЕСТЬ"
		elif name_ == "ride":
			if enter == null or not enter.can_ride():
				continue
		elif armed and name_ in ["punch", "block", "dodge"]:
			label = {punch = "ОГОНЬ", block = "ПРИЦЕЛ", dodge = "ЗАРЯД"}[name_]
		elif name_ == "block":
			var combat := game.sys("combat")
			if not (combat and combat.fighting()):
				continue
		elif name_ == "talk":
			var brain := game.sys("brain")
			var fight := game.sys("combat")
			if brain == null or (fight and fight.fighting()) or brain.talk_target() == null: # кнопка есть, только когда ответят
				continue
		out[name_] = label
	return out


func _release(finger: int) -> void:
	if finger == _stick_finger and finger >= 0:
		_stick_finger = -1
		_move(Vector2.ZERO)
	if not _fingers.has(finger):
		return
	var name_: String = _fingers[finger]
	_fingers.erase(finger)
	if name_ not in _fingers.values():
		_send(ITEMS[name_][5], 0.0)
		if name_ == "hand": # на скейте эта кнопка ещё и прыжок
			_send("jump", 0.0)


func release_all() -> void:
	for finger: int in _fingers.keys():
		_release(finger)
	_release(_stick_finger)


func _move(v: Vector2) -> void:
	_stick = v
	_send("move_left", maxf(0.0, -v.x))
	_send("move_right", maxf(0.0, v.x))
	_send("move_forward", maxf(0.0, -v.y))
	_send("move_back", maxf(0.0, v.y))


func _input(event: InputEvent) -> void:
	if not visible or get_tree().paused:
		return
	if event is InputEventScreenTouch:
		if not event.pressed:
			_release(event.index)
			return
		var at: Vector2 = event.position / scale.x
		var held := game.sys("phone")
		if held and held.rect().has_point(event.position): # палец по открытому телефону
			return
		for name_: String in _shown:
			var r := rect(name_, _size())
			if at.distance_to(r.get_center()) <= r.size.x / 2.0:
				_fingers[event.index] = name_
				_send(ITEMS[name_][5], 1.0)
				if name_ == "hand" and _shown[name_] == "ПРЫЖОК":
					_send("jump", 1.0)
				get_viewport().set_input_as_handled()
				return
		var size := _size()
		if _shown.has("jump") and _stick_finger < 0 and at.x < size.x * 0.4 and at.y > size.y * 0.4:
			_stick_finger = event.index
			_stick_from = at
	elif event is InputEventScreenDrag and event.index == _stick_finger:
		_move(((event.position / scale.x - _stick_from) / STICK).limit_length(1.0))


func _process(_dt: float) -> void:
	if game == null:
		return
	if not visible or get_tree().paused:
		release_all()
		return
	var s := dp_scale(get_viewport().get_visible_rect().size)
	scale = Vector2(s, s)
	_shown = _current()
	_name_keys()
	for finger: int in _fingers.keys():
		if not _shown.has(_fingers[finger]):
			_release(finger)
	if _stick_finger >= 0 and not _shown.has("jump"):
		_release(_stick_finger)
	_ui.queue_redraw()


func _paint() -> void:
	var size := _size()
	for name_: String in _shown:
		var r := rect(name_, size)
		var held: bool = name_ in _fingers.values()
		_ui.draw_circle(r.get_center(), r.size.x / 2.0, Color(0.055, 0.063, 0.078, 1.0 if held else 0.7))
		var label: String = preload("res://scripts/game/words.gd").t(_shown[name_])
		var fs := 28 if label.length() <= 3 else 13
		var w := _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		while w > r.size.x - 6.0 and fs > 7: # слово не шире кружка
			fs -= 1
			w = _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		_ui.draw_string(_font, r.get_center() + Vector2(-w / 2.0, fs * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
	_paint_prompt(size)
	if _shown.has("jump"):
		var base := _stick_from if _stick_finger >= 0 else stick_base(size)
		_ui.draw_circle(base, STICK, Color(1, 1, 1, 0.12))
		_ui.draw_circle(base + _stick * STICK, 26.0, Color(1, 1, 1, 0.45))


## что сделает кнопка действия: пешком строка над ней, за рулём внизу по центру (над кнопками там тесно)
func _paint_prompt(size: Vector2) -> void:
	var hud := game.sys("hud")
	var text: String = preload("res://scripts/game/words.gd").t(hud.get("_prompt")) if hud and hud.get("_prompt") else ""
	if text == "":
		return
	var foot := _shown.has("jump")
	var fs := 14
	var room := minf(210.0, size.x - 2.0 * SIDES)
	if not foot:
		room = size.x - 2.0 * SIDES
	var block := _font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, room, fs)
	var box := Rect2(Vector2.ZERO, block + Vector2(16, 10))
	if foot:
		var right := rect("block", size).position.x - 4.0 if _shown.has("block") else size.x - 10.0
		box.position = Vector2(right - box.size.x, rect("steal", size).position.y - 4.0 - box.size.y)
	else:
		box.position = Vector2((size.x - box.size.x) / 2.0, minf(hud.pick_low(), size.y - 8.0) - box.size.y)
	_ui.draw_rect(box, UiColors.PLATE)
	_ui.draw_multiline_string(_font, box.position + Vector2(8, 5 + _font.get_ascent(fs)), text, HORIZONTAL_ALIGNMENT_CENTER, block.x + 1.0, fs)

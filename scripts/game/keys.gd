class_name Keys
extends RefCounted
## Одна таблица кнопок: что нажать пешком, в машине и в меню. Отсюда берут подсказки экрана и заданий.
## Сами клавиши записаны в project.godot, раздел [input]: название клавиши читаем оттуда, второй раз его не пишем.
## В одном режиме клавиша делает одно дело (проверяет tests/test_a2_keys.gd).
## Пробел и Shift нарочно разные: пешком прыжок и бег, в машине тормоз и занос.

const BUFFER := 0.25 ## с: нажал чуть раньше, чем можно, всё равно сработает

## режим -> [[действия, что делает, что должна уметь машина (Car.INFO) или ""]]
const TABLE := {
	foot = [
		[["move_forward", "move_left", "move_back", "move_right"], "идти", ""], [["sprint"], "бег", ""], [["jump"], "прыжок", ""],
		[["interact"], "сесть, взять, помочь", ""], [["passenger"], "сесть пассажиром", ""], [["talk"], "поговорить", ""],
		[["shop"], "магазин", ""], [["bank"], "банк", ""], [["map"], "карта", ""], [["phone"], "телефон", ""], [["hints"], "скрыть подсказки", ""],
	],
	fight = [ ## пешком в драке, вместе с foot
		[["attack"], "удар, держать: сильный", ""], [["block"], "блок", ""], [["dodge"], "уклон", ""],
	],
	gun = [ ## оружие в руках: удар стреляет, блок целится
		[["gun"], "достать или убрать оружие", ""], [["attack"], "стрелять", ""], [["block"], "прицелиться", ""], [["reload"], "перезарядить", ""],
	],
	car = [
		[["move_forward", "move_back"], "газ / тормоз и назад", ""], [["move_left", "move_right"], "руль", ""],
		[["handbrake"], "стоп, с поворотом занос", ""], [["drift"], "занос", "drift"], [["boost"], "нитро", "boost"], [["hop"], "прыжок", "hop"],
		[["roof"], "крыша", "roof"], [["siren"], "сирена", "siren"], [["horn"], "гудок", ""], [["radio_next", "radio_prev"], "радио", ""], [["camera"], "камера: 1-е / 3-е лицо", ""],
		[["look_back"], "взгляд назад", ""], [["interact"], "выйти, на ходу держать: прыжок", ""], [["lights"], "фары", ""], [["flip"], "на колёса", ""],
		[["taxi_yes"], "согласиться: миссия, заказ, на линию", ""], [["taxi_no"], "такси: отказ, отмена", ""], [["map"], "карта", ""], [["phone"], "телефон", ""],
		[["hints"], "скрыть подсказки", ""],
	],
	## велик, скутер, самокат, скейт: имя режима это Bike.kind
	bike = [
		[["move_forward", "move_back"], "крутить педали / тормоз", ""], [["move_left", "move_right"], "руль", ""],
		[["sprint"], "спринт", ""], [["handbrake"], "сильный тормоз", ""], [["horn"], "звонок", ""], [["camera"], "камера: 1-е / 3-е лицо", ""],
		[["interact"], "слезть", ""], [["map"], "карта", ""], [["phone"], "телефон", ""], [["hints"], "скрыть подсказки", ""],
	],
	moped = [
		[["move_forward", "move_back"], "газ / тормоз и назад", ""], [["move_left", "move_right"], "руль", ""],
		[["handbrake"], "сильный тормоз", ""], [["horn"], "гудок", ""], [["radio_next", "radio_prev"], "радио", ""], [["lights"], "фары", ""],
		[["camera"], "камера: 1-е / 3-е лицо", ""], [["interact"], "слезть", ""], [["map"], "карта", ""], [["phone"], "телефон", ""],
		[["hints"], "скрыть подсказки", ""],
	],
	kick = [
		[["move_forward", "move_back"], "толкаться / тормоз", ""], [["move_left", "move_right"], "руль", ""],
		[["handbrake"], "сильный тормоз", ""], [["camera"], "камера: 1-е / 3-е лицо", ""], [["interact"], "слезть", ""],
		[["map"], "карта", ""], [["phone"], "телефон", ""], [["hints"], "скрыть подсказки", ""],
	],
	skate = [
		[["move_forward", "move_back"], "толкаться / тормоз", ""], [["move_left", "move_right"], "руль", ""],
		[["jump"], "прыжок", ""], [["camera"], "камера: 1-е / 3-е лицо", ""], [["interact"], "слезть", ""],
		[["map"], "карта", ""], [["phone"], "телефон", ""], [["hints"], "скрыть подсказки", ""],
	],
	heli = [
		[["move_forward", "move_back"], "вперёд / тормоз и назад", ""], [["move_left", "move_right"], "поворот", ""],
		[["handbrake"], "вверх, держать", ""], [["sprint"], "вниз, держать", ""], [["camera"], "камера: снаружи / из кабины", ""],
		[["look_back"], "взгляд назад", ""], [["lights"], "прожектор", ""], [["interact"], "выйти на земле", ""],
		[["map"], "карта", ""], [["phone"], "телефон", ""], [["hints"], "скрыть подсказки", ""],
	],
	work = [[["taxi_no"], "держать: отказаться от задачи, без задачи уйти со смены", ""]],
	menu = [[["pause"], "пауза, назад, пропустить ролик", ""]], ## skip: та же клавиша
}
## метка в тексте задания -> [действия, между ними, кнопка телефона]
const TAGS := {
	gas = [["move_forward"], "", "ГАЗ"], brake = [["move_back"], "", "ТОРМ"], turn = [["move_left", "move_right"], " и ", "◄ ►"],
	hand = [["handbrake"], "", "СТОП"], move = [["move_forward", "move_left", "move_back", "move_right"], " ", "джойстик"],
	act = [["interact"], "", "ОК"], exit = [["interact"], "", "ВЫЙТИ"], hit = [["attack"], "", "УДАР"], block = [["block"], "", "БЛОК"],
	take = [["interact"], "", "ЗАБРАТЬ"], water = [["attack"], "", "ВОДА"], run = [["sprint"], "", "БЕГ"],
}
const NAMES := {"Space": "Пробел", "Escape": "Esc", "Period": ".", "Comma": ","}
const MOUSE := {MOUSE_BUTTON_LEFT: "ЛКМ", MOUSE_BUTTON_RIGHT: "ПКМ"}

const ALIAS := {accept = "taxi_yes"} ## согласие одно на всю игру: миссия, заказ такси
## короткий список в первую минуту: первые действия строк TABLE.foot
const FOOT_FIRST := ["move_forward", "sprint", "jump", "interact", "map", "phone"]

static var _at := {} ## действие -> когда нажали, мс
static var buttons := {} ## действие -> подпись кнопки на экране, ставит touch.gd; пусто: играют с клавиатуры


## название первой клавиши или кнопки мыши действия
static func label(action: String) -> String:
	action = ALIAS.get(action, action)
	if not buttons.is_empty():
		return buttons.get(action, "")
	if InputMap.has_action(action):
		for e: InputEvent in InputMap.action_get_events(action):
			if e is InputEventKey:
				var text := OS.get_keycode_string(e.physical_keycode)
				return NAMES.get(text, text)
			if e is InputEventMouseButton:
				return MOUSE.get(e.button_index, "")
	return ""


static func labels(actions: Array, between: String) -> String:
	return between.join(PackedStringArray(actions.map(label)))


## что нажимать пешком в первую минуту
static func foot_short() -> Array:
	return TABLE.foot.filter(func(row: Array) -> bool: return row[0][0] in FOOT_FIRST)


## На телефоне без кнопки: строка стоит над самой кнопкой (touch.gd).
## подсказка с кнопкой: «E — Сесть: Стул». Кнопку ставим только здесь, системы в ask() пишут одно действие.
## wait = true в ответе ask(): нажимать пока нечего, объясняем, что мешает
static func ask(found: Dictionary, action := "interact") -> String:
	var text: String = found.get("text", "")
	return text if text == "" or found.get("wait", false) or not buttons.is_empty() else "%s — %s" % [label(action), text]


const ASIDE := 2.0 ## м: на столько дальше считается то, что у камеры за спиной

## прибавка к расстоянию за то, что вещь не там, куда смотрит камера: 0 прямо, ASIDE сзади
static func aside(from: Vector3, at: Vector3, look: Vector3) -> float:
	var to := Vector2(at.x - from.x, at.z - from.z)
	var eye := Vector2(look.x, look.z)
	if to.length() < 0.3 or eye.length() < 0.01:
		return 0.0
	return ASIDE * (1.0 - to.normalized().dot(eye.normalized())) / 2.0


## насколько дальше считать ответ ask(). Нет at (сюжет, «встать»): место не важно
static func rank(found: Dictionary, from: Vector3, look: Vector3) -> float:
	return found.dist + (aside(from, found.at, look) if found.has("at") else 0.0)


## кто главнее на E, меньше: важнее. Ряд важнее расстояния:
## 0 шаг дела, 1 дверь и предмет рядом, 2 свой транспорт, 3 чужой пустой, 4 заказ курьера, 5 угнать, 6 нажать нечего
static func order(row: int, found: Dictionary, from: Vector3, look: Vector3) -> float:
	return (6 if found.get("wait", false) else row) * 100.0 + rank(found, from, look)


## запомнить нажатие. Звать каждый шаг физики, пока идёт игра
static func note(action: String) -> void:
	if Input.is_action_just_pressed(ALIAS.get(action, action)):
		_at[action] = Time.get_ticks_msec()


## нажали не раньше BUFFER назад? Ответ «да» нажатие забирает
static func take(action: String) -> bool:
	if not _at.has(action):
		return false
	var fresh: bool = Time.get_ticks_msec() - _at[action] <= BUFFER * 1000.0
	_at.erase(action)
	return fresh

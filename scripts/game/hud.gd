extends CanvasLayer
## Экран игры (план 23): постоянно видны только мини-карта с полосками и скорость, всё остальное само гаснет.
## Слева над мини-картой поворот и лента карточек, внизу по центру цель, подсказка и реплики, справа сверху деньги и звёзды.
## Цвет дела из ui_colors.gd. Всё рисуется в одном Control._draw; мини-карту рисует minimap.gd, метки в мире world_marks.gd.

const Words := preload("res://scripts/game/words.gd")
const Guide := preload("res://scripts/game/guide.gd")
const Meter := preload("res://scripts/game/meter.gd")
const MyRide := preload("res://scripts/game/my_ride.gd")
const Weapons := preload("res://scripts/weapons/weapons.gd")
const Icons := preload("res://scripts/game/map_icons.gd")
const Touch := preload("res://scripts/game/touch.gd")
const Marks := preload("res://scripts/game/world_marks.gd")
const Mini := preload("res://scripts/game/minimap.gd")
const GOAL_TIME := 6.0 ## с: новая цель
const REMIND := 4.0 ## с: цель напомнили
const STILL := 8.0 ## с: стоит дольше, значит забыл, куда ехать
const FADE := 0.4
const MONEY_TIME := 4.0 ## с: деньги после изменения
const RATING_TIME := 4.0 ## с: столько виден рейтинг после изменения
const CARD_TIME := 4.0 ## с: карточка ленты; race.gd: столько игрок читает, что делать
const LEVEL_TIME := 6.0 ## с: сколько видно, что рейтинг вырос
const TITLE_TIME := 3.0
const FAIL_TIME := 4.0 ## с: сколько видно, почему провал и что попробовать
const READ := 12.0 ## знаков в секунду: быстрее сообщение не прочесть
const TIP_TIME := 5.0 ## с: подсказка клавиши
const TIP_SHOWS := 3 ## столько раз за всю игру
const BG := UiColors.PLATE
const ACCENT := UiColors.GOAL
const RED := UiColors.DANGER
const DIM := Color(1, 1, 1, 0.72)
const VEST := Color(0.6, 0.95, 1.0)
const NAMES_COLOR := {
	"player": "#7fd4ff", "aziz": "#ffc42e", "karim": "#8fe08a", "soya": "#ff6a5a",
	"scarf_1": "#c9b6ff", "scarf_2": "#c9b6ff", "scarf_3": "#c9b6ff", "boss": "#d0d4dc", "radio": "#6fa8ff",
}
const FAIL_TEXT := {
	"left_car": "Ты бросил такси", "hit_by_car": "Тебя сбила машина", "crashed": "Ты разбился на машине", "fell": "Ты упал с высоты",
	"car_destroyed": "Машина разбита", "knocked_out": "Тебя вырубили", "hurt": "Ты сильно ушибся", "busted": "Тебя поймали",
	"time": "Время вышло", "target_lost": "Упустили", "cargo_lost": "Плов пролился", "race_lost": "Тебя обогнали",
}
# экран смерти (ведёт player.gd downed())
const WASTED := ["ПОТРАЧЕНО", "TAMOM"]
const WASTED_AT := 0.9 ## с после смерти
const WASTED_IN := 0.25 ## с: слово садится на место
const WASTED_BAND := Color(0.0, 0.0, 0.0, 0.66)
const VIGNETTE := 0.5 ## темнота углов
## источник карточки: цвет значка, рисунок, заголовок
const SOURCES := {
	taxi = [UiColors.GOAL, "checks", "Taksichi.uz"], money = [UiColors.FARE, "+", "Деньги"], police = [UiColors.POLICE, "star", "Милиция"],
	radio = [UiColors.SERVICE, "note", "Радио"], how = [UiColors.GOAL, "?", "Как сделать"], info = [UiColors.SERVICE, "i", "Сообщение"],
}
## по этим словам видно, от кого сообщение: toast источник не называет
const SOURCE_WORDS := {
	police = ["розыск", "милиц", "полиц", "qidiruv", "militsiya", "politsiya"], taxi = ["заказ", "пассажир", "уровень", "buyurtma", "yo'lovchi", "daraja"],
	money = [" сум", " so'm"],
}
const NOT_NOUN := ["ую", "юю", "ый", "ий", "ой", "ому", "ему", "ое", "ее", "ые", "ие", "ых", "их", "ым", "им", "ей", "ого", "его"] ## прилагательное: красим и слово после него
const DOING := ["и", "й", "ь", "сь", "ся", "те", "ing", "ang"] ## так кончается «остановись», «зайди», «to'xtang»
const MARKS := {station = Vector2(1905, 4879), hokim = Vector2(-17, 8)} ## studs
const SAY_SIDES := 250.0 ## px: по бокам от реплик на телефоне кнопки «БЕГ» и «ОРУЖИЕ» (touch.gd)
const LEFT := 28.0 ## px: мини-карта и всё над ней
const SIDE := 206.0 ## px: на телефоне столбик справа от мини-карты
const GOAL_UP := 44.0 ## px: низ строки цели над краем экрана
const CARD_WIDE := 262.0
const CELL := 200.0 ## м: ячейка поиска дорог
const PAIR_GAP := 10.0 ## м: щель между двумя сторонами одной улицы на карте не шире этого
const ARRIVE := 15.0 ## м: у своей точки
const GO_NEAR := 5.0 ## м: у первого такси уже видна подсказка «сесть» (go_to.gd NEAR)
const TALK_FAR := 40.0 ## м: дальше подписи реплик не видно
const TALKS := 3 ## подписей сразу
# окно ответов случая (scripts/life)
const PICK_ROW := [40.0, 36.0] ## px: высота ответа на ПК и на телефоне, влезают две строки
const PICK_WIDE := 420.0
const PICK_UP := [70.0, 40.0] ## px: низ окна ответов над краем экрана, пока внизу только строка подсказки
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
var _angle := 0.0 ## стрелка поворота, рад: плавно идёт к нужному
var _marks: Node3D ## столб, ромб и кольцо цели в мире
var _line := {text = "", key = Vector2i.ZERO} ## строка цели и место главного слова в ней
var _goal_left := 0.0 ## с: столько ещё видна строка цели
var _still := 0.0
var _last_at := Vector3.ZERO
var _rode: Node3D ## пересел: цель напомнить
var _card := ["", 0.0] ## что сделать, если этап не дал цель; осталось секунд
var _goal_bottom := 0.0 ## px: на телефоне низ мини-карты с полосками, под ним список покупок (shop_hero.gd)
var _queue: Array = [] ## [имя, цвет, текст, секунды]
var _say: Array = []
var _say_left := 0.0
var _prompt := ""
var _title := ["", "", Color.WHITE, 0.0] ## крупно, мелко, цвет, осталось секунд
var _busted := 0.0
var _gone := false ## экран смерти: кнопки телефона убраны
var _corner: GradientTexture2D ## тёмные углы экрана смерти, делается один раз
var _feed: Array = [] ## карточки: {kind, head, text, left}; видны первые, остальные ждут
var _info := ""
var _told := "" ## что такси уже сказало карточкой: «жду заказ», «почини машину»
var _bars: Array = [] ## [{name, k, own}]
var _money := -1
var _gain := 0
var _money_left := 0.0
var status_bottom := 0.0 ## низ денег, звёзд и рейтинга, px экрана: под ним список покупок (shop_hero.gd)
var _rating: Array = [] ## [уровень, очки] в прошлый кадр; пусто: игра только началась
var _rating_left := 0.0
var _kmh := 0.0
var _keys_on := false ## весь список клавиш, по H
var _tips: Array = [] ## подсказки клавиш по очереди: {pairs: [[клавиша, дело]]} или {text}, left
var _tip_mode := "" ## foot, car, heli или вид велика: сменилось, значит есть что подсказать
var _tip_fight := false
var _redraw := 0.0
var _demo := ""
var _talks: Array = [] ## [{id, text, shout, left}]
var _pick := {} ## окно ответов случая: {owner, head, list: [текст], call: (номер)}
var _pick_wait: Array = [] ## окна других хозяев: ждут, пока закроют это
var _pick_low := INF ## px: низ окна ответов. Пока окно открыто, может только подняться: строка не уедет из-под пальца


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


## цель до самого действия: «Подъедь к профессору и остановись» это «Подъедь к профессору». Счёт и место после двоеточия остаются
static func short_goal(text: String) -> String:
	for cut: String in [". ", ": ", " и ", " va "]:
		var at := text.find(cut)
		if at < 4:
			continue
		var rest := text.substr(at + cut.length())
		var next := rest.get_slice(" ", 0).rstrip(".,!?:")
		if cut == ": " and RegEx.create_from_string("\\d").search(rest): # «осталось 5»
			continue
		if cut == ". " or next != "" and next == next.to_lower() and DOING.any(func(e: String) -> bool: return next.ends_with(e)):
			text = text.left(at)
	var shout := text.find("! ")
	return text.left(shout) if shout > 11 else text # «Уходи от полиции! Дворы на карте»; короткое «Держись!» не цель


## главное слово цели, место или человек: {начало, длина}. names: имена людей главы. Длина 0: красить нечего
static func key_word(text: String, names: Array = []) -> Vector2i:
	var tail := text.find(": ") + 2
	if tail > 1 and text.length() - tail > 2 and text[tail] != text[tail].to_lower() and text[tail + 1] != " ": # «Отвези пассажира: ЦУМ»
		return Vector2i(tail, text.length() - tail)
	var low := text.to_lower()
	for m: RegExMatch in RegEx.create_from_string("(?:^|\\s)(?:к|ко|в|во|на|у|до)\\s+([^\\s,.:;!?]+)(\\s+[^\\s,.:;!?]+)?").search_all(low):
		var word := m.get_string(1)
		if word.left(1).is_valid_int(): # «на 70 м»
			continue
		var two: bool = m.get_string(2).strip_edges().length() > 2 and NOT_NOUN.any(func(e: String) -> bool: return word.ends_with(e))
		return Vector2i(m.get_start(1), (m.get_end(2) if two else m.get_end(1)) - m.get_start(1))
	var quoted := RegEx.create_from_string("«[^»]+»").search(text)
	if quoted:
		return Vector2i(quoted.get_start(), quoted.get_string().length())
	for name_: String in names: # имя в тексте стоит в другом падеже: сравниваем без последней буквы
		for word: String in name_.to_lower().replace("-", " ").split(" ", false):
			var stem := word if word.length() < 5 else word.left(-1)
			var at := low.find(stem)
			if stem.length() < 3 or at < 0 or at > 0 and low[at - 1] not in " «(":
				continue
			var end := at
			while end < text.length() and text[end] not in " ,.:;!?":
				end += 1
			return Vector2i(at, end - at)
	if Words.uz: # по-узбекски «куда» в конце слова: mehmonlarga, professor yoniga
		var found := RegEx.create_from_string("(?:[^\\s,.:;!?]+ [^\\s,.:;!?]+iga|[^\\s,.:;!?]{2,}(?:ga|ka|qa))(?=$|[\\s,.:;!?])").search_all(low)
		if not found.is_empty():
			var m: RegExMatch = found[-1]
			return Vector2i(m.get_start(), m.get_string().length())
	return Vector2i.ZERO


## от кого сообщение: ключ SOURCES
static func source_of(text: String) -> String:
	var low := text.to_lower()
	for kind: String in SOURCE_WORDS:
		if SOURCE_WORDS[kind].any(func(w: String) -> bool: return w in low):
			return kind
	return "info"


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
	_title = [text, sub, color, minf(sec, FAIL_TIME if color == RED else TITLE_TIME)]


## stage: тип этапа, у некоторых свой совет
func fail(reason: String, stage := "") -> void:
	hush()
	_card[1] = 0.0
	var why := Words.t(FAIL_TEXT.get(reason, "Не вышло"))
	title(why, FAIL_TIME, Words.keys(Words.tip(reason, stage), _phone()), RED)


## совет после больницы: почему умер, уже сказал экран смерти
func fail_tip(reason: String) -> void:
	how(Words.tip(reason), 0.0)


## начало этапа: что сделать идёт в строку цели, как сделать в подсказку. {gas} и другие метки станут кнопками игрока
func card(what: String, how_: String) -> void:
	_card = [Words.t(what), GOAL_TIME]
	_remind()
	how(how_, CARD_TIME)


## как сделать этап: на ПК карточка слева сверху, на телефоне там мини-карта, поэтому в ленту
func how(text: String, _sec: float) -> void:
	text = Words.keys(Words.t(text), _phone())
	if text == "":
		return
	var left := clampf(text.length() / READ, CARD_TIME, 10.0)
	if _phone():
		_post("how", Words.t(SOURCES.how[2]), text, left)
	elif not _tips.any(func(t: Dictionary) -> bool: return t.get("text", "") == text):
		_tips.push_front({text = text, left = left})


## этап кончился: его цель, полоски и счётчик больше не нужны. Реплики договариваются
func stage_over() -> void:
	_goal = ""
	_marker = null
	_bars = []
	_info = ""
	_tips = _tips.filter(func(t: Dictionary) -> bool: return not t.has("text"))
	_feed = _feed.filter(func(c: Dictionary) -> bool: return c.kind != "how")


func done(head: String, reward: int) -> void:
	clear()
	title(head, TITLE_TIME, money_text(reward) + " " + Words.t("сум"))


func busted() -> void:
	_busted = 3.0


## короткое сообщение (банк, магазин, заказ): карточка ленты. Такое же второй раз не встаёт
func toast(text: String, sec := CARD_TIME) -> void:
	var kind := source_of(text)
	_post(kind, Words.t(SOURCES[kind][2]), text, maxf(maxf(sec, CARD_TIME), text.length() / READ))


func _post(kind: String, head: String, text: String, sec: float) -> void:
	for c: Dictionary in _feed:
		if c.text == text and c.head == head:
			c.left = maxf(c.left, sec)
			return
	_feed.append({kind = kind, head = head, text = text, left = sec})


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


## станция и песня; прошлая станция из ленты уходит
func radio(head: String, sub: String) -> void:
	_feed = _feed.filter(func(c: Dictionary) -> bool: return c.kind != "radio")
	_feed.push_front({kind = "radio", head = Words.t(SOURCES.radio[2]) if sub == "" else head, text = head if sub == "" else sub, left = CARD_TIME})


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


## счёт и время дела: справа внизу; "" убрать
func info(text: String) -> void:
	_info = text


## полоски здоровья такси и врагов: [{name, k 0..1, own}]
func bars(list: Array) -> void:
	_bars = list


func clear() -> void:
	hush()
	stage_over()
	_title[3] = 0.0
	_card[1] = 0.0


func visible_all(on: bool) -> void:
	visible = on
	if _marks:
		_marks.visible = on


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


## цвет дела: один на строку цели, мини-карту, карту и метку в мире
func goal_color() -> Color:
	if own_goal():
		return UiColors.OWN
	if _marker == null and (_case[1] != null or _goal == "" and _case[0] != ""):
		return UiColors.CASE
	var story := game.sys("story")
	if story and story.busy():
		var ctx: Object = story._attempt.get("ctx")
		return UiColors.DANGER if ctx and ctx.stage.get("type") == "chase" else UiColors.GOAL
	var taxi := game.sys("taxi")
	return UiColors.FARE if taxi and taxi.working() else UiColors.GOAL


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
	var fs := 14 if phone else 16
	_text(Vector2(v.x / 2, rects[0].position.y - 10.0), _pick.head, fs + 1, Color.WHITE, 0, true)
	for i in rects.size():
		var box: Rect2 = rects[i]
		_box(box)
		var size := fs
		var room := box.size.x - 54.0
		while size > 11 and _font.get_multiline_string_size(_pick.list[i], HORIZONTAL_ALIGNMENT_LEFT, room, size).y > box.size.y - 2.0: # длинный ответ идёт в две строки
			size -= 1
		var h := _font.get_multiline_string_size(_pick.list[i], HORIZONTAL_ALIGNMENT_LEFT, room, size).y
		_key(Vector2(box.position.x + 12, box.get_center().y), str(i + 1))
		_ui.draw_multiline_string(_font, Vector2(box.position.x + 42, box.get_center().y - h / 2.0 + _font.get_ascent(size)), _pick.list[i], HORIZONTAL_ALIGNMENT_LEFT, room, size)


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
	_marks = Marks.new()
	game.add_child(_marks)
	_take_way()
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


## низкий жёлтый столб кружка миссии (stages/go_to.gd)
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


## мир стоял: открывали карту или паузу. Закрыли, значит цель пора напомнить
func _notification(what: int) -> void:
	if what == NOTIFICATION_UNPAUSED:
		_remind()


func _process(dt: float) -> void:
	if game == null:
		return
	if Input.is_action_just_pressed("hints"):
		_keys_on = not _keys_on
	_say_left -= dt
	if _say.is_empty() or _say_left <= 0.0:
		_say = _queue.pop_front() if not _queue.is_empty() else []
		if not _say.is_empty():
			_say_left = _say[3]
	_busted = maxf(0.0, _busted - dt)
	for t: Dictionary in _talks:
		t.left -= dt
	_talks = _talks.filter(func(t: Dictionary) -> bool: return t.left > 0.0)
	_watch_money(dt)
	_watch_rating(dt)
	var car := _ride()
	var speed := 0.0
	if car:
		speed = absf(float(car.get("speed"))) if car.get("speed") != null else 0.0
	_kmh += (speed * 3.6 - _kmh) * (1.0 - exp(-12.0 * dt))
	if _demo == "car":
		_kmh = 66.0
	_arrive()
	_lead(dt)
	_turn_arrow(dt)
	_step_goal(dt)
	_step_feed(dt)
	_step_tips(dt, car)
	if visible: # экран отдан сценке: название ждёт, пока его увидят
		_title[3] = maxf(0.0, _title[3] - dt)
	if _marks:
		var at: Variant = _where()
		var work := game.sys("work")
		if at != null and work != null and work.task != null and work.task.ground_zone.get("kind") == "walk" and work.task.near(at, 40.0): # у круга работы свой столб
			at = null
		_marks.show_goal(at, goal_color())
	if (_downed() >= 0.0) != _gone:
		_gone = not _gone
		var touch := game.sys("touch")
		if touch:
			touch.visible = touch.on and not _gone and visible
	_redraw += dt
	if _redraw >= 1.0 / 30.0 or _downed() >= 0.0: # в замедлении рисуем каждый кадр
		_redraw = 0.0
		_ui.queue_redraw()


## на чём игрок: машина, велик или вертолёт; null: пешком
func _ride() -> Node3D:
	var car := _car()
	if car == null:
		car = MyRide.of(game)
	return car if car else _heli()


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


## что сейчас делать, одной строкой: сюжет и заказ, случай, работа, самое первое такси
func _goal_text() -> String:
	var text := Words.t(_goal if _goal != "" else _case[0])
	if text != "":
		return text
	var work := game.sys("work")
	if work and work.ui and work.job != "":
		return work.ui.text()
	if not _next.is_empty():
		return _next.text if _guide.left > GO_NEAR else ""
	return _card[0] if _card[1] > 0.0 else ""


func _step_goal(dt: float) -> void:
	var me := game.focus()
	if me and me.is_inside_tree():
		_still = _still + dt if me.global_position.distance_to(_last_at) < 0.3 * dt else 0.0
		_last_at = me.global_position
	var text := short_goal(_goal_text())
	if text != _line.text:
		var names := []
		for who: String in _cast:
			if who != "player":
				names.append(str(_cast[who].get("uz" if Words.uz and _cast[who].has("uz") else "name", "")))
		_line = {text = text, key = key_word(text, names)}
		_goal_left = GOAL_TIME
	if not visible or _title[3] > 0.0: # сначала название, потом что делать
		return
	_goal_left = maxf(0.0, _goal_left - dt)
	_card[1] = maxf(0.0, _card[1] - dt)
	var car := _ride()
	if car != _rode or _still >= STILL and _still - dt < STILL:
		_rode = car
		_remind()


func _remind() -> void:
	_goal_left = maxf(_goal_left, REMIND)


## насколько видна строка цели, 0..1
func goal_shown() -> float:
	return 0.0 if _line.text == "" or _title[3] > 0.0 or _failing() else clampf(_goal_left / FADE, 0.0, 1.0)


func _step_feed(dt: float) -> void:
	var taxi := game.sys("taxi")
	var said := ""
	if taxi and taxi.state == "line" and _info == taxi._info():
		said = _info
	if said != _told:
		_told = said
		if said != "":
			_post("taxi", SOURCES.taxi[2], said, CARD_TIME)
	if not visible or _failing():
		return
	for i in mini(_feed.size(), _slots()):
		_feed[i].left -= dt
	_feed = _feed.filter(func(c: Dictionary) -> bool: return c.left > 0.0)


## сколько карточек ленты видно: заказ такси занимает одно место
func _slots() -> int:
	return (1 if _phone() else 2) - int(not _order().is_empty())


## подсказка клавиши: первые TIP_SHOWS раз, когда действие стало возможным
func _tip(id: String, pairs: Array) -> void:
	var save := game.sys("save")
	if save == null:
		return
	var seen: Variant = save.take("hints_seen")
	var counts: Dictionary = seen if seen is Dictionary else {}
	if int(counts.get(id, 0)) >= TIP_SHOWS:
		return
	counts[id] = int(counts.get(id, 0)) + 1
	save.store("hints_seen", counts)
	_tips.append({pairs = pairs, left = TIP_TIME})


func _step_tips(dt: float, car: Node3D) -> void:
	var state := game.sys("state")
	if not visible or not game.is_ready or _phone() or _title[3] > 0.0 or state and not state.playing():
		return
	var mode := "foot"
	if car is Bike:
		mode = (car as Bike).kind
	elif car is Heli:
		mode = "heli"
	elif car is Car:
		mode = "car" if (car as Car).driver == "player" else "seat"
	if mode != _tip_mode:
		_tip_mode = mode
		_tips = _tips.filter(func(t: Dictionary) -> bool: return t.has("text"))
		match mode:
			"foot":
				_tip("foot", [[Keys.labels(Keys.TABLE.foot[0][0], " "), "идти"], [Keys.label("sprint"), "бег"]])
				_tip("map", [[Keys.label("map"), "карта"], [Keys.label("hints"), "все кнопки"]])
			"car":
				_tip("drive", [[Keys.label("move_forward"), "газ"], [Keys.label("move_back"), "тормоз"]])
				_tip("stop", [[Keys.label("handbrake"), "стоп"]])
				var taxi := game.sys("taxi")
				if taxi and taxi.state == "off" and (car as Car).kind == "taxi" and not _deal():
					_tip("line", [[Keys.label("taxi_yes"), "на линию"]])
			"heli":
				_tip("heli", [[Keys.label("handbrake"), "вверх"], [Keys.label("sprint"), "вниз"]])
			"bike", "moped", "kick", "skate":
				_tip("bike", [[Keys.label("move_forward"), "вперёд"], [Keys.label("move_back"), "тормоз"]])
	if _fighting() != _tip_fight:
		_tip_fight = not _tip_fight
		if _tip_fight:
			_tip("fight", [[Keys.label("attack"), "удар"], [Keys.label("block"), "блок"]])
	if not _tips.is_empty():
		_tips[0].left -= dt
		if _tips[0].left <= 0.0:
			_tips.pop_front()


# ---------- рисование ----------

## пока на экране кнопки телефона, раскладка телефонная при любом качестве
func _phone() -> bool:
	var touch := game.sys("touch")
	return phone_layout(game.quality, touch != null and touch.on)


static func phone_layout(quality: String, buttons: bool) -> bool:
	return buttons or quality == "phone"


## единица экрана: на ПК всё нарисовано для высоты 720, на телефоне в dp (touch.gd)
static func ui_scale(screen: Vector2, phone: bool) -> float:
	return Touch.dp_scale(screen) if phone else maxf(0.5, screen.y / 720.0)


## мини-карта: на телефоне слева сверху, слева внизу там джойстик
static func map_rect(v: Vector2, phone: bool) -> Rect2:
	return Rect2(LEFT, 14, 168, 108) if phone else Rect2(LEFT, v.y - 186.0, 232, 150)


## поворот: над мини-картой, на телефоне справа от неё. По тексту плашка бывает уже
static func guide_rect(v: Vector2, phone: bool) -> Rect2:
	return Rect2(SIDE, 44, 144, 34) if phone else Rect2(LEFT, map_rect(v, false).position.y - 44.0, 232, 34)


## шаг строк списка клавиш: не влезает, строки плотнее
static func hint_step(room: float, rows: int) -> float:
	return clampf(room / maxi(1, rows), 17.0, 24.0)


func _box(r: Rect2, color: Color = BG, radius: float = 10.0) -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(int(radius))
	_ui.draw_style_box(s, r)


func _width(text: String, size: int) -> float:
	return _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


## размер, с которым строка влезает в room
func _fit(text: String, size: int, room: float, least := 11) -> int:
	while size > least and _width(text, size) > room:
		size -= 1
	return size


## строка без плашки: обводка 2 px и мягкая тень
func _shade(at: Vector2, text: String, size: int, color: Color) -> void:
	_ui.draw_string_outline(_font, at + Vector2(0, 1), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 10, Color(0, 0, 0, 0.18 * color.a))
	_ui.draw_string_outline(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color(0, 0, 0, 0.8 * color.a))
	_ui.draw_string(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


## текст по центру/краю точки; align -1 слева, 0 по центру, 1 справа. y это базовая линия
func _text(pos: Vector2, text: String, size: int, color: Color = Color.WHITE, align: int = -1, outline: bool = false) -> float:
	var w := _width(text, size)
	var at := pos - Vector2(w * (align + 1) * 0.5, 0)
	if outline:
		_shade(at, text, size, color)
	else:
		_ui.draw_string(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
	return w


## куски [[текст, цвет]] одной фразы -> строки не шире room: [{w, words: [[слово, цвет, x]]}]
func _wrap(parts: Array, room: float, size: int) -> Array:
	var space := _width(" ", size)
	var lines := [{w = 0.0, words = []}]
	var gap := 0.0
	for part: Array in parts:
		var words: PackedStringArray = part[0].split(" ")
		for i in words.size():
			if i > 0:
				gap = space
			if words[i] == "":
				continue
			var line: Dictionary = lines[-1]
			var w := _width(words[i], size)
			if gap > 0.0 and line.w > 0.0 and line.w + gap + w > room:
				line = {w = 0.0, words = []}
				lines.append(line)
			var x: float = line.w + gap if line.w > 0.0 else 0.0
			line.words.append([words[i], part[1], x])
			line.w = x + w
			gap = 0.0
	return lines


## строки _wrap по центру, без плашки. bottom: низ последней. Возвращает верх
func _lines(lines: Array, x: float, bottom: float, size: int, alpha := 1.0) -> float:
	var step := size * 1.3
	var top := bottom - lines.size() * step
	for i in lines.size():
		for word: Array in lines[i].words:
			_shade(Vector2(x - lines[i].w / 2.0 + word[2], top + (i + 1) * step - size * 0.3), word[0], size, Color(word[1], word[1].a * alpha))
	return top


## клавиша в белом квадратике: левый край и середина по высоте. Возвращает ширину
func _key(at: Vector2, label: String, alpha := 1.0) -> float:
	var w := maxf(18.0, _width(label, 12) + 10.0)
	_box(Rect2(at.x, at.y - 9.0, w, 18), Color(0.95, 0.96, 0.96, alpha), 4)
	_text(Vector2(at.x + w / 2.0, at.y + 4.5), label, 12, Color(UiColors.INK, alpha), 0)
	return w


## клавиши и что они делают в одну строку: [[клавиша или "", дело]]. Возвращает ширину; draw = false: только меряет
func _key_row(at: Vector2, pairs: Array, size: int, outline: bool, draw := true) -> float:
	var x := at.x
	for pair: Array in pairs:
		if pair[0] != "":
			x += (_key(Vector2(x, at.y), pair[0]) if draw else maxf(18.0, _width(pair[0], 12) + 10.0)) + 5.0
		x += (_text(Vector2(x, at.y + size * 0.36), pair[1], size, Color.WHITE, -1, outline) if draw else _width(pair[1], size)) + 9.0
	return x - at.x - 9.0


func _paint() -> void:
	if game == null:
		return
	var phone := _phone()
	var s := ui_scale(_ui.size, phone)
	scale = Vector2(s, s)
	var v := _ui.size / s
	if _downed() >= 0.0: # умер: карта и полоски не нужны
		_paint_dead(v, phone, _downed())
		return
	var car := _ride()
	var failing := _failing()
	_paint_talks()
	if not failing:
		_paint_marker()
	Mini.paint(_ui, map_rect(v, phone), self, game)
	_paint_health(v, phone, car)
	_paint_status(v, phone)
	var y := 0.0 # ПК: верх столбика над мини-картой, телефон: низ столбика справа от неё
	if phone:
		_goal_bottom = map_rect(v, true).end.y + 14.0
		y = 118.0
		if not failing:
			_paint_guide(guide_rect(v, true).end.y, true)
		y = _paint_bars(y, true)
		_paint_feed(Vector2(v.x - 14.0, status_bottom / s + 6.0), v, true)
	else:
		y = map_rect(v, false).position.y - 10.0
		if not failing:
			y = _paint_guide(y, false)
		y = _paint_bars(y, false)
		y = _paint_feed(Vector2(LEFT, y), v, false)
		if _keys_on:
			_paint_keys(y, car)
		else:
			_paint_tip()
	_paint_speed(v, phone, car)
	_paint_bottom(v, phone)
	var work := game.sys("work")
	if work and work.ui:
		work.ui.paint(self, v, phone, y)
		work.ui.paint_ring(self, v, phone)
	_paint_pick(v, phone)
	_paint_center(v, phone)


## полоски под мини-картой: здоровье, а в машине и её состояние
func _paint_health(v: Vector2, phone: bool, car: Node3D) -> void:
	var map := map_rect(v, phone)
	var box := Rect2(map.position.x, map.end.y + 6.0, map.size.x, 6)
	var body := -1.0
	if car is Car:
		body = (car as Car).health / 100.0
	elif car is Heli:
		body = (car as Heli).hp / 100.0
	if body >= 0.0:
		box.size.x = (map.size.x - 3.0) * 5.0 / 9.0
		_bar(Rect2(box.end.x + 3.0, box.position.y, map.size.x - 3.0 - box.size.x, 6), body, UiColors.CAR)
	var hp: float = _value("player", "hp", 100.0)
	_bar(box, hp / maxf(_value("player", "max_hp", 100.0), 1.0), UiColors.HEALTH)
	var vest: float = _value("player", "vest", 0.0)
	if vest > 0.0: # жилет: светлая черта поверх здоровья
		_ui.draw_rect(Rect2(box.position, Vector2(box.size.x * clampf(vest / Weapons.VEST.extra, 0.0, 1.0), 2)), VEST)


func _bar(r: Rect2, k: float, color: Color) -> void:
	_ui.draw_rect(r, Color(UiColors.INK, 0.78))
	_ui.draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(k, 0.0, 1.0), r.size.y)), color)


## поворот: {angle: куда стрелка, big: что делать, far: через сколько, here: уже на месте}; пусто: вести некуда
func _guide_info() -> Dictionary:
	var to: Variant = _where()
	var cam := get_viewport().get_camera_3d()
	if to == null or cam == null:
		return {}
	if _guide.direct:
		var local: Vector3 = cam.global_basis.inverse() * ((to as Vector3) - game.focus().global_position)
		var here: bool = _guide.left < (ARRIVE if _driving() else NEAR_FOOT)
		var work := game.sys("work")
		if here and work and work.busy() or _at_first_taxi(): # дальше ведут круг на земле и строка шага
			return {}
		var text := ""
		if here:
			text = "Ты на месте"
		elif _guide.left < Guide.DIRECT:
			text = "Цель рядом"
		return {angle = atan2(local.x, -local.z), big = Words.t(text), far = "" if here else _far(_guide.left), here = here}
	var turn: Dictionary = _guide.turn
	if turn.is_empty():
		return {angle = 0.0, big = Words.t("Прямо"), far = _far(_guide.left), here = false}
	return {angle = {slight_left = -PI / 4, slight_right = PI / 4, left = -PI / 2, right = PI / 2, back = PI}[turn.kind],
		big = Words.t({slight_left = "Левее", slight_right = "Правее", left = "Налево", right = "Направо", back = "Развернись"}[turn.kind]),
		far = _far(turn.dist), here = false}


## новый игрок у своего такси: говорит одна подсказка на E, плашка и метка поверх неё не нужны
func _at_first_taxi() -> bool:
	return not _next.is_empty() and _where() == _next.pos and _guide.left < ARRIVE


static func _far(metres: float) -> String:
	return Words.far(metres).replace(".", ",")


## стрелка доворачивает за 0,2 с
func _turn_arrow(dt: float) -> void:
	var info_ := _guide_info()
	if not info_.is_empty():
		_angle = lerp_angle(_angle, info_.angle, 1.0 - exp(-15.0 * dt))


## bottom: низ плашки. Возвращает низ того, что над ней
func _paint_guide(bottom: float, phone: bool) -> float:
	var info_ := _guide_info()
	if info_.is_empty():
		return bottom
	var x := SIDE if phone else LEFT
	var gap := 9.0 if info_.big != "" and info_.far != "" else 0.0
	var box := Rect2(x, bottom - 34.0, 40.0 + _width(info_.big, 15) + gap + _width(info_.far, 13) + 12.0, 34)
	_box(box, BG, 8)
	var job := game.sys("work")
	var lit: bool = job != null and job.blink > 0.0 and fmod(job.blink, 0.5) > 0.25 # подсказка: стрелка мигает
	_arrow(Vector2(x + 21.0, box.get_center().y), 8.5, _angle, info_.here, RED if lit else goal_color())
	var w := _text(Vector2(x + 40.0, box.get_center().y + 5.5), info_.big, 15)
	_text(Vector2(x + 40.0 + w + gap, box.get_center().y + 5.0), info_.far, 13, DIM)
	return box.position.y - 10.0


## стрелка поворота. angle: 0 вверх, по часовой стрелке; here: кружок «на месте»
func _arrow(c: Vector2, r: float, angle: float, here: bool, color: Color) -> void:
	var thick := r * 0.3
	if here:
		_ui.draw_arc(c, r * 0.75, 0, TAU, 32, color, thick * 0.9, true)
		_ui.draw_circle(c, r * 0.3, color)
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
	_ui.draw_polyline(line, color, thick, true)
	var tip: Vector2 = line[line.size() - 1]
	var wing := dir.orthogonal() * r * 0.5
	_ui.draw_colored_polygon(PackedVector2Array([tip + dir * r * 0.6, tip + wing, tip - wing]), color)


## сколько до цели: над ромбом в мире. Ромб спрятан или за спиной: подписи нет
func _paint_marker() -> void:
	var cam := get_viewport().get_camera_3d()
	var to: Variant = _where()
	var at: Variant = _marks.label_at() if _marks and to != null else null
	if at == null or cam == null or _at_first_taxi() or cam.is_position_behind(at):
		return
	_text(cam.unproject_position(at) / scale.x + Vector2(0, -6), _far(game.focus().global_position.distance_to(to)), 15, Color.WHITE, 0, true)


func _star(c: Vector2, r: float, color: Color, edge := Color.TRANSPARENT) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		pts.append(c + Vector2.from_angle(-PI / 2 + i * PI / 5) * (r if i % 2 == 0 else r * 0.45))
	_ui.draw_colored_polygon(pts, color)
	if edge.a > 0.0:
		pts.append(pts[0])
		_ui.draw_polyline(pts, edge, 1.5, true)


## справа сверху: звёзды, пока ищут; деньги и рейтинг ненадолго после изменения
func _paint_status(v: Vector2, phone: bool) -> void:
	var right := v.x - (14.0 if phone else 30.0)
	var y := 14.0 if phone else 24.0
	var stars := clampi(_value("wanted", "stars", 0), 0, 5)
	if _demo != "" and _demo != "foot":
		stars = 3
	if stars > 0:
		var r := 9.0 if phone else 12.0
		for i in 5:
			_star(Vector2(right - r - (4 - i) * r * 2.3, y + r), r, Color.WHITE if i < stars else Color(0, 0, 0, 0.35), Color(0, 0, 0, 0.7))
		y += r * 2 + 8
	var state := game.sys("state")
	var buying: bool = state != null and state.mode() in ["SHOP", "CHOICE"]
	if _money >= 0 and (_money_left > 0.0 or buying):
		var size := 17 if phone else 24
		_text(Vector2(right, y + size), "%s %s" % [money_text(_money), Words.t("сум")], size, UiColors.FARE, 1, true)
		y += size + 8
		if _money_left > 0.0 and _gain != 0:
			var small := 14 if phone else 18
			_text(Vector2(right, y + small), ("+" if _gain > 0 else "") + money_text(_gain), small, UiColors.FARE if _gain > 0 else RED, 1, true)
			y += small + 8
	y = _paint_level(right, y, phone)
	status_bottom = y * scale.x


func _watch_money(dt: float) -> void:
	var money: int = _value("economy", "money", -1)
	if visible:
		_money_left = maxf(0.0, _money_left - dt)
	if money == _money:
		return
	if _money >= 0:
		_gain = money - _money
		_money_left = MONEY_TIME
	_money = money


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


## рейтинг такси: полоска до следующего и миссия, которая его ждёт. Возвращает новый y
func _paint_level(right: float, y: float, phone: bool) -> float:
	var economy := game.sys("economy")
	var story := game.sys("story")
	if _rating_left <= 0.0 or economy == null or not economy.has_method("progress") or story and story.busy():
		return y
	var p: Dictionary = economy.progress()
	var fs := 12 if phone else 15
	_text(Vector2(right, y + fs), Words.f("Уровень %d из 10", [economy.level()]), fs, Color.WHITE, 1, true)
	y += fs + 6
	if p.need > 0:
		var w := 110.0 if phone else 160.0
		_bar(Rect2(right - w, y, w, 5), float(p.have) / p.need, UiColors.GOAL)
		y += 12
	var wait: Dictionary = story.waiting() if story and _next.is_empty() else {}
	if not wait.is_empty():
		_text(Vector2(right, y + fs - 2), Words.f("Миссия «%s»: с уровня %d", [story.title_of(wait), int(wait.level)]), fs - 2, DIM, 1, true)
		y += fs + 6
	return y


## полоски работ и погони: имя и полоска. ПК: y это низ, растут вверх; телефон: y это верх. Возвращает новый y
func _paint_bars(y: float, phone: bool) -> float:
	for bar: Dictionary in _bars:
		var box := Rect2(SIDE, y + 16.0, 144, 6) if phone else Rect2(LEFT, y - 6.0, 232, 6)
		_text(box.position + Vector2(0, -5), Words.t(bar.name), 12, Color.WHITE, -1, true)
		_bar(box, bar.k, UiColors.GOAL if bar.own else RED)
		y += 28.0 if phone else -28.0
	return y


## заказ такси или тот, кто ловит на улице: {head, place, far, sum, keys}; пусто: нет
func _order() -> Dictionary:
	var taxi := game.sys("taxi")
	var held := game.sys("phone")
	if taxi == null or held and held.opened() or taxi.card().is_empty():
		return {}
	var hail: bool = taxi.offer.is_empty()
	var got: Dictionary = taxi._street if hail else taxi.offer
	var kind: String = taxi.KINDS[got.kind].title
	var head := "Taksichi.uz · " + Words.t("новый заказ" if got.kind == "simple" else kind).to_lower()
	if hail:
		head = Words.t("Ловит такси") + ("" if got.get("who", "") == "" else ": " + taxi.name_of(got))
	elif got.get("call", false):
		head = Words.f("Звонит %s", [taxi.name_of(got)])
	return {head = head, place = Words.t(kind if got.kind == "follow" else got.title), far = "" if got.kind == "follow" else _far(got.ride),
		sum = "%s %s" % [money_text(taxi.price(got)), Words.t("сум")],
		keys = [[Keys.label("taxi_yes"), Words.t("посадить" if hail else "взять")], [Keys.label("taxi_no"), Words.t("не брать" if hail else "нет")]]}


## лента. ПК: at это левый нижний угол, карточки растут вверх; телефон: правый верхний, одна карточка. Возвращает верх ленты
func _paint_feed(at: Vector2, v: Vector2, phone: bool) -> float:
	if _failing():
		return at.y
	var wide := minf(CARD_WIDE, v.x - SIDE - 170.0) if phone else CARD_WIDE
	var list := []
	var order := _order()
	if not order.is_empty():
		var parts := [[order.place, Color.WHITE], [" · ", Color.WHITE], [order.far + (" · " if order.far != "" else ""), Color.WHITE], [order.sum, UiColors.FARE]]
		var line: String = parts.reduce(func(sum: String, p: Array) -> String: return sum + p[0], "")
		var rows := [parts]
		if _width(line, 15) > wide - 68.0: # длинное место отдельной строкой
			rows = [[parts[0]], [parts[2], parts[3]]]
		list.append({kind = "taxi", head = order.head, rows = rows, keys = [] if phone else order.keys, a = 1.0}) # на телефоне свои кнопки «ВЗЯТЬ» и «НЕТ»
	for c: Dictionary in _feed.slice(0, _slots()):
		list.append({kind = c.kind, head = c.head, rows = [[[c.text, Color.WHITE]]], keys = [], a = clampf(c.left / 0.3, 0.0, 1.0)})
	var y := at.y
	for c: Dictionary in list:
		var lines := []
		for row: Array in c.rows:
			lines.append_array(_wrap(row, wide - 68.0, 15))
		var h := maxf(56.0, 36.0 + lines.size() * 19.0 + (25.0 if not c.keys.is_empty() else 0.0))
		var box := Rect2(at.x - wide if phone else at.x, y if phone else y - h, wide, h)
		_paint_card(box, c, lines)
		y += h + 6.0 if phone else -h - 6.0
	return y


func _paint_card(box: Rect2, c: Dictionary, lines: Array) -> void:
	_box(box, Color(BG, BG.a * c.a))
	var source: Array = SOURCES[c.kind]
	var square := Rect2(box.position.x + 10.0, box.get_center().y - 18.0, 36, 36)
	_box(square, Color(source[0], c.a), 8)
	_sign(square.get_center(), source[1], Color(UiColors.INK, c.a))
	var x := box.position.x + 56.0
	var y := box.position.y + 21.0
	_text(Vector2(x, y), c.head, _fit(c.head, 12, box.size.x - 64.0, 8), Color(1, 1, 1, 0.7 * c.a))
	for line: Dictionary in lines:
		y += 19.0
		for word: Array in line.words:
			_text(Vector2(x + word[2], y), word[0], 15, Color(word[1], c.a))
	if not c.keys.is_empty():
		_key_row(Vector2(x, y + 20.0), c.keys, 13, false)


## рисунок в квадрате карточки
func _sign(c: Vector2, sign_: String, color: Color) -> void:
	match sign_:
		"checks": # шашечки
			for i in 9:
				if i % 2 == 0:
					_ui.draw_rect(Rect2(c + Vector2(i % 3 - 1.5, i / 3 - 1.5) * 5.0, Vector2(5, 5)), color)
		"star":
			_star(c, 11.0, color)
		"note":
			_ui.draw_circle(c + Vector2(-3, 7), 4.0, color)
			_ui.draw_line(c + Vector2(0, 7), c + Vector2(0, -9), color, 2.5)
			_ui.draw_line(c + Vector2(0, -8), c + Vector2(7, -4), color, 3.0)
		_:
			_text(c + Vector2(0, 8), sign_, 22, color, 0)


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
			out.append(Icons.make("goal", at, 10.0, {stick = true, color = goal_color()}))
	return out


func draw_mark(on: Control, at: Vector2, r: float, m: Dictionary) -> void:
	Icons.draw(on, at, r, m)


## справа внизу: скорость за рулём, над ней счёт и время дела. На телефоне скорость справа от мини-карты, счёт под ней
func _paint_speed(v: Vector2, phone: bool, car: Node3D) -> void:
	var at := Vector2(v.x - 30.0, v.y - 26.0)
	var held := game.sys("phone")
	if not phone and held and held.opened():
		at.x = minf(at.x, held.rect().position.x / scale.x - 20.0)
	if car != null or _demo == "car":
		var unit := Words.t("км/ч").to_upper()
		var number := str(int(roundf(_kmh)))
		if phone:
			_text(Vector2(SIDE + _text(Vector2(SIDE, 110), number, 26, Color.WHITE, -1, true) + 5.0, 110), unit, 11, DIM, -1, true)
		else:
			_text(at - Vector2(_text(at, unit, 12, DIM, 1, true) + 5.0, 0), number, 30, Color.WHITE, 1, true)
			at.y -= 36.0
	var rows := [] ## [текст, размер, цвет], снизу вверх
	if car is Heli: # высота, а пока винт не раскрутился, его обороты
		var heli := car as Heli
		rows.append([Words.f("высота %d м", [int(heli.height_above)]) if heli.power >= Heli.FLY_POWER or not heli.grounded else Words.f("винт %d%%", [int(heli.power * 100.0)]), 14, DIM])
	elif car is Bike and (car as Bike).tired > 0.0:
		rows.append([Words.t("ОТДЫХ"), 14, DIM])
	if _info != "" and _info != _told:
		rows.append([_info, 15, Color.WHITE])
	var work := game.sys("work")
	if work and work.ui and work.job != "" and work.clock_left > 0.0:
		rows.append([work.ui.time_text(work.clock_left), 22, RED if work.clock_left < 15.0 else Color.WHITE])
	if phone: # по центру под строкой цели
		at = Vector2(v.x / 2.0, 58.0)
	for row: Array in rows:
		_text(at, row[0], row[1], row[2], 0 if phone else 1, true)
		at.y += (row[1] + 6.0) * (1.0 if phone else -1.0)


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


## весь список клавиш по H: над лентой слева
func _paint_keys(bottom: float, car: Node3D) -> void:
	var rows: Array = _car_hints(car) if car else (Keys.TABLE.fight if _fighting() else []) + Keys.TABLE.foot
	var step := hint_step(bottom - LEFT, rows.size())
	var wide := 0.0
	for row: Array in rows:
		wide = maxf(wide, _width(Words.t(row[1]), 13))
	var y := maxf(8.0, bottom - rows.size() * step - 8.0)
	_box(Rect2(LEFT, y, wide + 112.0, rows.size() * step + 8.0))
	for row: Array in rows:
		var label := Words.t(Keys.labels(row[0], " "))
		var w := maxf(18.0, _width(label, 12) + 10.0)
		_key(Vector2(LEFT + 88.0 - w, y + 4.0 + step / 2.0), label)
		_text(Vector2(LEFT + 98.0, y + 9.0 + step / 2.0), Words.t(row[1]), 13)
		y += step


## одна подсказка слева сверху: клавиши первых раз или как сделать этап
func _paint_tip() -> void:
	if _tips.is_empty() or _title[3] > 0.0 or _failing():
		return
	var tip: Dictionary = _tips[0]
	if tip.has("text"):
		var size := _font.get_multiline_string_size(tip.text, HORIZONTAL_ALIGNMENT_LEFT, 300, 14)
		_box(Rect2(LEFT, LEFT, minf(300.0, size.x) + 24.0, size.y + 18.0))
		_ui.draw_multiline_string(_font, Vector2(LEFT + 12.0, LEFT + 9.0 + _font.get_ascent(14)), tip.text, HORIZONTAL_ALIGNMENT_LEFT, 300, 14)
		return
	var pairs: Array = tip.pairs.map(func(p: Array) -> Array: return [Words.t(p[0]), Words.t(p[1])])
	_box(Rect2(LEFT, LEFT, _key_row(Vector2.ZERO, pairs, 14, false, false) + 24.0, 34))
	_key_row(Vector2(LEFT + 12.0, LEFT + 17.0), pairs, 14, false)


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


## снизу вверх: цель, что сделает клавиша, реплика. Места не ездят: строка цели погасла, остальное стоит где стояло
func _paint_bottom(v: Vector2, phone: bool) -> void:
	var shown := goal_shown()
	if shown > 0.0:
		var key: Vector2i = _line.key
		var text: String = _line.text
		var size := _fit(text, 18 if phone else 21, v.x - SIDE * 2.0 if phone else v.x * 0.5, 12)
		var lines := _wrap([[text.left(key.x), Color.WHITE], [text.substr(key.x, key.y), goal_color()], [text.substr(key.x + key.y), Color.WHITE]], INF, size)
		_lines(lines, v.x / 2.0, 14.0 + size * 1.3 if phone else v.y - GOAL_UP, size, shown)
	var bottom := v.y - (16.0 if phone else GOAL_UP + 32.0)
	var story := game.sys("story")
	var invite: String = story.invite() if story and story.has_method("invite") else ""
	var offered := invite != "" and _prompt.contains(invite) # строка внизу про то же, что и предложение
	if _busted <= 0.0 and not _failing(): # под «ПОЙМАЛИ» подсказку прячем
		if _prompt != "" and not offered and not phone: # на телефоне строку пишет touch.gd у самой кнопки
			bottom = _paint_act(v, prompt_pairs(Words.t(_prompt)), bottom)
		if invite != "":
			bottom = _paint_act(v, [["" if phone else Words.t(Keys.label("accept")), invite]], bottom)
	if not _say.is_empty():
		var room := minf(420.0, v.x - SAY_SIDES * 2.0) if phone else v.x * 0.56
		var parts := [[Words.t(_say[0]) + ": ", _say[1]], [_say[2], Color.WHITE]]
		var size := 15 if phone else 20
		var lines := _wrap(parts, room, size)
		while lines.size() > 2 and size > (12 if phone else 16):
			size -= 1
			lines = _wrap(parts, room, size)
		bottom = _lines(lines, v.x / 2.0, bottom, size) - 6.0
	_pick_low = minf(_pick_low, bottom - 8.0) if picking() or _choosing() else bottom - 8.0


## «E — Сесть · F — пассажиром» -> [[E, Сесть], [F, пассажиром]]; без клавиши первое пустое
static func prompt_pairs(text: String) -> Array:
	var out := []
	for part: String in text.split(" · "):
		var at := part.find(" — ")
		if at > 0 and at <= 8:
			out.append([part.left(at), part.substr(at + 3)])
		elif out.is_empty():
			out.append(["", part])
		else: # точка внутри самой подписи
			out[-1][1] += " · " + part
	return out


func _paint_act(v: Vector2, pairs: Array, bottom: float) -> float:
	var size := 17
	while size > 11 and _key_row(Vector2.ZERO, pairs, size, true, false) > v.x * 0.6:
		size -= 1
	_key_row(Vector2((v.x - _key_row(Vector2.ZERO, pairs, size, true, false)) / 2.0, bottom - 13.0), pairs, size, true)
	return bottom - 32.0


## только что очнулся: на экране одна плашка, почему упал. Цель, предложение и сообщения после неё
func _failing() -> bool:
	var story := game.sys("story")
	return _title[3] > 0.0 and _title[2] == RED and not (story and story.has_method("busy") and story.busy())


## крупно по центру: поймали, название миссии, итог, почему провал
func _paint_center(v: Vector2, phone: bool) -> void:
	if _busted > 0.0:
		_text(Vector2(v.x / 2, v.y * 0.38), Words.t("ПОЙМАЛИ"), 40 if phone else 72, UiColors.POLICE, 0, true)
	if _title[3] <= 0.0:
		return
	var alpha := clampf(_title[3] / FADE, 0.0, 1.0)
	var head := Words.t(_title[0])
	var big := _fit(head, 28 if phone else 46, v.x * 0.7, 14)
	var y := v.y * 0.32
	_text(Vector2(v.x / 2, y), head, big, Color(_title[2], alpha), 0, true)
	if _title[1] != "":
		var fs := 15 if phone else 21
		var lines := _wrap([[_title[1], Color.WHITE]], v.x * 0.5, fs)
		_lines(lines, v.x / 2, y + 12.0 + lines.size() * fs * 1.3, fs, alpha)


func _downed() -> float:
	var player := game.sys("player")
	return player.downed() if player else -1.0


## экран смерти: тёмные углы, потом полоса со словом и причиной. В миссии причину и совет следом скажет сюжет
func _paint_dead(v: Vector2, phone: bool, t: float) -> void:
	if _corner == null:
		var g := Gradient.new()
		g.set_color(0, Color(0, 0, 0, 0))
		g.set_color(1, Color(0, 0, 0, VIGNETTE))
		g.set_offset(0, 0.45)
		_corner = GradientTexture2D.new()
		_corner.gradient = g
		_corner.width = 128
		_corner.height = 128
		_corner.fill = GradientTexture2D.FILL_RADIAL
		_corner.fill_from = Vector2(0.5, 0.5)
		_corner.fill_to = Vector2(1.0, 1.0)
	_ui.draw_texture_rect(_corner, Rect2(Vector2.ZERO, v), false, Color(1, 1, 1, clampf(t / 0.8, 0.0, 1.0)))
	if t < WASTED_AT:
		return
	var k := smoothstep(0.0, WASTED_IN, t - WASTED_AT)
	var story := game.sys("story")
	var why := "" if story and story.has_method("busy") and story.busy() else Words.t(FAIL_TEXT.get(game.sys("player")._why, ""))
	var word: String = WASTED[int(Words.uz)]
	var big := _fit(word, 52 if phone else 92, v.x * 0.8, 20)
	var small := 16 if phone else 24
	var tall := big * 1.25 + (small * 1.6 if why != "" else 0.0)
	var band := Rect2(0, v.y * 0.36 - tall / 2.0, v.x, tall)
	_ui.draw_rect(band, Color(WASTED_BAND, WASTED_BAND.a * k))
	var size_ := lerpf(1.15, 1.0, k)
	_ui.draw_set_transform(Vector2(v.x / 2, band.position.y + big * 0.62), 0.0, Vector2(size_, size_))
	_text(Vector2(0, big * 0.36), word, big, Color(RED, k), 0)
	_ui.draw_set_transform(Vector2.ZERO)
	if why != "":
		_text(Vector2(v.x / 2, band.end.y - small * 0.75), why, _fit(why, small, v.x * 0.8), Color(1, 1, 1, 0.9 * k), 0)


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

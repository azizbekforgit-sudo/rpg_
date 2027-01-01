class_name NpcLife
## Куда и зачем идёт прохожий (план 21, задача 16). Чистые функции: роль, характер, место, час и случай приходят снаружи.
## Цели: assets/data/npc_goals.json (tools/port/goals.py), слова: assets/data/npc_goal_talk.json, проверка: tools/port/goals_check.py.
## День человека это plan(): одно–три дела подряд, последнее всегда с дверью: вошёл и пропал.
## Карточка дела: {goal: {id, kind, tag, uz, ru, pos, at, door}, from: {kind, tag, uz, ru}, why, pace, item, with}

const FILE := "res://assets/data/npc_goals.json"
const CELL := 128.0 ## м
const NEAREST := 35.0 ## м: ближе идти незачем
const FARTHEST := 550.0 ## м
const TRIES := 7 ## столько причин пробуем, пока рядом не найдётся место
const CHOICE := 10 ## из стольких ближних мест выбираем
const OPEN_AIR := ["park", "bazaar", "stop"] ## дела без двери: только в начале и середине цепочки
const MORE := 0.25 ## вероятность второго дела без двери: базар, потом парк
const HOME_FROM := 19.0 ## ч: отсюда доля идущих домой растёт
const HOME_ALL := 22.0 ## к этому часу домой идут все
const NIGHT := [23.0, 6.0] ## ч: на улице только NIGHT_WHY
const NIGHT_WHY := ["home_shift", "home_taxi", "home_guests", "night_train"]
const BEHIND_COS := 0.5 ## цель ближе 60° к направлению назад: «туда и обратно», такую не берём
const AWAY := 90.0 ## м: «откуда» берём из мест не дальше

## причина: вид цели, какие именно места (пусто: любые), часы, кому подходит (any: остальным), темп, что в руках.
## kid: только взрослому с ребёнком. Ключи и виды сверяет goals_check.py: строка словаря должна начинаться с имени причины
const WHY := {
	late_work = {kind = "work", tags = ["office", "plant", "craft", "paper"], hours = [7, 10], who = {official = 5, any = 1.5}, pace = 1.3, item = "case"},
	to_work = {kind = "work", tags = ["office", "plant", "craft", "paper"], hours = [6, 14], who = {official = 6, any = 2}, pace = 1.05, item = "case"},
	build_shift = {kind = "work", tags = ["site"], hours = [7, 16], who = {builder = 14}, pace = 1.1, item = "pack"},
	papers = {kind = "work", tags = ["paper"], hours = [9, 17], who = {official = 2, any = 1.2}, pace = 1.0, item = "case"},
	repair = {kind = "work", tags = ["craft"], hours = [9, 18], who = {builder = 3, any = 0.8}, pace = 1.0, item = "bag"},
	lesson = {kind = "study", tags = ["school", "college", "uni"], hours = [7, 15], who = {student = 9}, pace = 1.0, item = "pack"},
	late_lesson = {kind = "study", tags = ["school", "college", "uni"], hours = [7, 11], who = {student = 6}, pace = 2.2, item = "pack"},
	exam = {kind = "study", tags = ["college", "uni"], hours = [8, 15], who = {student = 3}, pace = 1.15, item = "pack"},
	course = {kind = "study", tags = ["course"], hours = [9, 19], who = {student = 5, official = 0.6, any = 0.5}, pace = 1.05, item = "pack"},
	fetch_school = {kind = "study", tags = ["school"], hours = [11, 18], who = {pensioner = 1.5, buyer = 1.5, official = 0.8}, pace = 1.1, item = ""},
	take_kinder = {kind = "kinder", tags = [], hours = [7, 10], who = {any = 9}, pace = 1.0, item = "", kid = true},
	fetch_kinder = {kind = "kinder", tags = [], hours = [15, 19], who = {pensioner = 2, any = 2, student = 0.2}, pace = 1.15, item = ""},
	plov = {kind = "bazaar", tags = ["food"], hours = [7, 18], who = {pensioner = 4, student = 0.3, any = 3}, pace = 1.0, item = "bag"},
	fruit = {kind = "bazaar", tags = ["food"], hours = [7, 18], who = {pensioner = 3, any = 2.5}, pace = 0.95, item = "bag"},
	meat = {kind = "bazaar", tags = ["food"], hours = [6, 13], who = {pensioner = 2, student = 0, any = 1.8}, pace = 1.05, item = "bag"},
	market_clothes = {kind = "bazaar", tags = ["clothes"], hours = [9, 18], who = {any = 1.5}, pace = 0.9, item = ""},
	market_flowers = {kind = "bazaar", tags = ["flower"], hours = [8, 19], who = {any = 1.2}, pace = 1.0, item = ""},
	car_market = {kind = "bazaar", tags = ["car"], hours = [7, 16], who = {taxi = 4, any = 0.6}, pace = 1.0, item = ""},
	bread = {kind = "shop", tags = ["bread"], hours = [7, 21], who = {pensioner = 3, any = 2}, pace = 1.0, item = ""},
	food = {kind = "shop", tags = ["food", "market"], hours = [8, 22], who = {buyer = 5, any = 2.5}, pace = 1.0, item = "bag"},
	medicine = {kind = "shop", tags = ["med"], hours = [8, 22], who = {pensioner = 3, any = 1}, pace = 1.1, item = ""},
	flowers = {kind = "shop", tags = ["flower"], hours = [9, 21], who = {pensioner = 0.3, any = 0.9}, pace = 1.05, item = ""},
	cake = {kind = "shop", tags = ["cake"], hours = [9, 21], who = {any = 0.9}, pace = 1.05, item = ""},
	clothes = {kind = "shop", tags = ["clothes", "mall"], hours = [10, 20], who = {student = 1.5, buyer = 2, any = 0.8}, pace = 0.9, item = ""},
	shoes_kid = {kind = "shop", tags = ["clothes", "mall"], hours = [9, 20], who = {any = 4}, pace = 0.9, item = "", kid = true},
	phone = {kind = "shop", tags = ["tech"], hours = [9, 20], who = {student = 1.5, any = 0.8}, pace = 1.0, item = ""},
	haircut = {kind = "shop", tags = ["hair"], hours = [9, 20], who = {any = 1}, pace = 1.0, item = ""},
	books = {kind = "shop", tags = ["book"], hours = [9, 19], who = {student = 2.5, any = 0.4}, pace = 1.0, item = "pack"},
	parcel = {kind = "shop", tags = ["post"], hours = [9, 18], who = {postman = 6, any = 1}, pace = 1.0, item = ""},
	nails = {kind = "shop", tags = ["build"], hours = [8, 19], who = {builder = 6, student = 0.1, any = 0.8}, pace = 1.05, item = ""},
	lunch = {kind = "cafe", tags = ["osh", "cafe"], hours = [11, 15], who = {official = 6, builder = 5, pensioner = 0.5, any = 2.5}, pace = 1.1, item = ""},
	somsa = {kind = "cafe", tags = ["somsa"], hours = [8, 20], who = {student = 3, any = 1.5}, pace = 1.1, item = ""},
	tea = {kind = "cafe", tags = ["osh"], hours = [9, 22], who = {pensioner = 4, any = 0.8}, pace = 0.85, item = ""},
	friends = {kind = "cafe", tags = ["cafe", "osh"], hours = [16, 23], who = {student = 4, pensioner = 0.5, any = 2.5}, pace = 1.0, item = ""},
	date = {kind = "cafe", tags = ["cafe"], hours = [16, 22], who = {pensioner = 0, student = 1.5, any = 0.8}, pace = 1.15, item = "flowers"},
	stroll = {kind = "park", tags = [], hours = [7, 23], who = {pensioner = 4, tourist = 3, any = 2.5}, pace = 0.8, item = ""},
	walk_kid = {kind = "park", tags = [], hours = [8, 22], who = {any = 8}, pace = 0.8, item = "", kid = true},
	jog = {kind = "park", tags = [], hours = [6, 22], who = {athlete = 7, any = 0.1}, pace = 2.2, item = ""},
	chess = {kind = "park", tags = [], hours = [9, 21], who = {pensioner = 4, any = 0}, pace = 0.85, item = ""},
	photo = {kind = "park", tags = [], hours = [8, 21], who = {tourist = 8, student = 0.8, any = 0}, pace = 0.85, item = "pack"},
	concert = {kind = "park", tags = [], hours = [15, 23], who = {musician = 12, any = 0}, pace = 1.0, item = "case"},
	doctor = {kind = "clinic", tags = ["doctor"], hours = [8, 17], who = {pensioner = 5, any = 1.3}, pace = 0.95, item = ""},
	tooth = {kind = "clinic", tags = ["tooth"], hours = [8, 18], who = {any = 0.9}, pace = 1.1, item = ""},
	blood_test = {kind = "clinic", tags = ["test", "doctor"], hours = [7, 12], who = {pensioner = 2.5, any = 0.9}, pace = 1.0, item = ""},
	visit_sick = {kind = "clinic", tags = ["doctor"], hours = [11, 18], who = {any = 0.9}, pace = 1.05, item = "bag"},
	electricity = {kind = "bank", tags = [], hours = [9, 17], who = {pensioner = 2.5, student = 0.3, any = 1.6}, pace = 1.0, item = ""},
	pension = {kind = "bank", tags = [], hours = [9, 14], who = {pensioner = 5, any = 0}, pace = 0.95, item = ""},
	bank_card = {kind = "bank", tags = [], hours = [9, 17], who = {student = 1, official = 1.5, any = 1}, pace = 1.05, item = ""},
	namoz = {kind = "mosque", tags = [], hours = [4, 21], who = {pensioner = 8, tourist = 2, any = 2}, pace = 1.0, item = ""},
	meet_train = {kind = "station", tags = [], hours = [5, 23], who = {any = 5}, pace = 1.15, item = "flowers"},
	take_train = {kind = "station", tags = [], hours = [5, 23], who = {tourist = 8, any = 5}, pace = 1.25, item = "bags"},
	training = {kind = "sport", tags = ["gym", "stadium"], hours = [7, 21], who = {athlete = 12, student = 2, pensioner = 0, any = 0.6}, pace = 1.15, item = "pack"},
	football = {kind = "sport", tags = ["stadium"], hours = [15, 22], who = {athlete = 5, student = 3, any = 1.5}, pace = 1.1, item = ""},
	swim = {kind = "sport", tags = ["pool"], hours = [7, 21], who = {athlete = 4, student = 2, any = 1.5}, pace = 1.05, item = "pack"},
	new_car = {kind = "salon", tags = [], hours = [9, 19], who = {taxi = 6, student = 0.5, any = 3}, pace = 1.0, item = ""},
	bus = {kind = "stop", tags = [], hours = [5, 23], who = {any = 1.6}, pace = 1.1, item = ""},
	bus_late = {kind = "stop", tags = [], hours = [6, 23], who = {student = 1, official = 1, any = 0.6}, pace = 2.2, item = ""},
	hotel_room = {kind = "hotel", tags = [], hours = [0, 24], who = {tourist = 9, any = 0.3}, pace = 0.95, item = "pack"},
	letters = {kind = "home", tags = [], hours = [8, 18], who = {postman = 16, any = 0}, pace = 1.1, item = "pack"},
	home_work = {kind = "home", tags = [], hours = [16, 23], who = {official = 6, builder = 6, pensioner = 0, student = 0, any = 3}, pace = 1.0, item = "case"},
	home_study = {kind = "home", tags = [], hours = [12, 20], who = {student = 5, any = 0}, pace = 1.0, item = "pack"},
	home = {kind = "home", tags = [], hours = [0, 24], who = {any = 2.5}, pace = 0.95, item = ""},
	home_shift = {kind = "home", tags = [], hours = [22, 6], who = {builder = 4, official = 1, any = 2}, pace = 0.95, item = "case"},
	home_guests = {kind = "home", tags = [], hours = [21, 4], who = {any = 2}, pace = 0.9, item = ""},
	home_train = {kind = "home", tags = [], hours = [21, 7], who = {any = 1.2}, pace = 1.0, item = "bags"},
	home_drugs = {kind = "home", tags = [], hours = [22, 6], who = {pensioner = 2, any = 0.8}, pace = 1.15, item = ""},
	home_taxi = {kind = "home", tags = [], hours = [22, 6], who = {taxi = 8, any = 0.7}, pace = 1.0, item = ""},
	night_train = {kind = "station", tags = [], hours = [22, 5], who = {tourist = 4, any = 6}, pace = 1.2, item = "bags"},
	home_dinner = {kind = "home", tags = [], hours = [18, 22], who = {any = 3}, pace = 1.2, item = "bread"},
	home_kid = {kind = "home", tags = [], hours = [11, 22], who = {any = 5}, pace = 0.9, item = "", kid = true},
	brother = {kind = "home", tags = [], hours = [10, 22], who = {any = 1.8}, pace = 1.0, item = "bag"},
	parents = {kind = "home", tags = [], hours = [9, 21], who = {pensioner = 0, any = 1.6}, pace = 1.0, item = "bags"},
	grandkids = {kind = "home", tags = [], hours = [9, 20], who = {pensioner = 3, any = 0}, pace = 0.95, item = "bag"},
	birthday = {kind = "home", tags = [], hours = [15, 22], who = {any = 1}, pace = 1.1, item = "flowers"},
}
## что бывает у приезжего; остальное ему не подходит
const TOURIST := ["plov", "fruit", "food", "clothes", "medicine", "lunch", "somsa", "tea", "friends", "stroll", "photo", "namoz", "take_train", "night_train", "hotel_room"]
## чего у этих людей не бывает
const NOT_FOR := {pensioner = ["late_work", "to_work", "course", "football", "home_shift"], student = ["late_work", "to_work", "home_shift", "home_taxi"]}
## откуда эти люди не идут: [чем заменить, виды мест]
const NOT_FROM := {tourist = ["hotel", ["home", "work", "study", "kinder", "bank"]], pensioner = ["home", ["work", "study"]], student = ["study", ["work"]]}
## во сколько раз чаще идут сюда утром 6–9, днём 9–17, вечером 17–21, ночью
const TIME := {
	work = [4.0, 1.0, 0.2, 0.2], study = [4.0, 1.0, 0.4, 0.0], kinder = [4.0, 1.0, 3.0, 0.0], bazaar = [1.0, 2.0, 0.3, 0.0], shop = [0.6, 1.6, 1.0, 0.3],
	cafe = [0.4, 1.0, 2.6, 0.5], park = [0.7, 0.8, 3.0, 0.3], clinic = [0.8, 1.8, 0.3, 0.0], bank = [0.2, 1.8, 0.0, 0.0], mosque = [0.6, 1.0, 1.0, 0.3],
	station = [1.0, 1.0, 1.0, 1.0], sport = [1.2, 1.0, 1.6, 0.1], salon = [0.0, 1.2, 0.8, 0.0], stop = [1.6, 1.0, 1.2, 0.8], hotel = [0.3, 0.6, 1.2, 2.0],
	home = [0.1, 0.5, 2.0, 6.0],
}
## что в руках у того, кто вышел отсюда и больше никуда за вещами не идёт
const CARRY := {bread = "bread", food = "bags", market = "bags", flower = "flowers", cake = "bag", clothes = "bag", mall = "bags", med = "bag", build = "bag", book = "bag", post = "bag", car = ""}
## из каких дверей выходят утром, днём, вечером, ночью
const OUT_OF := [["home", "home", "home", "home", "shop"], ["home", "home", "shop", "shop", "study", "work", "cafe", "clinic", "bank"],
	["work", "work", "shop", "shop", "study", "cafe", "home", "sport"], ["home", "home", "cafe", "hotel"]]
const NO_LIFE := ["criminal", "child", "medic", "fireman", "police", "guard"] ## у них своя служба

static var _all: Array = []
static var _grid := {} ## вид -> {Vector2i: [цели]}
static var _read := false


static func ensure() -> bool:
	if not _read:
		_read = true
		var got: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE)) if FileAccess.file_exists(FILE) else null
		if got is Array:
			load_rows(got)
	return not _all.is_empty()


static func load_rows(rows: Array) -> void:
	_read = true
	_all = []
	_grid = {}
	for r: Dictionary in rows:
		var pos := Vector3(r.x, r.y, r.z)
		var at: Array = r.get("at", [])
		var g := {id = r.id, kind = r.kind, tag = r.get("tag", r.kind), uz = r.uz, ru = r.ru, pos = pos, hours = r.get("hours"), door = bool(r.get("door", false)),
			at = Vector3(at[0], pos.y, at[1]) if at.size() == 2 else pos}
		_all.append(g)
		_grid.get_or_add(g.kind, {}).get_or_add(_cell(pos), []).append(g)


static func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))


## бывает ли у такого человека карточка
static func suits(role: String, stat: String) -> bool:
	return role not in NO_LIFE and not NpcStats.LIST.get(stat, {}).get("flags", {}).has("duty")


## двери в кольце least..most вокруг места, откуда сейчас могут выйти люди; вперемешку, вид двери по времени суток
static func exits(pos: Vector3, least: float, most: float, hour: float) -> Array:
	if not ensure():
		return []
	var kinds: Array = OUT_OF[period(hour)].duplicate()
	kinds.shuffle()
	for kind: String in kinds:
		var got := find(kind, [], pos, most).filter(func(g: Dictionary) -> bool: return g.door and _flat(g.pos, pos) >= least and open(g, hour))
		if not got.is_empty():
			got.shuffle()
			return got
	return []


static func open(goal: Dictionary, hour: float) -> bool:
	return NpcRoles.in_hours(goal.hours, hour)


## цели вида kind не дальше r, ближние первыми; tags пусто: любые
static func find(kind: String, tags: Array, pos: Vector3, r: float) -> Array:
	var cells: Dictionary = _grid.get(kind, {})
	var out := []
	var a := _cell(pos - Vector3(r, 0, r))
	var b := _cell(pos + Vector3(r, 0, r))
	for x in range(a.x, b.x + 1):
		for z in range(a.y, b.y + 1):
			for g: Dictionary in cells.get(Vector2i(x, z), []):
				var d := _flat(g.pos, pos)
				if d <= r and (tags.is_empty() or g.tag in tags):
					out.append([d, g])
	out.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
	return out.map(func(p: Array) -> Dictionary: return p[1])


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


static func period(hour: float) -> int:
	if hour >= 6 and hour < 9:
		return 0
	if hour >= 9 and hour < 17:
		return 1
	if hour >= 17 and hour < 21:
		return 2
	return 3


## насколько причина подходит этому человеку в этот час; 0: никак
static func weight(why: String, role: String, hour: float, kid := false) -> float:
	var w: Dictionary = WHY[why]
	if w.get("kid", false) != kid or not NpcRoles.in_hours(w.hours, hour):
		return 0.0
	if NpcRoles.in_hours(NIGHT, hour) and why not in NIGHT_WHY:
		return 0.0
	if (role == "tourist" and why not in TOURIST) or why in NOT_FOR.get(role, []):
		return 0.0
	return float(w.who.get(role, w.who.get("any", 0.0))) * TIME[w.kind][period(hour)]


## пара «цель и причина» одной строкой: у двоих рядом она не повторяется
static func key(card_: Dictionary) -> String:
	return "%s/%s" % [card_.goal.id, card_.why]


## карточка; {} если идти некуда. opts: from: откуда (по умолчанию ближний дом или магазин), taken: {key: true} занятое соседями,
## least, most: м до цели, toward: точка, мимо которой лучше пройти, show: точка, рядом с которой лучше закончить путь, kid: взрослый с ребёнком, only: цели одного вида, skip: {id цели: true} куда уже не вышло,
## back: направление, откуда пришёл, door: true с дверью, false без двери, home: из целей с дверью только дом
static func card(role: String, stat: String, pos: Vector3, hour: float, rng: RandomNumberGenerator, opts := {}) -> Dictionary:
	if not ensure():
		return {}
	var kid: bool = opts.get("kid", false)
	var from: Dictionary = opts.get("from", {})
	if from.is_empty():
		from = _origin(pos, hour, rng)
	if NOT_FROM.has(role) and from.get("kind", "") in NOT_FROM[role][1]:
		from = from.duplicate()
		from.kind = NOT_FROM[role][0]
	var left := {}
	var total := 0.0
	for why: String in WHY:
		var kind: String = WHY[why].kind
		if opts.has("only") and kind != opts.only:
			continue
		if (opts.has("door") and opts.door == (kind in OPEN_AIR)) or (opts.get("home", false) and kind not in OPEN_AIR and not _is_home(kind, role)):
			continue
		var w := weight(why, role, hour, kid)
		if from.get("kind") == WHY[why].kind and WHY[why].kind != "home": # из магазина не идут в магазин
			w *= 0.1
		if w > 0.0:
			left[why] = w
			total += w
	for i in TRIES:
		if left.is_empty():
			break
		var x := rng.randf() * total
		var why := ""
		for name: String in left:
			why = name
			x -= left[name]
			if x <= 0.0:
				break
		total -= left[why]
		left.erase(why)
		var goal := _pick(WHY[why], why, from, pos, hour, rng, opts)
		if not goal.is_empty():
			return make(goal, why, from, stat)
	return {}


## дом; у приезжего это гостиница
static func _is_home(kind: String, role: String) -> bool:
	return kind == ("hotel" if role == "tourist" else "home")


## доля цепочек, которые обязательно кончаются домом
static func home_share(hour: float) -> float:
	return 1.0 if hour < NIGHT[1] else clampf((hour - HOME_FROM) / (HOME_ALL - HOME_FROM), 0.0, 1.0)


## цель в той стороне, откуда пришёл; back = ZERO: откуда, неизвестно
static func behind(pos: Vector3, goal: Vector3, back: Vector3) -> bool:
	var a := Vector2(goal.x - pos.x, goal.z - pos.z).normalized()
	return a.dot(Vector2(back.x, back.z).normalized()) > BEHIND_COS


## дела подряд: [карточка, ...], последнее с дверью; [] если идти некуда. opts как у card(), они про первое дело
static func plan(role: String, stat: String, pos: Vector3, hour: float, rng: RandomNumberGenerator, opts := {}) -> Array:
	var home := not NpcRoles.in_hours(NIGHT, hour) and rng.randf() < home_share(hour)
	var ask := opts.duplicate()
	ask.home = home
	var first := card(role, stat, pos, hour, rng, ask)
	if first.is_empty():
		return []
	var out := [first]
	var start := pos
	while not out[-1].goal.door:
		var last: Dictionary = out[-1].goal
		var next := {from = last, skip = opts.get("skip", {}), taken = opts.get("taken", {}), kid = opts.get("kid", false), back = start - last.pos}
		var got := {}
		if out.size() == 1 and hour < HOME_FROM and rng.randf() < MORE: # ещё одно дело по пути
			got = card(role, stat, last.pos, hour, rng, next.merged({door = false}))
			if not got.is_empty() and got.goal.kind == last.kind:
				got = {}
		if got.is_empty():
			got = card(role, stat, last.pos, hour, rng, next.merged({door = true, home = home}))
		if got.is_empty() and not home: # нужного по пути нет: домой
			got = card(role, stat, last.pos, hour, rng, next.merged({door = true, home = true}))
		if got.is_empty():
			if out.size() == 1:
				return _only_door(role, stat, pos, hour, rng, ask)
			out.pop_back() # от второго места домой не дойти: сразу от первого
			var back: Vector3 = pos - out[-1].goal.pos
			got = card(role, stat, out[-1].goal.pos, hour, rng, next.merged({from = out[-1].goal, back = back, door = true, home = home}, true))
			if got.is_empty():
				return _only_door(role, stat, pos, hour, rng, ask)
		start = last.pos
		out.append(got)
	return out


## цепочка из одного дела с дверью
static func _only_door(role: String, stat: String, pos: Vector3, hour: float, rng: RandomNumberGenerator, opts: Dictionary) -> Array:
	var got := card(role, stat, pos, hour, rng, opts.merged({door = true}, true)) if not opts.has("only") else {}
	return [] if got.is_empty() else [got]


## карточка из готовых частей
static func make(goal: Dictionary, why: String, from: Dictionary, stat := "") -> Dictionary:
	var w: Dictionary = WHY[why]
	var item: String = w.item
	if CARRY.has(from.get("tag", "")) and item in ["", "bag"]: # несёт то, что купил
		item = CARRY[from.tag]
	if stat == "old" and item == "pack":
		item = "bag"
	return {goal = goal, from = {kind = from.get("kind", "home"), tag = from.get("tag", "home"), uz = from.get("uz", ""), ru = from.get("ru", "")},
		why = why, pace = w.pace, item = item, with = 0}


static func _pick(w: Dictionary, why: String, from: Dictionary, pos: Vector3, hour: float, rng: RandomNumberGenerator, opts: Dictionary) -> Dictionary:
	var least: float = opts.get("least", NEAREST)
	var taken: Dictionary = opts.get("taken", {})
	var skip: Dictionary = opts.get("skip", {})
	var back: Vector3 = opts.get("back", Vector3.ZERO)
	var fit := []
	for g: Dictionary in find(w.kind, w.tags, pos, opts.get("most", FARTHEST)):
		if _flat(g.pos, pos) < least or g.id == from.get("id", "") or skip.has(g.id) or not open(g, hour) or taken.has("%s/%s" % [g.id, why]) or behind(pos, g.pos, back):
			continue
		fit.append(g)
		if fit.size() >= CHOICE * (4 if opts.has("toward") or opts.has("show") else 1):
			break
	if fit.is_empty():
		return {}
	if opts.has("show"): # приход увидит игрок
		fit.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return _flat(p.pos, opts.show) < _flat(q.pos, opts.show))
		fit = fit.slice(0, 3)
	elif opts.has("toward"): # из нескольких мест то, дорога к которому проходит ближе к игроку
		var at := Vector2(opts.toward.x, opts.toward.z)
		var a := Vector2(pos.x, pos.z)
		var near := func(g: Dictionary) -> float:
			return Geometry2D.get_closest_point_to_segment(at, a, Vector2(g.pos.x, g.pos.z)).distance_to(at)
		fit.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return near.call(p) < near.call(q))
		fit = fit.slice(0, 2)
	return fit[rng.randi() % fit.size()]


## откуда идёт, если не сказано: место, которое рядом; вечером чаще с работы
static func _origin(pos: Vector3, hour: float, rng: RandomNumberGenerator) -> Dictionary:
	var kinds := ["home", "home", "shop"] if period(hour) != 2 else ["work", "shop", "home"]
	var first: String = kinds[rng.randi() % kinds.size()]
	for kind: String in [first, "home", "shop"]:
		var got := find(kind, [], pos, AWAY)
		if not got.is_empty():
			return got[rng.randi() % mini(got.size(), 4)]
	return {id = "", kind = "home", tag = "home", uz = "Uyimiz", ru = "Наш дом"}


# ---------------------------------------------------------------- слова по карточке (assets/data/npc_goal_talk.json)

const TALK := "res://assets/data/npc_goal_talk.json"
const MARK := 150.0 ## м: ориентир у дома, куда идёт
static var _talk := {}


## известное место рядом с домом: по нему и объясняют дорогу; {} если нет
static func landmark(pos: Vector3) -> Dictionary:
	var best := {}
	var near := MARK
	for kind: String in ["shop", "cafe", "park", "study", "clinic", "mosque", "sport"]:
		var got := find(kind, [], pos, near)
		if not got.is_empty():
			best = got[0]
			near = _flat(best.pos, pos)
	return best


## [uz, ru] с названием места или [], если сказать нечего. part: why, go, from, bye, cold
static func words(card_: Dictionary, part: String) -> Array:
	if _talk.is_empty():
		var got: Variant = JSON.parse_string(FileAccess.get_file_as_string(TALK)) if FileAccess.file_exists(TALK) else null
		_talk = got if got is Dictionary else {go = {}, why = {}, from = {}, bye = []}
	var place: Dictionary = card_.get("goal", {})
	var rows: Array = []
	var near := {}
	match part:
		"why":
			rows = _talk.why.get(card_.get("why", ""), [])
		"go": # тут важно название места
			var why: String = card_.get("why", "")
			if why != place.get("kind", "") and _talk.go.has(why): # к родне и с письмами: чей дом и где он
				near = landmark(place.pos)
				rows = _talk.go[why].filter(func(r: Array) -> bool: return ("{near}" in r[0]) != near.is_empty())
			else:
				rows = _talk.go.get(place.get("kind", ""), []).filter(func(r: Array) -> bool: return "{place}" in r[0])
		"from":
			if card_.from.kind == place.kind: # из дома домой: лучше про погоду
				return []
			place = card_.from
			rows = _talk.from.get(place.get("kind", ""), [])
		"bye", "cold":
			rows = _talk.get(part, [])
	if rows.is_empty():
		return []
	var row: Array = rows.pick_random()
	return [str(row[0]).replace("{place}", place.get("uz", "")).replace("{near}", near.get("uz", "")), str(row[1]).replace("{place}", place.get("ru", "")).replace("{near}", near.get("ru", ""))]

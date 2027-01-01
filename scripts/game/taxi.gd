extends Node
## Работа такси. Состояния: off → line (на линии) → offer (предложен заказ) → pickup (еду к пассажиру)
## → board (садится) → drive (везу) → bye (стоим у места, прощаемся) → out (высадил) → done (итог) → line или сразу следующий заказ.
## sorry: с пассажиром начинается миссия, сначала извиниться и высадить (excuse).
## Этот файл ведёт заказ, оценку и деньги. Человека ведёт passengers.gd: call_at, board, leave, cancel, say;
## шлёт seated, left, ran_away, lost, upset.
## drop(): всё убрать и уйти с линии. Зовут смерть, арест и story.gd перед миссией.

const Words := preload("res://scripts/game/words.gd")
const Logic := preload("res://scripts/game/drive_logic.gd")
const Graph := preload("res://scripts/cars/road_graph.gd")
const S := U.STUD
const Crew := preload("res://scripts/game/passengers.gd")
const Sounds := preload("res://scripts/game/sounds.gd")
# ===== деньги =====
const BASE := 10000 ## сум за посадку
const PER_METRE := 25 ## сум за метр поездки; 1 км = 35 000
const FAR_FROM := 2000.0 ## м: дальше этого метр дороже, поездка «далеко»
const PER_FAR := 32 ## сум за метр после FAR_FROM
const TIPS := {5: 0.30, 4: 0.10, 2: -0.20, 1: -0.40} ## звёзды -> доля сверху; за плохую поездку часть не отдают
const STREAK := [1.0, 1.2, 1.5, 2.0] ## множитель: 0, 1, 2, 3 и больше поездок подряд без ударов
## класс машины: множитель платы за заказ, чего нет в списке, то как такси (таблица в docs/plan22/NOT.md)
const CAR_K := {gentra = 1.1, xetchbek = 1.1, miniven = 1.2, krossover = 1.2, biznes_sedan = 1.35, beach = 1.35, oila_jipi = 1.4,
	kupe_krossover = 1.45, elektro = 1.5, coupe = 1.6, sport_sedan = 1.7, supercar = 2.0}
# ===== поездка =====
const RIDES := [[400.0, 900.0], [900.0, 2000.0], [2000.0, 4000.0]] ## м по дороге: близко, средне, далеко
const OFTEN := [0.4, 0.8] ## roll ниже первого: близко, ниже второго: средне, иначе далеко
const ELSE := [[0, 1, 2], [1, 0, 2], [2, 1, 0]] ## нет подходящего места: берём соседний вид
const FAR_MIN := 80.0 ## м: ближе пассажир не ждёт
const FAR_MAX := 350.0
const DRIVE_MAX := 700.0 ## м по дороге до пассажира
const ALONE := 200.0 ## м: дальше этого путь из одной точки значит, что дороги нет
const NAMED := 70.0 ## м: место ближе даёт заказу имя
const EMPTY := 350.0 ## м: вокруг нет ни домов, ни остановок
const PACE := 11.0 ## м/с: с такой средней скоростью (40 км/ч) успеваешь
const SPARE := 25.0 ## с сверху к сроку
const WAIT := [30.0, 60.0] ## с до предложения заказа
const ANSWER := 20.0 ## с на ответ
const RATED := 50 ## поездок в средней оценке
const GONE := 1000.0 ## м до пассажира: уехал дальше, заказ взял другой
const TALKS := "res://assets/data/ride_talks.json"
const NEXT_FROM := 350.0 ## м до конца поездки: предлагаем следующий заказ
const STOP_NEAR := 9.0 ## м от метки до машины: посадка
const DROP_NEAR := 8.0 ## м от метки до машины: высадка
const CLOSER := 15.0 ## м: встал ближе этого, но не на месте: просим подъехать
const STUCK_FOR := 6.0 ## с стоит ближе STOP_NEAR и не на месте (занято чужой машиной): выходит здесь
const BYE_FOR := 14.0 ## с: дольше не прощаемся
const BYE_AWAY := 6.0 ## м: отъехал, пока прощались
const HERE := 20.0 ## м: «вот здесь, остановите»
const EXCUSE_AWAY := 40.0 ## м: уехал, не извинившись: миссия отменяется, поездка продолжается
const EXCUSE_MOST := 20.0 ## с после остановки: дальше миссия начинается в любом случае
const CALL_OFF := 2.0 ## с после звонка с отказом
const SLOW := 1.5 ## м/с: остановился
const SEE := 100.0 ## м: ближе пассажир уже стоит на тротуаре
const PATIENCE := 150.0 ## с сверху к дороге: столько ждёт пассажир
const BOARD_FOR := 12.0 ## с: не сел за это время, заказ снят
const BOARD_AWAY := 15.0 ## м: уехал, пока садился
const OUT_FOR := 4.0 ## с ждём, пока выйдет
const RESULT_FOR := 3.0 ## с на экране итог
const LEFT_FOR := 25.0 ## с: вышел из машины и не вернулся
const LEAST_HEALTH := 10.0 ## пока идёт заказ, машину сильнее этого не разбить
const SURE := 3.0 ## с: второе нажатие «отменить»
# ===== звонки клиентов (память о них: clients.gd) =====
const CALL_ANSWER := 25.0 ## с на ответ
const CALL_RETRY := 20.0 ## с: места для клиента не нашлось
const RING_EVERY := 3.0 ## с между звонками
const HAIL_SEE := 25.0 ## м до того, кто ловит такси на улице: ближе видна карточка
const RideTalk := preload("res://scripts/people/ride_talk.gd")
const GOALS := "res://assets/data/npc_goals.json"
const NEAR_GOAL := 200.0 ## м от учебного места: «в институт»
const ALARMS := {hit_person = "person", shot = "police", beat = "police", ram_police = "police", steal_car = "police", stars = "police"} ## преступление -> что кричит пассажир
const HAIL_TIP := 1.1 ## уличный платит на 10 % больше за быстроту
const LEVELS := {1: "Знакомый", 2: "Постоянный клиент", 3: "Друг"}
const FROM := {student = "Мадины", grandpa = "Дедушки Равшана", accountant = "Гульноры Каримовны", groom = "Сардора",
	grandma = "Бабушки Зулайхо", worker = "Бахтиёра", coach = "Тренера Фарруха", musician = "Жасура", doctor = "Доктора Нигоры",
	tourist = "Шерзода из Самарканда"} ## «подарок от кого»
# ===== оценка =====
const HIT_FROM := 15.0 / 3.6 ## м/с: удар слабее не считается
const HIT_GAP := 1.5 ## с: один удар считаем один раз
const FAST := 110.0 / 3.6 ## м/с: пассажиру страшно
# ===== виды заказов: с какого рейтинга, плата, срок, как часто, сколько звёзд снимает удар =====
const KINDS := {
	simple = {title = "Обычный заказ", level = 1, pay = 1.0, time = 1.0, often = 6, hit = 1},
	hurry = {title = "Опаздывает", level = 2, pay = 1.3, time = 0.75, often = 3, hit = 1},
	tourists = {title = "Туристы", level = 3, pay = 1.3, time = 1.2, often = 2, hit = 1},
	drunk = {title = "Осторожно, укачивает", level = 4, pay = 1.5, time = 1.1, often = 2, hit = 2},
	follow = {title = "За той машиной", level = 6, pay = 2.0, time = 1.5, often = 1, hit = 1},
}
const POINTS := {home = "Жилой дом", door = "Подъезд", stall = "Киоск", stop = "Остановка", taxi = "Стоянка такси",
	photo = "Памятник", sport = "Спортплощадка"} ## точки, куда ездят, и как их звать без своего имени

var game: Game
var state := "off"
var order := {} ## текущий: {kind, from, to, ride, way, title}; from и to: {stop, walk} в метрах
var offer := {} ## предложенный
var streak := 0 ## поездок подряд без ударов

var _next := {} ## взятый до конца текущего
var _id := 0 ## пассажир
var _who_next := "" ## кому ищем заказ: id из ride_talks.json
var _simple := false ## следующий заказ обычный: объявили по радио
var _car: Object = null ## машина заказа
var _rode: Object = null ## чей crashed слушаем
var _shield: Object = null ## кому стоит least_health
var _pois: Array = [] ## {pos (studs), name}
var _areas: Array = [] ## новые районы: {name, box: [x0, z0, x1, z1] в м}
var _stops: Array = [] ## curbs(), считается один раз в другом потоке
var _wait := 0.0 ## с до предложения
var _left := 0.0 ## с: сколько осталось состоянию (ответ, срок, посадка)
var _answer := 0.0
var _fresh := 0.0 ## с до пересчёта расстояния предложенного заказа
var _away := 0.0 ## с без машины
var _sure := 0.0
var _hits := 0
var _people := 0
var _late := false
var _hit_ago := 0.0
var _said := {} ## что пассажир уже сказал в этой поездке
var _short := 0.0 ## с стоит, не доехав до метки
var _bye_left := 0.0 ## с на прощание
var _bye_at := Vector3.ZERO ## где встали прощаться
var _parted := false ## прощание было: второе «спасибо» не нужно
var _trip := 0.0 ## м по прямой до цели в начале поездки
var _driven_m := 0.0 ## м проехано с пассажиром
var _pending := Callable() ## миссия, которая ждёт, пока высадим
var _mission := ""
var _excuse := "" ## шаг в sorry: call, stop, reply, leave, out, bye
var _pause := 0.0 ## с до следующего шага
var _cap := 0.0 ## с до конца ожидания
var _excuse_at := Vector3.ZERO ## где попросили миссию
var _ran := false
var _sick := 0 ## сколько раз пьяного укачало
var _verdict := "" ## «за той машиной»: done или fail, осталось остановиться
var _call_in := 0.0 ## с до новой попытки позвать пассажира
var _task := -1
var _found := {}
var _calling := "" ## кому из клиентов ищет место задача; "" обычный заказ
var _call_wait := 0.0 ## с до новой попытки позвонить
var _ring_in := 0.0
var _hailing := false ## кто-то на улице ловит такси: новые заказы не предлагаем
var _street := {} ## готовый заказ для него, id в нём тот же, что у жителя
var _street_for := 0 ## кому ищет место задача; 0 не уличный заказ
var _skip := 0 ## от кого отказались
var _hail_wait := 0.0
var _fear := "" ## пассажир напуган: что он увидел
var _ran_over := false ## сбили того, кто ждал
var _dropped := {} ## житель, которого довезли -> id клиента: сбил, и он не позвонит
var _study: Array = [] ## учебные места: {pos (м), name}
var _faces: Array = [] ## пассажиры из ride_talks.json: {name, models}


# ---------- чистые функции ----------

static func fare(metres: float, kind := "simple") -> int:
	var sum := BASE + PER_METRE * minf(metres, FAR_FROM) + PER_FAR * maxf(0.0, metres - FAR_FROM)
	return int(roundf(sum * KINDS[kind].pay / 1000.0)) * 1000


static func stars(hits: int, late: bool, people: int, kind := "simple") -> int:
	return clampi(5 - hits * int(KINDS[kind].hit) - (1 if late else 0) - people * 2, 1, 5)


static func bonus(rides: int) -> float:
	return STREAK[clampi(rides, 0, STREAK.size() - 1)]


## во сколько раз больше платят за заказ на этой машине (цены в автосалоне те же)
static func car_k(kind: String) -> float:
	return CAR_K.get(kind, 1.0)


## вся сумма за поездку
static func pay(metres: float, kind: String, stars_: int, rides: int) -> int:
	return int(roundf(fare(metres, kind) * bonus(rides) * (1.0 + TIPS.get(stars_, 0.0)) / 1000.0)) * 1000


static func time_for(metres: float, kind := "simple") -> float:
	return (metres / PACE + SPARE) * KINDS[kind].time


## очки рейтинга: хорошая поездка поднимает, плохая чуть опускает
static func points(stars_: int) -> int:
	return {5: 5, 4: 3, 3: 1, 2: -1}.get(stars_, -3)


## вид заказа по рейтингу; roll 0..1
static func pick_kind(level: int, roll: float, follow: bool) -> String:
	var list := []
	for k: String in KINDS:
		if level >= KINDS[k].level and (k != "follow" or follow):
			for i in KINDS[k].often:
				list.append(k)
	return list[clampi(int(roll * list.size()), 0, list.size() - 1)]


## средняя оценка списка поездок [{stars}]; 0: пока нет
static func average(list: Array) -> float:
	if list.is_empty():
		return 0.0
	var sum := 0.0
	for r: Dictionary in list:
		sum += float(r.get("stars", 0))
	return sum / list.size()


## плохая средняя: дешевле на 20 %, отличная: дороже на 15 %
static func price_k(avg: float) -> float:
	if avg <= 0.0:
		return 1.0
	return 0.8 if avg < 3.5 else (1.15 if avg > 4.7 else 1.0)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## м по дороге; from и to в studs. INF: по дорогам туда не доехать
static func road(graph: Object, from: Vector3, to: Vector3) -> float:
	var points_: Array = Logic.route(graph, from, Vector3.ZERO, to)
	if points_.size() == 1 and _flat(from, to) * S > ALONE:
		return INF
	var sum := 0.0
	var last := from
	for p: Vector3 in points_:
		sum += _flat(last, p)
		last = p
	return sum * S


## все места, где такси может встать: середина каждой улицы на обеих сторонах, дворы не берём.
## {pos (studs), stop, walk: метры, где машина и где человек, name: место рядом, photo: рядом памятник}. pois: [{pos (studs), name, photo}]
## areas: новые районы, там пассажир ждёт и без точки рядом
static func curbs(graph: Object, pois: Array, areas := []) -> Array:
	var out := []
	for id in range(1, graph.links.size()):
		var l: Dictionary = graph.links[id]
		if l.len < 60.0 or l.flags & (8 + 16):
			continue
		for dir: int in [1, -1]:
			var count: int = graph.lane_count(id, dir)
			if count == 0:
				continue
			var lane: Array = graph.lane_point(id, count * dir, 0.5)
			var name_ := ""
			var best := INF
			var photo := false
			for p: Dictionary in pois:
				var d := _flat(p.pos, lane[0]) * S
				photo = photo or p.photo and d < NAMED
				if d < best:
					best = d
					name_ = p.name
			var area := ""
			for a: Dictionary in areas:
				if lane[0].x * S >= a.box[0] and lane[0].z * S >= a.box[1] and lane[0].x * S <= a.box[2] and lane[0].z * S <= a.box[3]:
					area = a.name
			if best > EMPTY and area == "": # за городом никто не ждёт
				continue
			var right := Vector3(-lane[1].z, 0.0, lane[1].x)
			out.append({pos = lane[0], stop = (lane[0] + right * (l.w / 2.0 - Crew.STOP_IN / S)) * S, walk = (lane[0] + right * (l.w / 2.0 + 9.0)) * S,
				name = name_ if best <= NAMED else (area if area != "" else "Адрес на карте"), photo = photo})
	return out


## заказ рядом с from (studs). Считает дороги, поэтому живёт в другом потоке. avoid: м, кружки миссий
static func make(stops: Array, avoid: Array, from: Vector3, kind: String, seed_: int, goals := []) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var graph := Graph.new()
	var free := stops.filter(func(p: Dictionary) -> bool:
		return not avoid.any(func(m: Vector3) -> bool: return _flat(m, p.stop) < 30.0))
	var near := free.filter(func(p: Dictionary) -> bool:
		var d := _flat(p.pos, from) * S
		return d >= FAR_MIN and d <= FAR_MAX)
	if near.is_empty():
		return {}
	var roll := rng.randf()
	for band: int in ELSE[0 if roll < OFTEN[0] else (1 if roll < OFTEN[1] else 2)]:
		var low: float = RIDES[band][0]
		var high: float = RIDES[band][1]
		for i in 6:
			var a: Dictionary = near[rng.randi() % near.size()]
			var way := road(graph, from, a.pos)
			if way == INF: # игрок во дворе без выезда в данных: меряем по прямой
				way = _flat(from, a.pos) * S
			if way > DRIVE_MAX:
				continue
			var ends := free.filter(func(p: Dictionary) -> bool:
				var d := _flat(p.pos, a.pos) * S
				return d >= low * 0.7 and d <= high * 0.85)
			if kind == "tourists": # им туда, где красиво
				var sights := ends.filter(func(p: Dictionary) -> bool: return p.photo)
				if not sights.is_empty():
					ends = sights
			if not goals.is_empty(): # студентке в институт, а не к киоску
				ends = ends.filter(func(p: Dictionary) -> bool:
					return goals.any(func(g: Dictionary) -> bool: return _flat(g.pos, p.stop) < NEAR_GOAL))
			for k in mini(5, ends.size()):
				var b: Dictionary = ends[rng.randi() % ends.size()]
				var ride := road(graph, a.pos, b.pos)
				if ride >= low and ride <= high:
					var title: String = "Памятник" if kind == "tourists" and b.photo else b.name
					for g: Dictionary in goals:
						if _flat(g.pos, b.stop) < NEAR_GOAL:
							title = g.name
					return {kind = kind, from = a, to = b, ride = ride, way = way, bend = clampf(way / maxf(_flat(from, a.pos) * S, 1.0), 1.0, 2.5), title = title}
	return {} if goals.is_empty() else make(stops, avoid, from, kind, seed_)


# ---------- сборка ----------

func start() -> void:
	Poi.ensure() # вместе с точками новых районов и без тех, что оказались внутри новых стен
	for p: Dictionary in Poi.points:
		if POINTS.has(p.kind):
			_pois.append({pos = p.pos / S, name = p.name if p.name else POINTS[p.kind], photo = p.kind == "photo"})
	var file := "res://assets/districts/districts.json"
	if FileAccess.file_exists(file):
		for d: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(file)):
			_areas.append({name = (d.name as String).get_slice(" (", 0), box = d.box})
	var talks: Variant = JSON.parse_string(FileAccess.get_file_as_string(TALKS)) if FileAccess.file_exists(TALKS) else null
	if talks is Dictionary and talks.get("passengers") is Array:
		_faces = talks.passengers
	var places: Variant = JSON.parse_string(FileAccess.get_file_as_string(GOALS)) if FileAccess.file_exists(GOALS) else null
	if places is Array:
		for p: Dictionary in places:
			if p.get("kind") == "study":
				_study.append({pos = Vector3(p.x, 0.0, p.z), name = str(p.get("uz" if Words.uz else "ru", ""))})
	var player := game.sys("player")
	if player:
		player.died.connect(func() -> void: _broke_off("Поездка сорвана: вы пострадали"))
	var wanted := game.sys("wanted")
	if wanted:
		wanted.busted.connect(func(_n: int) -> void: _broke_off("Поездка сорвана: вас задержали"))
		if wanted.has_signal("crime"): # пассажир видит, что натворил водитель
			wanted.crime.connect(func(kind: String, _at: Vector3) -> void: _alarm(ALARMS.get(kind, "police")))
	var people := game.sys("people")
	if people:
		people.stimulus.connect(_on_people)
	var crew := _crew()
	if crew:
		crew.seated.connect(_on_seated)
		crew.left.connect(_on_left)
		crew.ran_away.connect(_on_ran)
		crew.lost.connect(_on_lost)
		crew.upset.connect(_on_upset)


func _crew() -> Node:
	return game.sys("passengers")


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


# ---------- что видно снаружи ----------

func working() -> bool:
	return state != "off"


## {count, earned, list: [{name, stars, ru, uz, sum}] новые в конце, avg}
func profile() -> Dictionary:
	var save := game.sys("save") if game else null
	var kept: Variant = save.take("rides", {}) if save else {}
	var d: Dictionary = kept if kept is Dictionary else {}
	var list: Array = d.get("list") if d.get("list") is Array else []
	return {count = int(d.get("count", 0)), earned = int(d.get("earned", 0)), list = list, avg = average(list)}


## сколько заплатят за заказ без чаевых и серии; got.k: прибавка клиента
func price(got: Dictionary) -> int:
	var car: Object = _car if _car != null and is_instance_valid(_car) else (_driven() if game else null)
	var class_k := car_k(car.kind) if car else 1.0
	return int(roundf(fare(got.ride, got.kind) * price_k(profile().avg) * class_k * float(got.get("k", 1.0)) / 1000.0)) * 1000


## 0..1: сколько осталось подумать над предложенным заказом
func answer_left() -> float:
	return _answer / (CALL_ANSWER if offer.get("call", false) else ANSWER)


## имя без пояснения: «Мадина, студентка» это «Мадина»
func first_name(got: Dictionary) -> String:
	return name_of(got).get_slice(",", 0)


func _clients() -> Node:
	var clients := game.sys("clients")
	return clients if clients and clients.has_method("level") else null


func _level(who: String) -> int:
	var clients := _clients()
	return clients.level(who) if clients and who != "" else 0


func _face(who: String) -> Dictionary:
	for face: Dictionary in _faces:
		if face.get("id") == who:
			return face
	return {}


func way_now(got: Dictionary) -> float:
	# в поездке следующий заказ меряем от конца этой: оттуда за ним и поедут
	var at: Vector3 = order.to.stop if state in ["drive", "bye"] else game.focus().global_position
	return _flat(at, got.from.stop) * float(got.get("bend", 1.0))


func name_of(got: Dictionary) -> String:
	var n: Variant = got.get("name")
	if n is Dictionary:
		return str(n.get("uz" if Words.uz else "ru", ""))
	return Words.t("Пассажир") if n == null else str(n)


func map_marks() -> Array:
	if state in ["pickup", "board"]:
		return [{icon = "fare", pos = order.from.stop, color = Color(1.0, 0.77, 0.18), name = Words.t("Пассажир")}]
	if state in ["drive", "bye"]:
		var at: Variant = order.to.stop
		if order.kind == "follow":
			at = _crew().target(_id) if _crew() else null
		return [{icon = "fare", pos = at, color = Color(1.0, 0.77, 0.18), name = Words.t("Пассажир")}] if at != null else []
	return []


## карточка заказа для hud.gd: {head, lines, k: сколько осталось 0..1} или {}
func card() -> Dictionary:
	if offer.is_empty():
		return _hail_card() if _hail_near() else {}
	var sum := price(offer)
	var head := _sum_text(sum)
	var title := Words.t(KINDS[offer.kind].title)
	if offer.kind != "follow": # за той машиной расстояние заранее не известно
		head += " · " + Words.far(offer.ride)
		if offer.ride >= FAR_FROM:
			title += " · " + Words.t("Далеко, хорошая цена")
	if offer.get("call", false):
		var level := Words.t(LEVELS.get(_level(offer.who), LEVELS[1]))
		if offer.ride >= FAR_FROM:
			level += " · " + Words.t("Далеко, хорошая цена")
		return {head = head, k = answer_left(), lines = [
			Words.f("Звонит %s", [name_of(offer)]),
			level,
			Words.f("Забрать: %s", [Words.far(offer.get("now", offer.way))]),
			Words.f("Везти: %s, %s", [Words.far(offer.ride), Words.t(offer.title)]),
			Words.f("%s ответить, %s сбросить", [Keys.label("taxi_yes"), Keys.label("taxi_no")])]}
	return {head = head, k = answer_left(), lines = [
		title,
		Words.f("Забрать: %s", [Words.far(offer.get("now", offer.way))]),
		Words.t("Не упусти чужую машину") if offer.kind == "follow" else Words.f("Везти: %s, %s", [Words.far(offer.ride), Words.t(offer.title)]),
		Words.f("%s взять, %s отказаться", [Keys.label("taxi_yes"), Keys.label("taxi_no")])]}


## рядом тот, кто ловит такси, и место для него уже найдено
func _hail_near() -> bool:
	return offer.is_empty() and state == "line" and not _street.is_empty() and _driven() != null \
		and _flat(_driven().global_position, _street.from.stop) < HAIL_SEE


func _hail_card() -> Dictionary:
	var title := Words.t("Ловит такси")
	if _street.who != "":
		title += ": " + name_of(_street)
	return {head = "%s · %s" % [_sum_text(price(_street)), Words.far(_street.ride)], k = 1.0, lines = [
		title,
		Words.f("Забрать: %s", [Words.far(_flat(_driven().global_position, _street.from.stop))]),
		Words.f("Везти: %s, %s", [Words.far(_street.ride), Words.t(_street.title)]),
		Words.f("Остановись рядом: %s посадить, %s не брать", [Keys.label("taxi_yes"), Keys.label("taxi_no")])]}


## «45 000 сум, с чаевыми и серией до 59 000»: сколько можно получить на самом деле
func _sum_text(sum: int) -> String:
	var Economy := preload("res://scripts/game/economy.gd")
	var most := int(roundf(sum * bonus(streak) * (1.0 + TIPS[5]) / 1000.0)) * 1000
	return "%s %s · %s" % [Economy.format_sum(sum), Words.t("сум"), Words.f("до %s", [Economy.format_sum(most)])]


## подписи кнопок телефона: {taxi_yes, taxi_no}; нет подписи: нет кнопки
func buttons() -> Dictionary:
	if not offer.is_empty():
		return {taxi_yes = "ОТВЕТ", taxi_no = "СБРОС"} if offer.get("call", false) else {taxi_yes = "ВЗЯТЬ", taxi_no = "НЕТ"}
	if _hail_near():
		return {taxi_yes = "ВЗЯТЬ", taxi_no = "НЕТ"}
	match state:
		"off":
			return {taxi_yes = "ТАКСИ"} if _why_not() == "" else {}
		"line":
			return {taxi_no = "ХВАТИТ"}
		"pickup", "board", "drive", "bye":
			return {taxi_no = "ОТМЕНА"}
	return {}


# ---------- кнопки ----------

## машина, на которой можно работать: своя или любое такси; null: игрок не за рулём такой
func _driven() -> Object:
	var story := game.sys("story")
	var car: Object = story.driven() if story else null
	return car if car and (car == story.own_car() or car.kind == "taxi") else null


## почему нельзя выйти на линию; "" можно
func _why_not() -> String:
	var story := game.sys("story")
	var player := game.sys("player")
	var jobs := game.sys("jobs")
	var wanted := game.sys("wanted")
	if story == null or story.busy() or player == null or player.hp <= 0:
		return "Сейчас нельзя"
	if jobs and not jobs.job.is_empty():
		return "Сначала закончи доставку"
	if _driven() == null:
		return "Для такси нужна своя машина"
	if _driven().health <= 0.0:
		return "Машина разбита"
	if _on_shift():
		return "На смене такси закрыто"
	if _carrying():
		return "Сначала довези человека"
	if wanted and wanted.stars > 0:
		return "Сначала уйди от полиции"
	return ""


func press_yes() -> void:
	if not offer.is_empty():
		_take()
	elif _hail_near():
		var car := _driven()
		if _flat(car.global_position, _street.from.stop) <= STOP_NEAR and car.linear_velocity.length() <= SLOW:
			_pick_up(game.sys("street_fare"))
		else:
			_toast("Остановись рядом с ним")
	elif state == "off":
		var why := _why_not()
		if why != "":
			_toast(why)
			return
		_to_line()
		_toast("Ты на линии: жди заказ")


func press_no() -> void:
	if not offer.is_empty():
		_clear_offer()
		_rest()
	elif _hail_near():
		_skip = _street.id
		_street = {}
	elif state == "line":
		drop()
		_toast("Работа такси закончена")
	elif state in ["pickup", "board", "drive", "bye"]:
		if _sure > 0.0:
			_cancel("Заказ отменён")
		else:
			_sure = SURE
			_toast("Нажми ещё раз, чтобы отменить заказ")


# ---------- миссия, пока везёшь ----------

## миссия ждёт, пока высадим пассажира
func excusing() -> bool:
	return _pending.is_valid()


## зовёт story.gd. true: сначала прощаемся, миссию начнёт after; false: прощаться не с кем
func excuse(mission: String, after: Callable) -> bool:
	if game.testing:
		return false
	if excusing():
		return true
	if state not in ["pickup", "board", "drive", "bye", "out"]:
		return false
	_pending = after
	_mission = mission
	_clear_offer()
	_next = {}
	if state == "out": # уже выходит: деньги и оценку не теряем
		return true
	var talk := game.sys("ride_talk")
	if state in ["pickup", "board"]: # ещё не везём: звоним, заказ снят без штрафа
		if talk:
			talk.sorry_say("call", "player", false)
		_let_go()
		_excuse = "call"
		_pause = CALL_OFF
		_screen("", null)
	else:
		if talk:
			talk.hush()
		_excuse = "stop"
		_excuse_at = _car.global_position
	state = "sorry"
	return true


func _sorry(dt: float) -> void:
	_pause -= dt
	var talk := game.sys("ride_talk")
	var crew := _crew()
	if _excuse == "stop":
		if _lost(dt):
			return
		if _flat(_car.global_position, _excuse_at) > EXCUSE_AWAY:
			_pending = Callable()
			state = "drive"
			if talk:
				talk.stay()
			return
		if _car.linear_velocity.length() > SLOW:
			_screen(Words.t("Остановись и высади пассажира"), null)
			return
		_screen("", null)
		_cap = EXCUSE_MOST
		var part: String = _mission if talk and talk.has_sorry(_mission) else "any"
		_pause = (talk.sorry_say(part, "player", true) if talk else 0.0) + 0.4
		_excuse = "reply"
		return
	if _excuse != "call":
		_cap -= dt
		if _cap <= 0.0:
			_excuse_done()
			return
	if _pause > 0.0:
		return
	match _excuse:
		"call":
			_excuse_done()
		"reply":
			var who := str(order.get("who", ""))
			var name_ := first_name(order)
			if talk and talk.talking():
				who = talk.rider_id()
				name_ = talk.rider_name()
			_pause = (talk.sorry_say(who if talk.has_reply(who) else "other", name_, false) if talk else 0.0) + 0.4
			_excuse = "leave"
		"leave":
			_pay_part()
			if crew and _id > 0:
				crew.leave(_id, Crew.roadside(_car.global_position).pos, true)
			else:
				_id = 0
			_excuse = "out"
		"out":
			if _id == 0:
				_protect(null)
				_pause = (talk.sorry_say("bye", "player", false) if talk else 0.0) + 0.4
				_excuse = "bye"
		"bye":
			_excuse_done()


## плата за пройденную часть пути: без оценки, чаевых и серии
func _pay_part() -> void:
	var share := 0.0
	if order.kind == "follow":
		share = _driven_m / maxf(order.ride, 1.0)
	elif _trip > 0.0:
		share = 1.0 - _flat(_car.global_position, order.to.stop) / _trip
	var sum := int(roundf(price(order) * clampf(share, 0.0, 1.0) / 1000.0)) * 1000
	var economy := game.sys("economy")
	if sum <= 0 or economy == null:
		return
	economy.add(sum, "taxi")
	var save := game.sys("save")
	if save:
		save.flush()
	var hud := game.sys("hud")
	if hud:
		hud.title("+%s %s" % [preload("res://scripts/game/economy.gd").format_sum(sum), Words.t("сум")], RESULT_FOR)


## всё убрать и начать миссию
func _excuse_done() -> void:
	if not _pending.is_valid():
		return
	var go := _pending
	drop()
	go.call()


# ---------- переходы ----------

func _rest() -> void:
	_wait = randf_range(WAIT[0], WAIT[1])


func _to_line() -> void:
	_pending = Callable()
	state = "line"
	order = {}
	_next = {}
	_away = 0.0
	_rest()
	_screen("", null)


## предложение снято: звонок замолкает
func _clear_offer() -> void:
	if offer.get("call", false):
		var phone := game.sys("phone")
		if phone:
			phone.hush("phone_ring")
	offer = {}


func _take() -> void:
	var got := offer
	if state == "line" and _driven() == null: # из телефона пешком: заказ ждёт, пока сядет
		_toast("Сядь в такси, чтобы принять")
		return
	_clear_offer()
	if got.get("call", false):
		var talk := game.sys("ride_talk")
		if talk and talk.has_method("phone_call"):
			talk.phone_call(got.who)
	if state == "line":
		_begin(got)
	else:
		_next = got
		_toast("Следующий заказ взят")


func _begin(got: Dictionary) -> void:
	order = got
	_next = {}
	_id = 0
	_call_in = 0.0
	if _driven():
		_car = _driven()
	_away = 0.0
	_sure = 0.0
	_fear = ""
	_ran_over = false
	_protect(_car)
	state = "pickup"
	_left = way_now(order) / PACE + PATIENCE


func _start_ride() -> void:
	state = "drive"
	_left = time_for(order.ride, order.kind)
	_hits = 0
	_people = 0
	_sick = 0
	_verdict = ""
	_late = false
	_hit_ago = HIT_GAP
	_said = {}
	_short = 0.0
	_driven_m = 0.0
	_trip = _flat(_car.global_position, order.to.stop) if _car != null and is_instance_valid(_car) else 0.0
	_parted = false
	_wait = 0.0
	_listen(_car)
	_say("hello")
	var phone := game.sys("phone")
	if phone:
		phone.message(Words.f("Везём: %s", [name_of(order)]))


## пассажир в этой машине: её удары идут в оценку; null: поездка кончилась
func _listen(car: Object) -> void:
	if _rode != null and is_instance_valid(_rode) and _rode.crashed.is_connected(_on_crash):
		_rode.crashed.disconnect(_on_crash)
	_rode = car
	if car:
		car.crashed.connect(_on_crash)


## машину заказа до конца заказа не разбить в ноль; null: заказ кончился
func _protect(car: Object) -> void:
	if _shield != null and is_instance_valid(_shield) and _shield != car:
		_shield.set("least_health", 0.0)
	_shield = car if car != null and is_instance_valid(car) else null
	if _shield:
		_shield.set("least_health", LEAST_HEALTH)


func _arrived() -> void:
	state = "out"
	_left = OUT_FOR
	_ran = false
	_listen(null)
	_protect(null)
	if _verdict != "fail" and not _parted: # после своего «пока» второй раз не прощается
		_say("bad" if rating() < 4 else "thanks") # как оценит, так и прощается
	_screen("Пассажир выходит", null)
	var crew := _crew()
	if crew and _id > 0:
		crew.leave(_id, order.to.walk)
	else:
		_left = 0.0


## пассажир вышел: деньги, оценка и рейтинг
func _result() -> void:
	if str(order.get("who", "")) != "" and _id > 0:
		_dropped[_id] = str(order.who)
	_id = 0
	state = "done"
	_left = RESULT_FOR
	if _pending.is_valid(): # ждёт миссия: деньги и оценка ниже уже посчитаны
		_excuse_done.call_deferred()
	var hud := game.sys("hud")
	var clean := _hits == 0 and _people == 0
	if _verdict == "scared": # деньги и оценка уже посчитаны в _flee
		clean = false
	elif _ran:
		if hud:
			hud.title("Пассажир убежал, не заплатив", RESULT_FOR)
	elif _verdict == "fail":
		if hud:
			hud.title("Упустили", RESULT_FOR, Words.t("Без оплаты"))
	else:
		var verdict_ := _talked()
		var got := rating()
		var sum := int(roundf(price(order) * bonus(streak if clean else 0) * (1.0 + TIPS.get(got, 0.0)) / 1000.0)) * 1000
		_record(got, sum, verdict_)
		var economy := game.sys("economy")
		if economy:
			economy.add(sum, "taxi")
			economy.rate(points(got))
			var save := game.sys("save")
			if save:
				save.flush()
		if hud:
			var note := Words.f("Оценка %d из 5", [got])
			if TIPS.has(got):
				var part := int(roundf(TIPS[got] * 100.0))
				note += ", " + (Words.f("чаевые %d %%", [part]) if part > 0 else Words.f("удержано %d %%", [-part]))
			if clean and bonus(streak) > 1.0:
				note += ", " + Words.f("серия x%s", [_times(streak)])
			hud.toast("+%s %s · %s" % [preload("res://scripts/game/economy.gd").format_sum(sum), Words.t("сум"), note], 4.0)
		_remember(got, str(verdict_.get("reason", "")))
	if not clean:
		streak = 0
	elif not _ran and _verdict != "fail":
		streak += 1
	_screen("", null)


## память о клиенте: сердца, уровень, подарок
func _remember(got: int, reason: String) -> void:
	var who := str(order.get("who", ""))
	var clients := _clients()
	if clients == null or who == "":
		return
	var res: Dictionary = clients.ride_done(who, got, reason, int(order.get("model", 0)))
	var phone := game.sys("phone")
	var name_ := first_name(order)
	var lines := []
	if res.get("lost", false):
		lines.append(Words.f("%s больше не позвонит", [name_]))
	elif res.get("up", false):
		var said: String = {1: "%s сохранил твой номер", 2: "%s теперь постоянный клиент: платит на 15 %% больше",
			3: "%s теперь друг: платит на 30 %% больше"}.get(int(res.get("level", 0)), "")
		if int(res.get("level", 0)) == 1 and Sounds.sex(int(order.get("model", 0))) == "f":
			said = "%s сохранила твой номер"
		if said != "":
			lines.append(Words.f(said, [name_]))
	var gift := int(res.get("gift", 0))
	var economy := game.sys("economy")
	if gift > 0 and economy:
		economy.add(gift, "taxi")
		lines.append(Words.f("Подарок от %s: %s сум", [name_ if Words.uz else str(FROM.get(who, name_)),
			preload("res://scripts/game/economy.gd").format_sum(gift)]))
	if phone:
		for line: String in lines:
			phone.message(line)


## оценка и отзыв из разговора с пассажиром; {}: разговора не было
func _talked() -> Dictionary:
	var talk := game.sys("ride_talk")
	var said: Variant = talk.result() if talk and talk.has_method("result") else null
	return said if said is Dictionary else {}


## в профиль и сообщением в телефон
func _record(got: int, sum: int, said: Dictionary) -> void:
	var comment: Array = said.comment if said.get("comment") is Array and said.comment.size() == 2 else ["", ""]
	var who := str(said.get("name", "")) if said.get("name") is String else ""
	if who == "":
		who = name_of(order)
	var was := profile()
	var list: Array = was.list.duplicate()
	list.append({name = who, stars = got, ru = str(comment[0]), uz = str(comment[1]), sum = sum})
	if list.size() > RATED:
		list = list.slice(list.size() - RATED)
	var save := game.sys("save")
	if save:
		save.store("rides", {count = was.count + 1, earned = was.earned + sum, list = list})
	var phone := game.sys("phone")
	if phone:
		var text := "%s: %s" % [who, Words.f("Оценка %d из 5", [got])]
		var words_ := str(comment[1 if Words.uz else 0])
		phone.message(text + (". " + words_ if words_ != "" else "")) # деньги уже в строке итога


## заказ сорвался, но игрок ещё на линии
func _cancel(why: String) -> void:
	if state in ["drive", "bye"]:
		_say("cancel")
	_let_go()
	_to_line()
	_toast(why)


## человека отпускаем, где бы он ни был: ждёт, садится, едет
func _let_go() -> void:
	_listen(null)
	_protect(null)
	var crew := _crew()
	var id := _id
	_id = 0
	if crew and id > 0:
		crew.cancel(id)
	if state in ["drive", "bye"]:
		streak = 0


## убрать всё и уйти с линии
func drop() -> void:
	_pending = Callable()
	_fear = ""
	if state == "off":
		_clear_offer()
		return
	_let_go()
	_clear_offer()
	order = {}
	_next = {}
	_car = null
	state = "off"
	_screen("", null)
	var hud := game.sys("hud")
	if hud:
		hud.info("")


# ---------- что случилось в поездке ----------

func _stars() -> int:
	return maxi(1, stars(_hits, _late, _people, order.kind) - _sick)


## одна оценка: её видит игрок и её же ставит пассажир
func rating() -> int:
	return clampi(int(_talked().get("stars", _stars())) - _sick, 1, 5)


## арест, смерть: заказ не пропадает молча
func _broke_off(why: String) -> void:
	var had := state in ["pickup", "board", "drive", "bye"]
	drop()
	if had:
		_toast(why)


## пассажир увидел беду: кричит и требует остановить
func _alarm(reason: String) -> void:
	if state not in ["drive", "bye"] or _fear != "" or _id <= 0:
		return
	_fear = reason
	_say.call_deferred(reason)
	var talk := game.sys("ride_talk")
	if talk:
		talk.hush.call_deferred() # разговор про внука кончился


## остановились: напуганный выходит. Из дыма платит за то, что проехали, от милиции и крови не платит
func _flee() -> void:
	var smoke := _fear == "smoke"
	var got := 2 if smoke else 1
	if smoke:
		_pay_part()
	else:
		var hud := game.sys("hud")
		if hud:
			hud.title("Пассажир вышел и не заплатил", RESULT_FOR)
	_record(got, 0, {})
	_remember(got, "" if smoke else "rude")
	var economy := game.sys("economy")
	if economy:
		economy.rate(points(got))
	streak = 0
	_verdict = "scared"
	state = "out"
	_left = OUT_FOR
	_ran = false
	_listen(null)
	_protect(null)
	_screen("", null)
	var crew := _crew()
	crew.leave(_id, Crew.roadside(_car.global_position).pos, true)


func _on_shift() -> bool:
	var work := game.sys("work")
	return work != null and work.has_method("on_shift") and work.on_shift()


func _carrying() -> bool:
	var life := game.sys("life")
	return life != null and life.has_method("carrying") and life.carrying()


func _on_crash(_who: Object, _other: Object, _zone: String, dv: float) -> void:
	if state != "drive" or dv < HIT_FROM or _hit_ago < HIT_GAP:
		return
	_hit_ago = 0.0
	_hits += 1
	_say("hit", true)


func _on_people(kind: String, _pos: Vector3, data: Dictionary) -> void:
	if data.get("source", {}).get("kind") != "player" or kind not in ["hit", "carHit"]:
		return
	var victim: int = data.get("victim", {}).get("id", 0)
	if _dropped.has(victim): # сбил того, кого довёз: больше не позвонит
		var clients := _clients()
		if clients:
			clients.hurt(_dropped[victim])
		_dropped.erase(victim)
	if kind != "carHit":
		return
	if state in ["pickup", "board"] and victim == _id and _id > 0:
		_ran_over = true
	elif state == "drive":
		_people += 1
		_alarm("person")


func _on_seated(id: int) -> void:
	if state == "board" and id == _id:
		_start_ride()


func _on_left(id: int) -> void:
	if state == "out" and id == _id:
		_result()
	elif state == "sorry" and id == _id:
		_id = 0


func _on_ran(id: int) -> void:
	if state == "out" and id == _id:
		_ran = true
		_result()
	elif state == "sorry" and id == _id:
		_id = 0


## сбили, испугался и убежал или пропал вместе с машиной
func _on_lost(id: int) -> void:
	if id == _id and _id > 0:
		_id = 0
		if _pending.is_valid():
			_excuse_done()
		elif _ran_over:
			_record(1, 0, {})
			_remember(1, "rude")
			var economy := game.sys("economy")
			if economy:
				economy.rate(points(1))
			streak = 0
			_cancel("Вы сбили пассажира")
		else:
			_cancel("Пассажир ушёл")


func _on_upset(id: int) -> void:
	if state == "drive" and id == _id:
		_sick += 1


## again: можно повторять в одной поездке
func _say(reason: String, again := false) -> void:
	var crew := _crew()
	if crew and _id > 0 and (again or not _said.has(reason)):
		_said[reason] = true
		crew.say(_id, reason)


# ---------- экран ----------

func _toast(text: String) -> void:
	var hud := game.sys("hud")
	if hud:
		hud.toast(Words.t(text))


## цель и метка; в миссии они уже чужие
func _screen(text: String, at: Variant) -> void:
	var hud := game.sys("hud")
	var story := game.sys("story")
	if hud and not (story and story.busy()):
		hud.goal(text)
		hud.marker(at)


func _times(rides: int) -> String:
	return str(bonus(rides)).trim_suffix(".0").replace(".", ",")


func _info() -> String:
	match state:
		"line":
			if _driven() and _driven().health <= 0.0:
				return Words.t("Почини машину: заказов не будет")
			return Words.t("Такси: жду заказ") if _driven() else Words.t("Такси: сядь в свою машину")
		"pickup":
			return Words.f("Пассажир ждёт %s", [_clock_text(_left)])
		"drive", "bye":
			var text := Words.f("Оценка %d", [rating()])
			if order.kind != "follow":
				text += " · " + (Words.t("опаздываем") if _late else _clock_text(_left))
			return text + (" · x" + _times(streak) if streak > 0 and _hits + _people == 0 else "")
	return ""


static func _clock_text(sec: float) -> String:
	var n := maxi(0, int(ceilf(sec)))
	return "%d:%02d" % [n / 60, n % 60]


# ---------- ход ----------

func _physics_process(dt: float) -> void:
	if game == null or not game.is_ready:
		return
	var work := game.sys("work")
	if work and (work.busy() or _on_shift()) and state in ["off", "line"]: # на смене заказы не приходят
		if not offer.is_empty():
			_clear_offer()
		if state == "line" and _on_shift():
			drop()
		return
	var state_ := game.sys("state")
	var enter := game.sys("enter")
	if state_ and state_.playing() and enter and enter.car_of_player():
		if Keys.take("accept"): # одна кнопка с миссией: enter.gd сначала отдаёт её приглашению
			press_yes()
		elif Input.is_action_just_pressed("taxi_no"):
			press_no()
	_hail(dt)
	if state != "off":
		step(dt)
	else: # не на линии тихо
		_clear_offer()


## пассажир с улицы: место считаем заранее, садится по кнопке согласия, когда остановились рядом
func _hail(dt: float) -> void:
	_hail_wait -= dt
	var street := game.sys("street_fare")
	var got: Dictionary = street.waiting() if state == "line" and street and street.has_method("waiting") else {}
	var id: int = got.get("id", 0)
	_hailing = id != 0 and id != _skip and _why_not() == ""
	if not _hailing:
		_street = {}
		return
	if _street.get("id", 0) != id:
		_street = {}
		if _task < 0 and _hail_wait <= 0.0:
			_search_for(got)


func _search_for(got: Dictionary) -> void:
	_street_for = got.id
	_hail_wait = 2.0
	var stop: Vector3 = got.stop
	var spot: Vector3 = got.spot
	var from := spot / S
	var marks: Array = game.sys("story").map_marks().map(func(m: Dictionary) -> Vector3: return m.pos)
	var seed_ := randi()
	_task = WorkerThreadPool.add_task(func() -> void:
		var graph := Graph.new()
		if _stops.is_empty():
			_stops = curbs(graph, _pois, _areas)
		_found = make(_stops, marks, from, "simple", seed_)
		if not _found.is_empty(): # везти от того места, где он стоит
			var ride := road(graph, stop / S, _found.to.pos)
			if ride != INF:
				_found.ride = ride
			_found.merge({from = {stop = stop, walk = spot}, way = 0.0, bend = 1.0}, true))


## место для уличного найдено: запоминаем, карточка появится сама
func _street_ready(id: int) -> void:
	var street := game.sys("street_fare")
	var got: Dictionary = street.waiting() if street and street.has_method("waiting") else {}
	if _found.is_empty() or got.get("id", 0) != id:
		return
	var who := str(got.get("who", ""))
	_street = _found
	_street.merge({id = id, who = who, model = int(got.model), street = true, k = HAIL_TIP}, true)
	var face := _face(who)
	if face.is_empty(): # прохожий: тот же человек, которым его потом узнает разговор
		var n: Variant = game.sys("people").get_npc(id)
		if n:
			face = RideTalk.persona(_faces, n.model, n.stat)
			_street.who = str(face.get("id", ""))
	if not face.is_empty():
		_street.name = face.get("name")
		var clients := _clients()
		if clients:
			_street.k = HAIL_TIP * clients.price_k(_street.who)
		var crew := _crew()
		if crew:
			crew.name_ride(id, first_name(_street))


func _pick_up(street: Node) -> void:
	var got: Dictionary = street.take() # раньше смены state: иначе он уберёт человека сам
	if got.is_empty():
		return
	var ride := _street
	_street = {}
	_hailing = false
	_begin(ride)
	_id = got.id
	var crew := _crew()
	if crew == null:
		_start_ride()
		return
	if _level(ride.who) > 0:
		crew.befriend(_id)
	state = "board"
	_left = BOARD_FOR
	_screen(Words.t("Подожди, пассажир садится"), order.from.stop)
	if not crew.board(_id, _car):
		_cancel("В машине нет места")


## кто из клиентов сейчас хочет позвонить; "" никто или ещё рано пробовать
func _due() -> String:
	var clients := game.sys("clients")
	return str(clients.due()) if _call_wait <= 0.0 and clients and clients.has_method("due") else ""


func step(dt: float) -> void:
	var story := game.sys("story")
	if story and story.busy():
		drop()
		return
	_sure = maxf(0.0, _sure - dt)
	_call_wait -= dt
	_hit_ago += dt
	_left -= dt
	_offer(dt)
	match state:
		"pickup": _pickup()
		"board": _board()
		"drive": _drive(dt)
		"bye": _bye(dt)
		"sorry": _sorry(dt)
		"out":
			if _left <= 0.0: # так и не вышел: считаем, что вышел
				_result()
		"done":
			if _left <= 0.0:
				if _next.is_empty():
					_to_line()
				else:
					_begin(_next)
	var hud := game.sys("hud")
	if hud and state != "off":
		hud.info(_info())


## ищем и предлагаем заказ: на линии или под конец поездки
func _offer(dt: float) -> void:
	if not offer.is_empty():
		_answer -= dt
		if _answer <= 0.0:
			if offer.get("call", false):
				var phone := game.sys("phone")
				if phone:
					phone.message(Words.f("Пропущенный звонок: %s", [first_name(offer)]))
			_clear_offer()
			_rest()
			return
		if offer.get("call", false):
			_ring_in -= dt
			if _ring_in <= 0.0:
				_ring_in = RING_EVERY
				var phone := game.sys("phone")
				if phone:
					phone.sound("phone_ring")
		_fresh -= dt
		if _fresh <= 0.0:
			_fresh = 1.0
			offer.now = way_now(offer)
			if offer.now > GONE:
				_clear_offer()
				_rest()
				_toast("Заказ взял другой водитель")
		return
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		if _street_for != 0:
			_street_ready(_street_for)
			_street_for = 0
			return
		if _calling != "":
			_call(_calling)
			return
		if _found.is_empty() or state == "line" and _flat(game.focus().global_position, _found.from.stop) > DRIVE_MAX:
			_wait = 2.0 # рядом ничего или искали с прежнего места: спросим с другого места
		elif _can_offer() and _next.is_empty():
			offer = _found
			_dress(offer)
			offer.now = way_now(offer)
			_fresh = 1.0
			_answer = ANSWER
			_ring()
		return
	if _hailing or not _can_offer() or not _next.is_empty():
		return
	var who := _due() if state == "line" else ""
	if who == "":
		_wait -= dt
		if _wait > 0.0:
			return
	var from: Vector3 = (order.to.stop if state in ["drive", "bye"] else game.focus().global_position) / S
	var marks: Array = game.sys("story").map_marks().map(func(m: Dictionary) -> Vector3: return m.pos)
	var crew := _crew()
	var economy := game.sys("economy")
	var level: int = economy.level() if economy else 1
	var kind := pick_kind(level, randf(), crew != null)
	if kind == "simple" and profile().avg > 4.7: # отличному таксисту особые заказы чаще
		kind = pick_kind(level, randf(), crew != null)
	if _simple:
		_simple = false
		kind = "simple"
	var seed_ := randi()
	_calling = who
	if who != "":
		kind = "simple"
	else:
		_rest()
	_who_next = who if who != "" else _pick_face(kind)
	var goals := _study if _who_next == "student" else []
	_task = WorkerThreadPool.add_task(func() -> void:
		if _stops.is_empty():
			_stops = curbs(Graph.new(), _pois, _areas)
		_found = make(_stops, marks, from, kind, seed_, goals))


## место для клиента нашлось: телефон звонит
func _call(who: String) -> void:
	_calling = ""
	var clients := _clients()
	var face := _face(who)
	if _found.is_empty() or clients == null or face.is_empty() or not _can_offer() or state != "line" \
			or _flat(game.focus().global_position, _found.from.stop) > DRIVE_MAX:
		_call_wait = CALL_RETRY
		return
	offer = _found
	offer.merge({who = who, call = true, name = face.get("name"), model = clients.look(who), k = clients.price_k(who)}, true)
	if offer.model <= 0 and not face.get("models", []).is_empty():
		offer.model = int(face.models.pick_random())
	offer.now = way_now(offer)
	_fresh = 1.0
	_answer = CALL_ANSWER
	_ring_in = 0.0
	clients.called(who)


## имя и внешность пассажира из ride_talks.json: по модели ride_talk узнаёт, кто сел
func _dress(got: Dictionary) -> void:
	var face := _face(_who_next)
	var clients := _clients()
	var models: Array = face.get("models", [])
	if models.is_empty():
		return
	got.who = str(face.get("id", ""))
	got.name = face.get("name")
	got.model = int(models.pick_random())
	if clients: # знакомый приходит с тем же лицом
		if clients.look(got.who) > 0:
			got.model = clients.look(got.who)
		got.k = clients.price_k(got.who)


## кто сядет в этот заказ: решаем до поиска, чтобы место подошло человеку
func _pick_face(kind: String) -> String:
	if kind not in ["simple", "hurry"] or _faces.is_empty():
		return ""
	var clients := _clients()
	var list := []
	for f: Dictionary in _faces: # кого ещё не возил, вдвое чаще
		list.append(str(f.get("id", "")))
		if clients and clients.rides(str(f.get("id", ""))) == 0:
			list.append(str(f.get("id", "")))
	return list.pick_random()


func _ring() -> void:
	var phone := game.sys("phone")
	if phone == null:
		return
	phone.sound("phone") # карточка на экране говорит сама, строка не нужна


## обычный заказ сразу (объявление Нилуфар по радио). false: не на линии или заказ брать нельзя
func rush() -> bool:
	if state != "line" or not offer.is_empty() or not _can_offer():
		return false
	_simple = true
	_wait = 0.0
	return true


func _can_offer() -> bool:
	if _driven() == null or _driven().health <= 0.0: # на разбитой новый заказ сорвался бы сразу
		return false
	if _carrying() or _on_shift():
		return false
	if state == "line":
		var wanted := game.sys("wanted")
		return wanted == null or wanted.stars == 0
	# «за той машиной» кончается неизвестно где
	return state in ["drive", "bye"] and order.kind != "follow" and _flat(game.focus().global_position, order.to.stop) < NEXT_FROM


## машина заказа на месте и игрок за рулём
func _in_car() -> bool:
	return _car != null and is_instance_valid(_car) and _driven() == _car


## вышел или разбил: true, если заказа больше нет или надо ждать игрока
func _lost(dt: float) -> bool:
	# разбитая машина заказ не снимает: пропадает он, только если машины нет или игрок ушёл
	if _car == null or not is_instance_valid(_car):
		_cancel("Машина разбита")
		return true
	if _in_car():
		_away = 0.0
		return false
	_away += dt
	if _away > LEFT_FOR:
		_cancel("Пассажир не дождался")
	else:
		_screen(Words.t("Вернись в машину"), _car.global_position)
	return true


func _pickup() -> void:
	if _driven() and _driven() != _car: # пересел на другую свою
		_car = _driven()
		_protect(_car)
	if _left <= 0.0:
		_cancel("Пассажир не дождался")
		return
	if _lost(get_physics_process_delta_time()):
		return
	var far := _flat(_car.global_position, order.from.stop)
	var crew := _crew()
	_call_in -= get_physics_process_delta_time()
	if _id == 0 and crew and far < SEE and _call_in <= 0.0:
		_call_in = 1.0
		_id = crew.call_at(order.from.walk, order.kind, order.get("model", 0))
		if _id > 0: # он сам нашёл край дороги: метка на полосе напротив него
			var n: Variant = game.sys("people").get_npc(_id)
			if not order.has("name") and n:
				order.name = str(PersonMesh.data(n.model).name).get_slice(" ", 0)
			crew.name_ride(_id, first_name(order))
			if _level(str(order.get("who", ""))) > 0:
				crew.befriend(_id)
			order.from = {stop = crew.stop_at(_id), walk = crew.spot(_id)}
			far = _flat(_car.global_position, order.from.stop)
	_screen(Words.t("Забери пассажира и остановись рядом"), order.from.stop)
	if far > STOP_NEAR or _car.linear_velocity.length() > SLOW:
		return
	if crew == null: # человека показать некому, работа идёт
		_start_ride()
	elif _id == 0:
		_cancel("Пассажир ушёл")
	else:
		state = "board"
		_left = BOARD_FOR
		_screen(Words.t("Подожди, пассажир садится"), order.from.stop)
		if not crew.board(_id, _car):
			_cancel("В машине нет места")


func _board() -> void:
	if _lost(get_physics_process_delta_time()):
		return
	_screen(Words.t("Подожди, пассажир садится"), order.from.stop)
	var crew := _crew()
	if crew and crew.shaken(_id):
		_left = maxf(_left, BOARD_FOR)
	if _left <= 0.0 or _flat(_car.global_position, order.from.stop) > BOARD_AWAY:
		_cancel("Пассажир не сел")


func _drive(dt: float) -> void:
	if _lost(dt):
		return
	var speed: float = _car.linear_velocity.length()
	_driven_m += speed * dt
	var wanted := game.sys("wanted")
	if wanted and wanted.stars > 0:
		_alarm("police")
	elif _car.health <= Car.BLACK_FROM:
		_alarm("smoke")
	if _fear != "":
		_screen(Words.t("Остановись: пассажир хочет выйти"), null)
		if speed <= SLOW:
			_flee()
		return
	if speed > FAST:
		_say("fast")
	if order.kind == "follow":
		_shadow(speed)
		return
	if _left <= 0.0 and not _late:
		_late = true
		_say("late")
	var far := _flat(_car.global_position, order.to.stop)
	_screen(Words.f("Отвези пассажира: %s", [Words.t(order.title)]), order.to.stop)
	if far < 120.0:
		_say("near")
	if far < HERE:
		_say("here_stop")
	if speed > SLOW or far > CLOSER:
		_short = 0.0
		return
	if far > DROP_NEAR:
		_screen(Words.f("Подъезжай ближе, осталось %d м", [ceili(far - DROP_NEAR)]), order.to.stop)
		_short += dt
		if _short < STUCK_FOR:
			return
	_say_bye()


## машина на месте: сначала прощаемся, потом выходит
func _say_bye() -> void:
	_short = 0.0
	var talk := game.sys("ride_talk")
	_parted = talk != null and talk.has_method("farewell") and talk.farewell()
	if not _parted:
		_arrived()
		return
	state = "bye"
	_bye_left = BYE_FOR
	_bye_at = _car.global_position


func _bye(dt: float) -> void:
	if _lost(dt):
		return
	var talk := game.sys("ride_talk")
	if _flat(_car.global_position, _bye_at) > BYE_AWAY: # поехал дальше: прощание потом начнётся снова
		state = "drive"
		_parted = false
		talk.stay()
		return
	_screen(Words.t("Пассажир выходит"), null)
	_bye_left -= dt
	if _bye_left <= 0.0 or not talk.parting():
		_arrived()


## «за той машиной»: цель движется, конец поездки объявляет passengers.gd
func _shadow(speed: float) -> void:
	var crew := _crew()
	if _verdict == "":
		_verdict = crew.verdict(_id) if crew else "done"
		var at: Variant = crew.target(_id) if crew else null
		_screen(Words.t("Езжай за той машиной"), at)
		return
	_screen(Words.t("Остановись и высади пассажира"), null)
	if speed <= SLOW:
		order.to = {stop = _car.global_position, walk = _car.global_position}
		_arrived()

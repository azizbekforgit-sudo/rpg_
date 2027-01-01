extends Node
## Постоянные клиенты такси (план 12, пункты 15 и 16): кого возил, сколько у него сердец и когда он звонит.
## id это id пассажира из ride_talks.json. В сохранении ключ clients: {id: {rides, love, model, gift}}.
## Звонок показывает taxi.gd: спрашивает due() и, показав, зовёт called(id).

const FILE := "res://assets/data/ride_talks.json"
# ===== что можно крутить =====
const LEVELS := [1, 3, 6] ## с стольких сердец уровень 1, 2, 3
const MOST := 6 ## сердец не больше
const PRICE := [1.0, 1.0, 1.15, 1.3] ## множитель платы по уровню
const GIFT := 100000 ## сум: подарок друга, один раз за всю игру
const FIRST_IN := 120.0 ## с свободной езды до первого звонка
const NEXT_IN := [240.0, 420.0] ## с до следующего
const SAME_GAP := 900.0 ## с: один и тот же не чаще
const ALONE_GAP := 480.0 ## с: то же, если знакомый один
const NIGHT_TILL := 6.0 ## ч: с полуночи до этого часа звонят только NIGHT
const NIGHT := ["worker", "doctor", "musician"]
# ==============================

var game: Game
var _faces := {} ## id -> {ru, uz}
var _memory := {} ## если службы save нет
var _wait := FIRST_IN
var _due := ""
var _clock := 0.0
var _last := {} ## id -> когда звонил


func start() -> void:
	var got: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE)) if FileAccess.file_exists(FILE) else null
	if got is Dictionary and got.get("passengers") is Array:
		for p: Dictionary in got.passengers:
			_faces[str(p.id)] = p.name


# ---------- чистые функции ----------

static func level_of(love: int) -> int:
	return LEVELS.filter(func(n: int) -> bool: return love >= n).size()


## сердца после поездки
static func love_after(love: int, stars: int, reason: String) -> int:
	if reason == "rude" or stars <= 2:
		return 0
	return clampi(love + (1 if stars >= 5 else (-1 if stars == 3 else 0)), 0, MOST)


## из файла приходят дробные числа и что угодно: берём только целые записи
static func clean(raw: Variant) -> Dictionary:
	var out := {}
	if not raw is Dictionary:
		return out
	for id: Variant in raw:
		var e: Variant = raw[id]
		if not id is String or not e is Dictionary:
			continue
		var nums := ["rides", "love", "model"].all(func(k: String) -> bool: return e.get(k) is int or e.get(k) is float)
		if nums:
			out[id] = {rides = maxi(0, int(e.rides)), love = clampi(int(e.love), 0, MOST), model = maxi(0, int(e.model)), gift = e.get("gift") == true}
	return out


## игрок за рулём своей машины или такси, без миссии, розыска и курьерского заказа. Нужно и street_fare
static func free_driving(from: Game) -> bool:
	var state := from.sys("state")
	var story := from.sys("story")
	var player := from.sys("player")
	var wanted := from.sys("wanted")
	var jobs := from.sys("jobs")
	if state and not state.playing() or story == null or story.busy() or player == null or player.hp <= 0:
		return false
	if wanted and wanted.stars > 0 or jobs and not jobs.job.is_empty():
		return false
	var car: Object = story.driven()
	return car != null and (car == story.own_car() or car.kind == "taxi")


# ---------- что видно снаружи ----------

func level(id: String) -> int:
	return level_of(_all().get(id, {}).get("love", 0))


func rides(id: String) -> int:
	return _all().get(id, {}).get("rides", 0)


func look(id: String) -> int:
	return _all().get(id, {}).get("model", 0)


func price_k(id: String) -> float:
	return PRICE[level(id)]


## [{id, name: {ru, uz}, rides, love, level}]: знакомые, самые близкие первыми
func known() -> Array:
	var out := []
	var all := _all()
	for id: String in all:
		var e: Dictionary = all[id]
		if level_of(e.love) >= 1 and _faces.has(id):
			out.append({id = id, name = _faces[id], rides = e.rides, love = e.love, level = level_of(e.love)})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.love > b.love or a.love == b.love and a.rides > b.rides)
	return out


## поездка с пассажиром кончилась. {level, up, lost: больше не позвонит, gift: сум}
func ride_done(id: String, stars: int, reason: String, model: int) -> Dictionary:
	if id == "":
		return {level = 0, up = false, lost = false, gift = 0}
	var all := _all()
	var e: Dictionary = all.get(id, {rides = 0, love = 0, model = 0, gift = false})
	var was := level_of(e.love)
	e.love = love_after(e.love, stars, reason)
	e.rides += 1
	if e.model == 0:
		e.model = maxi(0, model)
	var now := level_of(e.love)
	var gift := 0
	if now == 3 and not e.gift:
		e.gift = true
		gift = GIFT
	all[id] = e
	_keep(all)
	if now == 0 and _due == id:
		_due = ""
	return {level = now, up = now > was, lost = was > 0 and now == 0, gift = gift}


## клиента сбили: обиделся, больше не звонит
func hurt(id: String) -> void:
	var all := _all()
	if not all.has(id):
		return
	all[id].love = 0
	_keep(all)
	if _due == id:
		_due = ""


## кому пора звонить; "" никому. Ничего не меняет
func due() -> String:
	return _due if _due != "" and _may(_due) else ""


## звонок показан, отсчёт заново
func called(id: String) -> void:
	_last[id] = _clock
	_due = ""
	_wait = randf_range(NEXT_IN[0], NEXT_IN[1])


# ---------- ход ----------

func _physics_process(dt: float) -> void:
	if game == null or not game.is_ready:
		return
	_clock += dt
	if _due != "":
		if not _may(_due): # наступила ночь или он больше не знакомый
			_due = ""
		return
	var taxi := game.sys("taxi")
	if taxi and taxi.state not in ["off", "line"] or not free_driving(game):
		return
	var list := known()
	if list.is_empty():
		_wait = FIRST_IN
		return
	_wait -= dt
	if _wait <= 0.0:
		_due = _pick(list)


## кто звонит: чем ближе, тем чаще (вес равен уровню); "" пока некому
func _pick(list: Array) -> String:
	var gap := ALONE_GAP if list.size() == 1 else SAME_GAP
	var fit := []
	for c: Dictionary in list:
		if _may(c.id) and _clock - float(_last.get(c.id, -INF)) >= gap:
			for i in c.level:
				fit.append(c.id)
	return "" if fit.is_empty() else str(fit.pick_random())


func _may(id: String) -> bool:
	if level(id) == 0:
		return false
	var people := game.sys("people") if game else null
	return people == null or people.hour() >= NIGHT_TILL or id in NIGHT


# ---------- сохранение ----------

func _all() -> Dictionary:
	var save := game.sys("save") if game else null
	return clean(save.take("clients", {}) if save else _memory)


func _keep(all: Dictionary) -> void:
	var save := game.sys("save") if game else null
	if save:
		save.store("clients", all)
	else:
		_memory = all

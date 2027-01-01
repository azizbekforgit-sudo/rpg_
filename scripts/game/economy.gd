extends Node
## Деньги, штрафы, банкомат, еда. Старое: EconomyConfig, EconomyService, BankService, ShopService.
## Договор: money, add(n, why), spend(n, why), signal changed(n).

signal changed(n: int)
signal level_up(n: int) ## рейтинг такси вырос до n

const MAX_STEP := 10000000
const ROUND := 1000
const REPLAY := 0.3
const GOOD_CITIZEN := 50000
const DEATH := {part = 0.10, max = 200000, keep = 100000}
const BUSTED := {per_star = 50000, max = 250000, keep = 100000} ## keep тут только для старого счёта: арест берёт, сколько есть
const FINE_GAP := 10.0
const SHOP_RANGE := 14 * U.STUD
## дом (inbox/story/economy): вилла из places.json, покупается после главы 1
const HOUSE := {id = "p13", price = 4000000, after = "chapter_one", reach = 6.0, confirm = 5.0}
const Words := preload("res://scripts/game/words.gd")
const BANK_RANGE := 10 * U.STUD
const SHOP_COOLDOWN := 1.0
const BANK_COOLDOWN := 0.5
const ITEMS := [
	{id = "water", name = "Вода", price = 5000, heal = 5},
	{id = "tea", name = "Чай", price = 10000, heal = 10},
	{id = "bread", name = "Лепёшка", price = 15000, heal = 20},
	{id = "samsa", name = "Самса", price = 15000, heal = 40},
	{id = "plov", name = "Плов", price = 35000, heal = 100},
]
const SHOP_NAMES := ["Korzinka", "ЦУМ", "Рынок", "рынок", "Market"]
const LEVELS := [0, 10, 25, 50, 90, 140, 210, 300, 420, 600] ## очков для рейтинга 1..10; поездка на 5 звёзд даёт 5
const MISSION_POINTS := 15 ## очков за миссию, пройденную впервые
const HRP := 3 * U.STUD ## старое расстояние мерили от середины тела

var game: Game
var money: int:
	get:
		return int(_profile().cash)
var bank: int:
	get:
		return int(_profile().bank)
var near_shop := false
var near_bank := false

var _own := {cash = 100000, bank = 0, missions = {}, stats = {}} ## пока нет save
var _shops: PackedVector3Array = []
var _atms: PackedVector3Array = []
var _clock := 0.0
var _looked := 0.0
var _fined := -INF
var _bought := -INF
var _moved := -INF
var _asked := -INF ## первое нажатие у дома: покупка со второго


# ---------- чистые функции ----------

static func valid(amount: Variant) -> bool:
	return (amount is int or amount is float) and amount > 0 and amount <= MAX_STEP and fmod(amount, 1.0) == 0.0


static func round_sum(n: float) -> int:
	return int(floor(n / ROUND + 0.5)) * ROUND


static func format_sum(n: int, short: bool = false) -> String:
	if short and n >= 1000000:
		var tenths := n / 100000
		var t := "%d,%d" % [tenths / 10, tenths % 10]
		return t.trim_suffix(",0") + Words.t(" млн")
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = " " + s.right(3) + out
		s = s.left(-3)
	return s + out


static func _record(profile: Dictionary, delta: int, reason: String) -> void:
	profile.cash = int(profile.cash) + delta
	profile.stats[reason] = int(profile.stats.get(reason, 0)) + delta


static func add_to(profile: Dictionary, amount: Variant, reason: String) -> bool:
	if not valid(amount):
		return false
	_record(profile, int(amount), reason)
	return true


static func spend_from(profile: Dictionary, amount: Variant, reason: String) -> bool:
	if not valid(amount) or profile.cash < amount:
		return false
	_record(profile, -int(amount), reason)
	return true


## плата за больницу (part) или арест (per_star): не больше max, последние keep не трогаем
static func penalty(cash: int, rule: Dictionary, stars: int = 1) -> int:
	var want: float = round_sum(cash * float(rule.part)) if rule.has("part") else rule.per_star * maxi(stars, 1)
	return maxi(0, int(floor(minf(want, minf(rule.max, cash - rule.keep)))))


## награда главы: первый раз вся, повтор 30 %. Возвращает выплаченное. Пройдена и без денег: добрый поступок стоит 0
static func chapter_to(profile: Dictionary, id: String, reward: int) -> int:
	var old: Variant = profile.missions.get(id)
	var again: bool = old is Dictionary and old.get("done") == true
	var amount := round_sum(reward * REPLAY) if again else reward
	if amount != 0 and not add_to(profile, amount, "chapter"):
		return 0
	var mission: Dictionary = (old as Dictionary).duplicate() if old is Dictionary else {}
	mission.done = true
	profile.missions[id] = mission
	return amount


## [сумма, ""] или [0, причина]
static func bank_move(profile: Dictionary, op: String, amount: Variant) -> Array:
	if op != "put" and op != "take":
		return [0, "Нет такой операции"]
	var from := "cash" if op == "put" else "bank"
	var to := "bank" if op == "put" else "cash"
	var n := 0
	if amount is String and amount == "all":
		n = int(profile[from])
	elif amount is int and (amount == 100000 or amount == 500000):
		n = amount
	else:
		return [0, "Нет такой суммы"]
	if n <= 0 or n > profile[from]:
		return [0, "Не хватает денег"]
	profile[from] = int(profile[from]) - n
	profile[to] = int(profile[to]) + n
	return [n, ""]


static func is_shop(kind: String, title: Variant) -> bool:
	if kind == "stall":
		return true
	if kind != "door" or not title is String:
		return false
	for word: String in SHOP_NAMES:
		if (title as String).contains(word):
			return true
	return false


static func shop_item(id: String) -> Dictionary:
	for item: Dictionary in ITEMS:
		if item.id == id:
			return item
	return {}


## рейтинг 1..10 по очкам
static func level_of(points: int) -> int:
	var n := 1
	for i in LEVELS.size():
		if points >= LEVELS[i]:
			n = i + 1
	return n


## очки после прибавки: уже взятый уровень не теряется
static func add_points(points: int, more: int) -> int:
	return maxi(points + more, LEVELS[level_of(points) - 1])


## "" если можно, иначе причина отказа
static func shop_check(id: String, near: bool, cash: int, health: float, max_health: float, fighting: bool) -> String:
	var item := shop_item(id)
	if item.is_empty():
		return "Нет такого товара"
	if health <= 0 or fighting:
		return "Сейчас нельзя"
	if not near:
		return "Магазин далеко"
	if health >= max_health:
		return "Вы не голодны"
	if cash < item.price:
		return "Не хватает денег"
	return ""


# ---------- игра ----------

func start() -> void:
	var list: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/npc_poi.json"))
	if list is Array:
		for p: Dictionary in list:
			var at := Vector3(p.x, p.y, p.z) * U.STUD
			if p.kind == "atm":
				_atms.append(at)
			elif game.sys("shop") and str(p.get("name")) == "Korzinka":
				pass # тут настоящий магазин (scripts/shop), кнопка «МАГАЗИН» не нужна
			elif is_shop(p.kind, p.get("name")):
				_shops.append(at)
	var player := game.sys("player")
	if player and player.has_signal("died"):
		player.died.connect(func() -> void:
			if not has_home(): # свой дом: больница бесплатна
				_fine(DEATH, "death", 1, "Лечение %s сум"))
	var ui: Node = preload("res://scripts/game/shop_ui.gd").new()
	ui.economy = self
	add_child(ui)


func _profile() -> Dictionary:
	var save := game.sys("save") if game else null
	return save.data if save and not save.data.is_empty() else _own


func _tell() -> void:
	changed.emit(money)


func add(n: int, why: String) -> bool:
	if not add_to(_profile(), n, why):
		return false
	_tell()
	var sounds := game.sys("sounds")
	if sounds:
		sounds.play("money", game.focus().global_position, 1.0)
	return true


func spend(n: int, why: String) -> bool:
	if not spend_from(_profile(), n, why):
		return false
	_tell()
	return true


## картой из банка: касса магазина
func spend_card(n: int, why: String) -> bool:
	var profile := _profile()
	if not valid(n) or int(profile.bank) < n:
		return false
	profile.bank = int(profile.bank) - n
	profile.stats[why] = int(profile.stats.get(why, 0)) - n
	_tell()
	return true


## рейтинг такси 1..10: открывает заказы (taxi.gd), машины (автосалон) и миссии (story.gd)
func level() -> int:
	return level_of(_points())


func _points() -> int:
	return int(_profile().get("points", 0))


## {have, need}: очков набрано на этом уровне и сколько нужно до следующего; need = 0: выше некуда
func progress() -> Dictionary:
	var n := level()
	if n >= LEVELS.size():
		return {have = 0, need = 0}
	return {have = _points() - LEVELS[n - 1], need = LEVELS[n] - LEVELS[n - 1]}


## прибавить или убавить очки
func rate(more: int) -> void:
	var was := level()
	_profile().points = add_points(_points(), more)
	if level() > was:
		level_up.emit(level())


# ---------- дом ----------

func has_home() -> bool:
	return _profile().get("home", false) == true


## вход в дом, метры; Vector3.INF: заведений нет
func _door() -> Vector3:
	var rooms := game.sys("rooms") if game else null
	var place: Dictionary = rooms.place(HOUSE.id) if rooms else {}
	if place.is_empty():
		return Vector3.INF
	var front := Vector3(0, 0, RoomLogic.HALF.Mansion.y) * U.STUD
	return (place.pos as Vector3) + front.rotated(Vector3.UP, deg_to_rad(float(place.yaw)))


## где просыпаться после падения в городе; Vector3.INF: дома нет
func home_spot() -> Vector3:
	var door := _door()
	return door + Vector3.UP if has_home() and door != Vector3.INF else Vector3.INF


## подсказка E у дома: зовёт enter.gd
func ask(pos: Vector3) -> Dictionary:
	var door := _door()
	if door == Vector3.INF or Vector2(pos.x - door.x, pos.z - door.z).length() > HOUSE.reach or absf(pos.y - door.y) > 3.0:
		return {}
	var text := ""
	if has_home():
		text = "Dam olish" if Words.uz else "Отдохнуть дома"
	else:
		text = ("Uy sotib olish · %s so'm" if Words.uz else "Купить дом · %s сум") % format_sum(HOUSE.price)
	return {dist = Vector2(pos.x - door.x, pos.z - door.z).length(), at = door, text = text, call = _use_home}


func _use_home() -> void:
	var player := game.sys("player")
	var note := ""
	if has_home():
		player.heal(FightModel.HP)
		note = "Dam oldingiz" if Words.uz else "Вы отдохнули"
	elif not chapter_done(HOUSE.after):
		note = "Avval 1-bobni tugating" if Words.uz else "Дом продают после главы 1"
	elif money < HOUSE.price:
		note = "Pul yetmaydi" if Words.uz else "Не хватает денег"
	elif _clock - _asked > HOUSE.confirm:
		_asked = _clock
		note = "Sotib olish uchun yana bosing" if Words.uz else "Нажмите ещё раз, чтобы купить дом"
	elif spend(HOUSE.price, "house"):
		_profile().home = true
		var save := game.sys("save")
		if save:
			save.flush()
		note = "Uy sizniki" if Words.uz else "Дом ваш. Здесь можно отдыхать и просыпаться после больницы"
	var hud := game.sys("hud")
	if hud:
		hud.toast(note)


## зовётся story ровно раз за прохождение
func chapter(id: String, reward: int) -> int:
	var first := not chapter_done(id)
	var paid := chapter_to(_profile(), id, reward)
	if chapter_done(id):
		if first:
			rate(MISSION_POINTS)
		_tell()
		var save := game.sys("save")
		if save:
			save.flush()
	return paid


func chapter_done(id: String) -> bool:
	var m: Variant = _profile().missions.get(id)
	return m is Dictionary and m.get("done") == true


## арест: зовёт wanted. what: за что. Денег меньше штрафа: берут сколько есть
func busted(stars: int, what := "") -> void:
	_fine(BUSTED.merged({keep = 0}, true), "busted", stars, "Штраф %s сум: %s", what)


## штраф со строкой «за что»; денег меньше: сколько есть
func fine(amount: int, why: String, what: String) -> void:
	var n := mini(amount, money)
	if n > 0 and spend(n, why):
		_say("Штраф %s сум: %s", n, what)


func _say(text: String, n: int, what := "") -> void:
	var hud := game.sys("hud")
	if hud:
		var sum := format_sum(n)
		hud.toast(Words.f(text, [sum, Words.t(what)]) if text.count("%s") > 1 else Words.f(text, [sum]), 4.0)


## зовёт тот, кто засчитал помощь полиции
func good_citizen() -> void:
	add(GOOD_CITIZEN, "goodCitizen")
	_say("Вор пойман. Награда %s сум", GOOD_CITIZEN)


func _fine(rule: Dictionary, reason: String, stars: int, text: String, what := "") -> void:
	var story := game.sys("story")
	if (story and story.busy()) or _clock - _fined < FINE_GAP:
		return
	var amount := penalty(money, rule, stars)
	if amount > 0 and spend(amount, reason):
		_fined = _clock
		_say(text, amount, what if what != "" else "нарушение порядка")


## игрок жив, пешком и рядом с одной из точек
func _near(points: PackedVector3Array, reach: float) -> bool:
	var player := game.sys("player")
	if player == null or player.hp <= 0 or player.seated():
		return false
	var at: Vector3 = player.global_position + Vector3.UP * HRP
	for p in points:
		if at.distance_to(p) <= reach:
			return true
	return false


func buy(id: String) -> String:
	if _clock - _bought < SHOP_COOLDOWN:
		return ""
	_bought = _clock
	var player := game.sys("player")
	if player == null:
		return ""
	var combat := game.sys("combat")
	var fighting: bool = combat != null and combat.has_method("busy") and combat.busy()
	var why := shop_check(id, _near(_shops, SHOP_RANGE), money, player.hp, FightModel.HP, fighting)
	if why != "":
		return Words.t(why)
	var item := shop_item(id)
	if not spend(item.price, "shop"):
		return Words.t("Не хватает денег")
	player.heal(item.heal)
	return Words.f("%s куплено", [Words.t(item.name)])


func move_money(op: String, amount: Variant) -> String:
	if _clock - _moved < BANK_COOLDOWN:
		return ""
	_moved = _clock
	if not _near(_atms, BANK_RANGE):
		return Words.t("Банкомат далеко")
	var r := bank_move(_profile(), op, amount)
	if r[0] == 0:
		return Words.t(r[1])
	_tell()
	return Words.f("Положено %s" if op == "put" else "Снято %s", [format_sum(r[0])])


func _process(dt: float) -> void:
	_clock += dt
	if _clock - _looked < 0.5:
		return
	_looked = _clock
	near_shop = _near(_shops, SHOP_RANGE)
	near_bank = _near(_atms, BANK_RANGE)

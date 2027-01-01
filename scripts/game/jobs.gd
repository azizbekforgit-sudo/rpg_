extends Node
## Курьер: заказ у двери, доставка к другой за время. Старое: MissionService, Courier. Расчёты в studs.

const Words := preload("res://scripts/game/words.gd")
const MyRide := preload("res://scripts/game/my_ride.gd")
const REACH := 14.0
const Economy := preload("res://scripts/game/economy.gd")
const PROMPT := 2.0 / U.STUD ## с такой дали берут заказ: 2 м, у самой двери
## где есть что везти: еда и лекарства. У банка, мечети, школы и хокимията заказов не берут, туда только привозят
const SENDERS := ["Кафе", "Ресторан", "Аптека", "Маркет", "Магазин", "Нон"]
const COOLDOWN := 10.0
const MIN_DISTANCE := 600.0
const MAX_DISTANCE := 4000.0
const WALK_SPEED := 16.0
const CAR_SPEED := 160.0 ## предел машины, если она своего не называет
const BOOST := 1.25 * 1.15
const WHY_TIME := 5.0 ## с: причина срыва видна и после затемнения

var game: Game
var job := {} ## {from, target, distance, started, until, speed, last}

var _doors: Array = [] ## где берут заказ: {id, pos (studs), name}
var _drops: Array = [] ## куда везут: все двери
var _parcel: Array = [] ## пакет в руке курьера
var _clock := 0.0
var _rested := -INF
var _tick := 0.0
var _demo := false


# ---------- чистые функции ----------

static func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


static func sends(title: String) -> bool:
	return SENDERS.any(func(word: String) -> bool: return title.begins_with(word))


## случайная дверь в нужной дали; таких нет — самая дальняя
static func pick_drop(doors: Array, from: Dictionary, roll: float) -> Dictionary:
	var fit := []
	var far := {}
	var farthest := 0.0
	for door: Dictionary in doors:
		if door.id == from.id:
			continue
		var d := flat(door.pos, from.pos)
		if d >= MIN_DISTANCE and d <= MAX_DISTANCE:
			fit.append(door)
		if d > farthest:
			far = door
			farthest = d
	if fit.is_empty():
		return far
	return fit[clampi(int(roll * fit.size()), 0, fit.size() - 1)]


static func reward(distance: float) -> int:
	var pay := 25000.0 * (20.0 + distance / 70.0) / 60.0
	return clampi(int(floor(pay / 1000.0 + 0.5)) * 1000, 8000, 80000)


static func time_limit(distance: float) -> int:
	return int(floor(45.0 + distance / 25.0))


static func too_fast(distance: float, elapsed: float, max_speed: float) -> bool:
	return elapsed < maxf(0.0, distance - REACH) / (maxf(max_speed, WALK_SPEED) * BOOST)


static func jumped(moved: float, dt: float, max_speed: float) -> bool:
	return moved > maxf(max_speed, WALK_SPEED) * BOOST * dt + 40.0


# ---------- игра ----------

func start() -> void:
	Poi.ensure() # без дверей, оказавшихся внутри новых стен
	for p: Dictionary in Poi.points:
		if p.kind == "door" and not Economy.is_shop(p.kind, p.name):
			var door := {id = p.id, pos = p.pos / U.STUD, name = p.name if p.name else "Курьер"}
			_drops.append(door)
			if sends(door.name):
				_doors.append(door)
	_demo = game.testing and OS.get_cmdline_user_args().has("--job")
	var player := game.sys("player")
	if player and player.has_signal("died"):
		player.died.connect(func() -> void: drop("Заказ сорван: вы не дошли"))
	var wanted := game.sys("wanted")
	if wanted:
		wanted.busted.connect(func(_n: int) -> void: drop("Заказ сорван: вас задержали"))


func _at() -> Vector3:
	var node: Node3D = game.focus()
	return (node.global_position if node.is_inside_tree() else node.position) / U.STUD


func _free() -> bool:
	var story := game.sys("story")
	var player := game.sys("player")
	var taxi := game.sys("taxi")
	var work := game.sys("work")
	var life := game.sys("life")
	if work and work.job != "" or life and life.has_method("carrying") and life.carrying():
		return false
	return job.is_empty() and not (taxi and taxi.working()) and player != null and player.hp > 0 and _clock - _rested >= COOLDOWN and not (story and story.busy())


## договор подсказки E: {dist (м), text, call} или {}
func ask(pos: Vector3) -> Dictionary:
	if not _free() or game.sys("player").seated():
		return {}
	var at := pos / U.STUD
	for door: Dictionary in _doors:
		var d := flat(at, door.pos)
		if d <= PROMPT and absf(at.y - door.pos.y) < 8.0:
			return {dist = d * U.STUD, at = door.pos * U.STUD, text = "взять заказ (%s)" % door.name, call = accept.bind(door)}
	return {}


func accept(door: Dictionary, roll: float = -1.0) -> bool:
	if not _free() or flat(_at(), door.pos) > REACH:
		return false
	var target := pick_drop(_drops if not _drops.is_empty() else _doors, door, randf() if roll < 0.0 else roll)
	if target.is_empty():
		return false
	var distance := flat(door.pos, target.pos)
	job = {from = door.pos, target = target.pos, distance = distance, started = _clock, until = _clock + time_limit(distance), speed = WALK_SPEED, last = _at()}
	_toast(Words.f("Заказ принят: %s сум", [Economy.format_sum(reward(distance))]))
	var player := game.sys("player")
	if player.get("person"):
		_parcel = NpcItems.put(player.person, "bag", player.MODEL, 0)
	return true


## why: одна строка, почему заказ пропал; пусто, если он доставлен
func drop(why := "") -> void:
	if job.is_empty():
		return
	job = {}
	NpcItems.drop(_parcel)
	_parcel = []
	_rested = _clock
	var hud := game.sys("hud")
	if hud:
		if why:
			hud.toast(Words.t(why), WHY_TIME)
		hud.info("")
		var story := game.sys("story")
		if not (story and story.busy()): # в главе метка уже чужая
			hud.marker(null)


func _toast(text: String) -> void:
	var hud := game.sys("hud")
	if hud:
		hud.toast(text)


func step(dt: float) -> void:
	var player := game.sys("player")
	var story := game.sys("story")
	if player == null or player.hp <= 0:
		drop("Заказ сорван: вы не дошли")
		return
	for n: Node3D in _parcel: # в машине пакет лежит рядом, а не торчит из руки
		n.visible = not player.seated()
	if story and story.busy():
		drop("Заказ снят: началась глава")
		return
	if _clock > job.until:
		drop("Заказ опоздал")
		return
	var top := WALK_SPEED
	if player.seated():
		var enter := game.sys("enter")
		var car: Variant = enter.car_of_player() if enter and enter.has_method("car_of_player") else null
		var own: Variant = car.get("max_speed") if car else null
		top = own / U.STUD if own != null else CAR_SPEED
		var bike := MyRide.of(game)
		if bike:
			top = Bike.CFG[bike.kind].sprint / 3.6 / U.STUD
		if enter and enter.has_method("heli_of_player") and enter.heli_of_player():
			top = Heli.TOP / U.STUD
		job.speed = maxf(job.speed, top) # для срока всей поездки
	var at := _at()
	if jumped(flat(at, job.last), dt, top):
		drop("Заказ снят: вы слишком быстро переместились")
		return
	job.last = at
	var hud := game.sys("hud")
	if hud:
		var left := maxi(0, int(job.until - _clock))
		hud.marker(job.target * U.STUD)
		hud.info("заказ %d м · %d:%02d" % [int(flat(at, job.target) * U.STUD), left / 60, left % 60])
	if flat(at, job.target) > REACH:
		return
	if not too_fast(job.distance, _clock - job.started, job.speed):
		var economy := game.sys("economy")
		if economy:
			economy.add(reward(job.distance), "courier")
		_toast(Words.f("Заказ доставлен: +%s сум", [Economy.format_sum(reward(job.distance))]))
	drop()


func map_marks() -> Array:
	if job.is_empty():
		return []
	return [{icon = "courier", text = "К", name = Words.t("Курьер"), pos = job.target * U.STUD, color = Color(0.35, 0.86, 0.47)}]


func _physics_process(dt: float) -> void:
	_clock += dt
	if _demo and game.is_ready and job.is_empty(): # только для снимка: --job demo
		var found := ask(game.focus().global_position)
		if not found.is_empty():
			found.call.call()
			_demo = false
	if job.is_empty():
		return
	_tick += dt
	if _tick >= 0.2:
		step(_tick)
		_tick = 0.0

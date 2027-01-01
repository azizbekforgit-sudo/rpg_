class_name Work
extends Node
## Работа героя: смена, выбор задачи, плата, звания, память. Данные: assets/data/work/<работа>.json (файла нет: работы нет).
## Начальник: work_boss.gd, форма: work_dress.gd, экран: work_ui.gd, задачи: наследники work_task.gd.
## Проверка одной задачи: запуск игры с --work police:debtor:v1

signal task_ended(job_id: String, task_id: String, ok: bool)
signal shift_changed(job_id: String) ## "": смена кончилась

const Words := preload("res://scripts/game/words.gd")
const W := preload("res://scripts/work/work_words.gd")
const Hud := preload("res://scripts/game/hud.gd")
const Economy := preload("res://scripts/game/economy.gd")
const Talk := preload("res://scripts/people/npc_talk.gd")
const Graph := preload("res://scripts/cars/road_graph.gd")
const DIR := "res://assets/data/work"
const JOBS := ["build", "police", "fire"]
# ===== что можно крутить =====
const RANKS := [0, 6, 18] ## сделанных задач до звания, если в json нет
const RATE := [1.0, 1.25, 1.5] ## плата по званию
const NEXT_IN := [20.0, 40.0] ## с до следующей задачи по рации
const AGAIN_IN := 15.0 ## с после провала
const FREE_NO := 2 ## отказов за смену бесплатно
const NO_COST := 10000
const CAR_COST := 20000
const CAR_LEAST := 30.0 ## здоровье: ниже служебная за смену не падает, иначе задача ждёт новую машину, а игрок сидит в старой
const BAN := 120.0 ## с: снят со смены за мирных
const HITS := 3 ## столько мирных ударил полицейский за смену: снят
const HIT_COST := 0.2 ## доля платы за каждого мирного
const BUSTED_COST := 0.2 ## доля платы, если во время задачи оштрафовали
const LEAST := 0.2 ## меньше этой доли плата не падает
const CAR_GONE := 70.0 ## м: ненужная машина исчезает дальше этого
const KEEP_NEAR := 80.0 ## м: сделанное руками лежит, пока герой ближе
const REVIVE_IN := 60.0 ## с: после больницы следующий вызов не раньше
const YARD := 60.0 ## м от начальника: машина дальше осталась там, где героя уложили
const VOICE_REACH := 45.0 ## м
const BOSS_NEAR := 25.0 ## м: начальник говорит сам, дальше по рации
# ==============================

var game: Game
var job := ""
var task: WorkTask
var jobs := {} ## id -> json
var waiting := {} ## задача ждёт, пока герой сядет в служебную: {id, variant}
var goal_from := 0.0 ## м до цели в тот миг, когда её поставили
var line_goal: Array = ["", -1, -1] ## строка задачи: текст, сколько, из скольких
var clock_left := 0.0
var refused := 0
var boss: Node
var dress: Node
var ui: Node
var mine: Node
var worlds := {} ## id -> узел здания: scripts/work/<работа>/site.gd

var _places := {}
var _solids := {}
var _state := {count = {}, bags = {}, last = {}, memo = {}, hired = {}}
var _next := -1.0 ## с до задачи по рации; -1 не ждём
var _skip := "" ## от неё только что отказались
var _bans := {} ## id -> с
var asked: PackedStringArray = [] ## [задача, вариант]: следующую задачу просит проверка (tools/play_bot.gd), а не случай
var hits := 0 ## мирных за смену ударил полицейский
var blink := 0.0 ## с: стрелка мигает после подсказки
var _cut := 0.0 ## доля, которую снимут с этой задачи
var _sacked := false ## со следующего шага снят со смены
var _hurt := {} ## кого уже посчитали
var _aim: Variant = null ## Vector3 или Node3D
var _marked: Variant = null ## что сейчас стоит в hud
var _queue: Array = [] ## [кто, строка, рация] ждут очереди
var _speaking := 0.0
var _after := Callable() ## после очереди реплик
var _car: Car
var _broken := 0.0
var _siren_on := false ## в прошлый шаг шла задача
var _siren_due := false ## включить сирену, когда герой сядет
var _late: Array = [] ## машины, которые уберутся, когда герой уедет
var _things: Array = [] ## [узел, id задачи]: сделанное, лежит рядом с героем
var _revive := false ## уложили на задаче: машину вернуть во двор
var _wrong: Car ## чужая машина, о которой уже сказали
var _voice: AudioStreamPlayer3D
var _speaker: AudioStreamPlayer


# ---------- чистые функции ----------

static func read_jobs(dir := DIR) -> Dictionary:
	var out := {}
	for id: String in JOBS:
		var file := dir.path_join(id + ".json")
		var got: Variant = JSON.parse_string(FileAccess.get_file_as_string(file)) if FileAccess.file_exists(file) else null
		if got is Dictionary and got.get("tasks") is Array:
			got.id = id
			out[id] = got
		elif got != null or FileAccess.file_exists(file):
			push_warning("[work] не прочитать " + file)
	return out


static func rank_of(done: int, needs: Array) -> int:
	var out := 1
	for i in needs.size():
		if done >= int(needs[i]):
			out = i + 1
	return clampi(out, 1, RATE.size())


## плата, округлённая до 1000
static func wage(pay: Array, rank_: int, k: float, rnd: float) -> int:
	if pay.size() < 2 or k <= 0.0:
		return 0
	return Economy.round_sum(lerpf(float(pay[0]), float(pay[1]), rnd) * RATE[clampi(rank_, 1, RATE.size()) - 1] * k)


## какая задача следующая; "" нет ни одной. first идут по порядку, пока каждая не сделана
static func choose(tasks: Array, counts: Dictionary, rank_: int, last: String, skip := "") -> String:
	var open := tasks.filter(func(t: Dictionary) -> bool: return int(t.get("rank", 1)) <= rank_)
	var first := open.filter(func(t: Dictionary) -> bool: return int(t.get("first", 0)) > 0 and int(counts.get(t.id, 0)) == 0 and t.id != skip)
	if not first.is_empty():
		first.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.first) < int(b.first))
		return first[0].id
	var fresh := open.filter(func(t: Dictionary) -> bool: return t.id != last and t.id != skip)
	if fresh.is_empty():
		fresh = open
	return "" if fresh.is_empty() else fresh.pick_random().id


## вариант из мешка: перемешали, раздали все, перемешали снова. bag меняется на месте
static func draw(bag: Array, all: Array, last := "") -> String:
	for i in range(bag.size() - 1, -1, -1): # вариант убрали из json
		if bag[i] not in all:
			bag.remove_at(i)
	if bag.is_empty():
		bag.append_array(all)
		bag.shuffle()
		if bag.size() > 1 and bag[-1] == last: # на стыке мешков не повторяемся
			bag.push_front(bag.pop_back())
	return "" if bag.is_empty() else bag.pop_back()


# ---------- запуск ----------

func _init() -> void:
	jobs = read_jobs()
	for id: String in JOBS:
		_places[id] = _read_place(id)


func _ready() -> void:
	for pair: Array in [["boss", "work_boss"], ["dress", "work_dress"], ["ui", "work_ui"], ["mine", "work_mine"]]:
		var path := "res://scripts/work/%s.gd" % pair[1]
		var s := load(path) as GDScript if ResourceLoader.exists(path) else null
		if s != null and s.can_instantiate():
			var node: Node = s.new()
			node.work = self
			node.game = game
			set(pair[0], node)
			add_child(node)


func start() -> void:
	_load()
	if mine:
		mine.restore()
	for id: String in jobs: # здание и двор ведёт хозяин работы
		var path := "res://scripts/work/%s/site.gd" % id
		var s := load(path) as GDScript if ResourceLoader.exists(path) else null
		if s != null and s.can_instantiate():
			var node: Node = s.new()
			if "work" in node:
				node.set("work", self)
			if "game" in node:
				node.set("game", game)
			worlds[id] = node
			add_child(node)
			if node.has_method("start"):
				node.call("start")
	var wanted := game.sys("wanted")
	if wanted:
		wanted.busted.connect(func(_stars: int) -> void: _busted())
	var people := game.sys("people")
	if people:
		people.stimulus.connect(_on_stimulus)
	var args := OS.get_cmdline_user_args()
	var at := args.find("--work")
	if at >= 0 and at + 1 < args.size():
		_try(args[at + 1].split(":"))


## --work работа:задача:вариант
func _try(what: PackedStringArray) -> void:
	if not jobs.has(what[0]):
		push_warning("[work] нет работы " + what[0])
		return
	if not game.is_ready:
		await game.started
	game.sys("player").teleport(ground(at(what[0], jobs[what[0]].get("boss", {}).get("at", [0, 0, 6]))) + Vector3(1.5, 0.3, 1.5))
	await get_tree().create_timer(2.0).timeout
	if begin_shift(what[0], false) and what.size() > 1:
		give(what[1], what[2] if what.size() > 2 else "")


# ---------- договор ----------

func on_shift() -> bool:
	return job != ""


## идёт задача или ждёт служебную машину
func busy() -> bool:
	return task != null or not waiting.is_empty()


func rank(job_id := "") -> int:
	var id := job_id if job_id != "" else job
	return rank_of(count(id), needs(id))


func count(job_id: String, task_id := "") -> int:
	var all: Dictionary = _state.count.get(job_id, {})
	if task_id != "":
		return int(all.get(task_id, 0))
	return all.values().reduce(func(sum: int, n: Variant) -> int: return sum + int(n), 0)


func needs(job_id: String) -> Array:
	var rows: Array = jobs.get(job_id, {}).get("ranks", [])
	return RANKS if rows.is_empty() else rows.map(func(r: Dictionary) -> int: return int(r.get("need", 0)))


func car() -> Car:
	return _car if job != "" and is_instance_valid(_car) and not _car.is_queued_for_deletion() else null


func in_car() -> bool:
	var enter := game.sys("enter") if game else null
	return car() != null and enter != null and enter.car_of_player() == _car and _car.driver == "player"


## who: "boss", "player", номер жителя строкой, иначе имя из cast работы. Отдаёт секунды
func say(who: String, line: String) -> float:
	return _say(who, line, false)


func radio(line: String) -> float:
	return _say("boss", line, true)


## Vector3, Node3D (метка едет за ним) или null
func aim(pos: Variant, text := "") -> void:
	_aim = pos
	if text != "":
		line_goal = [text_of(text), -1, -1]
	var to: Variant = goal_at()
	var me := game.focus() if game else null
	goal_from = Vector2(me.global_position.x - to.x, me.global_position.z - to.z).length() if to != null and me != null and me.is_inside_tree() else 0.0
	_mark()


func goal(key: String, n := -1, of := -1) -> void:
	line_goal = [text_of(key), n, of]


func clock(sec: float) -> void:
	clock_left = maxf(0.0, sec)


## где стоит здание работы: assets/work/<работа>/place.json
func place(job_id: String) -> Transform3D:
	return _places.get(job_id, Transform3D.IDENTITY)


func at(job_id: String, p: Array) -> Vector3:
	return place(job_id) * (Vector3(p[0], p[1], p[2]) if p.size() > 2 else Vector3(p[0], 0, p[1]))


## своя память работы в сохранении. value null: только прочитать
func memo(key: String, value: Variant = null) -> Variant:
	if value != null:
		_state.memo[key] = value
		_store()
	return _state.memo.get(key)


# ---------- ещё для задач ----------

## точка цели сейчас или null
func goal_at() -> Variant:
	if _aim is Object:
		return (_aim as Node3D).global_position if is_instance_valid(_aim) and (_aim as Node).is_inside_tree() else null
	return _aim


## вопрос с ответами 1–3: игра не стоит, машина едет. head и list: ключи lines. call получает номер
func choose_line(head: String, list: Array, call: Callable) -> void:
	var hud := game.sys("hud") if game else null
	if hud:
		hud.choose(self, text_of(head), list.map(func(k: String) -> String: return text_of(k)), func(i: int) -> void:
			hud.choose_off(self)
			call.call(i))


func choose_off() -> void:
	var hud := game.sys("hud") if game else null
	if hud:
		hud.choose_off(self)


## строка работы на языке игры; нет такой: словарь экрана
func text_of(line: String, job_id := "") -> String:
	var l: Variant = jobs.get(job_id if job_id != "" else job, {}).get("lines", {}).get(line)
	return Talk.clean(str(l.get("uz" if Words.uz else "ru", ""))) if l is Dictionary else W.t(line)


func has_line(line: String) -> bool:
	return jobs.get(job, {}).get("lines", {}).has(line)


## [x, z] или [x, y, z] м -> точка на земле
func spot(p: Array) -> Vector3:
	return ground(Vector3(p[0], p[1], p[2]) if p.size() > 2 else Vector3(p[0], Graph.y * U.STUD, p[1]))


## высота земли под точкой; город там ещё не загружен: точка как есть
func ground(p: Vector3) -> Vector3:
	var cars := game.sys("cars") as Node3D if game else null
	if cars == null or not cars.is_inside_tree():
		return p
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 2.5, p + Vector3.DOWN * 6.0, Layers.CITY)
	var hit := cars.get_world_3d().direct_space_state.intersect_ray(q)
	return Vector3(p.x, hit.position.y, p.z) if hit else p


## человек по описанию look: man_50, woman_30 или key из people.json. 0: не вышло
func person(look: String, pos: Vector3, opts := {}) -> int:
	var people := game.sys("people")
	var life := game.sys("life")
	if people == null:
		return 0
	var who: Dictionary = life.look_of(look) if life else {model = 42, scale = 1.0}
	var all := {keep = true, scale = who.scale}
	all.merge(opts, true)
	return people.spawn(int(who.model), pos, all)


## машина больше не нужна: рядом с героем не исчезает на глазах
func leave_car(c: Car) -> void:
	c.set_meta("goes", false)
	c.least_health = 0.0
	var enter := game.sys("enter")
	if not game.testing and (enter and enter.car_of_player() == c or c.global_position.distance_to(game.focus().global_position) < CAR_GONE):
		_late.append(c)
	else:
		game.sys("cars").remove(c)


# ---------- смена ----------

## почему сейчас не берут: ключ реплики; "" берут
func why_not(job_id: String) -> String:
	if ban_left(job_id) > 0.0:
		return "rest"
	var wanted := game.sys("wanted")
	if wanted and wanted.stars > 0:
		return "ban"
	var other := _other_work()
	return "busy" if other else ""


## сюжет, заказ такси или курьер
func _other_work() -> bool:
	var story := game.sys("story")
	var taxi := game.sys("taxi")
	var courier := game.sys("jobs")
	return story != null and story.busy() or taxi != null and taxi.state not in ["off", "line"] or courier != null and not courier.job.is_empty()


## speech: с речью начальника, потом первая задача сама
func begin_shift(job_id: String, speech := true) -> bool:
	if not jobs.has(job_id) or job != "" or why_not(job_id) != "":
		return false
	job = job_id
	refused = 0
	hits = 0
	_sacked = false
	_hurt.clear()
	_skip = ""
	if dress:
		dress.put(jobs[job_id].get("dress", {}), job_id)
	_give_car()
	var first: bool = not _state.hired.get(job_id, false)
	_state.hired[job_id] = true
	_store()
	shift_changed.emit(job)
	if speech:
		tell(["hire_1", "hire_2", "hire_3"] if first else ["again"], false, give)
	return true


func end_shift(line := "bye") -> void:
	if job == "":
		return
	if task:
		_drop_task()
	waiting = {}
	_next = -1.0
	_queue.clear()
	_after = Callable()
	choose_off()
	if line != "":
		tell([line], not boss_near())
		_drain_now()
	if dress:
		dress.take_off()
	var c := car()
	if c: # во дворе остаётся до следующей смены, далеко от двора уедет сама
		c.set_meta("story_locked", true)
		c.least_health = 0.0
		if c.global_position.distance_to(place(job).origin) > 60.0:
			leave_car(c)
			_car = null
	job = ""
	line_goal = ["", -1, -1]
	clock_left = 0.0
	aim(null)
	_store()
	shift_changed.emit("")


func boss_near() -> bool:
	var me := game.focus()
	return me != null and jobs.has(job) and me.global_position.distance_to(at(job, jobs[job].get("boss", {}).get("at", [0, 0, 6]))) < BOSS_NEAR


# ---------- задача ----------

func _task_row(task_id: String) -> Dictionary:
	for t: Dictionary in jobs.get(job, {}).get("tasks", []):
		if t.id == task_id:
			return t
	return {}


## дать задачу: без имени выбирает сама. Отдаёт, вышло ли
func give(task_id := "", variant := "") -> bool:
	_next = -1.0
	if job == "" or busy():
		return false
	var rows: Array = jobs[job].tasks.filter(func(t: Dictionary) -> bool: return ResourceLoader.exists(str(t.get("script", ""))) and _can(str(t.id)))
	if task_id == "":
		task_id = choose(rows, _state.count.get(job, {}), rank(), str(_state.last.get(job, "")), _skip)
	if not asked.is_empty():
		task_id = asked[0]
		variant = asked[1] if asked.size() > 1 else variant
	var row := _task_row(task_id)
	if row.is_empty() or not ResourceLoader.exists(str(row.get("script", ""))):
		_next = AGAIN_IN * 4.0 # задач ещё нет: смена не ломается
		return false
	_skip = ""
	if _revive:
		_revive = false
		var c := car()
		if c and not in_car() and c.global_position.distance_to(at(job, jobs[job].get("boss", {}).get("at", [0, 0, 6]))) > YARD:
			leave_car(c)
			_car = null
			_give_car()
	var one := variant if variant != "" else _variant(row)
	if boss_near():
		tell(["brief_" + task_id], false)
	else:
		tell(["brief_" + task_id], true)
	if row.get("car", false) and not in_car() and car() != null and not game.testing:
		waiting = {id = task_id, variant = one}
		aim(car(), "Садись в служебную машину")
		return true
	return _begin(row, one)


## здание может запретить задачу: красить нечего, пока дом не дорос
func _can(task_id: String) -> bool:
	var site: Node = worlds.get(job)
	return site == null or not site.has_method("can") or site.can(task_id)


func _variant(row: Dictionary) -> String:
	var all: Array = row.get("variants", []).filter(func(v: Dictionary) -> bool: return not _walled(v) and not _is_bad(row.id, str(v.id))).map(func(v: Dictionary) -> String: return str(v.id))
	var bags: Dictionary = _state.bags.get_or_add(job, {})
	var bag: Array = bags.get_or_add(row.id, [])
	var got := draw(bag, all, str(_state.memo.get("_v_%s_%s" % [job, row.id], "")))
	_state.memo["_v_%s_%s" % [job, row.id]] = got
	return got


func _bad_key(task_id: String) -> String:
	return "_bad_%s_%s" % [job, task_id]


## к этому варианту не подойти: проверено на месте
func _is_bad(task_id: String, variant: String) -> bool:
	var list: Variant = _state.memo.get(_bad_key(task_id))
	return list is Array and variant in list


## герой приехал, а к главной точке не подойти: вариант запоминаем и сразу даём другой, без потерь для игрока
func bad_variant(t: WorkTask, at_: Vector3) -> void:
	if t != task:
		return
	var id := t.id
	var variant := str(t.data.get("id", ""))
	print("[work] не подойти к цели: %s:%s:%s у %s, даю другой вариант" % [job, id, variant, at_])
	var all: Array = _task_row(id).get("variants", [])
	var known: Array = (_state.memo.get_or_add(_bad_key(id), []) as Array)
	if variant not in known:
		known.append(variant)
	if known.size() >= all.size(): # плохи все: список врёт, лучше играть как есть
		_state.memo.erase(_bad_key(id))
		return
	_drop_task()
	_store()
	_begin(_task_row(id), _variant(_task_row(id)))


## точка варианта внутри стен нового здания работы
func _walled(v: Dictionary) -> bool:
	var p: Variant = v.get("at")
	if not p is Array or p.size() < 2:
		return false
	var x: float = p[0]
	var z: float = p[-1]
	for id: String in _places:
		var local: Vector3 = place(id).affine_inverse() * Vector3(x, 0, z)
		for s: Array in _solid(id):
			var d := Vector2(local.x - s[0], local.z - s[2]).rotated(deg_to_rad(float(s[6]) if s.size() > 6 else 0.0))
			if absf(d.x) < s[3] / 2.0 + 0.5 and absf(d.y) < s[5] / 2.0 + 0.5 and s[1] + s[4] / 2.0 > 0.5:
				return true
	return false


## вещь остаётся лежать после задачи
func linger(node: Node3D, task_id: String) -> void:
	node.reparent(self)
	_things.append([node, task_id])


func _begin(row: Dictionary, variant: String) -> bool:
	for one: Array in _things.duplicate(): # та же задача заново: старое мешало бы
		if one[1] == row.get("id"):
			if is_instance_valid(one[0]):
				one[0].queue_free()
			_things.erase(one)
	waiting = {}
	line_goal = ["", -1, -1]
	_cut = 0.0
	var s := load(row.script) as GDScript
	if s == null or not s.can_instantiate():
		push_error("[work] не открылась задача " + str(row.script))
		_next = AGAIN_IN
		return false
	task = s.new()
	task.work = self
	task.game = game
	task.id = row.id
	for v: Dictionary in row.get("variants", []):
		if str(v.id) == variant:
			task.data = v
	add_child(task)
	aim(null)
	_siren_due = row.get("siren", true)
	task.begin()
	return task != null


## зовёт сама задача (finish, fail) или её сторож
func task_over(t: WorkTask, ok: bool, k: float, note: String) -> void:
	if t != task:
		return
	var id := t.id
	var was := rank()
	_drop_task()
	if ok:
		var all: Dictionary = _state.count.get_or_add(job, {})
		all[id] = int(all.get(id, 0)) + 1
		_state.last[job] = id
		var sum := wage(_task_row(id).get("pay", []), was, k * maxf(LEAST, 1.0 - _cut), randf())
		var economy := game.sys("economy")
		if sum > 0 and economy:
			economy.add(sum, "work")
		var hud := game.sys("hud")
		if hud:
			hud.title("+%s %s" % [Hud.money_text(sum), W.t("сум")], 2.0, text_of("Время вышло, заплатили за сделанное" if note == "timeout" and not has_line(note) else note) if note != "" else "")
		tell(["thanks_%d" % randi_range(1, 3)] + (["rank_%d" % rank()] if rank() > was else []), not boss_near())
		_next = randf_range(NEXT_IN[0], NEXT_IN[1]) if jobs[job].get("auto", job != "build") else -1.0
	else:
		var row := _task_row(id)
		(_state.bags.get_or_add(job, {}) as Dictionary).get_or_add(row.get("id", id), [])
		tell([note], true)
		_next = REVIVE_IN if note == "down" else AGAIN_IN
		_revive = _revive or note == "down"
	_store()
	task_ended.emit(job, id, ok)


func _drop_task() -> void:
	var t := task
	task = null
	t.over = true
	t.clean()
	t.queue_free()
	choose_off()
	line_goal = ["", -1, -1]
	clock_left = 0.0
	aim(null)


## «Отказаться»
func refuse() -> void:
	if not busy():
		return
	_skip = task.id if task else str(waiting.id)
	var id := _skip
	if task:
		_drop_task()
	waiting = {}
	aim(null)
	line_goal = ["", -1, -1]
	refused += 1
	var economy := game.sys("economy")
	if refused > FREE_NO and economy and economy.money >= NO_COST:
		economy.spend(NO_COST, "work")
	tell(["refuse"], true)
	_next = AGAIN_IN
	task_ended.emit(job, id, false)


## шаг затянулся: напомнить, где цель
func hint() -> void:
	blink = 4.0
	if task and has_line("help_" + task.step_key):
		radio("help_" + task.step_key)
	elif has_line("hint"):
		radio("hint")
	elif game.sys("hud"):
		game.sys("hud").toast(W.t("Цель отмечена на карте"), 4.0)


# ---------- служебная машина ----------

func _give_car() -> void:
	var info: Dictionary = jobs[job].get("car", {})
	var cars := game.sys("cars")
	if info.is_empty() or cars == null:
		return
	if is_instance_valid(_car) and not _car.is_queued_for_deletion() and _car.get_meta("work_car", "") == job and _car.health > 0.0:
		_car.remove_meta("story_locked")
		_car.least_health = CAR_LEAST
		return
	if is_instance_valid(_car):
		leave_car(_car)
	var spots: Array = info.get("spots", [])
	if spots.is_empty():
		return
	var free: Array = spots.filter(func(s: Array) -> bool: return cars.nearest(at(job, s), 3.0) == null)
	var s: Array = (spots if free.is_empty() else free)[0]
	var yaw := place(job).basis.get_euler().y + deg_to_rad(float(s[3]) if s.size() > 3 else 0.0)
	_car = cars.spawn(str(info.kind), ground(at(job, s)), yaw, {color = Color.html(info.color)} if info.has("color") else {})
	_car.set_meta("work_car", job)
	_car.least_health = CAR_LEAST
	_broken = 0.0
	if worlds.has(job) and worlds[job].has_method("dress_car"):
		worlds[job].dress_car(_car)


## сломалась или пропала: новая во дворе за деньги
func _watch_car(dt: float) -> void:
	if job == "" or jobs[job].get("car", {}).is_empty():
		return
	if car() != null and _car.health > 0.0:
		_broken = 0.0
		return
	_broken += dt
	if _broken < 5.0:
		return
	var economy := game.sys("economy")
	if economy and economy.money >= CAR_COST:
		economy.spend(CAR_COST, "work")
	_give_car()
	radio("new_car")
	if not waiting.is_empty():
		aim(car(), "Садись в служебную машину")


# ---------- ход ----------

func _physics_process(dt: float) -> void:
	if game == null or not game.is_ready:
		return
	var state := game.sys("state")
	if state and state.mode() == "MENU":
		return
	tick(dt)


func tick(dt: float) -> void:
	for id: String in _bans.keys():
		_bans[id] = maxf(0.0, _bans[id] - dt)
	_sweep()
	_drain(dt)
	if job == "":
		return
	if _sacked:
		_sack()
		return
	var story := game.sys("story")
	if story and story.busy(): # согласился на миссию: смена кончилась
		end_shift("")
		return
	blink = maxf(0.0, blink - dt)
	var wanted := game.sys("wanted")
	if task: # ищет милиция: задача ждёт, время шага стоит
		var hid := task.hiding
		task.hiding = wanted != null and wanted.stars > 0
		if hid and not task.hiding: # убежал далеко: «уехал от цели» считаем уже отсюда
			aim(_aim)
	_watch_car(dt)
	_mark()
	_siren()
	if clock_left > 0.0 and not (task and task.hiding):
		clock_left = maxf(0.0, clock_left - dt)
	if task:
		task.tick(dt)
	elif not waiting.is_empty():
		_say_wrong_car()
		if in_car() or car() == null and _broken <= 0.0:
			_begin(_task_row(waiting.id), waiting.variant)
	elif _next >= 0.0 and not _other_work():
		_next -= dt
		if _next < 0.0:
			_next = -1.0
			give()


## ждём в служебной, а герой сел в другую: говорим один раз на машину
func _say_wrong_car() -> void:
	var enter := game.sys("enter")
	var c: Variant = enter.car_of_player() if enter else null
	if c == null or c == _car:
		_wrong = null
	elif c != _wrong:
		_wrong = c
		var hud := game.sys("hud")
		if hud:
			hud.toast(W.t("Это не служебная машина"), 5.0)


## метка миссий, такси и работы в hud одна: держим свою, пока идёт задача
func _mark() -> void:
	var hud := game.sys("hud") if game else null
	if hud == null:
		return
	var to: Variant = goal_at()
	if to != null:
		hud.marker(to)
	elif _marked != null and hud._marker == _marked:
		hud.marker(null)
	_marked = to


## в выезде сирена включается сама один раз: выключил рукой, больше не лезем. Гудок меняет тон
func _siren() -> void:
	if job == "build" or not in_car():
		return
	if task and _siren_due and goal_at() != null:
		_siren_due = false
		_car.extras.set_siren(true)
	elif task == null and waiting.is_empty() and _car.extras.siren and _siren_on:
		_car.extras.set_siren(false)
	_siren_on = task != null
	if _car.extras.siren and InputMap.has_action("horn") and Input.is_action_just_pressed("horn"):
		_car.extras.siren_tone = 1.3 if _car.extras.siren_tone < 1.1 else 1.0


## значки карты: [метка, (x, z) м, цвет, радиус]. Метки w:... рисует work_ui.gd
func marks() -> Array:
	var out := []
	for id: String in jobs:
		var p := at(id, jobs[id].get("boss", {}).get("at", [0, 0, 6]))
		out.append(["w:" + id, Vector2(p.x, p.z), ui.COLORS[id] if ui else Color.WHITE, 11.0])
	if car() and not in_car():
		out.append(["w:car", Vector2(_car.global_position.x, _car.global_position.z), ui.COLORS[job] if ui else Color.WHITE, 9.0])
	var own: Variant = mine.at() if mine else null
	if own != null:
		out.append(["w:mine", Vector2(own.x, own.z), Color("ffc42e"), 9.0])
	return out


func _sweep() -> void:
	var me := game.focus()
	for one: Array in _things.duplicate():
		if not is_instance_valid(one[0]):
			_things.erase(one)
		elif me and me.global_position.distance_to(one[0].global_position) > KEEP_NEAR:
			one[0].queue_free()
			_things.erase(one)
	var enter := game.sys("enter")
	for c: Variant in _late.duplicate():
		if not is_instance_valid(c):
			_late.erase(c)
		elif me and (enter == null or enter.car_of_player() != c) and me.global_position.distance_to(c.global_position) > CAR_GONE:
			_late.erase(c)
			game.sys("cars").remove(c)


## E пешком: задача важнее начальника
func ask(pos: Vector3) -> Dictionary:
	var a := task.ask(pos) if task else {}
	if not a.is_empty():
		a.task = true # главнее «сесть в машину»: enter.gd
	if a.is_empty() and boss:
		a = boss.ask(pos)
	for site: Node in worlds.values():
		var b: Dictionary = site.ask(pos) if a.is_empty() and site.has_method("ask") else {}
		if not b.is_empty():
			a = b
	return a


func buttons() -> Dictionary:
	return task.buttons() if task else {}


# ---------- милиция ----------

## оштрафовали: штраф берёт economy, задача остаётся, но платят меньше
func _busted() -> void:
	if job == "":
		return
	if task:
		_cut += BUSTED_COST
	tell(["busted"], not boss_near())


## полицейский на смене бьёт мирного. Люди задачи и преступники не считаются
func _on_stimulus(kind: String, _pos: Vector3, info: Dictionary) -> void:
	if job != "police" or kind not in ["hit", "carHit"] or info.get("source", {}).get("kind") != "player":
		return
	var victim: Dictionary = info.get("victim", {})
	if victim.get("kind") != "npc":
		return
	var id := int(victim.get("id", 0))
	var n: Variant = game.sys("people").get_npc(id)
	if n == null or _hurt.has(id) or n.stat in ["criminal", "cop"] or task and task._npcs.has(id):
		return
	_hurt[id] = true
	peaceful_hit()


func peaceful_hit() -> void:
	hits += 1
	_cut += HIT_COST
	var hud := game.sys("hud")
	if hits < HITS:
		if hud:
			hud.toast(W.f("Ударил мирного: плата меньше. Ещё %d, и снимут со смены", [HITS - hits]), 5.0)
		return
	_sacked = true # не здесь: идёт разбор удара, людей задачи сейчас убирать нельзя


func _sack() -> void:
	_sacked = false
	var id := job
	end_shift("")
	_bans[id] = BAN
	_hurt.clear()
	var hud := game.sys("hud")
	if hud:
		hud.title(W.t("Снят со смены"), 6.0, W.t("Ты бил мирных людей. Вернись через 2 минуты"), Hud.RED)


## сколько с ещё не берут; для значка на карте
func ban_left(job_id: String) -> float:
	return float(_bans.get(job_id, 0.0))


## житель этой задачи: «поговорить» с ним не предлагаем
func is_mine(npc: int) -> bool:
	return task != null and task._npcs.has(npc)


# ---------- речь ----------

## реплики подряд; строк, которых нет в json, не ждём. done после последней
func tell(lines_: Array, by_radio := false, done := Callable()) -> void:
	for l: String in lines_:
		if has_line(l):
			_queue.append(["boss", l, by_radio])
	if done.is_valid():
		_after = done


func _drain(dt: float) -> void:
	_speaking = maxf(0.0, _speaking - dt)
	if _speaking > 0.0:
		return
	if not _queue.is_empty():
		var q: Array = _queue.pop_front()
		_speaking = _say(q[0], q[1], q[2]) + 0.3
	elif _after.is_valid():
		var f := _after
		_after = Callable()
		f.call()


## смена кончается: последняя реплика ещё знает свою работу
func _drain_now() -> void:
	if not _queue.is_empty():
		var q: Array = _queue.pop_back()
		_queue.clear()
		_speaking = _say(q[0], q[1], q[2])


func voice_file(line: String) -> String:
	return "res://assets/sounds/work/%s_%s.ogg" % [job, line]


func _say(who: String, line: String, by_radio: bool) -> float:
	var shown := text_of(line)
	if shown == "":
		return 0.0
	var sec := Hud.say_time(shown)
	var stream: AudioStream = load(voice_file(line)) if ResourceLoader.exists(voice_file(line)) else null
	if stream:
		sec = maxf(sec, stream.get_length())
	var music := game.sys("radio") if game else null
	if music and music.has_method("quiet"):
		music.quiet(sec)
	var people := game.sys("people") if game else null
	var hud := game.sys("hud") if game else null
	var id: int = who.to_int() if who.is_valid_int() else (boss.npc if who == "boss" and boss and not by_radio else 0)
	var n: Variant = people.get_npc(id) if people and id != 0 else null
	if n != null: # подпись над головой, как у жителей
		people.spoke.emit(id, {uz = _raw(line, "uz", shown), ru = _raw(line, "ru", shown), file = "", n = 0, reason = "work", voice = "", sec = sec})
	elif hud:
		hud.say(_name(who), shown, sec)
	if stream:
		_play(stream, n.pos if n != null else null)
	return sec


func _raw(line: String, lang: String, fallback: String) -> String:
	return str(jobs.get(job, {}).get("lines", {}).get(line, {}).get(lang, fallback))


func boss_name(job_id: String) -> String:
	var entry: Variant = jobs[job_id].get("boss", {}).get("name", "")
	return str(entry.get("uz" if Words.uz else "ru", "")) if entry is Dictionary else str(entry)


func _name(who: String) -> String:
	if who == "player":
		return who
	var book: Dictionary = jobs.get(job, {})
	var entry: Variant = book.get("boss", {}).get("name", "") if who == "boss" else book.get("cast", {}).get(who, who)
	return str(entry.get("uz" if Words.uz else "ru", who)) if entry is Dictionary else str(entry)


func _play(stream: AudioStream, pos: Variant) -> void:
	var bus: StringName = &"Voice" if AudioServer.get_bus_index(&"Voice") >= 0 else &"Master"
	if pos == null:
		if _speaker == null:
			_speaker = AudioStreamPlayer.new()
			add_child(_speaker)
		_speaker.bus = bus
		_speaker.stream = stream
		_speaker.play()
		return
	if _voice == null:
		_voice = AudioStreamPlayer3D.new()
		_voice.max_distance = VOICE_REACH
		_voice.unit_size = VOICE_REACH / 5.0
		add_child(_voice)
	_voice.bus = bus
	_voice.stream = stream
	_voice.global_position = pos + Vector3.UP * 1.6
	_voice.play()


# ---------- место и память ----------

func _place_file(id: String) -> Dictionary:
	var file := "res://assets/work/%s/place.json" % id
	var got: Variant = JSON.parse_string(FileAccess.get_file_as_string(file)) if FileAccess.file_exists(file) else null
	return got if got is Dictionary else {}


## {x, z, y, yaw в градусах, solid: [[x, y, z, ширина, высота, глубина, yaw], ...]}
func _read_place(id: String) -> Transform3D:
	var p: Dictionary = _place_file(id)
	if not p.has("x"):
		p = {build = {x = 271.0, z = 1069.0}, police = {x = -514.0, z = 970.0}, fire = {x = -453.0, z = 1180.0}}[id]
	return Transform3D(Basis(Vector3.UP, deg_to_rad(float(p.get("yaw", 0.0)))), Vector3(p.x, float(p.get("y", 0.0)), p.z))


func _solid(id: String) -> Array:
	if not _solids.has(id):
		var rows: Variant = _place_file(id).get("solid", [])
		_solids[id] = rows.filter(func(r: Variant) -> bool: return r is Array and r.size() >= 6) if rows is Array else []
	return _solids[id]


func _store() -> void:
	var save := game.sys("save") if game else null
	if save:
		save.store("work", _state.duplicate(true))


## посреди задачи не сохраняем: после загрузки герой не на смене
func _load() -> void:
	var save := game.sys("save") if game else null
	var kept: Variant = save.take("work") if save else null
	if kept is Dictionary:
		for key: String in _state:
			if kept.get(key) is Dictionary:
				_state[key] = kept[key].duplicate(true)

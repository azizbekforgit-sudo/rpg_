extends Node
## Розыск и службы 102/103. Старое: CrimeConfig, WantedService, DispatchService. Расстояния в метрах.
## Полицейских и медиков водит мозг жителей (people.duty), машины служб водит поток (traffic.dispatch).

signal changed(n: int)
signal busted(stars: int)

const POINTS := {"hit": 10, "theft": 20, "carjack": 20, "runOver": 25, "weapon": 30, "knockout": 40, "hitCop": 60, "downCop": 100}
const STARS := [20, 60, 140, 260, 420]
const STAR_HIDE := 10.0 ## с: полиция не видит столько, и гаснет одна звезда, потом следующая
const HUNT_WAIT := 25.0 ## с: отсчёт не идёт, пока первый экипаж едет к месту, но не дольше этого
const RESPONSE := [[2, 1], [2, 1], [2, 2], [2, 3], [2, 4]] ## пеших, машин
const ID_TIME := 300.0
const COP_RANGE := 300.0
const SIGHT := 40.0
const CAR_SIGHT := 60.0 ## м: патрульная машина видит дальше
const CAR_MOVED := 8.0 ## м: цель сдвинулась на столько, путь строим заново
const CAR_SEARCH := [30.0, 60.0] ## м: потеряла и ищет вокруг последнего места
const CAR_STOP := 15.0 ## м: ближе патруль встаёт, если игрок пеший или почти стоит
const CAR_PASS := 40.0 ## м: ближе дороги не подводят: встаёт, как только начала удаляться
const CREW_OUT := 60.0 ## м: ближе экипаж выходит из вставшей машины, если видит игрока
const CREW_IN := 6.0 ## м от машины: экипаж уже может сесть
const CREW_OUT_SPEED := 4.0 ## м/с
const CREW_BACK := 40.0 ## м: игрок уехал дальше, машина снова гонится
const MAX_CHASERS := 6 ## пеших полицейских разом
const CALL_TIME := 60.0
const MEDIC_DELAY := [20.0, 40.0]
const MAX_MEDIC_CALLS := 2
const AMBULANCE_WAIT := 45.0 ## с: машина скорой не доехала, медики приходят пешком
const DANGER_DIST := 30.0
const DANGER_TIME := 5.0
const SPAWN_GAP := 30.0
const CAR_GAP := 15.0
const STORY_GAP := 3.0
const RETARGET := 3.0
const FREE := ["Walk", "Job", "Duty", "Watch"]
const QUIET := 60.0 ## с: столько милиционер не болтает после погони
const CORNER_NEAR := 30.0 ## м от игрока: ближе новые не появляются, даже за спиной
const PLAYER := 0 ## «кого искать» в вызове: игрок. Номера жителей с единицы, -1 неизвестно кто
const DOOR_SIDE := 1.9 ## м от середины машины: выходят к тротуару, а не на дорогу

var game: Game
var stars: int:
	get:
		return stars_for(_rec.points)

var _rec := new_record()
var _shown := 0
var _clock := 0.0
var _tick := 0.0
var _slow := 0.0
var _tasks := {} ## npc id -> {type, player, npc, pos}
var _cars := {} ## id машины потока -> вышли ли
var _goals := {} ## id машины -> последнее известное место, к которому едет
var _near := {} ## id машины -> сколько было до игрока секунду назад
var _crews := {} ## id машины -> [номера вышедших]
var _calls: Array = []
var _medics := {} ## npc id лежачего -> {pos, at, sent, car (номер машины скорой, -1 нет, -2 не звали), car_at}
var _dangers: Array = []
var _spawned := {} ## роль -> когда
var _guards := {}
var _last_car := -INF
var _plan := {} ## этап police: {cars, retarget_at}
var _freeze := 0.0


# ---------- чистые функции ----------

static func new_record() -> Dictionary:
	return {points = 0, unseen_from = 0.0, last_seen = null, ids = {}, story = {}, hunt_from = -INF}


static func stars_for(points: int) -> int:
	var n := 0
	for i in STARS.size():
		if points >= STARS[i]:
			n = i + 1
	return n


static func add_record(r: Dictionary, crime_name: String, id: String, now: float, pos: Variant) -> bool:
	if not POINTS.has(crime_name):
		return false
	if id != "":
		for k: String in r.ids.keys():
			if now - r.ids[k] > ID_TIME:
				r.ids.erase(k)
		if r.ids.has(id):
			return false
		r.ids[id] = now
	r.points += POINTS[crime_name]
	r.unseen_from = now
	if pos != null:
		r.last_seen = pos
	return true


## звезда гаснет через STAR_HIDE без видимости; очки без звезды так же
static func decay(r: Dictionary, now: float) -> void:
	var story: Dictionary = r.story
	if not story.is_empty():
		# не раньше first; каждая звезда после hide секунд вне глаз полиции
		if r.points > 0 and now >= story.first and now - maxf(r.unseen_from, story.off_at) >= story.hide:
			story.off_at = now
			var n := stars_for(r.points)
			r.points = STARS[n - 2] if n >= 2 else 0
		if r.points <= 0:
			r.last_seen = null
		return
	while r.points > 0:
		var n := stars_for(r.points)
		var from := maxf(r.unseen_from, r.get("hunt_from", -INF))
		if now - from < STAR_HIDE:
			return
		r.unseen_from = from + STAR_HIDE
		r.points = STARS[n - 2] if n >= 2 else 0
	r.last_seen = null


static func crime_of(kind: String, victim_stat: String) -> String:
	var cop := victim_stat == "cop"
	match kind:
		"hit", "fight":
			return "hitCop" if cop else "hit"
		"down":
			return "downCop" if cop else "knockout"
		"carHit":
			return "runOver"
		"carjack":
			return "carjack"
		"shot", "aim":
			return "weapon"
	return ""


# ---------- договор ----------

func seen(pos: Vector3) -> void:
	if _rec.points > 0:
		_rec.last_seen = pos
		_rec.unseen_from = _clock
		_on_spot()


## полиция на месте: с этой минуты считаем, сколько она не видит игрока
func _on_spot() -> void:
	_rec.hunt_from = minf(_rec.hunt_from, _clock)


func last_seen() -> Variant:
	return _rec.last_seen


func clear() -> void:
	_rec = new_record()
	_publish()


## глава: свой розыск со своими правилами; {} снять. Пока идёт, обычные преступления не копятся
func story(rules: Dictionary, pos: Variant = null) -> void:
	if rules.is_empty():
		_rec = new_record()
		_end_story()
	else:
		_rec = new_record()
		_rec.points = STARS[clampi(rules.stars, 1, STARS.size()) - 1]
		_rec.unseen_from = _clock
		_rec.last_seen = pos
		_rec.story = {first = _clock + float(rules.first), hide = float(rules.hidden_for), off_at = 0.0}
		_plan = {cars = int(rules.get("cars", 0)), retarget_at = 0.0}
		_last_car = -INF
	_publish()


func report(crime_name: String, pos: Variant = null, crime_id: String = "") -> bool:
	var chapter := game.sys("story") if game else null
	if not _rec.story.is_empty() or (chapter and chapter.busy()):
		return false
	var before := stars
	var added := add_record(_rec, crime_name, crime_id, _clock, pos)
	if added:
		if before == 0 and stars > 0:
			_rec.hunt_from = _clock + HUNT_WAIT
		_publish()
	return added


## преступление игрока, увиденное свидетелем
func crime(kind: String, victim_stat: String, pos: Vector3, crime_id: String = "") -> bool:
	var what := crime_of(kind, victim_stat)
	return what != "" and report(what, pos, crime_id)


## что увидел сам полицейский или охранник
func witness(npc_id: int, stat: String, s: Dictionary) -> void:
	if stat != "cop" and stat != "guard":
		return
	var by_player: bool = s.get("player", true)
	var id := "%s/%s/%s" % [s.kind, s.get("victim", 0), s.get("time", 0)]
	if stat == "guard":
		if (s.kind == "fight" or s.kind == "hit") and _clock - _guards.get(npc_id, -INF) > 30.0:
			_guards[npc_id] = _clock
			call_service("102", s.pos)
			if by_player:
				crime(s.kind, str(s.get("victim_stat", "")), s.pos, id)
		return
	var me: bool = int(s.get("victim", 0)) == npc_id and not s.get("victim_player", false) # ударили его самого: видеть не надо
	if not me and (not s.get("seen", false) or float(s.get("dist", 0.0)) > SIGHT):
		return
	if by_player:
		crime(s.kind, str(s.get("victim_stat", "")), s.pos, id)
		if stars > 0:
			seen(s.pos)
			if (not _tasks.has(npc_id) and _chasers() < 2) or (me and not _tasks.get(npc_id, {}).get("player", false)):
				_assign(npc_id, {type = "police", player = true, npc = -1, pos = s.pos})
	elif _tasks.has(npc_id):
		return
	elif s.get("victim_player", false) and s.kind == "hit" and stars == 0 and str(s.get("source_stat", "")) != "cop": # героя бьют на глазах
		_assign(npc_id, {type = "police", player = false, npc = int(s.get("source", -1)), pos = s.pos})
	elif s.get("criminal", false) and crime_of(s.kind, "") != "":
		_assign(npc_id, {type = "police", player = false, npc = int(s.get("source", -1)), pos = s.pos})


## offender: кого описал свидетель: номер жителя, PLAYER или -1
func call_service(service: String, pos: Vector3, offender: int = -1) -> bool:
	if service == "102":
		var chapter := game.sys("story")
		if chapter and chapter.busy() and game.focus().global_position.distance_to(pos) < 300 * U.STUD:
			return true
		_calls.append({pos = pos, npc = offender, at = _clock})
		return true
	if service == "103":
		var people := game.sys("people")
		if people == null:
			return false
		var victim := -1
		var best := 10.0
		for npc: Variant in people.near(pos, 10.0):
			var d: Dictionary = _npc(npc if npc is int else npc.id)
			if d.get("state") == "Down" and d.pos.distance_to(pos) <= best:
				victim = npc if npc is int else npc.id
				best = d.pos.distance_to(pos)
		if victim < 0 or _medics.has(victim) or _medics.size() >= MAX_MEDIC_CALLS:
			return false
		_medics[victim] = {pos = pos, at = _clock + randf_range(MEDIC_DELAY[0], MEDIC_DELAY[1]), sent = false, car = -2, car_at = 0.0}
		return true
	return false


## стрельба, драка: медики ждут в стороне
func danger_at(pos: Vector3) -> void:
	_dangers.append({pos = pos, at = _clock})


func danger(pos: Vector3) -> bool:
	for d: Dictionary in _dangers:
		if _clock - d.at < DANGER_TIME and d.pos.distance_to(pos) < DANGER_DIST:
			return true
	return false


func finish(npc_id: int) -> void:
	var task: Variant = _tasks.get(npc_id)
	_tasks.erase(npc_id)
	if task != null and task.type == "medic":
		for other: Dictionary in _tasks.values():
			if other.type == "medic" and other.npc == task.npc:
				return
		_medics.erase(task.npc)


func arrest(npc_id: int) -> void:
	var task: Variant = _tasks.get(npc_id)
	if task == null:
		return
	var people := game.sys("people")
	if not task.player:
		_lead_away(npc_id, task.npc)
		return
	var n := stars
	clear()
	_drop_tasks()
	_freeze = 2.0
	game.sys("state").hold("arrest", "ARREST")
	var hud := game.sys("hud")
	if hud:
		hud.busted()
	var economy := game.sys("economy")
	if economy:
		economy.busted(n)
	busted.emit(n)


## задержанный не исчезает: милиционер уводит его с глаз
func _lead_away(cop: int, who: int) -> void:
	_tasks.erase(cop)
	var people := game.sys("people")
	var brain := game.sys("brain")
	var n: Variant = people.get_npc(who) if people else null
	if n == null or brain == null:
		return
	brain.director._release(who)
	brain.hold(who)
	people.tell(cop, "Siz ushlandingiz. Yuring, bo'limga!", "Вы задержаны. Пройдёмте в отделение!")
	_assign(cop, {type = "police", player = false, npc = who, pos = n.pos, lead = true})


## полицейский просит машину (долго бежит за машиной)
func car(pos: Vector3) -> void:
	if stars > 0 and _plan.is_empty() and _cars.size() <= RESPONSE[stars - 1][1]:
		_dispatch_car(pos)


func map_marks() -> Array:
	var out := []
	var traffic := game.sys("traffic")
	if traffic:
		for id: Variant in _cars:
			var info: Dictionary = traffic.get_car(id)
			if not info.is_empty():
				out.append({icon = "police", text = "П", pos = info.pos, color = Color(0.35, 0.59, 1.0)})
	return out


func start() -> void:
	var args := OS.get_cmdline_user_args() # только для снимков: --wanted 3
	var at := args.find("--wanted")
	if game.testing and at >= 0 and at + 1 < args.size():
		get_tree().create_timer(0.5).timeout.connect(_demo.bind(int(args[at + 1])))
	var player := game.sys("player")
	if player and player.has_signal("died"):
		player.died.connect(clear)


# ---------- наряды ----------

func _demo(level: int) -> void:
	_rec.points = STARS[clampi(level, 1, STARS.size()) - 1]
	seen(game.focus().global_position)
	_publish()


func _npc(id: int) -> Dictionary:
	var people := game.sys("people")
	var info: Variant = people.get_npc(id) if people else null
	if info == null or info is Dictionary:
		return info if info else {}
	return {state = info.state, stat = info.stat, pos = info.pos, role = info.role} # у S3 это объект Npc


func _publish() -> void:
	var n := stars
	if n != _shown:
		_shown = n
		if n == 0 and _plan.is_empty():
			_dismiss_cars()
		changed.emit(n)


func _assign(npc_id: int, task: Dictionary) -> void:
	_tasks[npc_id] = task
	var brain := game.sys("brain") # наряд ведёт мозг S3
	if brain:
		brain.duty(npc_id, task)


func _drop_tasks() -> void:
	var brain := game.sys("brain")
	var people := game.sys("people")
	for id: int in _tasks.keys():
		if _tasks[id].player:
			_tasks.erase(id)
			var n: Variant = people.get_npc(id) if people else null
			if n != null:
				n.afraid_until = people.now() + QUIET # минуту после погони не болтает
			if brain:
				brain.duty(id, {})


## звёзд нет: патрули глушат сирену и едут по своим делам
func _dismiss_cars() -> void:
	var traffic := game.sys("traffic") if game else null
	if traffic and traffic.has_method("dismiss"):
		for id: int in _cars:
			traffic.dismiss(id)
	_cars.clear()
	_goals.clear()
	_near.clear()
	_crews.clear()


func _end_story() -> void:
	_dismiss_cars()
	_plan = {}
	if game:
		_drop_tasks()


func _chasers() -> int:
	var n := 0
	for t: Dictionary in _tasks.values():
		if t.player:
			n += 1
	return n


func _spawn_service(role: String, pos: Vector3) -> int:
	var people := game.sys("people")
	if people == null:
		return -1
	if people.has_method("spawn_service"):
		return people.spawn_service(role, pos)
	var models: Array = people.service_models(role) if people.has_method("service_models") else []
	if models.is_empty():
		return -1
	var id: int = people.spawn(models.pick_random(), pos, {role = role, ejected = true})
	return id if id > 0 else -1


## тротуар в 45–70 м, которого игрок не видит; INF: сейчас такого нет, попробуем через секунду
func corner(pos: Vector3) -> Vector3:
	var people := game.sys("people")
	for i in 12:
		var node := FootGraph.nearest(pos + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(45.0, 70.0))
		if node and FootGraph.pos[node].distance_to(game.focus().global_position) > CORNER_NEAR and not people.watched(FootGraph.pos[node]):
			return FootGraph.pos[node]
	return Vector3.INF


## ближайшие свободные этой службы; не хватает — новые выходят из-за угла
func _units(stat: String, role: String, pos: Vector3, n: int) -> Array:
	var people := game.sys("people")
	if people == null:
		return []
	var list := []
	var all := 0
	for npc: Variant in people.near(pos, COP_RANGE):
		var id: int = npc if npc is int else npc.id
		var d := _npc(id)
		all += 1 if d.get("stat") == stat else 0
		if d.get("stat") == stat and not _tasks.has(id) and d.get("state") in FREE:
			list.append([d.pos.distance_to(pos), id])
	list.sort()
	var out := []
	for item: Array in list.slice(0, n):
		out.append(item[1])
	if out.size() < n and _clock - _spawned.get(role, -INF) >= SPAWN_GAP:
		for i in mini(n - out.size(), MAX_CHASERS - all):
			var at := corner(pos)
			var id := _spawn_service(role, at) if at.is_finite() else -1
			if id >= 0:
				_spawned[role] = _clock
				out.append(id)
	return out


func _dispatch_car(pos: Vector3) -> void:
	var traffic := game.sys("traffic")
	if traffic == null:
		return
	_last_car = _clock
	var id: int = traffic.dispatch("police", pos)
	if id >= 0:
		_cars[id] = false


## экипаж в машине видит: не дальше far и прямой луч
func _sees(from: Vector3, far := SIGHT) -> bool:
	var focus: Node3D = game.focus()
	var enter := game.sys("enter")
	if enter and enter.high(): # высоко в вертолёте
		return false
	var to := focus.global_position + Vector3.UP
	if to.distance_to(from) > far:
		return false
	var query := PhysicsRayQueryParameters3D.create(from + Vector3.UP, to, Layers.SIGHT_MASK)
	if focus is CollisionObject3D:
		query.exclude = [(focus as CollisionObject3D).get_rid()]
	var hit := focus.get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty() or hit.collider == focus


func _story_police() -> void:
	var pos: Variant = _rec.last_seen
	if stars == 0 or pos == null:
		return
	var traffic := game.sys("traffic")
	if traffic == null:
		return
	var move: bool = _clock >= _plan.retarget_at
	if move:
		_plan.retarget_at = _clock + RETARGET
	for id: int in _cars:
		var info: Dictionary = traffic.get_car(id)
		if not info.is_empty() and _sees(info.pos):
			seen(game.focus().global_position)
		if move and not _cars[id]:
			traffic.retarget(id, _rec.last_seen)
	if _cars.size() < _plan.cars and _clock - _last_car >= STORY_GAP:
		_dispatch_car(pos)


func _forget_car(id: int) -> void:
	_cars.erase(id)
	_goals.erase(id)
	_near.erase(id)
	_crews.erase(id)


## экипаж на улице. Игрок уехал: бегут к машине, садятся и гонятся снова. true: машина пока стоит
func _crew_waits(id: int, info: Dictionary, here: Vector3) -> bool:
	var crew: Array = _crews.get(id, []).filter(func(npc: int) -> bool: return _tasks.has(npc))
	_crews[id] = crew
	if crew.is_empty(): # садиться некому
		game.sys("traffic").dismiss(id)
		_forget_car(id)
		return true
	var gone: bool = not _catchable() and info.pos.distance_to(here) > CREW_BACK
	for npc: int in crew:
		if gone:
			_tasks[npc].back = info.pos
		else:
			_tasks[npc].erase("back")
	if not gone or not crew.all(func(npc: int) -> bool: return _npc(npc).get("pos", Vector3.INF).distance_to(info.pos) < CREW_IN):
		return true
	for npc: int in crew:
		game.sys("people").despawn(npc)
	_crews.erase(id)
	_cars[id] = false
	_goals.erase(id)
	return false


## где встают вышедшие: у правого борта, со стороны тротуара
static func _doors(info: Dictionary) -> Array:
	var look: Vector3 = info.get("look", Vector3.FORWARD)
	look.y = 0.0
	look = look.normalized()
	var side: Vector3 = info.pos + look.cross(Vector3.UP) * DOOR_SIDE
	return [side + look * 0.8, side - look * 0.8]


## патрули вне миссий, раз в секунду: видят игрока, едут за ним; потеряли, едут к последнему месту и ищут вокруг
func _patrol() -> void:
	var traffic := game.sys("traffic")
	if traffic == null or stars == 0:
		return
	var here: Vector3 = game.focus().global_position
	for id: int in _cars.keys():
		var info: Dictionary = traffic.get_car(id)
		if info.is_empty():
			continue # уберёт _unload
		var sees := _sees(info.pos, CAR_SIGHT)
		if sees:
			seen(here)
		if info.arrived:
			_on_spot()
		if _cars[id] and _crew_waits(id, info, here): # экипаж вышел
			continue
		var dist: float = info.pos.distance_to(here)
		var away: bool = dist > _near.get(id, INF)
		_near[id] = dist
		if sees and not info.arrived and _catchable() and (dist < CAR_STOP or (dist < CAR_PASS and away)):
			traffic.halt(id) # мимо не проезжает: дальше выйдет экипаж
			continue
		if _rec.last_seen == null:
			continue
		var last: Vector3 = _rec.last_seen
		var goal := last
		if _goals.has(id) and _goals[id].distance_to(last) < CAR_MOVED:
			if not info.arrived or sees:
				continue
			goal += Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(CAR_SEARCH[0], CAR_SEARCH[1])
		_goals[id] = last
		if not traffic.retarget(id, goal) and goal == last: # вызов у потока кончился: пришлём другую
			_forget_car(id)


## игрок пеший или почти остановился: полиции есть смысл выходить из машины
func _catchable() -> bool:
	var enter := game.sys("enter")
	var heli: Heli = enter.heli_of_player() if enter else null
	if heli:
		return heli.grounded
	var mine: Node3D = enter.car_of_player() if enter else null
	return mine == null or absf(mine.speed) < CREW_OUT_SPEED


func _want_police() -> void:
	if not _plan.is_empty():
		_story_police()
		return
	_patrol()
	if stars == 0 or _rec.last_seen == null:
		return
	var pos: Vector3 = _rec.last_seen
	var response: Array = RESPONSE[stars - 1]
	if _clock - _last_car >= CAR_GAP and _cars.size() < response[1]:
		_dispatch_car(pos)
	var need: int = response[0] - _chasers()
	if need > 0:
		for id: int in _units("cop", "police", pos, need):
			_assign(id, {type = "police", player = true, npc = -1, pos = pos})


## машина доехала: выходят двое и получают наряд. Вне миссий только если игрок рядом и его можно догнать пешком
func _unload() -> void:
	var traffic := game.sys("traffic")
	if traffic == null:
		return
	for id: int in _cars.keys():
		var info: Dictionary = traffic.get_car(id)
		if info.is_empty():
			_forget_car(id)
		elif info.arrived and not _cars[id]:
			if _plan.is_empty() and not (_catchable() and info.pos.distance_to(game.focus().global_position) < CREW_OUT and _sees(info.pos)):
				continue
			if stars == 0 or _chasers() >= MAX_CHASERS:
				continue
			_cars[id] = true
			_crews[id] = []
			var pos: Vector3 = _rec.last_seen if _rec.last_seen != null else info.pos
			for at: Vector3 in _doors(info):
				var npc := _spawn_service("police", at)
				if npc >= 0:
					_crews[id].append(npc)
					_assign(npc, {type = "police", player = true, npc = -1, pos = pos})


## скорая: машина едет к лежащему, у места выходят двое. Не проехать: медики приходят пешком
func _ambulance(c: Dictionary) -> Array:
	var traffic := game.sys("traffic")
	if c.car == -2:
		c.car = traffic.dispatch("ambulance", c.pos) if traffic else -1
		c.car_at = _clock
	if c.car >= 0 and _clock - c.car_at < AMBULANCE_WAIT:
		var info: Dictionary = traffic.get_car(c.car)
		if not info.is_empty():
			if not info.arrived:
				return []
			c.car = -1 # эта машина свою пару уже высадила
			var out := []
			for side: int in [-1, 1]:
				var id := _spawn_service("medic", info.pos + Vector3(side * 7 * U.STUD, 0, 0))
				if id > 0:
					out.append(id)
			return out
	c.car = -1
	return _units("medic", "medic", c.pos, 2)


func _step() -> void:
	_dangers = _dangers.filter(func(d: Dictionary) -> bool: return _clock - d.at < DANGER_TIME)
	for id: int in _tasks.keys():
		var d := _npc(id)
		if d.is_empty() or d.get("state") == "Down":
			finish(id)
		elif _tasks[id].player and _rec.last_seen != null and d.pos.distance_to(_rec.last_seen) < 15.0:
			_on_spot()
	_unload()
	_want_police()
	for i in range(_calls.size() - 1, -1, -1):
		var c: Dictionary = _calls[i]
		if c.npc == PLAYER and stars > 0: # за ним уже гонятся
			_calls.remove_at(i)
			continue
		var list := _units("cop", "police", c.pos, 1)
		if not list.is_empty():
			_assign(list[0], {type = "police", player = c.npc == PLAYER, npc = c.npc, pos = c.pos, warn = c.npc == PLAYER})
			_calls.remove_at(i)
		elif _clock - c.at > CALL_TIME:
			_calls.remove_at(i)
	for victim: int in _medics.keys():
		var c: Dictionary = _medics[victim]
		if _npc(victim).get("state") != "Down":
			_medics.erase(victim)
		elif not c.sent and _clock >= c.at:
			for id: int in _ambulance(c):
				c.sent = true
				_assign(id, {type = "medic", player = false, npc = victim, pos = c.pos})
		elif c.sent:
			c.sent = _tasks.values().any(func(t: Dictionary) -> bool: return t.type == "medic" and t.npc == victim)


func _physics_process(dt: float) -> void:
	_clock += dt
	if _freeze > 0.0:
		_freeze -= dt
		if _freeze <= 0.0:
			game.sys("state").release("arrest")
	_tick += dt
	if _tick >= 0.5:
		_tick = 0.0
		decay(_rec, _clock)
		_publish()
	_slow += dt
	if _slow >= 1.0:
		_slow = 0.0
		_step()

extends Node
## Розыск и службы 102/103. Старое: CrimeConfig, WantedService, DispatchService. Расстояния в метрах.
## Полицейских и медиков водит мозг жителей (people.duty), машины служб водит поток (traffic.dispatch).

signal changed(n: int)
signal busted(stars: int)
signal crime(kind: String, at: Vector3) ## что сделал игрок: hit_person, shot, beat, ram_police, steal_car; stars: прибавилась звезда

const Words := preload("res://scripts/game/words.gd")
const Pursuit := preload("res://scripts/game/pursuit.gd")
const POINTS := {"hit": 10, "theft": 20, "carjack": 20, "beat": 20, "armed": 20, "weapon": 30, "shot": 30, "knockout": 40,
	"beatStaff": 60, "runOver": 60, "ram": 60, "hitCop": 60, "downCop": 100}
const WHY := {"hit": "удар", "theft": "кража в магазине", "carjack": "угон машины", "beat": "избиение", "armed": "оружие в руках",
	"weapon": "угроза оружием", "shot": "стрельба в городе", "knockout": "избиение", "beatStaff": "избиение продавца",
	"runOver": "сбил человека", "ram": "таран патрульной машины", "hitCop": "нападение на милиционера", "downCop": "избил милиционера"}
const IN_MISSION := ["beat", "beatStaff", "runOver", "hitCop", "downCop", "ram"] ## остальное в миссии бывает по заданию
const CHASES := ["chase", "police", "race", "escape", "fight"] ## этапы, где дерутся и таранят по заданию
const WITNESS := 60.0 ## м
const HEARD := {"shot": 60.0} ## м: слышно тем, кто не видел; остальное на HEARD_LESS
const HEARD_LESS := 20.0
const SEEN_WAIT := 2.0 ## с: очевидец набирает 102
const HEARD_WAIT := [8.0, 15.0] ## с: услышал, убежал, позвонил
const BEATEN := 2 ## ударов: это уже избиение
const DEFENCE := 60.0 ## с: кто ударил первым, того бить можно
const RED_FINE := 50000
const GUN_SEE := 15.0 ## м: милиционер замечает оружие в руке
const GUN_TIME := 6 ## с на то, чтобы убрать
const STARS := [20, 60, 140, 260, 420]
const STAR_HIDE := 10.0 ## с: полиция не видит столько, и гаснет одна звезда, потом следующая
const HUNT_WAIT := 25.0 ## с: отсчёт не идёт, пока первый экипаж едет к месту, но не дольше этого
const RESPONSE := [[2, 1], [2, 1], [2, 2], [2, 3], [2, 4]] ## пеших, машин
# ===== игрок в машине: погоня и «зажали» =====
const CHASE_CARS := [1, 2, 3, 4, 4] ## машин в погоне по звёздам
const CHASE_GAP := 6.0 ## с между новыми машинами погони
const BOARDED := 5.0 ## с: только что сел, из машины не арестуют
const PIN_SPEED := 8.0 ## км/ч: медленнее считаем, что зажали
const PIN_FREE := 15.0 ## км/ч: вырвался, отсчёт заново
const PIN_TIME := [3.0, 3.0, 3.0, 2.0, 2.0] ## с по звёздам
const PIN_CAR := 6.0 ## м между серединами машин
const PIN_COP := 1.6 ## м от милиционера до кузова
const STAND_SPEED := 1.0 ## м/с: пеший стоит
# ==============================================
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
const FREEZE := 2.6 ## с: «Вас поймали», последняя секунда темнеет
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
var _pending := {} ## преступление -> {name, pos, at, who}: свидетель звонит
var _blows := {} ## житель -> сколько раз игрок его ударил
var _attackers := {} ## житель -> когда первым ударил игрока
var _ran := {} ## житель -> когда игрок его сбил
var _gun_for := 0 ## с: милиционер видит оружие в руке
var _stared := {}
var _red_at := -INF
var _why := "" ## за что последняя звезда
var _plan := {} ## этап police: {cars, retarget_at}
var _freeze := 0.0
var _taken := {} ## арест вне миссии: {stars, why}
var pursuit: Node ## машины погони (pursuit.gd)
var _boarded := -INF ## когда сел в машину
var _pinned := 0.0 ## с: сколько зажат
var _hands := false ## игрок сдаётся, руки вверх
var _hands_until := -INF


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
	_pending.clear()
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
	if _muted(crime_name):
		return false
	var before := stars
	var added := add_record(_rec, crime_name, crime_id, _clock, pos)
	if added:
		if _driving() != null and stars == 1: # от пешего милиционера на машине не сдаются: сразу погоня
			_rec.points = STARS[1]
		if before == 0 and stars > 0:
			_rec.hunt_from = _clock + HUNT_WAIT
		_publish()
		if stars > before:
			_why = WHY.get(crime_name, "")
			var hud := game.sys("hud") if game else null
			if hud and _why != "":
				hud.toast(Words.f("Розыск: %s", [Words.t(_why)]), 3.0)
			crime.emit("stars", pos if pos != null else Vector3.ZERO)
	return added


## сейчас это не считаем: погоня по сюжету или так велит задание
func _muted(crime_name: String) -> bool:
	if not _rec.story.is_empty():
		return true
	var work := game.sys("work") if game else null
	if work and work.job == "police" and work.task != null: # на службе милиционер: таранит и задерживает по задаче
		return true
	var chapter := game.sys("story") if game else null
	return chapter != null and chapter.busy() and (crime_name not in IN_MISSION or chapter.stage_type() in CHASES)


## всё, что случилось в городе (people.stimulus): выбираем дела игрока
func _on_act(kind: String, pos: Vector3, data: Dictionary) -> void:
	var s := {kind = kind, pos = pos, source = data.get("source", {}), victim = data.get("victim", {})}
	var people := game.sys("people")
	var n: Variant = people.get_npc(s.victim.id) if s.victim.get("kind") == "npc" else null
	if s.source.get("kind") == "npc":
		if s.kind == "hit" and s.victim.get("kind") == "player" and not _blows.has(s.source.get("id")):
			_attackers[s.source.get("id")] = _clock
		return
	if s.source.get("kind") != "player":
		return
	var id: int = n.id if n != null else 0
	var work := game.sys("work")
	if n != null and work and work.busy() and work.is_mine(id): # людей задачи считает сама работа
		return
	match s.kind:
		"shot":
			crime.emit("shot", s.pos)
			_offence("shot", s.pos, 0, "shot/%d" % int(_clock / 30.0))
		"aim":
			_offence("weapon", s.pos, id, "aim/%d" % id)
		"carjack":
			crime.emit("steal_car", s.pos)
			_offence("carjack", s.pos, id, "jack/%d" % id)
			if n != null and n.stat == "cop": # вытащили из патрульной: падает, встаёт и только потом кричит
				game.sys("brain").force(n, "Fall")
		"carHit":
			if n == null or n.stat == "criminal":
				return
			_ran[id] = _clock
			crime.emit("hit_person", s.pos)
			_offence("runOver", s.pos, id, "run/%d" % id)
		"hit", "down":
			if n == null or n.stat == "criminal" or _clock - _attackers.get(id, -INF) < DEFENCE or _clock - _ran.get(id, -INF) < 2.0:
				return
			_blows[id] = _blows.get(id, 0) + 1
			if s.kind == "hit":
				crime.emit("hit_person", s.pos)
			if n.stat == "cop":
				_offence("hitCop" if s.kind == "hit" else "downCop", s.pos, 0, "%sCop/%d" % [s.kind, id])
			elif _blows[id] >= BEATEN or s.kind == "down":
				crime.emit("beat", s.pos)
				_offence("beatStaff" if n.role == "seller" or n.stat == "guard" else "beat", s.pos, id, "beat/%d" % id)


## нарушение: звезда, если видел милиционер, или после звонка свидетеля. Никто не видел и не слышал: сошло с рук
func _offence(name_: String, pos: Vector3, victim: int, id: String) -> void:
	if _muted(name_) or _pending.has(id) or _clock - _rec.ids.get(id, -INF) < ID_TIME:
		return
	if _police_sees(pos):
		report(name_, pos, id)
		seen(game.focus().global_position)
		return
	var w := _who_saw(pos, victim, HEARD.get(name_, HEARD_LESS))
	if not w.is_empty():
		_pending[id] = {name = name_, pos = pos, at = _clock + w.wait, who = w.id}


## милиционер или патруль в WITNESS м, и между ними нет стены
func _police_sees(pos: Vector3) -> bool:
	var people := game.sys("people")
	var brain := game.sys("brain")
	if people == null or brain == null:
		return false
	for n: Variant in people.near(pos, WITNESS):
		if n.stat == "cop" and n.hp > 0 and n.state != "Down" and brain.can_see(n.pos, pos):
			return true
	var registry := game.sys("registry")
	return registry != null and registry.near(pos, WITNESS).any(func(e: Dictionary) -> bool:
		return e.kind == "police" and e.driver not in ["", "player"] and brain.can_see(e.pos, pos))


## {id, wait}: кто видел; нет таких, кто слышал (или сам пострадавший): убегает и звонит
func _who_saw(pos: Vector3, victim: int, heard: float) -> Dictionary:
	var people := game.sys("people")
	var brain := game.sys("brain")
	var ear := 0
	for n: Variant in people.near(pos, WITNESS):
		if n.hp <= 0 or n.state == "Down" or n.seat >= 0 or n.story or n.role == "child" or n.stat == "criminal" or brain.is_held(n):
			continue
		if n.id != victim and brain.can_see(n.pos, pos):
			return {id = n.id, wait = SEEN_WAIT}
		if ear == 0 and n.pos.distance_to(pos) <= heard:
			ear = n.id
	if ear == 0:
		return {}
	var who: Variant = people.get_npc(ear)
	if who.state in ["Walk", "Job", "Talk", "Watch"]:
		brain.force(who, "Flee", {pos = pos, enemy = {kind = "player", id = 1}})
	return {id = ear, wait = randf_range(HEARD_WAIT[0], HEARD_WAIT[1])}


## дозвонились. Свидетеля успели вырубить: звонка нет
func _dial() -> void:
	for id: String in _pending.keys():
		var c: Dictionary = _pending[id]
		if _clock < c.at:
			continue
		_pending.erase(id)
		var d := _npc(c.who)
		if not d.is_empty() and d.state != "Down":
			report(c.name, c.pos, id)


## игрок протаранил патрульную машину (crash.gd)
func ram(pos: Vector3) -> void:
	crime.emit("ram_police", pos)
	if report("ram", pos, "ram/%d" % int(_clock / 30.0)):
		seen(game.focus().global_position)


## игрок проехал на красный (npc_chatter.gd): штраф, если это видит милиция
func red_light(pos: Vector3) -> void:
	if _clock - _red_at < 20.0 or _muted("runOver") or not _police_sees(pos):
		return
	_red_at = _clock
	var economy := game.sys("economy")
	if economy:
		economy.fine(RED_FINE, "redLight", "проезд на красный")


## оружие в руке, раз в секунду: в магазине и школе сразу нарушение, на улице милиционер сначала просит убрать
func _watch_gun() -> void:
	var combat := game.sys("combat")
	if combat == null or combat.weapons == null or not combat.weapons.armed or _muted("armed"):
		_gun_for = 0
		return
	var people := game.sys("people")
	var brain := game.sys("brain")
	var pos: Vector3 = game.sys("player").global_position
	var shop := game.sys("shop")
	var blocks := game.sys("blocks")
	var house: int = blocks.house_at(pos) if blocks else -1
	if (shop and shop.inside(pos)) or (house >= 0 and blocks.houses[house].type in ["S", "T"]):
		_offence("armed", pos, 0, "armed/%d" % int(_clock / 60.0))
		return
	var cop: Variant = null
	for n: Variant in people.near(pos, GUN_SEE):
		if not brain.can_see(n.pos, pos):
			continue
		if n.stat == "cop" and n.hp > 0 and not _tasks.has(n.id):
			cop = n if cop == null else cop
		elif n.state in ["Walk", "Job"] and not n.story and not brain.is_held(n) and _clock - _stared.get(n.id, -INF) > 60.0:
			_stared[n.id] = _clock
			brain.force(n, "Watch", {pos = pos, enemy = {kind = "player", id = 1}, duration = 4.0})
	if cop == null or stars > 0:
		_gun_for = 0
		return
	_gun_for += 1
	people.face(cop.id, pos)
	if _gun_for == 1:
		people.tell(cop.id, "Qurolni yashiring! Darhol!", "Уберите оружие! Немедленно!")
	elif _gun_for > GUN_TIME:
		_gun_for = 0
		_offence("armed", pos, 0, "armed/%d" % int(_clock / 60.0))


## что увидел сам полицейский или охранник
func witness(npc_id: int, stat: String, s: Dictionary) -> void:
	if stat != "cop" and stat != "guard":
		return
	var by_player: bool = s.get("player", true)
	if stat == "guard":
		if (s.kind == "fight" or s.kind == "hit") and _clock - _guards.get(npc_id, -INF) > 30.0:
			_guards[npc_id] = _clock
			call_service("102", s.pos, PLAYER if by_player else -1)
		return
	var me: bool = int(s.get("victim", 0)) == npc_id and not s.get("victim_player", false) # ударили его самого: видеть не надо
	if not me and (not s.get("seen", false) or float(s.get("dist", 0.0)) > SIGHT):
		return
	if by_player:
		if stars > 0: # звезду дал _on_act
			seen(s.pos)
			if (not _tasks.has(npc_id) and _chasers() < 2) or (me and not _tasks.get(npc_id, {}).get("player", false)):
				_assign(npc_id, {type = "police", player = true, npc = -1, pos = s.pos, saw = me or float(s.get("dist", INF)) <= NpcDuty.SAW_DIST})
	elif _tasks.has(npc_id):
		return
	elif s.get("victim_player", false) and s.kind == "hit" and stars == 0 and str(s.get("source_stat", "")) != "cop": # героя бьют на глазах
		_assign(npc_id, {type = "police", player = false, npc = int(s.get("source", -1)), pos = s.pos})
	elif s.get("criminal", false) and crime_of(s.kind, "") != "":
		_assign(npc_id, {type = "police", player = false, npc = int(s.get("source", -1)), pos = s.pos})


## offender: кого описал свидетель: номер жителя, PLAYER или -1
func call_service(service: String, pos: Vector3, offender: int = -1) -> bool:
	if service == "102":
		if _muted("beat") or offender > 0 and _npc(offender).get("stat") == "cop": # дерётся милиционер: он и есть милиция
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
	_free_slot(npc_id)
	if task != null and task.type == "medic":
		for other: Dictionary in _tasks.values():
			if other.type == "medic" and other.npc == task.npc:
				return
		_medics.erase(task.npc)


func arrest(npc_id: int) -> void:
	var task: Variant = _tasks.get(npc_id)
	if task == null:
		return
	if not task.player:
		_lead_away(npc_id, task.npc)
		return
	_bust(npc_id)


## игрок пойман. npc_id: кто говорит, -1 никто
func _bust(npc_id: int) -> void:
	if _freeze > 0.0:
		return
	var people := game.sys("people")
	var n := stars
	var chapter := game.sys("story")
	_taken = {} if chapter and chapter.busy() else {stars = n, why = _why} # в миссии арест это повтор этапа
	clear()
	_drop_tasks()
	_freeze = FREEZE
	game.sys("state").hold("arrest", "ARREST")
	if people:
		people.tell(npc_id, "Qo'lga tushdingiz. Bo'limga ketdik!", "Попались. Поехали в отделение!")
	var hud := game.sys("hud")
	if hud:
		hud.busted()
	busted.emit(n)


## конец ареста: темнота, участок, штраф со строкой, оружие и краденое забрали
func _to_station() -> void:
	var player := game.sys("player")
	var taken := _taken
	_taken = {}
	if taken.is_empty() or player == null or player.hp <= 0:
		if player:
			player.dark = false
		game.sys("state").release("arrest")
		return
	var work := game.sys("work")
	var site: Node = work.worlds.get("police") if work else null
	var pos: Vector3 = site.spot("path") if site and not site.data.is_empty() else game.spawn_point()
	var to_yaw: float = site.yaw(180.0) if site and not site.data.is_empty() else game.spawn_yaw()
	player.take_to(pos + Vector3.UP * 0.1, to_yaw, func() -> void:
		game.sys("state").release("arrest")
		ReturnCar.bring(game, pos, to_yaw)
		var economy := game.sys("economy")
		if economy:
			economy.busted(taken.stars, taken.why)
		var combat := game.sys("combat")
		var hud := game.sys("hud")
		if combat and combat.weapons and combat.weapons.confiscate() and hud:
			hud.toast(Words.t("Оружие изъято"), 3.0)
		var shop := game.sys("shop")
		if shop and shop.till and shop.till.guard and shop.till.guard.unpaid() > 0:
			shop.till.guard.give()
			if hud:
				hud.toast(Words.t("Краденое вернули в магазин"), 3.0))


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
	if stars > 0 and _plan.is_empty() and _cars.size() + pursuit.size() < _cars_wanted():
		_dispatch_car(pos)


func map_marks() -> Array:
	var out := []
	var traffic := game.sys("traffic")
	if traffic:
		for id: Variant in _cars:
			var info: Dictionary = traffic.get_car(id)
			if not info.is_empty():
				out.append({icon = "police", text = "П", pos = info.pos, color = Color(0.35, 0.59, 1.0)})
	for at: Vector3 in pursuit.places():
		out.append({icon = "police", text = "П", pos = at, color = Color(0.35, 0.59, 1.0)})
	return out


func _init() -> void:
	pursuit = Pursuit.new()
	pursuit.wanted = self
	add_child(pursuit)


func start() -> void:
	pursuit.game = game
	pursuit.start()
	var enter := game.sys("enter")
	if enter:
		enter.entered.connect(_on_entered)
	var args := OS.get_cmdline_user_args() # только для снимков: --wanted 3
	var at := args.find("--wanted")
	if game.testing and at >= 0 and at + 1 < args.size():
		get_tree().create_timer(0.5).timeout.connect(_demo.bind(int(args[at + 1])))
	var player := game.sys("player")
	if player and player.has_signal("died"):
		player.died.connect(clear)
	var people := game.sys("people")
	if people:
		people.stimulus.connect(_on_act)


# ---------- сдача, побег, машина ----------

## звёзд не меньше двух: убегает, ударил, сел за руль. false: звёзды сейчас считает сюжет
func _raise(pos: Vector3) -> bool:
	if _muted("resist"):
		return false
	if stars == 1:
		_rec.points = STARS[1]
		_publish()
		crime.emit("stars", pos)
	return true


## после окрика пошёл прочь (npc_duty.gd)
func resist(pos: Vector3) -> bool:
	if not _raise(pos):
		return false
	seen(pos)
	return true


## машина, в которой игрок сидит; null: пеший, на велосипеде, в вертолёте
func _driving() -> Car:
	var enter := game.sys("enter") if game else null
	return enter.car_of_player() if enter else null


## гонимся за машиной, а не за пешим. В главе со своим розыском машины ведёт сюжет
func chasing() -> bool:
	return stars >= 2 and _plan.is_empty() and _rec.story.is_empty() and _driving() != null


func _cars_wanted() -> int:
	return CHASE_CARS[stars - 1] if chasing() else RESPONSE[stars - 1][1]


func _on_entered(car: Car, _seat: int) -> void:
	_boarded = _clock
	_pinned = 0.0
	if stars == 0 or car.driver != "player" or not _rec.story.is_empty():
		return
	_raise(car.global_position)
	if _rec.last_seen != null:
		self.car(_rec.last_seen)


func on_bike() -> bool:
	var enter := game.sys("enter")
	return enter != null and enter.bike_of_player() != null


## стащить с велосипеда или скутера. true: сидел на нём
func drag_off() -> bool:
	if not on_bike():
		return false
	game.sys("enter").eject()
	return true


func _pace() -> float:
	if on_bike():
		return absf(game.sys("enter").bike_of_player().speed)
	var v: Vector3 = game.sys("player").velocity
	return Vector2(v.x, v.z).length()


## игрок стоит и ничего не делает: можно сдаваться. В меню, в посадке и в приёме драки отсчёт не идёт
func standing() -> bool:
	var p := game.sys("player")
	var combat := game.sys("combat")
	return p != null and p.active and p.hp > 0 and p.wish.length() < 0.1 and _pace() < STAND_SPEED and not (combat and combat.locked())


## игрок бежит от from, а ноги не идут: упёрся в стену, застрял
func cornered(from: Vector3, speed: float) -> bool:
	var p := game.sys("player")
	var combat := game.sys("combat")
	if p == null or not p.active or _pace() >= speed or (combat and combat.locked()):
		return false
	return on_bike() or p.wish.length() > 0.1 and p.wish.dot(from - p.global_position) <= 0.0


## игрок сдаётся: зовёт npc_duty.gd, пока стоит рядом
func hold_hands() -> void:
	if not drag_off():
		_hands_until = _clock + 0.6


## руки вверх держатся, пока стоит; сдвинулся: опустил
func _step_hands() -> void:
	var p := game.sys("player")
	if p == null:
		return
	if _hands and p._show != "HandsUp": # позу сменили: упал, сел, перенесли
		_hands = false
	var up: bool = _freeze > 0.0 and _hands or _clock < _hands_until and standing()
	if up and not _hands and p._show == "" and not p.seated():
		_hands = true
		var combat := game.sys("combat")
		if combat and combat.weapons:
			combat.weapons.draw_gun(false)
		p.drop_phone()
		p.show_pose("HandsUp")
	elif not up and _hands:
		_hands = false
		_hands_until = -INF
		p.stop_pose()


## арест в машине только так: почти стоит, рядом патруль или милиционер у двери, и так PIN_TIME подряд
func _pin(dt: float) -> void:
	var enter := game.sys("enter")
	var ride: Node3D = _driving()
	if ride == null and enter and enter.heli_of_player() and enter.heli_of_player().grounded:
		ride = enter.heli_of_player()
	if ride == null or stars == 0 or _freeze > 0.0 or _clock - _boarded < BOARDED or not _rec.story.is_empty():
		_pinned = 0.0
		return
	var mine := ride as Car
	var kmh: float = (mine.linear_velocity.length() if mine else ride.speed) * 3.6
	if kmh > PIN_FREE:
		_pinned = 0.0
		return
	if mine and (mine.global_basis.y.y < 0.5 or mine.physics.grounded() == 0): # на боку или в воздухе: отсчёт стоит
		return
	if kmh >= PIN_SPEED:
		return
	var cop := _cop_at(ride)
	if cop < 0 and not _patrol_at(ride):
		_pinned = 0.0
		return
	_pinned += dt
	if _pinned >= PIN_TIME[stars - 1]:
		_pinned = 0.0
		enter.eject()
		_hands_until = _clock + 0.6
		game.sys("player").show_pose("HandsUp")
		_hands = true
		_bust(cop)


## милиционер у самого кузова; -1: нет
func _cop_at(ride: Node3D) -> int:
	for id: int in _tasks:
		if not _tasks[id].player:
			continue
		var d := _npc(id)
		if d.get("state") != "Duty":
			continue
		if ride is Car:
			if preload("res://scripts/cars/enter.gd").hull_distance(ride.global_transform, (ride as Car).half, d.pos) <= PIN_COP:
				return id
		elif d.pos.distance_to(ride.global_position) <= PIN_COP + 2.0:
			return id
	return -1


## патрульная с водителем на вызове вплотную
func _patrol_at(ride: Node3D) -> bool:
	var registry := game.sys("registry")
	var more: float = maxf(0.0, (ride as Car).half.z - 2.2) if ride is Car else 1.0 # длинный грузовик
	return registry != null and registry.near(ride.global_position, PIN_CAR + more).any(func(e: Dictionary) -> bool:
		return e.kind == "police" and e.driver not in ["", "player"] and (_cars.has(e.id) or pursuit.owns(e.car)))


## за рулём патрульной милиционер, а не прохожий: поток сажает кого попало
func uniform(id: int) -> void:
	var people := game.sys("people")
	var registry := game.sys("registry")
	var e: Dictionary = registry.get_one(id) if registry else {}
	if people == null or e.is_empty() or not e.driver.is_valid_int():
		return
	var n: Variant = people.get_npc(int(e.driver))
	var models: Array = people.service_models("police")
	if n == null or n.stat == "cop" or models.is_empty():
		return
	people.despawn(n.id)
	e.car.driver = "traffic" if not e.real else ""
	people.seat(models.pick_random(), e.car)


func _free_slot(id: int) -> void:
	var brain := game.sys("brain") if game else null
	var people := game.sys("people") if game else null
	var n: Variant = people.get_npc(id) if people else null
	if brain and n != null:
		brain.free_slot(n)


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
			_free_slot(id)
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
	pursuit.leave()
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
	var after_car := chasing()
	for id: int in _cars.keys():
		var info: Dictionary = traffic.get_car(id)
		if info.is_empty():
			continue # уберёт _unload
		uniform(id)
		if after_car and not _cars[id] and pursuit.take(id): # дальше её ведёт водитель погони
			_forget_car(id)
			continue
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
	if _clock - _last_car >= (CHASE_GAP if chasing() else CAR_GAP) and _cars.size() + pursuit.size() < _cars_wanted():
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
			if chasing() and not _cars[id]: # протаранили раньше, чем погоня её забрала: гонится дальше
				pursuit.take(id)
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
			for at: Vector3 in _doors(info): # к тротуару, не под машины
				var id := _spawn_service("medic", at)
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
		if _freeze < 1.0 and not _taken.is_empty():
			game.sys("player").dark = true
		if _freeze <= 0.0:
			_to_station()
	_pin(dt)
	_step_hands()
	_tick += dt
	if _tick >= 0.5:
		_tick = 0.0
		_dial()
		decay(_rec, _clock)
		_publish()
	_slow += dt
	if _slow >= 1.0:
		_slow = 0.0
		_step()
		_watch_gun()
		for list: Dictionary in [_blows, _attackers, _ran, _stared]: # номера ушедших не копим
			if list.size() > 200:
				list.clear()

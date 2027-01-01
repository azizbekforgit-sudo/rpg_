extends Node3D
## Мозг жителей (server/Services/NpcBrain.luau): один на всех. Здесь мир и помощники для NpcStates и NpcDuty.
## Для сюжета: hold(id, {punch}), release(id), attack(id), force(id, state, data). Службы: duty(id, task).

const S := U.STUD
## предел состояния, с; дольше предела × 2 завершается само
const LIMIT := {Job = 300, Talk = 20, Watch = 8, Argue = 3, Report = 10, Duty = 180, Cower = 30, Fight = 300, Flee = 60,
	HandsUp = 60, Dodge = 0.8, Stagger = 0.8, Fall = 5, Down = 60}
const ALARM := ["Down", "Fall", "Stagger", "Dodge", "HandsUp", "Flee", "Fight", "Cower"]
const SCARY := ["Flee", "Fight", "Cower", "HandsUp"]
const CALM := ["Walk", "Job"]
const FIRM := ["Flee", "Fight", "Cower", "HandsUp", "Dodge", "Stagger", "Report", "Duty"] ## пустяком не перебить
const RECALL_GAP := 60.0
const STALL_FAR := 120.0 ## м: прилавок ищут вокруг базара
const BEATEN_TIME := 300.0 ## с
const GAWK_GAP := 90.0 ## с: на того же лежащего второй раз не смотрит
const BUMP_HARD := 6.0 ## м/с: герой врезался бегом, человек пошатнулся
const TALK_RANGE := 8.0 * U.STUD
# прохожие с целью (npc_life.gd)
const FIND_STEP := 40 ## узлов тротуара за кадр: один поиск пути на всех
const FIND_CAP := 2000 ## узлов на весь путь: хватает на 95 % целей до 550 м
const LOST_MOST := 3 ## столько целей подряд не вышло: уходит по улице и пропадает
const CAME := 10.0 ## м: прошёл столько, значит ясно, откуда пришёл
const END_TIME := 20.0 ## с: столько стоит в конце улицы, если на него смотрят
const WAYS_MOST := 8 ## столько раз прокладывает путь к одной цели (сбили, испугали, застрял)
const STOP_NEAR := 6.0 ## м: остановка
const PAUSE := [2.5, 2.0] ## с: постоял на дорожке парка, от и ещё до
const CHAT := ["why", "go", "from"] ## что рассказывает по кнопке «говорить», по порядку
const AT_PLACE := ["hello", "small"] ## сидит, ждёт или работает: поздоровался, сказал о своём, попрощался
const Talk := preload("res://scripts/people/npc_talk.gd")
const Chatter := preload("res://scripts/people/npc_chatter.gd")
const CLASH := 60.0 ## с после последнего удара: стычка та же, решение то же
const SHOUTS := ["hit", "fight", "down", "carjack", "bump"] ## чужое: дерущегося не отвлекает
const TAKE_BACK := 0.3 ## доля вытащивших героя, кто садится в свою машину и уезжает
const POSTS := ["seller", "taxi", "janitor", "musician", "builder"] ## половину времени заняты своим делом на улице

var game: Game
var people: Node
var player: Node3D
var combat: Node
var wanted: Node
var bus := StimulusBus.new()
var director: CrimeDirector
var _recs := {} ## id -> {npc, state, data, why, recent, recall_at}
var _slots := {} ## цель -> {id: true}
var _slot_of := {}
var _reports := {} ## преступление -> {npc, dist, at}: звонит один
var _gawked := {} ## "житель/лежащий" -> когда заметил
var _tasks := {} ## id -> задача службы
var _directed := {}
var _held := {} ## люди главы: {punch, talk}
var _next_talk := 0.0
var _next_director := 0.0
var _hint: Label3D
var _hint_left := 0.0
var _finds: Array = [] ## очередь поиска пути [{id, goal, search}]
var _ways := {} ## id -> {goal, way: [точки]}: найдено, житель ещё не забрал
var _rng := RandomNumberGenerator.new()


## people: узел жителей; вызывается из start() и из тестов
func setup(residents: Node) -> void:
	people = residents
	bus.near = people.near
	bus.clock = people.now
	bus.los = can_see
	bus.delivered.connect(_on_delivered)
	bus.raw.connect(_on_raw)
	people.stimulus.connect(emit)
	people.despawned.connect(forget)
	people.set_brain(step_npc)
	director = CrimeDirector.new(self)


func start() -> void:
	_rng.randomize()
	player = game.sys("player")
	combat = game.sys("combat")
	wanted = game.sys("wanted")
	setup(game.sys("people"))
	director.traffic = game.sys("traffic")
	director.registry = game.sys("registry")
	var enter: Node = game.sys("enter")
	if enter and enter.has_signal("stolen"):
		enter.stolen.connect(_on_stolen)
	_hint = Label3D.new()
	_hint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hint.no_depth_test = true
	_hint.pixel_size = 0.003
	_hint.font_size = 48
	_hint.outline_size = 14
	_hint.visible = false
	add_child(_hint)


## событие мира: hit, down, carHit, carRush, bump, carjack, horn, shot, aim
func emit(kind: String, pos: Vector3, data := {}) -> bool:
	return bus.emit(kind, pos, data)


func now() -> float:
	return people.now()


func random() -> float:
	return randf()


# ---------- состояния ----------

func _call(name: String, what: String, n: Variant, data: Dictionary) -> void:
	if what == "enter":
		NpcStates.enter(name, self, n, data)
	else:
		NpcStates.exit(name, self, n, data)


func _rec(n: Variant) -> Dictionary:
	var r: Dictionary = _recs.get(n.id, {})
	if r.is_empty():
		people.set_state(n.id, "Walk")
		r = {npc = n, state = "Walk", data = {}, why = "", recent = [], recall_at = 0.0}
		_recs[n.id] = r
		_call("Walk", "enter", n, r.data)
	elif n.state != r.state:
		change(n, n.state) # состояние сменили снаружи: всё равно честный выход и вход
	return _recs[n.id]


## выход вызывается всегда
func change(n: Variant, name: String, data := {}) -> void:
	var r: Dictionary = _recs.get(n.id, {})
	if r.is_empty():
		r = _rec(n)
	var old: String = r.state
	_call(old, "exit", n, r.data)
	if old not in CALM and old != "Talk": # отбежал или отскочил: возвращается к своему делу любой дорогой
		n.came = 0
	if old in SCARY and name not in SCARY: # после испуга 20–60 с настороже
		n.afraid_until = now() + 20 + 40 * random()
	if n.get("bench") != null and name not in ["Talk", "Job"] and not (name == "Walk" and n.follows): # говорит сидя, на всё остальное встаёт
		people.rise(n)
	n.state = name
	n.state_since = now()
	r.state = name
	r.data = data
	_call(name, "enter", n, r.data)


func force(n: Variant, name: String, data := {}) -> void:
	var npc: Variant = people.get_npc(n) if n is int else n
	if npc != null and npc.hp > 0:
		change(npc, name, data)


func _finish(n: Variant) -> void:
	var r := _rec(n)
	var next: Dictionary = r.data.get("next", {})
	if not next.is_empty():
		change(n, next.state, next.get("data", {}))
	else:
		change(n, "Job" if n.objective != null and n.state != "Job" and not _tasks.has(n.id) else "Walk")


## перебить можно тем, что важнее. Менее важным только через 2 с и только если не бежит, не дерётся и не звонит
func _may_change(n: Variant, name: String) -> bool:
	if n.state in ["Down", "Fall"]:
		return false
	return n.state in CALM or people.PRIORITY[name] > people.PRIORITY[n.state] or (n.state not in FIRM and now() - n.state_since >= 2)


func step_npc(n: Variant, dt: float) -> void:
	var r := _rec(n)
	if n.hp <= 0 and n.state != "Down":
		change(n, "Down")
		return
	if _floored(n): # сбит с ног в драке: лежит и встаёт на месте, решённое сделает потом
		people.stop(n.id)
		n.state_since += dt
		free_slot(n)
		if r.data.has("wind"): # замах сорван
			r.data.wind = -1.0
		if n.state == "Stagger":
			r.data.t += dt
		return
	NpcRoles.grow(n.needs, dt, people.hour())
	if n.state in CALM:
		if _tasks.has(n.id): # службу перебили: возвращается к наряду
			change(n, "Duty", {pos = _tasks[n.id].pos})
			return
		_recall(n, r)
		if r.state != n.state:
			return
		r = _rec(n)
	var name: String = n.state
	if LIMIT.has(name) and not _held.has(n.id) and not _tasks.has(n.id) and now() - n.state_since > LIMIT[name] * 2:
		if name == "Down":
			despawn(n)
		else:
			r.data.next = {}
			_finish(n)
		return
	var result := NpcStates.step(name, self, n, r.data, dt)
	if result == "" or people.get_npc(n.id) == null or not is_same(_rec(n), r) or n.state != name:
		return
	if result == "done":
		_finish(n)
	else:
		var d: Dictionary = r.data
		var enemy: Dictionary = d.get("enemy", {})
		change(n, result, {pos = d.get("pos") if d.get("pos") != null else actor_pos(enemy), enemy = enemy})


# ---------- события ----------

func _remember(n: Variant, s: Dictionary) -> void:
	var who: Dictionary = s.source
	if who.is_empty():
		return
	var t := now()
	n.memory = n.memory.filter(func(e: Dictionary) -> bool: return t - e.at <= _memory_time(n, e))
	var beaten: bool = s.get("is_victim", false) and s.kind in ["hit", "carHit"]
	for e: Dictionary in n.memory:
		if e.who.kind == who.kind and e.who.id == who.id and e.what == s.kind:
			e.beaten = e.get("beaten", false) or beaten
			var fresh: bool = t - e.at <= NpcDecide.REPEAT_WINDOW
			e.count = e.count + 1 if fresh else 1
			e.mine = (e.get("mine", 0) if fresh else 0) + int(s.get("is_victim", false))
			e.at = t
			if s.get("seen", false) or s.get("is_victim", false):
				e.seen_at = t
			return
	n.memory.append({who = who, what = s.kind, at = t, count = 1, mine = int(s.get("is_victim", false)), seen_at = t, beaten = beaten})
	while n.memory.size() > 5:
		n.memory.pop_front()


## избитый помнит обидчика не меньше BEATEN_TIME
static func _memory_time(n: Variant, e: Dictionary) -> float:
	return maxf(NpcRoles.memory_time(n.role), BEATEN_TIME if e.get("beaten", false) else 0.0)


func _friends(n: Variant) -> int:
	if n.group == null:
		return 0
	return people.all().filter(func(o: Variant) -> bool: return o != n and o.group == n.group and o.state != "Down" and o.pos.distance_to(n.pos) <= 10.0).size()


static func crime_key(s: Dictionary) -> String:
	return "%s/%s%s/%s%s/%d" % [s.kind, s.source.get("kind", ""), s.source.get("id", ""), s.victim.get("kind", ""), s.victim.get("id", ""), int(s.time / 10)]


## true, если звонить должен этот житель (ближайший; остальные смотрят)
func _claim_report(n: Variant, key: String, dist: float) -> bool:
	var c: Dictionary = _reports.get(key, {})
	if not c.is_empty() and c.npc != n.id:
		if now() - c.at >= 1 or dist >= c.dist:
			return false
		var other: Variant = people.get_npc(c.npc)
		if other != null and other.state == "Report":
			change(other, "Watch", {pos = _recs[c.npc].data.get("pos")})
	_reports[key] = {npc = n.id, dist = dist, at = now()}
	return true


func _on_delivered(n: Variant, s: Dictionary) -> void:
	_witness(n, s)
	if n.state == "Down" and s.get("is_victim", false) and s.kind in ["hit", "carHit"]: # лежит и не отвечает, но обидчика запомнит
		_remember(n, s)
	react(n, s)


func _armed(who: Dictionary) -> bool:
	return who.get("kind") == "player" and combat != null and combat.has_method("armed") and combat.armed()


## работник заведения: пост не бросает (room_people.gd и shop_staff.gd иначе сажают его в Cower)
func _at_work(n: Variant) -> bool:
	return n.get("keep") == true and is_directed(n) and n.role == "seller"


## его ударили или вытащили из машины: решает характер, один раз на стычку с этим обидчиком. "": решают правила
func _verdict(n: Variant, s: Dictionary) -> String:
	if not s.get("is_victim", false) or s.kind not in ["hit", "carjack"] or stat(n).flags.has("duty"):
		return ""
	if n.role == "child" or _armed(s.source): # против ствола с кулаками не идут
		return "flee"
	var r := _rec(n)
	var who := "%s%s" % [s.source.get("kind", ""), s.source.get("id", "")]
	var c: Dictionary = r.get("clash", {})
	if c.get("who") != who or now() - c.at > CLASH:
		c = {who = who, choice = NpcStats.nature(n)}
	elif c.choice == "argue": # ударили второй раз
		c.choice = NpcStats.second(n)
	if c.choice == "fight" and n.hp < NpcStates.GIVE_UP and n.stat not in NpcStates.HARD:
		c.choice = "flee"
	c.at = now()
	r.clash = c
	return c.choice


## бьют того, с кем он вместе, а сам он не трус: вступается
func _avenges(n: Variant, s: Dictionary) -> bool:
	if s.get("is_victim", false) or s.kind not in ["hit", "carjack"] or s.victim.get("kind") != "npc" or n.role == "child" or stat(n).flags.has("duty") or _armed(s.source):
		return false
	var other: Variant = people.get_npc(s.victim.id)
	if other == null or other == n or not (n.get("mate") == other.id or (n.group != null and other.group == n.group)):
		return false
	return NpcStats.nature(n) == "fight" and n.hp >= NpcStates.GIVE_UP


## дерётся или сейчас начнёт: пошатнулся или отскочил от машины
func _in_fight(n: Variant, r: Dictionary) -> bool:
	return n.state == "Fight" or (n.state in ["Stagger", "Dodge"] and r.data.get("next", {}).get("state") == "Fight")


func react(n: Variant, s: Dictionary) -> void:
	# пока событие ждало в очереди, жителя могли убрать
	if people.get_npc(n.id) != n or _held.has(n.id) or n.get("ride") != null:
		return
	# кто ждёт по делу (пассажир такси): чужие драки и кражи его не уводят, только своё и игрок
	if n.get("keep") == true and is_directed(n) and not s.get("is_victim", false) and s.source.get("kind") != "player":
		return
	_rec(n)
	if n.state in ["Down", "Fall"]: # лежит: встанет и убежит сам
		return
	if s.kind == "down" and not s.victim.is_empty(): # лежащего замечает один раз, а не каждый его крик
		var seen_key := "%d/%s" % [n.id, s.victim.get("id", "")]
		if now() - _gawked.get(seen_key, -INF) < GAWK_GAP:
			return
		_gawked[seen_key] = now()
	if s.kind in SHOUTS and not s.get("is_victim", false) and _in_fight(n, _rec(n)): # дерётся: чужие удары и крики его не прогонят
		_remember(n, s)
		return
	if s.kind == "down" and s.victim.get("kind") == "npc" and s.victim.get("id") == n.id:
		return
	var context := NpcDecide.context(n.memory, s, now(), _friends(n)) # повторы по записям до этого события
	context.roll = random()
	context.nature = _verdict(n, s)
	if _avenges(n, s):
		context.nature = "fight"
	var got := NpcDecide.decide(n, s, context)
	_remember(n, s)
	if got.is_empty():
		return
	var name: String = got.state
	var post: bool = name == "Fight" and _at_work(n)
	if post: # на работе не дерётся: ругается и зовёт милицию
		name = "Argue"
	var key := crime_key(s) if s.kind != "down" else "down/%s" % s.victim.get("id", "") # о лежащем звонят один раз
	if name == "Report" and not _claim_report(n, key, s.get("dist", 0.0)):
		name = "Watch"
	var data := {pos = s.pos, enemy = s.source, duration = 6.0 if name == "Watch" and got.state == "Report" else got.duration,
		call = got.call, crime = s.kind, crime_key = key if name == "Report" else "", stimulus = s}
	var r := _rec(n)
	r.why = "%s правило %d угроза %d обида %d%s%s" % [s.kind, got.rule, int(got.threat), int(got.insult),
		" характер " + context.nature if context.nature != "" else "", ", на работе: ругается и звонит" if post else ""]
	if name == "Argue" and context.nature != "": # накричался и звонит 102
		data.next = {state = "Report", data = {pos = s.pos, enemy = s.source, call = "102", crime = s.kind, crime_key = key, stimulus = s}}
		if post and _may_change(n, name): # не через «пошатнулся»: там его перехватило бы заведение
			change(n, name, data)
			return
	if name == "Dodge" and n.state == "Fight": # отскочил от машины и снова в драку
		data.next = {state = "Fight", data = {enemy = r.data.enemy, crime = r.data.get("crime", ""), stimulus = r.data.get("stimulus", {})}}
	if name == "Fight" and _in_fight(n, r): # боец остаётся бойцом: качнуть его успели правила драки
		var fight: Dictionary = r.data if n.state == "Fight" else r.data.next.data
		fight.enemy = data.enemy
		fight.touch = now()
		return
	# удар: сначала пошатнулся, потом то, что решил
	if s.get("is_victim", false) and (s.kind in ["hit", "carHit"] or (s.kind == "bump" and s.get("power", 0.0) > BUMP_HARD)) and _may_change(n, "Stagger") and n.state != "Stagger" \
			and not (n.stat == "cop" and combat and combat.rules.blows(n.id) >= 2): # второй удар милиционера уже не сбивает: он задерживает
		change(n, "Stagger", {next = {state = name, data = data}})
		return
	if n.state == "Stagger" or n.state == "Dodge":
		var cur: Dictionary = r.data.get("next", {})
		if cur.is_empty() or people.PRIORITY[name] >= people.PRIORITY[cur.state]:
			r.data.next = {state = name, data = data}
		return
	if n.state == name:
		# то же состояние: освежаем угрозу; звонящий сообщает о том, что увидел сначала
		if name != "Report":
			r.data.pos = data.pos
			r.data.enemy = data.enemy if not data.enemy.is_empty() else r.data.get("enemy", {})
			r.data.quiet_from = now()
		return
	if n.state in SCARY and s.kind != "bump":
		r.data.quiet_from = now()
	if _may_change(n, name):
		change(n, name, data)


## свободный житель увидел того, кто его обидел
func _recall(n: Variant, r: Dictionary) -> void:
	var t := now()
	if _held.has(n.id) or t - r.recall_at < 1:
		return
	r.recall_at = t
	for e: Dictionary in n.memory:
		if e.who.kind != "player" or t - e.at > _memory_time(n, e) or t - e.get("seen_at", e.at) < 20:
			continue
		var pos: Variant = actor_pos(e.who)
		if pos == null or not bus.sense(n, "hit", pos)[0]:
			continue
		e.seen_at = t
		r.recall_at = t + RECALL_GAP
		if e.get("beaten", false) and not stat(n).flags.has("duty") and not n.keep: # узнал того, кто его избил: убегает, а боец кричит
			change(n, "Argue" if NpcStats.nature(n) == "fight" else "Flee", {pos = pos, enemy = e.who})
			return
		match NpcRoles.recall(n.stat, stat(n)):
			"shout":
				change(n, "Argue", {pos = pos, enemy = e.who})
			"watch":
				change(n, "Watch", {pos = pos, enemy = e.who})
			"avoid":
				var away: Vector3 = n.pos - pos
				if n.state == "Walk" and away.length() > 0.1 * S:
					move(n, [n.pos + away.normalized() * 6.0], _speed(n, 7.0 * S))
		return


# ---------- розыск ----------

func _witness(n: Variant, s: Dictionary) -> void:
	if not wanted or (n.stat != "cop" and n.stat != "guard"):
		return
	var victim: Variant = people.get_npc(s.victim.id) if s.victim.get("kind") == "npc" else null
	var attacker: Variant = people.get_npc(s.source.id) if s.source.get("kind") == "npc" else null
	wanted.witness(n.id, n.stat, {kind = s.kind, pos = s.pos, victim = s.victim.get("id", 0), victim_stat = victim.stat if victim != null else "",
		time = int(s.time / 10), player = s.source.get("kind") == "player", seen = s.seen, dist = s.dist * S,
		victim_player = s.victim.get("kind") == "player", source_stat = attacker.stat if attacker != null else "",
		source = s.source.get("id", -1), criminal = s.source.get("kind") == "npc" and director.outlaws.has(s.source.get("id"))})


func _on_raw(s: Dictionary) -> void:
	var traffic: Node = game.sys("traffic") if game else null
	if traffic and s.kind in ["shot", "explosion"]:
		traffic.panic_near(s.pos) # выстрелы пугают поток
	if wanted and s.kind in ["shot", "fight", "hit", "explosion", "aim"]:
		wanted.danger_at(s.pos)


## свидетель дозвонился
func report(n: Variant, d: Dictionary) -> void:
	if not wanted:
		return
	var enemy: Dictionary = d.get("enemy", {})
	var call: String = d.get("call", "102") if d.get("call", "") != "" else "102"
	wanted.call_service(call, d.pos, enemy.id if enemy.get("kind") == "npc" else (0 if enemy.get("kind") == "player" else -1)) # 0: игрок, wanted.PLAYER


func end_report(n: Variant, d: Dictionary) -> void:
	# сорванный звонок освобождает место другому свидетелю
	var key: String = d.get("crime_key", "")
	if _reports.get(key, {}).get("npc") == n.id and not d.get("sent", false):
		_reports.erase(key)


## наряд от wanted: {type, player, npc, pos}; {} снимает
func duty(id: int, task: Dictionary) -> void:
	var n: Variant = people.get_npc(id)
	if n == null:
		return
	if task.is_empty():
		_tasks.erase(id)
		n.objective = null
		if n.state == "Duty":
			change(n, "Walk")
		return
	_tasks[id] = task
	n.objective = {kind = "duty"} # служба на вызове не исчезает за спиной
	_rec(n)
	if n.state not in ["Down", "Fall"]: # встанет и сам вернётся к наряду
		change(n, "Duty", {pos = task.pos})


func task_of(n: Variant) -> Dictionary:
	return _tasks.get(n.id, {})


func finish_task(n: Variant) -> void:
	_tasks.erase(n.id)
	n.objective = null
	if wanted:
		wanted.finish(n.id)


func arrest(n: Variant) -> void:
	_tasks.erase(n.id)
	n.objective = null
	if wanted: # может сразу дать новый наряд: увести задержанного
		wanted.arrest(n.id)


## на игрока пожаловались, но розыска нет
func warn(n: Variant) -> void:
	people.tell(n.id, "Fuqaro, sizdan shikoyat tushdi. Ehtiyot bo'ling!", "Гражданин, на вас жалуются. Поосторожнее!")


func stars() -> int:
	return wanted.stars if wanted else 0


func danger(pos: Vector3) -> bool:
	return wanted != null and wanted.danger(pos)


func good_citizen() -> void:
	var economy: Node = game.sys("economy") if game else null
	if economy:
		economy.good_citizen()


# ---------- сюжет и разговор ----------

func direct(id: int, on: bool) -> void:
	if on:
		_directed[id] = true
	else:
		_directed.erase(id)
	var n: Variant = people.get_npc(id)
	if n != null and on:
		n.objective = null
		if _rec(n).state != "Walk":
			change(n, "Walk")
		people.stop(id)


## человек главы: не гуляет, не пугается, никого не зовёт
func hold(id: int, opts := {}) -> void:
	_held[id] = opts
	direct(id, true)


func release(id: int) -> void:
	_held.erase(id)
	_directed.erase(id)


## напасть на игрока и драться, пока кто-то не упадёт
func attack(id: int) -> void:
	var n: Variant = people.get_npc(id)
	if n != null and _held.has(id) and n.hp > 0 and _rec(n).state != "Fight":
		change(n, "Fight", {enemy = {kind = "player", id = 1}, story = true})


## медик поднял: половина здоровья
func revive(id: int) -> bool:
	var n: Variant = people.get_npc(id)
	if n == null or n.state != "Down":
		return false
	n.hp = people.MAX_HP / 2
	change(n, "Walk")
	return true


## игрок нажал «Поговорить»: ответ зависит от состояния
func talk_to(id: int) -> bool:
	var n: Variant = people.get_npc(id)
	if n == null:
		return false
	var rec := _rec(n)
	if n.state == "Talk" and rec.data.has("wait"): # говорит тот, с кем идёт
		n = people.get_npc(rec.data.wait)
		if n == null:
			return false
		id = n.id
		rec = _rec(n)
	if _held.has(id):
		var talk: Variant = _held[id].get("talk")
		if talk != null:
			talk.call()
		return talk != null
	var who := {kind = "player", id = 1}
	var pos: Variant = actor_pos(who)
	if pos == null or n.state == "Down" or pos.distance_to(n.pos) > 4.0:
		return false
	if n.state == "Talk" and rec.data.has("chat"):
		return _chat(n)
	if n.state in SCARY:
		say(n, "fight" if n.state == "Fight" else "panic")
		return false
	if n.state not in CALM or n.afraid_until > now():
		return false
	if n.role == "child" and n.follows: # за ребёнка отвечает взрослый
		var lead: Variant = people.get_npc(n.mate)
		if lead != null and lead.state == "Walk" and lead.afraid_until <= now():
			n = lead
	if n.state == "Walk" and (lives(n) or n.follows) and n.life.has("goal") and not n.life.get("done", false):
		change(n, "Talk", {partner = who, chat = 0})
		var mate: Variant = people.get_npc(n.mate) if n.mate else null
		if mate != null and mate.state == "Walk":
			change(mate, "Talk", {partner = who, wait = n.id})
		return _chat(n)
	var sells: bool = n.role == "seller" and n.state == "Job" and n.objective != null and Poi.get_point(str(n.objective.get("poi", ""))).get("kind") == "stall"
	change(n, "Talk", {partner = who, chat = 0, parts = ["call", "small"] if sells else AT_PLACE}) # товар зовёт покупать только у прилавка
	return _chat(n)


## следующая фраза по карточке: куда и зачем, какое место, откуда или погода, потом прощается
func _chat(n: Variant) -> bool:
	var d: Dictionary = _rec(n).data
	d.t = 0.0
	n.state_since = now() # пока игрок спрашивает, предел состояния не считаем
	d.chat += 1
	var parts: Array = d.get("parts", CHAT)
	if d.chat > parts.size():
		goodbye(n)
		_finish(n)
		return true
	var part: String = parts[d.chat - 1]
	if part in ["hello", "call"]:
		if not people.say(n.id, part, randi_range(1, 100)):
			people.tell(n.id, "Assalomu alaykum!", "Здравствуйте!")
		return true
	if part == "small":
		people.hush(n.id)
		small_talk(n)
		return people.talking_left(n.id) > 0.0 or _chat(n)
	var line: Array = NpcLife.words(n.life, part)
	if not line.is_empty():
		return people.tell(n.id, line[0], line[1])
	people.hush(n.id)
	var sky := Chatter.sky(people.hour())
	if sky == 0: # зима
		line = NpcLife.words({}, "cold")
		return people.tell(n.id, line[0], line[1]) if not line.is_empty() else _chat(n)
	if not people.speak(n.id, "weather", sky):
		return _chat(n) # рядом уже говорят: не молчит, а прощается
	return true


func goodbye(n: Variant) -> void:
	var line: Array = NpcLife.words(n.life, "bye")
	if not line.is_empty():
		people.tell(n.id, line[0], line[1])


## рассказывает ли он сейчас игроку
func chatting(id: int) -> bool:
	var n: Variant = people.get_npc(id)
	return n != null and n.state == "Talk" and _rec(n).data.has("chat")


## двое свободных жителей начинают разговор
func talk(a: Variant, b: Variant) -> bool:
	for n: Variant in [a, b]:
		_rec(n)
		if _held.has(n.id) or n.state not in CALM or n.afraid_until > now():
			return false
	var each := randi_range(1, 2) # вдвоём 2 или 4 фразы
	change(a, "Talk", {partner = {kind = "npc", id = b.id}, turn = 0, lines = each})
	change(b, "Talk", {partner = {kind = "npc", id = a.id}, turn = 1, lines = each})
	return true


## двое рядом, которым хочется общения, заговаривают
func socialize() -> void:
	var list: Array = people.all().filter(func(n: Variant) -> bool: return n.state == "Walk" and n.get("ride") == null and not n.get("follows") and not n.get("on_link") and n.needs.get("social", 0.0) >= 60)
	for i in list.size():
		var a: Variant = list[i]
		for j in range(i + 1, list.size()):
			var b: Variant = list[j]
			if a.state == "Walk" and b.state == "Walk" and a.pos.distance_to(b.pos) <= 3.0 and not FootGraph.on_road(a.pos) and not FootGraph.on_road(b.pos) and _room_to_talk(a, b) and talk(a, b):
				a.needs.social = 0.0
				b.needs.social = 0.0
				break


## рядом ещё не стоят другие: вместе не больше CROWD
func _room_to_talk(a: Variant, b: Variant) -> bool:
	return not people.has_method("standing") or people.standing(a.pos, people.CROWD_NEAR, b) + 1 <= people.CROWD - 1


func end_talk(n: Variant, partner: Dictionary) -> void:
	if partner.get("kind") != "npc":
		return
	var other: Dictionary = _recs.get(partner.id, {})
	if not other.is_empty() and other.state == "Talk" and other.data.get("partner", {}).get("id") == n.id:
		other.data.partner = {} # закончит на своём шаге


# ---------- мир ----------

func stat(n: Variant) -> Dictionary:
	return NpcStats.LIST[n.stat]


func _speed(n: Variant, base: float) -> float:
	var k := 1.25 if stat(n).flags.has("fast") else 1.0
	if n.stat == "old":
		k = 0.7
	return base * k


func walk_speed(n: Variant) -> float:
	return _speed(n, (7.0 if n.afraid_until > now() else 5.0) * S)


func run_speed(n: Variant) -> float:
	return _speed(n, 22.5 * S if n.stat == "cop" and _tasks.has(n.id) else 15.0 * S) # милиционер в погоне: 6,3 м/с


## упал от удара и ещё не встал
func _floored(n: Variant) -> bool:
	return combat != null and combat.npc_floored(n.id)


func move(n: Variant, points: Array, speed: float) -> void:
	if _floored(n):
		return
	people.move_to(n.id, points, speed)


func stop(n: Variant) -> void:
	people.stop(n.id)


func moving(n: Variant) -> bool:
	return people.moving(n.id)


func face(n: Variant, pos: Vector3) -> void:
	people.face(n.id, pos)


func say(n: Variant, reason: String) -> void:
	people.say(n.id, reason, randi_range(1, 100))


## реплика беседы; part: open начинает, reply отвечает, last прощается
func small_talk(n: Variant, part := "open") -> void:
	if people.has_method("speak"):
		people.speak(n.id, "small_talk", Talk.small(Talk.voice_of(n.model, n.stat, n.role), part))
	else:
		say(n, "talk")


func play(n: Variant, anim: String) -> void:
	people.play(n.id, anim)


func despawn(n: Variant) -> void:
	people.despawn(n.id)


func is_held(n: Variant) -> bool:
	return _held.has(n.id)


func is_directed(n: Variant) -> bool:
	return _directed.has(n.id)


func punch_of(n: Variant) -> float:
	return _held.get(n.id, {}).get("punch", 1.0)


# ---------- жизнь прохожего: цель, путь, приход ----------

## этому человеку положены дела: обычный прохожий в живой игре. Ребёнок без взрослого (слез с самоката) идёт домой
func lives(n: Variant) -> bool:
	return game != null and n.get("life") != null and not n.keep and not n.story and (n.role == "child" or NpcLife.suits(n.role, n.stat)) and NpcLife.ensure()


## направление, откуда он пришёл; ZERO: только что появился
func back_of(n: Variant) -> Vector3:
	var start: Variant = n.life.get("start")
	if start != null and Vector2(start.x - n.pos.x, start.z - n.pos.z).length() > CAME:
		return start - n.pos
	return FootGraph.pos[n.came] - n.pos if n.came else Vector3.ZERO


## дело сделано или сорвалось: следующее из цепочки, а если она кончилась, новая цепочка, но не назад.
## Продавец или дворник вместо этого может заняться своей работой на улице
func new_life(n: Variant) -> void:
	var old: Dictionary = n.life
	var back := back_of(n)
	var got: bool = old.get("done", false) and not old.get("missed", false)
	var from: Dictionary = old.get("goal", {}) if got else {}
	var skip: Dictionary = old.get("skip", {})
	if old.has("goal") and not got:
		skip[old.goal.id] = true
	if n.role in POSTS and n.mate == 0 and random() < 0.5:
		var job := choose_job(n)
		if not job.is_empty() and not NpcLife.behind(n.pos, job.target, back):
			n.objective = job
			return
	var plan: Array = old.get("next", [])
	if plan.is_empty():
		var mate: Variant = people.get_npc(n.mate) if n.mate else null
		plan = NpcLife.plan(_life_role(n), n.stat, n.pos, people.hour(), _rng, {from = from, skip = skip, taken = people.taken_lives(n.pos), back = back,
			kid = mate != null and mate.role == "child"})
	_begin(n, plan, skip, got and from.get("kind") in ["shop", "bazaar"])


func _life_role(n: Variant) -> String:
	return "student" if n.role == "child" else n.role


## взяться за первое дело из plan; пусто: уходит с улицы. bought: новая вещь в руках после покупки, иначе из воздуха не появляется
func _begin(n: Variant, plan: Array, skip: Dictionary, bought := false) -> void:
	var carried: String = n.life.get("item", "")
	if plan.is_empty():
		n.life = {leave = true, item = carried}
	else:
		n.life = plan[0]
		n.life.next = plan.slice(1)
		n.life.start = n.pos
		n.life.skip = skip
		n.life.fresh = true # первый путь этого дела: не назад по своему следу
		if not bought:
			n.life.item = carried
	people.share_life(n)


## дела тому, кто слез с велосипеда или самоката (riders.gd)
func set_plan(n: Variant, plan: Array) -> void:
	_begin(n, plan, {})


## до цели не дойти: следующее дело или ближняя дверь того же вида в другой стороне; не нашлось: уходит по улице
func lose_way(n: Variant) -> void:
	var old: Dictionary = n.life
	var skip: Dictionary = old.get("skip", {})
	var plan: Array = old.get("next", [])
	n.lost += 1
	if old.has("goal"):
		skip[old.goal.id] = true
		if plan.is_empty() and n.lost < LOST_MOST:
			var mate: Variant = people.get_npc(n.mate) if n.mate else null
			var card := NpcLife.card(_life_role(n), n.stat, n.pos, people.hour(), _rng, {from = old.from, only = old.goal.kind, door = true, skip = skip,
				back = back_of(n), taken = people.taken_lives(n.pos), kid = mate != null and mate.role == "child"})
			plan = [card] if not card.is_empty() else []
	_begin(n, plan if n.lost < LOST_MOST else [], skip)


## идти некуда: по улице вперёд, не сворачивая назад, и пропадает, когда герой не видит
func leave_step(n: Variant) -> void:
	var seen: bool = people.watched(n.pos)
	if not seen and unseen(n):
		despawn(n)
		return
	if n.life.has("end"): # улица кончилась
		if not seen or now() - n.life.end > END_TIME:
			despawn(n)
		return
	var node := FootGraph.nearest(n.pos)
	var was: int = _behind_node(n, node)
	var ahead: Vector3 = FootGraph.pos[node] - FootGraph.pos[was] if was else Vector3(-sin(n.yaw), 0, -cos(n.yaw))
	var best := 0
	var top := -0.5 # круче назад не поворачивает
	for i: int in FootGraph.calm_neighbors(node):
		if i == was or (now() < n.no_cross_until and FootGraph.is_crossing(FootGraph.link_between(node, i))):
			continue
		var way: Vector3 = FootGraph.pos[i] - FootGraph.pos[node]
		var k := Vector2(way.x, way.z).normalized().dot(Vector2(ahead.x, ahead.z).normalized())
		if k > top:
			top = k
			best = i
	if best:
		move(n, [FootGraph.pos[best]], walk_speed(n))
	else:
		n.life.end = now()
		play(n, "look")


## сосед узла node, с которого он пришёл; 0: неизвестно
func _behind_node(n: Variant, node: int) -> int:
	if node == n.from:
		return n.came
	return n.from if n.came and FootGraph.link_between(node, n.from) else 0


## путь до цели: null ещё считаем, [] не дойти. Считает sweep(), по одному и понемногу
func life_way(n: Variant) -> Variant:
	var goal: Dictionary = n.life.goal
	var got: Dictionary = _ways.get(n.id, {})
	if got.get("goal") == goal.id:
		_ways.erase(n.id)
		if got.way.is_empty() or got.way[0].distance_to(n.pos) < 18.0: # пока считали, его могли спугнуть далеко
			return got.way
	if not _finds.any(func(f: Dictionary) -> bool: return f.id == n.id and f.goal == goal.id):
		_finds = _finds.filter(func(f: Dictionary) -> bool: return f.id != n.id)
		_finds.append({id = n.id, goal = goal.id, pos = goal.pos, search = null, was = 0, free = false})
	return null


func _find_step() -> void:
	if _finds.is_empty():
		return
	var f: Dictionary = _finds[0]
	var n: Variant = people.get_npc(f.id)
	if n == null or n.life.get("goal", {}).get("id") != f.goal:
		_finds.pop_front()
		return
	if f.search == null:
		var node := FootGraph.nearest(n.pos)
		f.was = _behind_node(n, node)
		f.shut = n.shut_link if now() < n.no_cross_until else 0
		var shut: int = f.shut
		if not shut and not f.free and f.was and n.life.get("fresh", false):
			shut = FootGraph.link_between(node, f.was)
		f.search = FootGraph.Search.new(FootGraph.nearest(n.pos), FootGraph.nearest(f.pos), FIND_CAP, shut)
	if not f.search.step(FIND_STEP):
		return
	var out: Array = f.search.out
	if not f.free and f.was and (out.is_empty() or (out.size() > 1 and out[1] == f.was)) and (f.shut or n.life.get("fresh", false)):
		# вышло только назад по своему следу. Из тупика можно, иначе другая цель
		var other := FootGraph.neighbors(f.search.from).filter(func(i: int) -> bool: return i != f.was)
		if other.is_empty():
			f.free = true
			f.search = null
			return
		if other.all(func(i: int) -> bool: return FootGraph.link_between(f.search.from, i) == f.shut): # вперёд только этот переход: ждёт у него дальше
			n.no_cross_until = 0.0
			f.search = null
			return
		f.search.out = []
	_finds.pop_front()
	n.life.fresh = false
	_ways[f.id] = {goal = f.goal, way = f.search.out.map(func(i: int) -> Vector3: return FootGraph.pos[i])}


func life_speed(n: Variant) -> float:
	return walk_speed(n) * float(n.life.get("pace", 1.0))


## что делает, когда дошёл: дело для состояния Job
func arrival(n: Variant) -> Dictionary:
	var goal: Dictionary = n.life.goal
	var why: String = n.life.why
	var steps: Array = []
	var job := {kind = "life", target = goal.pos, steps = steps}
	if goal.tag == "market":
		steps.append({op = "market"})
	if goal.door:
		if n.life.get("blocked", false) or goal.at == goal.pos: # к двери прямо не пройти
			steps.append({op = "enter", look = goal.at if goal.at != goal.pos else null})
			return job
		steps.append({op = "face", pos = goal.at + (goal.at - goal.pos)})
		steps.append({op = "enter", door = goal.at, pos = NpcStates.beyond(goal.pos, goal.at)})
		return job
	match goal.kind:
		"stop":
			if people.crowded(n, goal.pos, STOP_NEAR): # на остановке уже трое: идёт дальше по делам
				steps.append({op = "pass"})
				return job
			steps.append_array([{op = "wait", time = 60.0 + 120.0 * random()}, {op = "tell", uz = "Avtobus yo'q, piyoda ketaman.", ru = "Автобуса нет, пойду пешком."}])
		"bazaar":
			var stall := _ahead(n, Poi.find("stall", goal.pos, STALL_FAR))
			if not stall.is_empty():
				steps.append({op = "goto", pos = stall[0].pos})
				job.poi = stall[0].id
				steps.append_array([{op = "say", line = "buy"}, {op = "wait", time = 8.0 + 8.0 * random()}])
			else: # прилавка нет: посмотрел и ушёл без покупки
				n.life.missed = true
				steps.append({op = "wait", time = PAUSE[0] + PAUSE[1] * random()})
		"park":
			var bench: Array = _ahead(n, Poi.find("bench", goal.pos, 45.0)) if why not in ["jog", "photo", "concert"] else []
			if why == "concert":
				steps.append({op = "play", anim = "music", time = 40.0})
			elif why == "photo":
				steps.append({op = "play", anim = "photo", time = 5.0})
			elif why == "jog":
				steps.append({op = "play", anim = "stretch", time = 14.0})
			elif not bench.is_empty() and random() < 0.75:
				job.poi = bench[0].id
				steps.append_array([{op = "goto", pos = bench[0].pos, bench = true}, {op = "sit", time = 25.0 + 25.0 * random()}])
			var at: Vector3 = bench[0].pos if job.has("poi") else goal.pos
			var back: Vector3 = back_of(n) if at == goal.pos else goal.pos - at
			for i in (5 if NpcZones.zone_at(goal.pos) in people.STROLL_ZONES else 2): # прогуляться по дорожкам рядом
				var spot := _stroll_spot(at, back)
				if spot == Vector3.INF:
					break
				steps.append_array([{op = "goto", pos = spot}, {op = "wait", time = PAUSE[0] + PAUSE[1] * random()}])
				back = at - spot
				at = spot
		_:
			steps.append({op = "pass"})
	return job


## точки Poi не в той стороне, откуда пришёл; таких нет: все
func _ahead(n: Variant, points: Array) -> Array:
	var back := back_of(n)
	var fine := points.filter(func(p: Dictionary) -> bool: return not NpcLife.behind(n.pos, p.pos, back))
	return fine if not fine.is_empty() else points


## место на дорожке в 12–30 м, не назад
func _stroll_spot(from: Vector3, back: Vector3) -> Vector3:
	for i in 6:
		var a := randf() * TAU
		var id := FootGraph.nearest(from + Vector3(cos(a), 0, sin(a)) * randf_range(12.0, 30.0))
		if id and not FootGraph.is_stub(id) and FootGraph.pos[id].distance_to(from) > 6.0 and not NpcLife.behind(from, FootGraph.pos[id], back):
			return FootGraph.pos[id]
	return Vector3.INF


func choose_job(n: Variant) -> Dictionary:
	return NpcRoles.choose(n, people.hour(), Poi.find, random, _rec(n).recent)


func job_done(n: Variant, obj: Dictionary) -> void:
	NpcRoles.done(n, obj.get("kind", ""), _rec(n).recent)


func actor_pos(a: Dictionary) -> Variant:
	if a.get("kind") == "npc":
		var n: Variant = people.get_npc(a.id)
		return n.pos if n != null else null
	if a.get("kind") == "player" and player:
		var enter: Node = game.sys("enter") if game else null
		if enter and enter.has_method("high") and enter.high(): # высоко в вертолёте: с земли не достать
			return null
		return player.global_position
	return null


func actor_down(a: Dictionary) -> bool:
	if a.get("kind") == "npc":
		var n: Variant = people.get_npc(a.id)
		return n == null or n.hp <= 0
	return not player or player.hp <= 0


func aims_at(a: Dictionary, n: Variant) -> bool:
	if a.get("kind") != "player" or not player:
		return true
	if combat and combat.weapons and not combat.weapons._raised(): # опустил ствол: больше не целится
		return false
	var to: Vector3 = n.pos - player.global_position
	to.y = 0
	return Vector3(-sin(player.yaw), 0, -cos(player.yaw)).dot(to.normalized()) > 0.5


## удар только вплотную; идёт через правила драки (блок, уклон)
func damage(a: Dictionary, amount: float, n: Variant) -> void:
	if a.get("kind") == "npc":
		people.hit(a.id, amount, {kind = "npc", id = n.id})
		return
	if player and player.global_position.distance_to(n.pos) <= 3.0:
		if not (combat and combat.npc_strike(n.id, amount)):
			player.hurt(amount)


## {car, door, speed}, если игрок за рулём. boarding: и если он только садится
func car_of(a: Dictionary, n: Variant, boarding := false) -> Dictionary:
	var enter: Node = game.sys("enter") if game else null
	if a.get("kind") != "player" or not enter or not enter.has_method("car_of_player"):
		return {}
	var car: Node3D = enter.car_of_player()
	if not car and boarding and is_instance_valid(enter.get("_car")):
		car = enter._car
	if not car and enter.has_method("heli_of_player") and enter.heli_of_player():
		var heli: Heli = enter.heli_of_player()
		var a_side := heli.to_global(Vector3(1.75, 0, -0.9))
		var b_side := heli.to_global(Vector3(-1.75, 0, -0.9))
		var near_side := a_side if a_side.distance_to(n.pos) < b_side.distance_to(n.pos) else b_side
		return {car = heli, door = Vector3(near_side.x, n.pos.y, near_side.z), speed = heli.speed if heli.grounded else INF}
	if not car:
		return {}
	var half: float = car.half.x + 1.5 * S # ближняя из двух дверей
	var left := car.global_transform * Vector3(-half, 0, 0)
	var right := car.global_transform * Vector3(half, 0, 0)
	var door := left if left.distance_to(n.pos) < right.distance_to(n.pos) else right
	return {car = car, door = Vector3(door.x, n.pos.y, door.z), speed = absf(car.speed)}


## by: где стоит тот, кто тащит; тогда герой выходит на ноги лицом к нему
func eject(car: Object, by := Vector3.INF) -> void:
	var enter: Node = game.sys("enter") if game else null
	if enter and by != Vector3.INF and enter.eject.get_argument_count() >= 1 and (enter.car_of_player() == car or enter.get("_car") == car or enter.heli_of_player() == car):
		enter.eject(by)
	elif enter and (enter.car_of_player() == car or enter.has_method("heli_of_player") and enter.heli_of_player() == car):
		enter.eject()


## машину угнали: остальные выходят сами и бегут
func _on_stolen(car: Node3D, victim: int) -> void:
	for n: Variant in people.all():
		if n.ride != car or n.seat < 0 or n.id == victim or n.story or _held.has(n.id):
			continue
		var at: Vector3 = car.seats[n.seat].pos
		people.unseat(n.id, car.to_global(Vector3((1.0 if at.x > 0.0 else -1.0) * (car.half.x + 0.7), -car.height, at.z)))
		change(n, "Flee", {pos = car.global_position, enemy = {kind = "player", id = 1}, crime = "carjack"})


## вытащил героя и сел за свой руль: машина снова едет в потоке (та же запись, что в life/bricks_car.gd). false: не вышло, дерётся
func take_back(n: Variant, car: Variant) -> bool:
	var traffic: Node = game.sys("traffic") if game else null
	if traffic == null or not is_instance_valid(car) or not car is Car or car.driver != "" or car.health <= 0.0 or car.has_meta("story_locked"):
		return false
	var seat: int = car.driver_seat()
	var side: Vector3 = car.to_local(n.pos)
	if side.x * car.seats[seat].pos.x <= 0.0 or side.length() > car.half.z + 1.0 or people.seat_taken(car, seat): # стоит не у водительской двери
		return false
	change(n, "Walk")
	n.keep = true
	people.ride(n.id, car, seat)
	car.driver = str(n.id)
	for door: String in ["L", "R"]:
		car.door(door, false)
	car.wake()
	traffic._shaken[car] = {id = car.get_instance_id(), calm = 0.0, stuck = 0.0, back = 0.0, since = 0.0, around = 0.0, side = 0.0, flee = false, mood = null}
	traffic._promoted[car] = 0.0
	return true


func player_dist(n: Variant) -> float:
	return player.global_position.distance_to(n.pos) if player else INF


func unseen(n: Variant) -> bool:
	return player_dist(n) > 35.0


func can_see(from: Vector3, to: Vector3) -> bool:
	if not is_inside_tree():
		return true
	var eye := Vector3.UP * 5.0 * S
	var q := PhysicsRayQueryParameters3D.create(from + eye, to + eye, Layers.SIGHT_MASK)
	if player is CollisionObject3D:
		q.exclude = [player.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## только по тротуарам: путь по графу и последний шаг к точке; [] если не выйдет
func route(n: Variant, target: Vector3) -> Array:
	if target.distance_to(n.pos) < 12.0 * S:
		return [target]
	var a := FootGraph.nearest(n.pos)
	var c := FootGraph.nearest(target)
	var shut: int = n.shut_link if now() < n.no_cross_until else 0
	var ids := FootGraph.path(a, c, shut) if a and c else []
	if ids.is_empty():
		return []
	var out := ids.map(func(i: int) -> Vector3: return FootGraph.pos[i])
	out.append(target)
	# уже на этом отрезке: назад к ближнему узлу не ходим (иначе погоня топчется, перестраивая путь)
	if out.size() > 1 and n.pos.distance_to(out[1]) <= out[0].distance_to(out[1]):
		out.remove_at(0)
	return out


func take_slot(n: Variant, enemy: Dictionary) -> bool:
	var key := "%s%s" % [enemy.get("kind", "player"), enemy.get("id", 1)] # у игрока номера может не быть
	if _slot_of.get(n.id) == key:
		return true
	free_slot(n)
	var taken: Dictionary = _slots.get_or_add(key, {})
	for id: int in taken.keys(): # пропал, лежит, убежал или сел в машину: места не держит
		var o: Variant = people.get_npc(id)
		if o == null or o.hp <= 0 or _floored(o) or o.get("ride") != null or (_recs.has(id) and _recs[id].state not in ["Fight", "Duty"]):
			taken.erase(id)
			_slot_of.erase(id)
	if taken.size() >= 1: # бьёт один, остальные обходят
		return false
	taken[n.id] = true
	_slot_of[n.id] = key
	return true


## кто занял место у врага; null: свободно
func slot_holder(enemy: Dictionary) -> Variant:
	var taken: Dictionary = _slots.get("%s%s" % [enemy.get("kind", "player"), enemy.get("id", 1)], {})
	return people.get_npc(taken.keys()[0]) if not taken.is_empty() else null


## рядом с врагом готов бить тот, кто бил раньше, чем n: сейчас его очередь
func waits_longer(n: Variant, d: Dictionary) -> bool:
	var pos: Variant = actor_pos(d.enemy)
	if pos == null or _slot_of.has(n.id) or not d.has("struck"):
		return false
	for r: Dictionary in _recs.values():
		var o: Variant = r.npc
		if r.state != "Fight" or o == n or o.hp <= 0 or r.data.get("enemy", {}).get("kind") != d.enemy.get("kind") or r.data.enemy.get("id", 1) != d.enemy.get("id", 1):
			continue
		if r.data.get("struck", -INF) < d.struck and now() >= r.data.get("rest", 0.0) and o.pos.distance_to(pos) <= NpcStates.SLOT_DIST and (combat == null or combat.npc_ready(o.id)):
			return true
	return false


## встать точно туда, где его видно: боковой сдвиг при обходе (people._avoid) входит в место. Иначе к врагу вплотную не подойти
func steady(n: Variant) -> void:
	if people.has_method("place"):
		people.place(n.id, n.pos, n.yaw)


## того же врага бьёт кто-то ещё рядом
func rivals(n: Variant, enemy: Dictionary) -> bool:
	for r: Dictionary in _recs.values():
		if r.state == "Fight" and r.npc != n and r.npc.hp > 0 and r.npc.pos.distance_to(n.pos) <= 6.0:
			var other: Dictionary = r.data.get("enemy", {})
			if other.get("kind") == enemy.get("kind") and other.get("id", 1) == enemy.get("id", 1):
				return true
	return false


## ближе всех, кто дерётся с этим врагом и стоит на ногах
func closest(n: Variant, enemy: Dictionary) -> bool:
	var pos: Variant = actor_pos(enemy)
	if pos == null:
		return false
	var mine: float = n.pos.distance_to(pos)
	for r: Dictionary in _recs.values():
		var o: Variant = r.npc
		if r.state != "Fight" or o == n or o.hp <= 0 or r.data.get("enemy", {}).get("kind") != enemy.get("kind") or r.data.enemy.get("id", 1) != enemy.get("id", 1):
			continue
		var far: float = o.pos.distance_to(pos)
		if (far < mine or (far == mine and o.id < n.id)) and not _floored(o):
			return false
	return true


func free_slot(n: Variant) -> void:
	var key: Variant = _slot_of.get(n.id)
	if key != null:
		_slots[key].erase(n.id)
		_slot_of.erase(n.id)


func fighting(n: Variant) -> void:
	if not _held.has(n.id):
		emit("fight", n.pos, {source = {kind = "npc", id = n.id}})


func lying(n: Variant) -> void:
	if not _held.has(n.id):
		emit("down", n.pos, {victim = {kind = "npc", id = n.id}})


## житель ушёл: всё освободить
func forget(id: int) -> void:
	var r: Dictionary = _recs.get(id, {})
	if not r.is_empty():
		_call(r.state, "exit", r.npc, r.data)
		free_slot(r.npc)
		_recs.erase(id)
	Poi.release_all(id)
	_ways.erase(id)
	_held.erase(id)
	_directed.erase(id)
	if _tasks.erase(id) and wanted:
		wanted.finish(id)


## события и уборка, каждый кадр
func sweep() -> void:
	var t := now()
	bus.step(t)
	_find_step()
	if _gawked.size() > 300:
		_gawked.clear()
	for key: String in _reports.keys():
		if t - _reports[key].at > 30:
			_reports.erase(key)
	if t >= _next_talk:
		_next_talk = t + 3
		socialize()
	if t >= _next_director:
		_next_director = t + 0.5
		director.step()


## первый из list (ближний первым), с кем можно говорить: кто лежит, дерётся или сидит в машине, не заслоняет остальных
static func talkable(list: Array) -> Variant:
	for n: Variant in list:
		if n.ride == null and n.state in ["Walk", "Job", "Talk"]:
			return n
	return null


## ближайший спокойный житель ближе 8 studs: ему можно сказать «привет». По нему же touch.gd показывает кнопку
func talk_target() -> Variant:
	if not player or player.hp <= 0 or player.seated() or not player.active: # в сценке подсказок нет
		return null
	var story: Node = game.sys("story")
	if story and story.has_method("busy") and story.busy(): # люди сюжета говорят по сюжету
		return null
	var near: Array = people.near(player.global_position, TALK_RANGE)
	var work: Node = game.sys("work")
	if work and work.busy(): # люди задачи говорят по задаче
		near = near.filter(func(n: Variant) -> bool: return not work.is_mine(n.id))
	return talkable(near.filter(func(n: Variant) -> bool: # испуганный и занятый главой не ответят: подсказки нет
		return n.afraid_until <= now() and (not _held.has(n.id) or _held[n.id].get("talk") != null)))


func _physics_process(_dt: float) -> void:
	if not game or not game.is_ready:
		return
	sweep()
	var target: Variant = talk_target()
	var hud: Node = game.sys("hud") # и на плашку награды или BUSTED тоже
	var covered: bool = hud != null and (hud._title[3] > 0.0 or hud._busted > 0.0)
	_hint.visible = target != null and not covered and (target.state != "Talk" or (chatting(target.id) and people.talking_left(target.id) <= 0.0 and now() - target.state_since > 1.5)) # пока говорит, не налезаем на реплику
	if target != null:
		var menu: Node = game.sys("menu")
		var russian: bool = menu != null and menu.settings.get("lang", "uz") == "ru"
		var touch: bool = game.quality == "phone" or DisplayServer.is_touchscreen_available()
		_hint.pixel_size = 0.0045 if touch else 0.003 # на маленьком экране крупнее
		_hint.text = hint_text(russian, touch)
		_hint.global_position = target.pos + Vector3.UP * 2.1


## на телефоне клавиши нет: там кнопка «ГОВОРИТЬ»
static func hint_text(russian: bool, touch: bool) -> String:
	var word := "поговорить" if russian else "gaplashish"
	return word.capitalize() if touch else "%s — %s" % [Keys.label("talk"), word]


func _unhandled_input(event: InputEvent) -> void:
	if game and event.is_action_pressed("talk"):
		var target: Variant = talk_target()
		if target != null:
			talk_to(target.id)


func debug_text(id: int) -> String:
	var n: Variant = people.get_npc(id)
	return "%d · %s · %s · %s" % [id, n.stat, n.state, _recs.get(id, {}).get("why", "")] if n != null else ""

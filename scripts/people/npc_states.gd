class_name NpcStates
## 15 состояний жителя (server/Npc/States). b: мозг (мир и помощники), n: житель, d: данные состояния.
## step возвращает "", "done" или имя следующего состояния.

const S := U.STUD
const GLANCE := 4.0 ## с: ждёт на месте и оглядывается так часто
const CHAT_FAR := 6.0 ## м: игрок отошёл, разговор окончен
const CHAT_QUIET := 8.0 ## с: игрок молчит, прощается и идёт дальше
const GLANCE_ODDS := 0.03 ## раз в секунду с такой вероятностью гуляющий встаёт посмотреть в телефон
const ARRIVED := 2.0 ## м: считается, что дошёл
const BY_DOOR := 15.0 ## м от тротуара до двери: дальше значит спугнули
const DOOR_TRIES := 3
const TO_KERB := 6.0 ## с: столько уходит с дороги, потом делает своё дело
const DOOR_WAIT := 15.0 ## с: игрок стоит в проёме, житель ждёт сбоку, потом идёт дальше
const DOOR_ASIDE := Vector2(1.5, 0.8) ## м от двери: вбок и от стены
const WALL_TIME := 20.0 ## с: к двери не пройти, стоит у стены, пока на него смотрят
const STALLS := ["stall", "bench"] ## тут вместе стоят и сидят сколько влезет
const STOPS := 6.0 ## м: остановка
const DOOR_DEEP := 1.3 ## м за дверь: тут житель уже внутри
const DOOR_SHUT := 0.7 ## с: дверь за ним закрылась
const DOOR_MATE := 5.0 ## с: столько ждёт за порогом ребёнка или друга
const WINDUP := 0.45 ## с: замах видно, можно успеть закрыться
const WINDUP_QUICK := 0.4
const SLOT_DIST := 4.0 ## м: ближе встаёт в очередь на удар
const TURN_REST := 1.5 ## с: ударил, уступает очередь другому
const TURN_MOST := 5.0 ## с: занял место и не бьёт (не подойти), уступает
const GIVE_UP := 25.0 ## здоровья меньше: сдаётся и бежит
const HARD := ["tough", "criminal", "taxi", "guard"] ## дерутся, пока не упадут
const CHASE := 25.0 ## м: враг ушёл дальше, драка кончена
const CHASE_TIME := 20.0 ## с без контакта: тоже
const DROVE_OFF := 15.0 ## м: угнал и уехал
const PULL_TIME := 0.35 ## с: рука на плече, потом рывок
const YANKED := 1.3 ## с: герой летит из двери и оглушён (enter.gd: 0,7 + 0,6)
const BANG_DIST := 8.0 ## м: ругается у стоящей машины, стучит по ней
## журнал: боец дольше LOG_IDLE не начал замах, почему. Только из папки проекта, не в собранной игре
const FIGHT_LOG := true
const LOG_FILE := "res://docs/plan26/fight_log.txt"
const LOG_IDLE := 4.0
const LOG_MOST := 300
const SCARED := 0.8 ## с: стоит с поднятыми руками, потом бежит
const KICK_DIST := 1.1 ## м: отсюда пинает лежащего
const TURN := 6.5 ## с на одну реплику разговора: фраза и пауза
const QUICK := ["cop", "guard", "criminal"] ## замах WINDUP_QUICK


static var _logged := 0


## строка в журнал драк: время, номер, роль, причина
static func fight_log(b: Object, n: Variant, why: String) -> void:
	if not FIGHT_LOG or _logged >= LOG_MOST or OS.has_feature("template") or b.get("game") == null:
		return
	var file := FileAccess.open(LOG_FILE, FileAccess.WRITE if _logged == 0 else FileAccess.READ_WRITE)
	if file == null:
		return
	file.seek_end()
	_logged += 1
	file.store_line("%.1f с, n%d, %s/%s: %s" % [b.now(), n.id, n.role, n.stat, why])


## точка за порогом двери at, если подходить из from
static func beyond(from: Vector3, at: Vector3) -> Vector3:
	return at + Vector3(at.x - from.x, 0, at.z - from.z).normalized() * DOOR_DEEP


## стоит на проезжей части: сначала на тротуар. Начавший переход доходит до его конца
static func _off_road(b: Object, n: Variant, d: Dictionary, speed: float) -> void:
	var to := FootGraph.kerb(n.pos)
	if n.get("on_link") and n.at < n.path.size():
		to = n.path[n.at]
	if to.distance_to(n.pos) > 0.3:
		d.kerb = to
		d.kerb_at = b.now()
		b.move(n, [to], speed)


## ещё уходит с дороги
static func _leaving(b: Object, n: Variant, d: Dictionary) -> bool:
	if not d.has("kerb"):
		return false
	if b.moving(n) and b.now() - d.kerb_at < TO_KERB:
		return true
	d.erase("kerb")
	b.stop(n)
	return false


static func enter(name: String, b: Object, n: Variant, d: Dictionary) -> void:
	match name:
		"Walk":
			d.idle = 0.0
		"Argue": # ругается: повернулся, фраза, отошёл на 3 м
			d.t = 0.0
			b.stop(n)
			b.say(n, d.crime if d.get("crime", "") in ["bump", "carjack"] else "argue")
			_off_road(b, n, d, b.run_speed(n))
			if d.get("pos") != null and not d.has("kerb"):
				var away: Vector3 = n.pos - d.pos
				away.y = 0.0 # d.pos бывает серединой машины: без этого уходит под асфальт
				var to: Vector3 = n.pos + away.normalized() * (1.0 if d.get("crime") == "bump" else 3.0)
				if away.length() > 0.1 * S and not FootGraph.on_road(to):
					b.move(n, [to], b.walk_speed(n))
		"Cower": # прячется, пока 6 с не будет тихо
			b.stop(n)
			b.play(n, "cower")
			d.quiet_from = b.now()
		"Dodge": # 0,8 с прыгает вбок: d.pos это ближняя точка пути машины (пожилой отступает)
			d.t = 0.0
			var old: bool = b.stat(n).flags.has("noDive")
			var from: Vector3 = d.get("pos", n.pos)
			var away := Vector3(n.pos.x - from.x, 0, n.pos.z - from.z)
			away = away.normalized() if away.length() > 0.1 * S else Vector3.RIGHT
			var side: Vector3 = FootGraph.kerb(n.pos) - n.pos # на дороге прыгает к тротуару, если машина не с той стороны
			side.y = 0.0
			if side.length() > 0.3 and side.normalized().dot(away) > -0.1:
				away = side.normalized()
			b.play(n, "stepback" if old else "dive")
			b.move(n, [n.pos + away * ((3.0 if old else 7.0) * S)], b.run_speed(n))
		"Down": # лежит: медик поднимет или через 60 с без свидетелей исчезнет
			b.stop(n)
			b.play(n, "down")
			n.objective = null
			d.t = 0.0
			d.cried = 0.0
		"Duty":
			b.stop(n)
			d.t = 0.0
			NpcDuty.enter(b, n, d)
		"Fall": # сбила машина: 2–3 с лежит, встаёт и убегает от места удара (служба возвращается к наряду)
			b.stop(n)
			b.play(n, "down")
			d.t = 0.0
			d.time = 2.0 + 0.6 * b.random()
			var rise := {}
			if not b.stat(n).flags.has("duty"):
				var scare: Variant = n.get("scare")
				rise.next = {state = "Flee", data = {pos = scare if scare != null and scare != Vector3.INF else n.pos}}
			d.next = {state = "Stagger", data = rise}
		"Fight":
			d.t = 0.0
			d.wind = -1.0
			d.pause = 0.0
			d.touch = b.now()
			b.say(n, "carjack" if d.get("crime") == "carjack" else "fight")
		"Flee":
			d.t = 0.0
			d.quiet_from = b.now()
			if d.get("pos") == null:
				d.pos = n.pos
			b.stop(n)
			b.say(n, "panic")
		"HandsUp":
			b.stop(n)
			b.play(n, "handsup")
			d.away = 0.0
		"Job":
			_job_enter(b, n, d)
		"Report": # свидетель звонит 102/103
			_off_road(b, n, d, b.run_speed(n) * 0.7)
			if not d.has("kerb"):
				b.stop(n)
				b.play(n, "phone")
			d.t = 0.0
			d.from = n.pos
			if d.get("duration", 0.0) <= 0:
				d.duration = 7.0
		"Stagger":
			b.stop(n)
			b.play(n, "stagger")
			d.t = 0.0
		"Talk":
			if n.get("bench") != null: # сидит: отвечает сидя
				Poi.reserve(n.bench.poi, n.id)
				b.play(n, "sit")
			else:
				_off_road(b, n, d, b.walk_speed(n) * 1.3)
			if not d.has("kerb"):
				b.stop(n)
			d.t = 0.0
			d.said = 0
			d.lines = d.get("lines", 3)
			d.turn = d.get("turn", 0)
		"Watch":
			_off_road(b, n, d, b.run_speed(n) * 0.7)
			if not d.has("kerb"):
				b.stop(n)
			d.t = 0.0
			if d.get("duration", 0.0) <= 0:
				d.duration = 6.0


static func step(name: String, b: Object, n: Variant, d: Dictionary, dt: float) -> String:
	match name:
		"Walk":
			return _walk(b, n, d, dt)
		"Argue":
			if _leaving(b, n, d):
				return ""
			if d.get("crime") == "carjack" and not d.has("banged") and _bang(b, n, d, dt):
				return ""
			d.t += dt
			if not b.moving(n) and d.get("pos") != null:
				b.face(n, d.pos)
			return "done" if d.t >= (d.duration if d.get("duration", 0.0) > 0 else 3.0) else ""
		"Cower":
			return "done" if b.now() - d.quiet_from >= 6 else ""
		"Dodge":
			d.t += dt
			return "" if d.t < 0.8 else ("done" if d.has("next") else "Argue") # дрался: возвращается в драку
		"Down":
			d.t += dt
			if d.t >= d.cried: # прохожие замечают лежащего раз в 3 с
				d.cried += 3.0
				b.lying(n)
			if not b.is_held(n) and b.now() - n.state_since >= 60 and b.unseen(n):
				b.despawn(n)
			return ""
		"Duty":
			d.t += dt
			return NpcDuty.step(b, n, d, dt)
		"Fall":
			d.t += dt
			return "done" if d.t >= d.time else ""
		"Fight":
			return _fight(b, n, d, dt)
		"Flee":
			return _flee(b, n, d, dt)
		"HandsUp": # стрелок отвернулся на 1,5 с или ушёл дальше 10 м: бежит
			var pos: Variant = b.actor_pos(d.get("enemy", {}))
			if pos == null:
				return "done"
			b.face(n, pos)
			if pos.distance_to(n.pos) > 10.0:
				return "Flee"
			d.away = 0.0 if b.aims_at(d.enemy, n) else d.away + dt
			return "Flee" if d.away >= 1.5 else ""
		"Job":
			return _job(b, n, d, dt)
		"Report":
			if d.has("kerb"):
				if _leaving(b, n, d):
					return ""
				b.play(n, "phone")
				d.from = n.pos
			if n.pos.distance_to(d.from) > 10.0:
				return "done"
			d.t += dt
			if d.t >= d.duration:
				d.sent = true
				b.report(n, d)
				return "done"
			return ""
		"Stagger":
			d.t += dt
			return "done" if d.t >= 0.6 else ""
		"Talk": # лицом к собеседнику, реплики по очереди
			var pos: Variant = b.actor_pos(d.get("partner", {}))
			if _leaving(b, n, d):
				return ""
			if d.has("wait"): # ждёт, пока договорит тот, с кем идёт
				if pos != null:
					b.face(n, pos)
				return "" if b.chatting(d.wait) else "done"
			if d.has("chat"): # рассказывает игроку по карточке, следующая фраза по кнопке (npc_brain.gd)
				d.t += dt
				if pos != null and pos.distance_to(n.pos) <= CHAT_FAR and d.t < CHAT_QUIET:
					b.face(n, pos)
					return ""
				b.goodbye(n)
				return "done"
			if pos == null or pos.distance_to(n.pos) > 4.0:
				return "done"
			b.face(n, pos)
			d.t += dt
			if d.t >= d.said * TURN * 2 + d.turn * TURN and d.said < d.lines:
				d.said += 1
				b.small_talk(n, "open" if d.turn == 0 else ("last" if d.said >= 2 else "reply"))
			return "done" if d.t >= d.lines * TURN * 2 else ""
		"Watch":
			if _leaving(b, n, d):
				return ""
			if d.get("pos") != null:
				b.face(n, d.pos)
			d.t += dt
			return "done" if d.t >= d.duration else ""
	return "done"


static func exit(name: String, b: Object, n: Variant, d: Dictionary) -> void:
	match name:
		"Argue", "Dodge", "Flee", "Walk", "Duty":
			b.stop(n)
		"Cower", "HandsUp":
			b.play(n, "stand")
		"Down":
			b.play(n, "getup")
		"Fight":
			b.free_slot(n)
			b.stop(n)
		"Job":
			var obj: Variant = d.get("obj")
			b.stop(n)
			if n.get("inside") != null: # спугнули в дверях
				n.inside = null
			if obj != null and obj.get("poi") != null:
				Poi.release(obj.poi, n.id)
			# прерванное дело продолжается с того же шага
			if obj != null and n.objective != null and is_same(n.objective, obj):
				obj.at = d.i
		"Report":
			b.end_report(n, d)
		"Talk":
			if n.get("bench") != null:
				n.look = null
			b.end_talk(n, d.get("partner", {}))


static func _walk(b: Object, n: Variant, d: Dictionary, dt: float) -> String:
	if b.is_directed(n):
		return ""
	if n.objective != null:
		return "Job"
	if n.get("follows"): # идёт рядом с тем, кто ведёт (people.gd)
		return ""
	if b.has_method("lives") and b.lives(n):
		return _go(b, n, dt)
	# время в Walk идёт всегда: между узлами житель почти всё время в пути
	d.idle += dt
	if b.moving(n):
		return ""
	if d.idle >= 8:
		d.idle = 0.0
		var job: Dictionary = b.choose_job(n)
		if not job.is_empty():
			n.objective = job
			return "Job"
	var node := FootGraph.nearest(n.pos)
	if not node or FootGraph.neighbors(node).is_empty(): # занесло туда, где тротуара нет: назад к последнему узлу
		if n.node and n.node != node and not FootGraph.neighbors(n.node).is_empty():
			b.move(n, [FootGraph.pos[n.node]], b.walk_speed(n))
	else:
		var list := FootGraph.calm_neighbors(node) # дикий переход не выбирает, пока есть куда ещё
		if b.now() < n.no_cross_until: # на этом переходе уже ждал слишком долго: идёт в другую сторону
			var dry := list.filter(func(i: int) -> bool: return not FootGraph.is_crossing(FootGraph.link_between(node, i)))
			if not dry.is_empty():
				list = dry
		if not list.is_empty():
			var i := int(b.random() * list.size()) % list.size()
			if list[i] == d.get("prev", 0) and list.size() > 1: # назад только из тупика
				i = (i + 1) % list.size()
			d.prev = node
			n.node = list[i]
			b.move(n, [FootGraph.pos[list[i]]], b.walk_speed(n))
	return ""


## идёт к своей цели до конца: путь один раз, без случайных поворотов. Сбили или испугали: потом идёт туда же
static func _go(b: Object, n: Variant, dt: float) -> String:
	if b.moving(n):
		if n.life.get("pace", 1.0) < 0.9 and n.mate == 0 and n.pause_until == 0.0 and b.random() < dt * GLANCE_ODDS:
			b.people.glance(n.id, 3.0 + 1.5 * b.random())
		return ""
	var life: Dictionary = n.life
	if life.get("leave", false):
		b.leave_step(n)
		return ""
	if not life.has("goal") or life.get("done", false):
		b.new_life(n)
		return "Job" if n.objective != null else ""
	var goal: Dictionary = life.goal
	var at_door: bool = life.get("at_door", false)
	var spot: Vector3 = goal.at if at_door else goal.pos
	if Vector2(n.pos.x - spot.x, n.pos.z - spot.z).length() <= ARRIVED:
		if goal.door and not at_door and goal.at != goal.pos: # с тротуара к самой двери
			life.at_door = true
			if b.people.clear_to(goal.pos, goal.at):
				b.move(n, [goal.at], b.life_speed(n))
				return ""
			life.blocked = true
		life.done = true
		n.lost = 0
		n.objective = b.arrival(n)
		return "Job"
	if at_door and n.pos.distance_to(goal.pos) < BY_DOOR:
		life.door_tries = life.get("door_tries", 0) + 1
		if life.door_tries <= DOOR_TRIES and b.people.clear_to(n.pos, goal.at): # остановили у двери (разговор): идёт дальше
			b.move(n, [goal.at], b.life_speed(n))
			return ""
		# что-то мешает: не топчется, а встаёт у стены
		life.blocked = true
		life.done = true
		n.lost = 0
		n.objective = b.arrival(n)
		return "Job"
	life.at_door = false
	var way: Variant = b.life_way(n)
	if way == null: # путь ещё считают
		return ""
	life.ways = life.get("ways", 0) + 1
	if way.is_empty() or life.ways > b.WAYS_MOST:
		b.lose_way(n)
	else:
		b.move(n, FootGraph.ahead(way, n.pos), b.life_speed(n))
	return ""


static func _job_enter(b: Object, n: Variant, d: Dictionary) -> void:
	var obj: Variant = n.objective
	d.obj = obj
	if obj == null:
		return
	# точка занята, пока отвлекались: дело брошено
	if obj.get("poi") != null and not Poi.reserve(obj.poi, n.id):
		n.objective = null
		d.obj = null
		return
	var steps: Array = obj.get("steps", [])
	if steps.is_empty():
		if obj.has("target"):
			steps.append({op = "goto", pos = obj.target})
		steps.append({op = "wait", time = obj.get("time", 8)})
	d.steps = steps
	d.i = obj.get("at", 0)
	d.started = false


static func _job(b: Object, n: Variant, d: Dictionary, dt: float) -> String:
	var obj: Variant = d.get("obj")
	if obj == null or n.objective == null or not is_same(obj, n.objective):
		return "done"
	if d.i >= d.steps.size():
		n.objective = null
		b.job_done(n, obj)
		return "done"
	var s: Dictionary = d.steps[d.i]
	var first: bool = not d.started
	if first:
		d.started = true
		d.t = 0.0
	d.t += dt
	if first and s.op in ["wait", "play", "use"] and _no_room(b, n, obj): # тут уже стоят трое: не встаёт четвёртым
		d.i += 1
		d.started = false
		return ""
	var finished := false
	match s.op:
		"goto":
			if first and s.get("bench", false):
				if n.get("bench") != null: # уже сидит: разговор кончился
					d.i += 1
					d.started = false
					return ""
				s.pos = Poi.place(obj.poi, n.id).front
			if first:
				var path: Array = b.route(n, s.pos)
				if path.is_empty():
					n.objective = null
					return "done"
				d.limit = 30.0
				var from: Vector3 = n.pos
				for p: Vector3 in path:
					d.limit += p.distance_to(from) / (4.0 * S)
					from = p
				b.move(n, path, b.walk_speed(n))
			elif not b.moving(n):
				if Vector2(n.pos.x - s.pos.x, n.pos.z - s.pos.z).length() > ARRIVED: # путь оборвался: дело бросает, а не делает посреди дороги
					n.objective = null
					return "done"
				finished = true
			if n.get("waiting") == true: # ждать зелёный это не «не дошёл»
				d.limit = d.get("limit", 60.0) + dt
			if d.t > d.get("limit", 60.0): # не дошли за отведённое по длине пути время
				n.objective = null
				return "done"
		"face":
			if s.has("yaw"):
				n.yaw = s.yaw
			else:
				b.face(n, s.pos)
			finished = true
		"sit":
			if first:
				var place := Poi.place(obj.poi, n.id)
				if n.get("bench") == null and not place.is_empty() and Vector2(n.pos.x - place.front.x, n.pos.z - place.front.z).length() > ARRIVED: # спугнули и отошёл: сначала обратно
					d.i -= 1
					d.started = false
					return ""
				if n.get("bench") == null and not b.people.sit_down(n, place): # место занято
					n.objective = null
					return "done"
				b.play(n, "sit")
			if d.t >= s.get("time", 30.0):
				b.people.rise(n)
				b.play(n, "")
				finished = true
		"play", "use":
			if first:
				b.play(n, s.get("anim", s.op))
			finished = d.t >= s.get("time", 3)
		"say":
			b.say(n, s.get("line", "hello"))
			finished = true
		"tell":
			b.people.tell(n.id, s.uz, s.ru)
			finished = true
		"wait": # ждёт и оглядывается, а не стоит столбом
			if int(d.t / GLANCE) != int((d.t - dt) / GLANCE):
				n.yaw += (b.random() - 0.5) * 1.6
				var idle: float = b.random()
				if idle < 0.3:
					b.play(n, "watch" if idle < 0.15 else "look")
			finished = d.t >= s.get("time", 3)
		"enter":
			return _enter_door(b, n, d, s)
		"market": # дошёл до супермаркета: дальше его ведёт shop_folk.gd
			var shop: Node = b.game.sys("shop") if b.get("game") else null
			if shop and shop.folk and shop.folk.welcome(n.id):
				return ""
			finished = true
		_:
			finished = true
	if finished:
		d.i += 1
		d.started = false
	return ""


## место занято: вместе стоят не больше трёх. Прилавок и лавка не в счёт
static func _no_room(b: Object, n: Variant, obj: Dictionary) -> bool:
	if not b.get("people") or not b.people.has_method("crowded") or b.is_held(n) or b.stat(n).flags.has("duty"):
		return false
	var kind: String = Poi.get_point(str(obj.get("poi", ""))).get("kind", "")
	return kind not in STALLS and b.people.crowded(n, n.pos, STOPS if kind == "stop" else b.people.CROWD_NEAR)


## двери нет или к ней не пройти: подошёл к стене, постучал, пропал, как только герой не смотрит. На улицу не возвращается
static func _at_wall(b: Object, n: Variant, d: Dictionary, s: Dictionary) -> String:
	if not d.has("wall"):
		d.wall = b.people.wall_spot(n.pos, s.get("look"))
		if d.wall.at.distance_to(n.pos) > 0.3:
			b.move(n, [d.wall.at], b.walk_speed(n))
		return ""
	if d.t < WALL_TIME:
		if b.moving(n):
			return ""
		if not d.has("knock"):
			d.knock = true
			b.face(n, d.wall.look)
			b.play(n, "knock")
		if b.people.watched(n.pos):
			return ""
	n.objective = null
	b.people.went_in(n, s.look if s.get("look") != null else n.pos)
	b.despawn(n)
	return "done"


## герой в проёме: ждёт сбоку от двери лицом к ней
static func _beside_door(b: Object, n: Variant, d: Dictionary, s: Dictionary) -> void:
	if not d.has("aside"):
		var into := Vector3(s.pos.x - s.door.x, 0, s.pos.z - s.door.z).normalized()
		var side := Vector3(-into.z, 0, into.x)
		if side.dot(n.pos - s.door) < 0.0: # с той стороны, где уже стоит
			side = -side
		var out: Vector3 = s.door - into * DOOR_ASIDE.y
		if not b.people.clear_to(out, out + side * DOOR_ASIDE.x):
			side = -side
		d.aside = out + side * DOOR_ASIDE.x
		b.move(n, [d.aside], b.walk_speed(n))
	elif not b.moving(n):
		b.face(n, s.door)


## дверь открылась, шаг за порог, следом ребёнок или друг, дверь закрылась. s: {door, pos} или {look}: двери нет
static func _enter_door(b: Object, n: Variant, d: Dictionary, s: Dictionary) -> String:
	if not s.has("door"):
		return _at_wall(b, n, d, s)
	if not d.has("went"):
		if b.people.in_doorway(s.door):
			if d.t >= DOOR_WAIT: # не дождался: идёт дальше по улице, эта дверь больше не цель
				if n.life.has("goal"):
					n.life.missed = true
				n.objective = null
				return "done"
			_beside_door(b, n, d, s)
			return ""
		d.went = d.t
		n.inside = s.pos
		b.move(n, [s.door, s.pos] if d.has("aside") else [s.pos], b.walk_speed(n))
	var mate: Variant = b.people.get_npc(n.mate) if n.mate else null
	var waits: bool = mate != null and mate.follows and mate.state == "Walk" and mate.pos.distance_to(s.pos) > 0.8
	if (b.moving(n) or waits) and d.t - d.went < DOOR_MATE:
		b.people.open_door(s.door, 0.3)
		d.shut = d.t
		return ""
	if d.t - d.get("shut", d.went) < DOOR_SHUT:
		return ""
	n.objective = null
	b.people.went_in(n, s.door)
	b.despawn(n)
	return "done"


## его машина стоит, герой в ней: подходит и стучит по ней ладонью. true: ещё идёт
static func _bang(b: Object, n: Variant, d: Dictionary, dt: float) -> bool:
	d.to_car = d.get("to_car", 0.0) + dt
	var ride: Dictionary = b.car_of(d.get("enemy", {}), n, true)
	if ride.is_empty() or ride.speed > 1.5 or d.to_car > 4.0 or ride.door.distance_to(n.pos) > BANG_DIST:
		d.banged = false
		b.stop(n)
		return false
	if Vector2(ride.door.x - n.pos.x, ride.door.z - n.pos.z).length() > 0.8:
		b.move(n, [ride.door], b.run_speed(n) * 0.7)
		return true
	d.banged = true
	b.stop(n)
	b.face(n, ride.car.global_position)
	b.play(n, "knock")
	return false


## почему не бьёт, словами
static func _why(b: Object, n: Variant, d: Dictionary) -> String:
	var fx: Object = b.combat
	match d.get("why", ""):
		"busy":
			var f: Dictionary = fx.rules.rec("n%d" % n.id).f
			return "не готов: %s ещё %.1f с" % ["лежит," if fx.npc_floored(n.id) else "busy", maxf(f.busy_until, f.open_until) - fx.now()]
		"hold":
			return "клип доигрывается ещё %.1f с" % (d.hold - b.now())
		"slot":
			var who: Variant = b.slot_holder(d.enemy)
			return "нет места: занял n%d (%s)" % [who.id, who.state] if who != null else ("уступил очередь ещё %.1f с" % maxf(0.0, d.get("rest", 0.0) - b.now()))
		"far":
			var pos: Variant = b.actor_pos(d.enemy)
			return "далеко: %.1f м" % (pos.distance_to(n.pos) if pos != null else INF)
		"pause":
			return "пауза перед ударом ещё %.1f с" % d.pause if d.pause > 0.0 else "готов: дразнит перед первым ударом или сбивали замах"
	return d.get("why", "")


static func _fight(b: Object, n: Variant, d: Dictionary, dt: float) -> String:
	var out := _fight_step(b, n, d, dt)
	d.idle = d.get("idle", 0.0) + dt if d.wind < 0 else 0.0
	if d.idle >= LOG_IDLE:
		d.idle = 0.0
		if out == "":
			fight_log(b, n, _why(b, n, d))
	return out


## подошёл на 1,2 м, замах, удар, пауза 0,6–1,2 с; одного бьёт один, остальные ждут очереди
static func _fight_step(b: Object, n: Variant, d: Dictionary, dt: float) -> String:
	d.t += dt
	var enemy: Dictionary = d.get("enemy", {})
	var pos: Variant = b.actor_pos(enemy)
	var fx: Object = b.combat
	if pos == null or b.actor_down(enemy):
		if fx and pos != null and not d.has("won"): # отдышался на месте, потом уходит
			fx.npc_show(n.id, "Win_Breath")
			d.won = b.now() + Clips.get_clip("Win_Breath").len
			b.free_slot(n)
			b.stop(n)
		return "done" if pos == null or b.now() >= d.get("won", 0.0) else ""
	# d.story: бой главы, никто не убегает и не бросает драку
	if n.hp < GIVE_UP and n.stat not in HARD and not d.get("story", false):
		if fx and n.hp > 0 and not d.has("scared"):
			fx.npc_show(n.id, "Scared_Hands")
			d.scared = b.now() + SCARED
			b.free_slot(n)
			b.stop(n)
		return "Flee" if b.now() >= d.get("scared", 0.0) else ""
	if n.hp != d.get("hp", n.hp) or not d.has("touch"): # его ударили: контакт есть
		d.touch = b.now()
	d.hp = n.hp
	if fx and not fx.npc_ready(n.id):
		d.why = "busy"
		d.wind = -1.0
		d.pause -= dt
		b.free_slot(n) # лежит: бьёт следующий
		b.stop(n)
		return "" # лежит или оглушён
	if d.has("quit"): # крикнул вслед и уходит
		b.stop(n)
		b.face(n, pos)
		return "done" if b.now() >= d.quit else ""
	if b.now() < d.get("hold", 0.0): # клип доигрывается: с места не сходит
		d.why = "hold"
		d.pause -= dt
		b.stop(n)
		b.face(n, pos)
		return ""
	var dist: float = pos.distance_to(n.pos)
	var ride: Dictionary = b.car_of(enemy, n, true)
	if dist > DROVE_OFF and d.get("crime") == "carjack" and not ride.is_empty() and not d.get("story", false): # угнал и уехал: ругается и звонит 102
		var time: float = d.get("stimulus", {}).get("time", 0.0)
		var call := {pos = pos, enemy = enemy, call = "102", crime = d.crime, stimulus = d.get("stimulus", {}), crime_key = "carjack/%d/%s" % [n.id, time]}
		d.next = {state = "Argue", data = {pos = pos, enemy = enemy, next = {state = "Report", data = call}}}
		return "done"
	b.face(n, pos)
	if (dist > CHASE or b.now() - d.touch > CHASE_TIME) and d.wind < 0 and not d.get("story", false):
		b.free_slot(n)
		b.stop(n)
		d.why = "ушёл: кричит вслед"
		d.quit = b.now()
		if fx:
			b.say(n, "fight")
			fx.npc_show(n.id, "Taunt_Come")
			d.quit += Clips.get_clip("Taunt_Come").len
		return ""
	# враг за рулём: не бьём, а тащим из машины у двери
	if not ride.is_empty():
		return _pull_out(b, n, d, ride)
	d.erase("pull_at")
	if d.has("own_car"): # вытащил: одни дерутся, другие садятся за свой руль
		var own: Variant = instance_from_id(d.own_car)
		d.erase("own_car")
		if d.get("crime") == "carjack" and b.random() < b.TAKE_BACK and b.take_back(n, own):
			return ""
	if d.wind >= 0: # замахнулся: бьёт с места, даже если враг отошёл
		b.stop(n)
		d.wind += dt
		if d.wind >= d.get("windup", WINDUP):
			d.wind = -1.0
			d.pause = 0.6 + 0.6 * b.random()
			b.damage(enemy, (12.0 if d.get("heavy", false) else 6.0) * b.stat(n).punch * b.punch_of(n), n)
			d.struck = b.now()
			d.touch = b.now()
			if fx: # у драки свои часы: npc_free_at с b.now() не сравнивать, боец застывал бы на минуту
				d.hold = b.now() + fx.npc_free_in(n.id)
			if b.rivals(n, enemy):
				b.free_slot(n)
				d.rest = b.now() + TURN_REST
		return ""
	if fx and enemy.get("kind") == "player":
		if fx.hero_down():
			d.why = "герой лежит или встаёт"
			return _over_lying(b, n, d, enemy, pos, fx)
		d.erase("kicked")
	if dist > SLOT_DIST: # издалека очередь не держит
		b.free_slot(n)
	var slot: bool = dist <= SLOT_DIST and b.now() >= d.get("rest", 0.0) and not b.waits_longer(n, d) and b.take_slot(n, enemy)
	d.slot_time = d.get("slot_time", 0.0) + dt if slot else 0.0
	if d.slot_time > TURN_MOST and b.rivals(n, enemy): # занял место, а подойти не может
		b.free_slot(n)
		d.struck = b.now()
		d.rest = b.now() + TURN_REST
		slot = false
	d.why = "slot" if not slot else "pause"
	# без места у врага ходим кругом в 2,5 м и дразним
	if not slot and dist <= 3.5:
		d.wind = -1.0
		d.turn = d.get("turn", 0.0) + dt
		if d.turn >= 1:
			d.turn = 0.0
			var from: Vector3 = n.pos - pos
			var angle := atan2(from.z, from.x) + (0.6 if n.id % 2 == 0 else -0.6)
			var spot: Vector3 = pos + Vector3(cos(angle), 0, sin(angle)) * 2.5
			spot.y = n.pos.y
			if fx and b.random() < 0.15: # дразнит стоя
				var taunt := "Taunt_Come" if b.random() < 0.5 else "Taunt_Neck"
				fx.npc_show(n.id, taunt)
				b.stop(n)
				d.hold = b.now() + Clips.get_clip(taunt).len
			else:
				b.move(n, [spot], b.run_speed(n) * 0.4)
		return ""
	var want := 1.2 if slot else 2.5
	if dist > want + 0.5 * S:
		d.why = "far"
		d.wind = -1.0
		if dist < SLOT_DIST:
			b.steady(n)
		var from_enemy: Vector3 = n.pos - pos
		from_enemy.y = 0.0
		var goal: Vector3 = pos + from_enemy.normalized() * want
		goal.y = n.pos.y
		b.move(n, [goal], b.run_speed(n))
		return ""
	b.stop(n)
	if not slot:
		return ""
	d.pause -= dt
	if d.pause <= 0:
		if fx and enemy.get("kind") == "player" and fx.npc_taunt(n.id): # перед первой атакой
			d.hold = b.now() + Clips.get_clip("Taunt_Neck").len
			return ""
		d.wind = 0.0
		d.slot_time = 0.0
		b.fighting(n) # прохожие слышат драку
		var flags: Dictionary = b.stat(n).flags
		d.windup = WINDUP_QUICK if n.stat in QUICK else WINDUP
		d.heavy = not flags.has("punchOnly") and b.random() < 0.25
		if fx:
			fx.npc_swing(n.id, d.heavy, d.windup)
		else:
			b.play(n, "kick" if flags.has("kick") and b.random() < 0.3 else "punch")
	return ""


## герой в машине: бежит к двери, кладёт руку на плечо, рывок. Едет быстрее 15 км/ч: бежит следом
static func _pull_out(b: Object, n: Variant, d: Dictionary, ride: Dictionary) -> String:
	d.why = "герой в машине"
	d.wind = -1.0
	var gap := Vector2(ride.door.x - n.pos.x, ride.door.z - n.pos.z).length()
	if d.has("pull_at") and gap <= 2.2 and ride.speed < 15.0 / 3.6:
		b.stop(n)
		if b.now() >= d.pull_at:
			d.erase("pull_at")
			d.eject_at = b.now()
			d.touch = b.now()
			d.hold = b.now() + YANKED
			d.own_car = ride.car.get_instance_id()
			b.eject(ride.car, n.pos)
		return ""
	d.erase("pull_at")
	if gap > 1.5:
		b.move(n, [ride.door], b.run_speed(n))
		return ""
	b.stop(n)
	if ride.speed < 15.0 / 3.6 and b.now() - d.get("eject_at", -INF) >= 5:
		d.pull_at = b.now() + PULL_TIME
		b.play(n, "pull")
	return ""


## герой лежит или встаёт: пинает ближайший, потом шаг назад и ждёт. Остальные стоят
static func _over_lying(b: Object, n: Variant, d: Dictionary, enemy: Dictionary, pos: Vector3, fx: Object) -> String:
	d.pause = maxf(d.pause, 0.5) # встал: сразу не бьёт
	b.free_slot(n)
	if fx.can_kick() and b.closest(n, enemy):
		var away := Vector3(n.pos.x - pos.x, 0, n.pos.z - pos.z)
		if away.length() > KICK_DIST + 0.2:
			b.move(n, [Vector3(pos.x, n.pos.y, pos.z) + away.normalized() * KICK_DIST], b.run_speed(n) * 0.5)
			return ""
		b.stop(n)
		if fx.npc_kick(n.id):
			d.kicked = true
		return ""
	b.stop(n)
	if d.get("kicked", false):
		d.kicked = false
		fx.npc_back(n.id)
		d.hold = b.now() + fx.BACK_TIME + Clips.get_clip("Taunt_Come").len
	return ""


## бежит по узлам тротуара прочь: 10 с бегом, потом шагом; загнан: прячется
static func _flee(b: Object, n: Variant, d: Dictionary, dt: float) -> String:
	d.t += dt
	var far: bool = n.pos.distance_to(d.pos) >= 40.0
	if far and b.now() - d.quiet_from >= 6:
		var s: Dictionary = d.get("stimulus", {})
		if s.get("is_victim", false) and d.get("crime") in ["hit", "carHit"] and d.get("enemy", {}).get("kind") == "player" and n.role != "child":
			d.next = {state = "Report", data = {pos = s.pos, enemy = d.enemy, call = "102", crime = d.crime, crime_key = b.crime_key(s), stimulus = s}} # избитый отбежал и звонит сам
		return "done"
	if b.moving(n):
		return ""
	var speed: float = b.run_speed(n) if d.t < 10 and not far else b.walk_speed(n)
	var node := FootGraph.nearest(n.pos)
	if node:
		var next := FootGraph.flee_step(node, d.pos)
		if not next:
			return "Cower"
		n.node = next
		b.move(n, [FootGraph.pos[next]], speed)
	else:
		var away: Vector3 = n.pos - d.pos
		away.y = 0.0
		away = away.normalized() if away.length() > 0.1 * S else Vector3.RIGHT
		b.move(n, [n.pos + away * (20.0 * S)], speed)
	return ""

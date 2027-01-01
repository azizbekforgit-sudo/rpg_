class_name NpcDuty
## Служба (server/Npc/Duty/Police, Medic). Задачу ставит wanted.gd через people.duty:
## {type: "police"|"medic", player: bool, npc: int, pos: Vector3}. Работает руками, не стреляет.

const SIGHT := 40.0
const LOOK_EVERY := 0.3
const ARREST_DIST := 2.0
const ARREST_TIME := 1.5 ## с: столько держит жителя-преступника
const ARREST_SPEED := 4.0 * U.STUD ## м/с: машина медленнее этого
const NPC_SPEED := 5.0 ## м/с: жителя догнал и держит, даже если тот идёт шагом. Для игрока правила свои, ниже
const HOLD_DIST := 3.0 ## м: схватил жителя и не отпускает, пока тот не дальше
const SHOUT_EVERY := 6.0 ## с между выкриками в погоне
const SHOUT_DIST := 25.0
# ===== арест пешего игрока: окрик, сдача, побег =====
const HAIL_DIST := 10.0 ## м: отсюда «Стой! Милиция!»
const SAW_DIST := 15.0 ## м: сам видел преступление, кричит отсюда
const HAIL_TIME := 1.2 ## с: крикнул и машет «сюда», только потом подходит или бьёт
const WALK_UP := 1.6 ## во столько раз быстрее прогулки подходит после окрика
const STOP_DIST := 3.0 ## м: встаёт и ждёт, сдастся ли
const STOP_MORE := 0.8 ## м: игрок всё ещё «в трёх метрах»
const STAND_TIME := 3.0 ## с: игрок столько стоит и поднимает руки
const HANDS_TIME := 1.0 ## с с поднятыми руками, потом арест
const CUFF_DIST := 1.5 ## м
const RUN_OFF := 6.0 ## м: после окрика отошёл дальше, это побег
const RUN_MORE := 1.5 ## м: и отходит, а не стоит там, где его окликнули
const GRAB_DIST := 1.3 ## м: бегущего хватает только вплотную
const GRAB_SPEED := 3.0 ## м/с: и только если тот упёрся и почти не движется
const GRAB_TIME := 1.0 ## с
const LYING_TIME := 2.0 ## с: сбитого с ног
const FIGHT_DIST := 3.5 ## м: с двух звёзд догнал и дерётся
# ===== игрок в машине =====
const DOOR_RUN := 3.0 ## с: бежит за едущей машиной, потом отстаёт
const DOOR_SPEED := 8.0 / 3.6 ## м/с: машина почти стоит, идёт к двери
const DOOR_DIST := 1.2 ## м
const PULL_EVERY := 1.4 ## с: дёргает дверь
# ====================================
const LEAD_GAP := 1.6 ## м: ведёт задержанного, идёт за ним
const SEARCH_POINTS := 3
const NEW_PLACE := 15.0 ## м
const LIFT_TIME := 4.0
const WAIT_DIST := 30.0


static func enter(b: Object, n: Variant, d: Dictionary) -> void:
	d.merge({look_at = 0.0, visible = false, still = 0.0, in_car = 0.0, searched = -1, move_at = 0.0, lift = 0.0,
		up = 0.0, grab = 0.0, lying = 0.0, pull_at = 0.0}, true)


static func step(b: Object, n: Variant, d: Dictionary, dt: float) -> String:
	var task: Dictionary = b.task_of(n)
	if task.is_empty():
		if d.get("pos") != null:
			b.face(n, d.pos)
		return "done" if d.t >= 5 else ""
	return _medic(b, n, d, dt, task) if task.type == "medic" else _police(b, n, d, dt, task)


static func _flat(a: Vector3, c: Vector3) -> float:
	return Vector2(a.x - c.x, a.z - c.z).length()


static func _medic(b: Object, n: Variant, d: Dictionary, dt: float, task: Dictionary) -> String:
	var victim: Variant = b.people.get_npc(task.npc)
	if victim == null or victim.state != "Down":
		b.finish_task(n)
		return "done"
	var gap := _flat(victim.pos, n.pos)
	if b.danger(victim.pos): # угроза рядом: ждать в 30 м
		d.lift = 0.0
		if gap < WAIT_DIST:
			var away: Vector3 = n.pos - victim.pos
			away = away.normalized() if away.length() > 0.03 else Vector3.RIGHT
			b.move(n, [victim.pos + away * WAIT_DIST], b.walk_speed(n))
		return ""
	if gap > 1.5:
		d.lift = 0.0
		if not b.moving(n):
			var path: Array = b.route(n, victim.pos)
			b.move(n, path if not path.is_empty() else [victim.pos], b.run_speed(n))
		return ""
	b.stop(n)
	b.face(n, victim.pos)
	if d.lift == 0:
		b.play(n, "heal")
	d.lift += dt
	if d.lift >= LIFT_TIME:
		b.revive(task.npc)
		b.finish_task(n)
		return "done"
	return ""


static func _go(b: Object, n: Variant, pos: Vector3, speed: float) -> void:
	var path: Array = b.route(n, pos)
	b.move(n, path if not path.is_empty() else [pos], speed)


## ведёт задержанного туда, где его уже не видно
static func _lead(b: Object, n: Variant, task: Dictionary) -> String:
	var who: Variant = b.people.get_npc(task.npc)
	if who != null and who.hp > 0 and not (b.unseen(who) and not b.people.watched(who.pos)):
		if not b.moving(who):
			if _flat(who.pos, task.pos) < 4.0:
				task.pos = b.wanted.corner(who.pos)
			if task.pos.is_finite():
				_go(b, who, task.pos, b.walk_speed(who))
		if _flat(n.pos, who.pos) > LEAD_GAP:
			b.move(n, [who.pos], b.walk_speed(n) * 1.3)
		else:
			b.stop(n)
			b.face(n, who.pos)
		return ""
	if who != null and who.hp > 0:
		b.despawn(who)
	b.finish_task(n)
	return "done"


static func _police(b: Object, n: Variant, d: Dictionary, dt: float, task: Dictionary) -> String:
	if task.get("lead", false):
		return _lead(b, n, task)
	var after_player: bool = task.get("player", false)
	var target := {}
	if after_player:
		target = {kind = "player", id = 1}
	elif task.get("npc", -1) >= 0:
		target = {kind = "npc", id = task.npc}
	if target.is_empty(): # просто проверить место
		if _flat(n.pos, task.pos) > 3.0 and b.now() - n.state_since < 90:
			if not b.moving(n):
				_go(b, n, task.pos, b.run_speed(n))
			return ""
		d.wait = d.get("wait", 0.0) + dt
		if d.wait >= 5:
			b.finish_task(n)
			return "done"
		return ""
	if task.has("back"): # игрок уехал: к своей машине, дальше погонит она
		if _flat(n.pos, task.back) > 3.0 and not b.moving(n):
			_go(b, n, task.back, b.run_speed(n))
		return ""
	# warn: на игрока жалуются, но розыска нет: подойдёт и предупредит
	var warn: bool = task.get("warn", false) and b.stars() == 0
	if (after_player and b.stars() == 0 and not warn) or b.actor_down(target) or (warn and b.now() - n.state_since > 90):
		b.finish_task(n)
		return "done"
	var pos: Variant = b.actor_pos(target)
	if b.now() >= d.look_at:
		d.look_at = b.now() + LOOK_EVERY
		var was: bool = d.visible
		d.visible = pos != null and _flat(n.pos, pos) <= SIGHT and b.can_see(n.pos, pos)
		if d.visible:
			d.searched = -1
			# скорость цели по двум взглядам
			d.speed = _flat(pos, d.prev) / maxf(b.now() - d.prev_at, 0.05) if was and d.has("prev") else INF
			d.prev = pos
			d.prev_at = b.now()
			if after_player and b.wanted:
				b.wanted.seen(pos)
			if not after_player and b.now() >= d.get("shout_at", 0.0) and _flat(n.pos, pos) <= SHOUT_DIST:
				d.shout_at = b.now() + SHOUT_EVERY
				b.say(n, "stop") # «Стой! Милиция!»
	if d.visible and pos != null:
		if after_player and not warn:
			return _chase(b, n, d, dt, task, target, pos)
		var ride: Dictionary = b.car_of(target, n) if after_player else {}
		var goal: Vector3 = ride.door if not ride.is_empty() else pos
		var gap := _flat(n.pos, goal)
		b.face(n, pos)
		if gap <= (ARREST_DIST if d.still <= 0.0 else HOLD_DIST):
			if warn:
				b.stop(n)
				if ride.is_empty() or ride.speed < ARREST_SPEED:
					b.warn(n)
					b.finish_task(n)
					return "done"
				return ""
			var speed: float = d.get("speed", INF)
			if speed > ARREST_SPEED and gap > 1.0: # идёт: держится рядом
				b.move(n, [goal], b.run_speed(n))
			else:
				b.stop(n)
			d.still = d.still + dt if speed < NPC_SPEED else 0.0
			if d.still >= ARREST_TIME:
				b.arrest(n)
				return "done"
		else:
			d.still = 0.0
			_run_to(b, n, d, goal)
		return ""
	# не видит: к последнему виденному месту и три точки рядом
	d.still = 0.0
	d.up = 0.0
	b.free_slot(n)
	var last: Variant = b.wanted.last_seen() if after_player and b.wanted and not warn else d.get("prev", task.pos)
	if last == null:
		b.finish_task(n)
		return "done"
	if d.searched >= 0 and _flat(last, d.get("hunt", last)) > NEW_PLACE: # игрока увидел кто-то другой: бежит туда
		d.searched = -1
	if b.moving(n) and d.searched >= 0:
		return ""
	if d.searched < 0:
		d.searched = 0
		d.hunt = last
		_go(b, n, last, b.run_speed(n))
	elif d.searched < SEARCH_POINTS:
		d.searched += 1
		var a: float = b.random() * TAU
		_go(b, n, last + Vector3(cos(a), 0, sin(a)) * 10.0, b.walk_speed(n))
	else:
		b.finish_task(n)
		return "done"
	return ""


## бежит к цели: вблизи напрямую, издалека по тротуарам
static func _run_to(b: Object, n: Variant, d: Dictionary, goal: Vector3) -> void:
	if b.now() < d.move_at:
		return
	d.move_at = b.now() + 0.5
	if _flat(n.pos, goal) < 8.0:
		b.move(n, [goal], b.run_speed(n))
	else:
		_go(b, n, goal, b.run_speed(n))


## «Стой! Милиция!» Первый окрик слышен всегда, даже если рядом говорят
static func _shout(b: Object, n: Variant, task: Dictionary, first: bool) -> void:
	task.cry_at = b.now() + SHOUT_EVERY
	if not b.people.say(n.id, "stop", 1 + int(b.random() * 4.0)) and first:
		b.people.tell(n.id, "To'xtang! Militsiya!", "Стой! Милиция!")


## игрок в розыске и на виду. Счёт окрика в наряде: d после встряски новый
static func _chase(b: Object, n: Variant, d: Dictionary, dt: float, task: Dictionary, target: Dictionary, pos: Vector3) -> String:
	b.face(n, pos)
	var ride: Dictionary = b.car_of(target, n)
	var angry: bool = b.stars() >= 2 or task.get("fled", false) # две звезды: уговоры кончились
	var gap := _flat(n.pos, pos)
	if not task.has("shouted"):
		if gap > (SHOUT_DIST if angry else (SAW_DIST if task.get("saw", false) else HAIL_DIST)):
			_run_to(b, n, d, pos)
			return ""
		task.shouted = b.now()
		task.near = gap
		_shout(b, n, task, true)
		if not angry and b.combat:
			b.stop(n)
			b.combat.npc_show(n.id, "Taunt_Come") # рука вперёд: «сюда»
	elif b.now() >= task.cry_at:
		_shout(b, n, task, false)
	if not ride.is_empty():
		b.free_slot(n)
		return _at_car(b, n, d, dt, pos, ride)
	d.in_car = 0.0
	var hailed: bool = b.now() - task.shouted < HAIL_TIME
	return _hunt(b, n, d, dt, target, pos, gap, hailed) if angry else _hail(b, n, d, dt, task, pos, gap, hailed)


## одна звезда: крикнул, подошёл на три метра и ждёт. Стоишь: руки вверх и арест. Отходишь: побег
static func _hail(b: Object, n: Variant, d: Dictionary, dt: float, task: Dictionary, pos: Vector3, gap: float, hailed: bool) -> String:
	task.near = minf(task.near, gap)
	if hailed:
		b.stop(n)
		return ""
	if gap > RUN_OFF and gap > task.near + RUN_MORE:
		if not b.wanted or not b.wanted.resist(pos): # в миссии звёзды считает сюжет
			task.fled = true
		return ""
	if b.wanted == null or not b.wanted.standing() or gap > STOP_DIST + STOP_MORE:
		d.still = 0.0
		d.up = 0.0
	else:
		d.still += dt
	if d.still >= STAND_TIME: # сдаётся
		b.wanted.hold_hands()
		d.up += dt
		if gap > CUFF_DIST:
			b.move(n, [_beside(n, pos, CUFF_DIST - 0.4)], b.walk_speed(n) * WALK_UP)
		else:
			b.stop(n)
			if d.up >= HANDS_TIME:
				b.arrest(n)
				return "done"
		return ""
	if gap > STOP_DIST + (STOP_MORE * 0.5 if d.still > 0.0 else 0.0):
		b.move(n, [_beside(n, pos, STOP_DIST - 0.2)], b.walk_speed(n) * WALK_UP)
	else:
		b.stop(n)
	return ""


## точка в far метрах от pos со стороны милиционера
static func _beside(n: Variant, pos: Vector3, far: float) -> Vector3:
	var away := Vector3(n.pos.x - pos.x, 0, n.pos.z - pos.z)
	var out: Vector3 = pos + away.normalized() * far
	out.y = n.pos.y
	return out


## две звезды и больше: догоняет и валит. Арест лежащего или упёршегося, шагом и бегом от него уходят
static func _hunt(b: Object, n: Variant, d: Dictionary, dt: float, target: Dictionary, pos: Vector3, gap: float, hailed: bool) -> String:
	if b.combat and b.combat.hero_down():
		b.free_slot(n)
		d.erase("fight")
		d.lying += dt
		if gap > CUFF_DIST:
			b.move(n, [_beside(n, pos, CUFF_DIST - 0.4)], b.run_speed(n))
		else:
			b.stop(n)
			if d.lying >= LYING_TIME:
				b.arrest(n)
				return "done"
		return ""
	d.lying = 0.0
	d.grab = d.grab + dt if gap <= GRAB_DIST and b.wanted and b.wanted.cornered(n.pos, GRAB_SPEED) else 0.0
	if d.grab >= GRAB_TIME:
		if b.wanted.drag_off(): # стащил с велосипеда или скутера, дальше как с пешим
			b.play(n, "pull")
			d.grab = 0.0
			return ""
		b.arrest(n)
		return "done"
	if hailed or gap > FIGHT_DIST or (b.wanted and b.wanted.on_bike()):
		b.free_slot(n)
		d.erase("fight")
		if gap > GRAB_DIST * 0.8:
			_run_to(b, n, d, pos)
		else:
			b.stop(n)
		return ""
	if not d.has("fight"): # story: не убегает и не бросает драку через 12 с
		d.fight = {enemy = target, story = true, t = 0.0, wind = -1.0, pause = 0.0}
	NpcStates._fight(b, n, d.fight, dt)
	return ""


## игрок в машине. Едет: пробежал за ней и отстал. Стоит: к двери и дёргает. Сам арест считает wanted.gd
static func _at_car(b: Object, n: Variant, d: Dictionary, dt: float, pos: Vector3, ride: Dictionary) -> String:
	if not d.get("called", false):
		d.called = true
		if b.wanted:
			b.wanted.car(pos)
	if ride.speed < DOOR_SPEED:
		d.in_car = 0.0
	else:
		d.in_car += dt
		if d.in_car >= DOOR_RUN:
			b.stop(n)
			return ""
	if _flat(n.pos, ride.door) > DOOR_DIST:
		_run_to(b, n, d, ride.door)
		return ""
	b.stop(n)
	if ride.speed < DOOR_SPEED and b.now() >= d.pull_at:
		d.pull_at = b.now() + PULL_EVERY
		b.play(n, "pull")
	return ""

class_name NpcDuty
## Служба (server/Npc/Duty/Police, Medic). Задачу ставит wanted.gd через people.duty:
## {type: "police"|"medic", player: bool, npc: int, pos: Vector3}. Работает руками, не стреляет.

const SIGHT := 40.0
const LOOK_EVERY := 0.3
const ARREST_DIST := 2.0
const ARREST_TIME := 1.5
const ARREST_SPEED := 4.0 * U.STUD ## м/с: машина медленнее этого
const WALK_SPEED := 5.0 ## м/с: пешего догнал и держит, даже если тот идёт шагом; бегом вырвется
const HOLD_DIST := 3.0 ## м: схватил и не отпускает, пока цель не дальше
const SHOUT_EVERY := 6.0 ## с между выкриками в погоне
const SHOUT_DIST := 25.0
const CAR_AFTER := 5.0 ## с пешей погони за машиной, потом вызываем машину
const SEARCH_POINTS := 3
const NEW_PLACE := 15.0 ## м
const LIFT_TIME := 4.0
const WAIT_DIST := 30.0


static func enter(b: Object, n: Variant, d: Dictionary) -> void:
	d.merge({look_at = 0.0, visible = false, still = 0.0, in_car = 0.0, searched = -1, move_at = 0.0, lift = 0.0}, true)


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


static func _police(b: Object, n: Variant, d: Dictionary, dt: float, task: Dictionary) -> String:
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
			if not warn and b.now() >= d.get("shout_at", 0.0) and _flat(n.pos, pos) <= SHOUT_DIST:
				d.shout_at = b.now() + SHOUT_EVERY
				b.say(n, "stop") # «Стой! Милиция!»
	if d.visible and pos != null:
		var ride: Dictionary = b.car_of(target, n) if after_player else {}
		var goal: Vector3 = ride.door if not ride.is_empty() else pos
		var gap := _flat(n.pos, goal)
		b.face(n, pos)
		if not ride.is_empty():
			d.in_car += dt
			if d.in_car >= CAR_AFTER and not d.get("called", false):
				d.called = true
				if b.wanted:
					b.wanted.car(pos)
		else:
			d.in_car = 0.0
		if gap <= (ARREST_DIST if d.still <= 0.0 else HOLD_DIST):
			var on_foot: bool = ride.is_empty()
			var speed: float = d.get("speed", INF) if on_foot else ride.speed
			if warn:
				b.stop(n)
				if on_foot or speed < ARREST_SPEED:
					b.warn(n)
					b.finish_task(n)
					return "done"
				return ""
			if on_foot and speed > ARREST_SPEED and gap > 1.0: # идёт: держится рядом
				b.move(n, [goal], b.run_speed(n))
			else:
				b.stop(n)
			d.still = d.still + dt if speed < (WALK_SPEED if on_foot else ARREST_SPEED) else 0.0
			if d.still >= ARREST_TIME:
				if not ride.is_empty():
					b.eject(ride.car)
				b.arrest(n)
				return "done"
		else:
			d.still = 0.0
			if b.now() >= d.move_at:
				d.move_at = b.now() + 0.5
				if gap < 8.0: # вблизи напрямую, издалека по тротуарам
					b.move(n, [goal], b.run_speed(n))
				else:
					_go(b, n, goal, b.run_speed(n))
		return ""
	# не видит: к последнему виденному месту и три точки рядом
	d.still = 0.0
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

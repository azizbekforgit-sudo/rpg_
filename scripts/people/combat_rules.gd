class_name CombatRules
extends RefCounted
## Правила драки (server/Services/CombatService.luau). Бойцы: "p1" игрок, "n<id>" житель. Метры.
## Мир подаётся объектом world: now(), body(key) -> {pos (грудь), look, hp, seated, running, weakness, stat} или {},
## near(pos, r) -> ключи, blocked(a, b), push(key, dir, dist) -> bool (впечатался), hurt(key, dmg, from), emit(fx).

const S := U.STUD
const STEP := 2.5 * S ## подшаг
const AIM := 4.0 ## м: врага впереди видим отсюда
const STEP_FROM := 1.35 ## м: отсюда сначала шаг (Step_F), ближе сразу удар. Враг стоит в 1,2–1,34 м: по нему рука идёт без задержки
const STEP_MOST := 0.5 ## м: один шаг к цели, дальше подходит сам игрок
const STEP_TIME := 0.2 ## с: сначала шаг, потом удар
const BEHIND := 2.0 ## м: врага за спиной бьём только вплотную
const HELD := 1.0 ## м: на столько ближе должен быть другой, чтобы сменить цель
const TURN := 60.0 ## доворот, градусы
const SECTOR := 0.6427876 ## cos 50°: сектор удара 100°
const MEMORY := 3.0 ## сколько держим цель и обидчика
const BUSY := 5.0 ## «в драке» после последнего удара
const WALL_DAMAGE := 8.0
const HIGH := 3.0 * S ## разница высот, при которой не достать
## расстояние, на котором кулак достаёт (gap в Clips), studs
const GAP := {jab = 3.1, cross = 2.8, hook = 2.8, heavy = 3.4, kick = 2.6, counter = 2.7}
const CLIP := {jab = "Jab", cross = "Cross", hook = "Hook", heavy = "Heavy", kick = "Kick", counter = "Counter"}
const GUARD_CHANCE := {tough = 0.4, cop = 0.7, guard = 0.4}
const BLOWS_TIME := 20.0 ## с: столько милиционер помнит, сколько раз его ударили
const DODGE_CHANCE := {sport = 0.25}
const SLOW_RISE := 35.0 ## здоровья меньше: встаёт медленно
# ===== пинают лежащего игрока =====
const KICK_DAMAGE := 8.0
const KICK_FROM := 0.45 ## с после падения: раньше он ещё летит
const KICK_GAP := 1.2 ## с между пинками от всех врагов вместе
const KICK_MOST := 2 ## за одно падение

var world: Object
var recs := {}
var random := func() -> float: return randf()


func _init(w: Object) -> void:
	world = w


func rec(key: String) -> Dictionary:
	if not recs.has(key):
		recs[key] = {f = FightModel.fighter(), swing = {}, target = "", target_until = 0.0, queued = "", queued_dir = "Back", hit_by = "", hit_by_until = 0.0,
			busy_until = 0.0, taken = 0, taken_at = 0.0, guard_until = 0.0, heavy = false, blows = 0, blows_at = -INF,
			shown = "", swing_end = 0.0, taunted = false, kick_at = 0.0, # житель: какой удар показал, когда клип кончится, дразнил ли, когда пинок коснётся
			down_at = -INF, down_until = -INF, up_at = -INF, kicks = 0, kicked_at = -INF} # упал, лежит до, встал; пинки за это падение
	return recs[key]


func reset(key: String) -> void:
	recs.erase(key)


## сколько раз игрок ударил этого жителя за последнее время
func blows(npc_id: int) -> int:
	var r: Dictionary = recs.get("n%d" % npc_id, {})
	return r.blows if not r.is_empty() and world.now() - r.blows_at <= BLOWS_TIME else 0


static func flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)


## кого бить: ближайший враг впереди в AIM; прохожего только вплотную. Враг за спиной хуже, но лучше пустоты.
## near_reach: докуда достаёт обычный подшаг. {key, pos, hostile} или {}
func aim(key: String, near_reach := 4.5 * S + STEP) -> Dictionary:
	var body: Dictionary = world.body(key)
	if body.is_empty() or body.hp <= 0 or body.seated:
		return {}
	var now: float = world.now()
	var r: Dictionary = recs.get(key, {})
	var hit_by: String = r.hit_by if not r.is_empty() and now <= r.hit_by_until else ""
	var held: String = r.target if not r.is_empty() and now <= r.target_until else ""
	var look := flat(body.look).normalized()
	var best := {}
	var best_score := INF
	for other: String in world.near(body.pos, AIM):
		var b: Dictionary = world.body(other)
		if other == key or b.is_empty() or b.hp <= 0 or b.seated or b.get("child", false) or absf(b.pos.y - body.pos.y) > HIGH:
			continue
		if recs.has(other) and now < recs[other].f.safe_until: # лежит или встаёт: бить нельзя
			continue
		var hostile: bool = b.get("hostile", false) or other == hit_by or other == held
		var d := flat(b.pos - body.pos)
		var distance := d.length()
		if distance > (AIM if hostile else near_reach):
			continue
		var ahead := distance < 0.5 * S or d.normalized().dot(look) > 0.3
		if not ahead and not (hostile and distance <= BEHIND):
			continue
		var score := distance + (0.0 if ahead else 3.0) - (10.0 if hostile else 0.0) - (HELD if other == held else 0.0)
		if score < best_score and (distance <= near_reach or not world.blocked(body.pos, b.pos)):
			best = {key = other, pos = b.pos, hostile = hostile}
			best_score = score
	return best


func _emit(fx: Dictionary) -> void:
	if recs.has(fx.key):
		fx.stamina = FightModel.stamina(recs[fx.key].f, world.now())
	world.emit(fx)


## на нас замахнулись: крепкие после двух пропущенных ставят блок, милиционер после первого, спортсмен уходит
func _defend(key: String, now: float) -> void:
	var body: Dictionary = world.body(key)
	if not key.begins_with("n") or body.is_empty() or body.get("stat", "") == "":
		return
	var r := rec(key)
	if not FightModel.ready(r.f, now):
		return
	var dodge: float = DODGE_CHANCE.get(body.stat, 0.0)
	var guard: float = GUARD_CHANCE.get(body.stat, 0.0)
	if dodge > 0 and random.call() < dodge:
		if FightModel.dodge(r.f, now):
			_emit({key = key, what = "dodge", at = now, dir = "Back"})
	elif guard > 0 and r.taken >= (1 if body.stat == "cop" else 2) and now - r.taken_at <= FightModel.FLINCH_SPAN and random.call() < guard:
		FightModel.block(r.f, true, now - FightModel.PERFECT - 0.01) # не точный: житель не ас
		r.guard_until = now + 1
		_emit({key = key, what = "block", on = true, at = now})


func _begin(key: String, r: Dictionary, want: String, now: float) -> void:
	var body: Dictionary = world.body(key)
	if body.is_empty() or body.hp <= 0 or body.seated:
		return
	var swing := FightModel.swing(r.f, want, body.running, now)
	if swing.is_empty():
		return
	var target := aim(key, swing.strike.range * S + STEP)
	var turn: Variant = null
	var step := 0.0
	if not target.is_empty():
		r.target = target.key
		r.target_until = now + MEMORY
		var d := flat(target.pos - body.pos)
		turn = target.pos
		var gap: float = GAP[swing.name] * S
		if d.length() > gap and not world.blocked(body.pos, target.pos):
			step = minf(d.length() - gap, STEP_MOST)
			var run := STEP_TIME if d.length() >= STEP_FROM else 0.0
			for k: String in ["at", "contact_at", "end_at"]:
				swing[k] += run
			r.f.busy_until = swing.end_at
			if r.f.combo_until > 0.0:
				r.f.combo_until += run
	r.swing = {swing = swing, target = target.get("key", "")}
	r.busy_until = now + BUSY
	if not target.is_empty():
		_defend(target.key, now)
	_emit({key = key, what = "swing", clip = CLIP[swing.name], at = swing.at, run = swing.at - now, contact = swing.contact_at - now, speed = swing.strike.len / (swing.end_at - swing.at),
		turn = turn, step = step, target = target.get("key", "")})


static func _strike_name(strike: Dictionary) -> String:
	for n: String in FightModel.STRIKES:
		if is_same(FightModel.STRIKES[n], strike):
			return n
	return ""


## урон дошёл: damage до слабости жителя
func _land(from_key: String, key: String, strike: Dictionary, damage: float, now: float, shown := "") -> Dictionary:
	var from: Dictionary = world.body(from_key)
	var to: Dictionary = world.body(key)
	var r := rec(key)
	var back_to: Vector3 = from.pos - to.pos
	var side := FightModel.side(to.look.x, to.look.z, back_to.x, back_to.z)
	var result := FightModel.contact(r.f, strike, damage * to.weakness, to.hp, side[0], side[1], now)
	if result.kind == "hit":
		r.taken = r.taken + 1 if now - r.taken_at <= FightModel.FLINCH_SPAN else 1
		r.taken_at = now
	if from_key == "p1" and result.kind not in ["safe", "dodged"]:
		r.blows = r.blows + 1 if now - r.blows_at <= BLOWS_TIME else 1
		r.blows_at = now
	r.hit_by = from_key
	r.hit_by_until = now + MEMORY
	r.busy_until = now + BUSY
	if result.react != "":
		r.swing = {}
		r.queued = ""
	var dir := flat(to.pos - from.pos)
	dir = dir.normalized() if dir.length() > 0.001 else flat(from.look).normalized()
	var amount: float = result.damage
	var push: float = result.push * S
	if amount > 0:
		if push > 0 and world.push(key, dir, push):
			amount += WALL_DAMAGE * to.weakness
		world.hurt(key, amount / to.weakness, from_key)
	var after: Dictionary = world.body(key)
	if amount > 0 and after.get("hp", 1.0) <= 0: # добила стена
		result.react = "down"
	var rise := ""
	if result.react == "fall": # пока не встал целиком, он не дерётся и его не бьют
		rise = "GetUp_Slow" if after.get("hp", FightModel.HP) < SLOW_RISE or FightModel.stamina(r.f, now) < FightModel.TIRED else "GetUp_Fast"
		r.down_at = now
		r.down_until = now + FightModel.DOWN_TIME
		r.up_at = r.down_until + Clips.get_clip(rise).len
		r.kicks = 0
		r.f.busy_until = r.up_at
		r.f.safe_until = maxf(r.f.safe_until, r.up_at)
	if result.kind == "perfect":
		var a := rec(from_key)
		a.f.busy_until = now + result.stun
		a.swing = {}
		a.queued = ""
		_emit({key = from_key, what = "react", react = "stagger", at = now, stun = result.stun})
	var fx := {key = key, what = "react", react = result.react, kind = result.kind, back = side[1], by = from_key,
		at = now, stun = result.stun, push = push, dir = dir, damage = amount, hp = after.get("hp", 0.0)}
	fx["with"] = shown if shown != "" else _strike_name(strike)
	if rise != "":
		fx.rise = rise
	_emit(fx)
	return result


## доходит ли удар: цель жива, рядом, в секторе и не за стеной
func _connects(key: String, target: String, strike: Dictionary) -> bool:
	var from: Dictionary = world.body(key)
	var to: Dictionary = world.body(target)
	if from.is_empty() or to.is_empty() or from.hp <= 0 or to.hp <= 0 or to.seated or from.seated:
		return false
	var d := flat(to.pos - from.pos)
	if d.length() > (strike.range + 1.0) * S or absf(to.pos.y - from.pos.y) > HIGH:
		return false # отошёл во время замаха
	if d.length() > 0.5 * S:
		# бьющий уже повёрнут к цели на величину до TURN
		var angle := rad_to_deg(flat(from.look).normalized().angle_to(d.normalized()))
		if maxf(0.0, angle - TURN) > rad_to_deg(acos(SECTOR)):
			return false
	return not world.blocked(from.pos, to.pos)


func _contact(key: String, r: Dictionary, now: float) -> void:
	var pending: Dictionary = r.swing
	r.swing = {}
	var strike: Dictionary = pending.swing.strike
	if pending.target != "" and _connects(key, pending.target, strike):
		_land(key, pending.target, strike, strike.damage * pending.swing.scale, now)
	elif pending.swing.name == "heavy":
		r.f.open_until = now + 0.6 # промахнулся сильным: открыт


## want: light | heavy | block | unblock | dodge; dir для уклона: L | R | Back
func request(key: String, want: String, dir := "Back") -> void:
	var now: float = world.now()
	var r := rec(key)
	var body: Dictionary = world.body(key)
	if body.is_empty() or body.hp <= 0 or body.seated:
		return
	match want:
		"light", "heavy":
			if FightModel.ready(r.f, now):
				_begin(key, r, want, now)
			elif maxf(r.f.busy_until, r.f.open_until) - now <= FightModel.BUFFER:
				r.queued = want
		"block", "unblock":
			FightModel.block(r.f, want == "block", now)
			_emit({key = key, what = "block", on = want == "block", at = now})
		"dodge":
			if FightModel.dodge(r.f, now):
				r.swing = {}
				r.queued = ""
				_emit({key = key, what = "dodge", at = now, dir = dir if dir in ["L", "R"] else "Back"})
			elif not FightModel.ready(r.f, now) and maxf(r.f.busy_until, r.f.open_until) - now <= FightModel.BUFFER:
				r.queued = want
				r.queued_dir = dir


## удар жителя в миг касания (замах он уже показал сам)
func npc_strike(npc_id: int, amount: float, to := "p1") -> bool:
	var from := "n%d" % npc_id
	var a: Dictionary = world.body(from)
	var b: Dictionary = world.body(to)
	if a.is_empty() or b.is_empty():
		return false
	var now: float = world.now()
	var r := rec(from)
	if b.hp <= 0 or flat(b.pos - a.pos).length() > 6.0 * S or world.blocked(a.pos, b.pos):
		if r.heavy:
			r.f.open_until = now + 0.6
		return true # промах
	if not FightModel.ready(r.f, now):
		return true # жителя как раз качнуло
	_land(from, to, FightModel.STRIKES.heavy if r.heavy else FightModel.STRIKES.jab, amount, now, r.shown)
	return true


## житель начал замах: все видят клип, касание через windup секунд
func npc_swing(npc_id: int, heavy: bool, windup: float) -> void:
	var key := "n%d" % npc_id
	rec(key).heavy = heavy
	var n: String = "heavy" if heavy else ("jab" if random.call() < 0.5 else "cross")
	var strike: Dictionary = FightModel.STRIKES[n]
	rec(key).shown = n
	rec(key).swing_end = world.now() + strike.len * windup / strike.contact
	_emit({key = key, what = "swing", clip = CLIP[n], at = world.now(), speed = strike.contact / windup})


## когда житель доиграет свой удар: до этого с места не сходит
func npc_free_at(npc_id: int) -> float:
	return rec("n%d" % npc_id).swing_end


## перед первой атакой один раз разминает шею. true: начал сейчас
func npc_taunt(npc_id: int) -> bool:
	var r := rec("n%d" % npc_id)
	if r.taunted:
		return false
	r.taunted = true
	npc_show(npc_id, "Taunt_Neck")
	return true


# ---------- лежащий ----------

## сбит с ног и ещё не встал
func down(key: String) -> bool:
	return recs.has(key) and world.now() < recs[key].up_at


## успеет ли ещё один пинок, пока игрок лежит
func can_kick() -> bool:
	if not down("p1"):
		return false
	var p := rec("p1")
	var touch: float = maxf(maxf(world.now(), p.down_at + KICK_FROM) + FightModel.STRIKES.kick.contact, p.kicked_at + KICK_GAP)
	return p.kicks < KICK_MOST and touch < p.down_until


## житель пинает лежащего игрока. true: пинок пошёл
func npc_kick(npc_id: int) -> bool:
	var key := "n%d" % npc_id
	var r := rec(key)
	var p := rec("p1")
	var now: float = world.now()
	var kick: Dictionary = FightModel.STRIKES.kick
	if not can_kick() or not FightModel.ready(r.f, now) or now < p.down_at + KICK_FROM or now + kick.contact < p.kicked_at + KICK_GAP:
		return false
	r.kick_at = now + kick.contact
	r.f.busy_until = now + kick.len
	p.kicks += 1
	p.kicked_at = r.kick_at
	_emit({key = key, what = "swing", clip = CLIP.kick, at = now, speed = 1.0})
	return true


## касание: без толчка и нового падения, последнюю единицу здоровья не отнимает
func _kick(key: String) -> void:
	var from: Dictionary = world.body(key)
	var to: Dictionary = world.body("p1")
	if from.is_empty() or to.is_empty() or from.hp <= 0 or to.hp <= 0 or to.seated or world.now() >= rec("p1").down_until:
		return
	var way := flat(to.pos - from.pos)
	if way.length() > (FightModel.STRIKES.kick.range + 1.0) * S or world.blocked(from.pos, to.pos):
		return
	var damage := minf(KICK_DAMAGE, to.hp - 1.0)
	if damage > 0.0:
		world.hurt("p1", damage, key)
	_emit({key = "p1", what = "react", react = "", kind = "kick", back = false, by = key, at = world.now(), stun = 0.0, push = 0.0,
		dir = way.normalized(), damage = maxf(0.0, damage), hp = world.body("p1").get("hp", 0.0), with = "kick"})


## житель может действовать: не лежит, не оглушён
func npc_ready(npc_id: int) -> bool:
	return FightModel.ready(rec("n%d" % npc_id).f, world.now())


## дразнит, сдаётся, отдыхает; wait: через сколько секунд
func npc_show(npc_id: int, clip: String, wait := 0.0) -> void:
	_emit({key = "n%d" % npc_id, what = "show", clip = clip, at = world.now() + wait})


func npc_guard(npc_id: int, on: bool) -> void:
	var key := "n%d" % npc_id
	FightModel.block(rec(key).f, on, world.now())
	_emit({key = key, what = "block", on = on, at = world.now()})


## в драке: магазин и угон не открывать
func busy(key := "p1") -> bool:
	return recs.has(key) and world.now() < recs[key].busy_until


func tick() -> void:
	var now: float = world.now()
	for key: String in recs.keys():
		var r: Dictionary = recs[key]
		if r.guard_until > 0 and now >= r.guard_until:
			r.guard_until = 0.0
			FightModel.block(r.f, false, now)
			_emit({key = key, what = "block", on = false, at = now})
		if not r.swing.is_empty() and now >= r.swing.swing.contact_at:
			_contact(key, r, r.swing.swing.contact_at)
		if r.kick_at > 0 and now >= r.kick_at:
			r.kick_at = 0.0
			_kick(key)
		if r.queued != "" and FightModel.ready(r.f, now):
			var want: String = r.queued
			r.queued = ""
			if want == "dodge":
				request(key, want, r.queued_dir)
			else:
				_begin(key, r, want, now)
		if key.begins_with("n") and world.body(key).is_empty():
			recs.erase(key) # исчезнувшие жители не копятся

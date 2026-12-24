class_name FightModel
## Перенос shared/Fight/FightModel.luau. Только числа и чистые функции: время даётся снаружи.
## range и push в studs, как в старой игре: перевод в метры делает combat.gd.

const HP := 100.0
const STAMINA := 100.0
const REST := 0.8
const STAMINA_RATE := 22.0
const TIRED := 10.0
const TIRED_DAMAGE := 0.6
const TIRED_SLOW := 1.25
const HOLD_HEAVY := 0.3
const BUFFER := 0.25
const COMBO_WAIT := 0.45
const PERFECT := 0.18
const PERFECT_STUN := 0.6
const BLOCK := 0.2
const BLOCK_HEAVY := 0.5
const BLOCK_COST := 10.0
const BREAK_OPEN := 0.8
const BACK := 1.25
const DODGE_STEP := 3.0
const DODGE_TIME := 0.35
const DODGE_SAFE := 0.2
const DODGE_COST := 15.0
const DODGE_PAUSE := 0.7
const COUNTER_WINDOW := 0.6
const FLINCH_SPAN := 2.0
const DOWN_TIME := 1.6
const RISE_SAFE := 0.5 ## вместе с DOWN_TIME: упавшего 2,1 с нельзя бить
const REGEN_DELAY := 6.0
const REGEN_RATE := 3.0
const REGEN_CAP := 50.0
const COMBO := ["jab", "cross", "hook"]

const STRIKES := {
	jab = {contact = 0.13, len = 0.36, damage = 12.0, cost = 5.0, range = 4.5, react = "flinch", stun = 0.25, push = 0.0, heavy = false},
	cross = {contact = 0.18, len = 0.45, damage = 15.0, cost = 7.0, range = 4.8, react = "flinch", stun = 0.3, push = 0.0, heavy = false},
	hook = {contact = 0.24, len = 0.58, damage = 22.0, cost = 10.0, range = 4.2, react = "knock", stun = 0.6, push = 6.0, heavy = false},
	heavy = {contact = 0.42, len = 0.85, damage = 32.0, cost = 20.0, range = 5.0, react = "knock", stun = 0.6, push = 6.0, heavy = true},
	kick = {contact = 0.30, len = 0.75, damage = 24.0, cost = 16.0, range = 5.5, react = "knock", stun = 0.6, push = 8.0, heavy = true},
	counter = {contact = 0.12, len = 0.50, damage = 30.0, cost = 0.0, range = 5.0, react = "fall", stun = 0.6, push = 0.0, heavy = false},
}


static func fighter() -> Dictionary:
	return {stamina = STAMINA, act_at = -INF, combo = 0, combo_until = 0.0, busy_until = 0.0, open_until = 0.0, safe_until = 0.0,
		invuln_until = 0.0, dodge_ready_at = 0.0, counter_until = 0.0, block_at = null, released_at = -INF, fresh_block = false, flinches = []}


static func stamina(f: Dictionary, now: float) -> float:
	var resting := maxf(0.0, now - f.act_at - REST)
	return minf(STAMINA, f.stamina + resting * STAMINA_RATE)


static func _spend(f: Dictionary, cost: float, now: float) -> void:
	f.stamina = maxf(0.0, stamina(f, now) - cost)
	f.act_at = now


static func ready(f: Dictionary, now: float) -> bool:
	return now >= f.busy_until and now >= f.open_until


static func pick(f: Dictionary, want: String, running: bool, now: float) -> String:
	if now < f.counter_until:
		return "counter"
	if want == "heavy":
		return "kick" if running else "heavy"
	var step: int = f.combo if now <= f.combo_until else 0
	return COMBO[step % COMBO.size()]


## начать удар; пустой словарь, если сейчас нельзя
static func swing(f: Dictionary, want: String, running: bool, now: float) -> Dictionary:
	if not ready(f, now):
		return {}
	var n := pick(f, want, running, now)
	var s: Dictionary = STRIKES[n]
	var tired := n != "counter" and stamina(f, now) < TIRED
	var slow := TIRED_SLOW if tired else 1.0
	var out := {name = n, strike = s, at = now, contact_at = now + s.contact * slow, end_at = now + s.len * slow, scale = TIRED_DAMAGE if tired else 1.0}
	_spend(f, s.cost, now)
	f.busy_until = out.end_at
	f.counter_until = 0.0
	f.block_at = null
	var index := COMBO.find(n)
	f.combo = (index + 1) % COMBO.size() if index >= 0 else 0
	f.combo_until = out.end_at + COMBO_WAIT if f.combo > 0 else 0.0
	return out


static func block(f: Dictionary, on: bool, now: float) -> void:
	if on:
		if f.block_at == null:
			f.block_at = now
			f.fresh_block = now - f.released_at >= 0.4 # частыми перехватами точный блок не поймать
	elif f.block_at != null:
		f.block_at = null
		f.released_at = now


static func blocking(f: Dictionary, now: float) -> bool:
	return f.block_at != null and now >= f.open_until and now >= f.busy_until


static func dodge(f: Dictionary, now: float) -> bool:
	if not ready(f, now) or now < f.dodge_ready_at or stamina(f, now) < DODGE_COST:
		return false
	_spend(f, DODGE_COST, now)
	f.invuln_until = now + DODGE_SAFE
	f.busy_until = now + DODGE_TIME
	f.dodge_ready_at = now + DODGE_PAUSE
	f.combo = 0
	f.block_at = null
	return true


static func npc_damage(heavy: bool, punch: float) -> float:
	return (12.0 if heavy else 6.0) * punch


## [перед (блок держит), спина]
static func side(look_x: float, look_z: float, to_x: float, to_z: float) -> Array:
	var a := sqrt(look_x * look_x + look_z * look_z)
	var b := sqrt(to_x * to_x + to_z * to_z)
	if a < 1e-6 or b < 1e-6:
		return [true, false]
	var dot := (look_x * to_x + look_z * to_z) / (a * b)
	return [dot >= 0.5 - 1e-6, dot <= -0.5]


static func _result(kind: String, dmg: float, react: String, stun: float, push: float) -> Dictionary:
	return {kind = kind, damage = dmg, react = react, stun = stun, push = push}


## касание дошло до цели. react "" = не прерываем
static func contact(target: Dictionary, s: Dictionary, damage: float, hp: float, front: bool, back: bool, now: float) -> Dictionary:
	if now < target.safe_until:
		return _result("safe", 0.0, "", 0.0, 0.0)
	if now < target.invuln_until:
		target.counter_until = now + COUNTER_WINDOW
		target.busy_until = now
		return _result("dodged", 0.0, "", 0.0, 0.0)
	var kind := "hit"
	var react: String = s.react
	var stun: float = s.stun
	var push: float = s.push
	if front and blocking(target, now):
		if target.fresh_block and now - target.block_at <= PERFECT:
			return _result("perfect", 0.0, "", PERFECT_STUN, 0.0)
		damage *= BLOCK_HEAVY if s.heavy else BLOCK
		_spend(target, BLOCK_COST, now)
		kind = "block"
		react = "step" if s.heavy else ""
		stun = 0.4 if s.heavy else 0.0
		push = 1.5 if s.heavy else 0.0
		if target.stamina <= 0:
			kind = "broken"
			react = "flinch"
			stun = BREAK_OPEN
			target.open_until = now + BREAK_OPEN
			target.block_at = null
	elif back:
		damage *= BACK
	var left := hp - damage
	if left <= 0:
		react = "down"
	elif kind == "hit" and s == STRIKES.heavy and left < HP / 2:
		react = "fall"
	if react == "fall" or react == "down":
		target.safe_until = now + DOWN_TIME + RISE_SAFE
		target.busy_until = now + DOWN_TIME
		target.block_at = null
		target.combo = 0
		stun = DOWN_TIME
		target.flinches.clear()
	elif react == "flinch" and kind == "hit":
		var list: Array = target.flinches # третье вздрагивание за 2 с удар врага не прерывает
		while not list.is_empty() and now - list[0] > FLINCH_SPAN:
			list.pop_front()
		if list.size() >= 2:
			react = ""
			stun = 0.0
			list.clear()
		else:
			list.append(now)
	if react == "knock": # отбросили: счёт вздрагиваний заново
		target.flinches.clear()
	if react != "":
		target.busy_until = maxf(target.busy_until, now + stun)
		target.combo = 0
	return _result(kind, damage, react, stun, push)


static func regen(hp: float, last_hurt: float, now: float, dt: float) -> float:
	if hp <= 0 or hp >= REGEN_CAP or now - last_hurt < REGEN_DELAY:
		return hp
	return minf(REGEN_CAP, hp + REGEN_RATE * dt)


static func heal(hp: float, amount: float) -> float:
	if hp <= 0 or not amount > 0:
		return hp
	return minf(HP, hp + amount)


static func hits_to_down(weakness: float) -> int:
	var hp := HP
	var n := 0
	while hp > 0:
		n += 1
		hp -= STRIKES[COMBO[(n - 1) % COMBO.size()]].damage * weakness
	return n

class_name NpcDecide
## Решение жителя (shared/Npc/NpcDecide.luau). Чистая функция. dist в studs, радиусы таблицы в метрах.

const M := 3.571428 ## studs в метре
## слышно и видно (м), угроза, обида жертве
const KINDS := {
	bump = {hear = 0, see = 2, threat = 5, insult = 25},
	hit = {hear = 20, see = 25, threat = 30, insult = 45},
	carjack = {hear = 10, see = 35, threat = 25, insult = 40},
	fight = {hear = 20, see = 30, threat = 30, insult = 0},
	aim = {hear = 0, see = 25, threat = 75, insult = 0},
	shot = {hear = 60, see = 80, threat = 65, insult = 0},
	explosion = {hear = 120, see = 150, threat = 90, insult = 0},
	down = {hear = 0, see = 20, threat = 20, insult = 0},
	carRush = {hear = 10, see = 20, threat = 0, insult = 0},
	carHit = {hear = 25, see = 40, threat = 35, insult = 0},
	siren = {hear = 60, see = 0, threat = 0, insult = 0},
	horn = {hear = 15, see = 0, threat = 0, insult = 0},
}
const HANDS_UP_DIST := 6 * M
const REPEAT_WINDOW := 60.0
const MEMORY_UNSEEN := 20.0
const DODGE_TIME := 1.2
const CALL := {down = "103", explosion = "101"}
const DURATION := {Argue = [3, 3], Watch = [4, 8], Report = [5, 10], Cower = [6, 6], Flee = [6, 6], Fight = [0, 0], Dodge = [0.8, 0.8]}


## дальше половины радиуса угроза падает линейно до половины
static func falloff(kind: String, dist: Variant, seen: Variant) -> float:
	var k: Dictionary = KINDS.get(kind, {})
	if k.is_empty() or dist == null:
		return 1.0
	var r: float = (k.hear if seen == false else maxi(k.see, k.hear)) * M
	if r <= 0 or dist <= r / 2:
		return 1.0
	return 1.0 - 0.5 * minf((dist - r / 2) / (r / 2), 1.0)


## контекст из памяти жителя: повторы, память, друзья
static func context(memory: Array, s: Dictionary, now: float, friends := 0) -> Dictionary:
	var ctx := {repeats = 1, friends = friends, remembered = false}
	var src: Dictionary = s.get("source", {})
	if src.is_empty():
		return ctx
	var last_seen := -INF
	var known := false
	for e: Dictionary in memory:
		if e.who.kind == src.kind and e.who.id == src.id:
			known = true
			last_seen = maxf(last_seen, e.get("seen_at", e.at))
			# накопление только от игрока: замахи дерущегося жителя не складываются
			if src.kind == "player" and e.what == s.kind and now - e.at <= REPEAT_WINDOW:
				ctx.repeats = (e.get("mine", 0) if s.get("is_victim", false) else e.count) + 1 # жертва считает только удары по себе
	if known and ctx.repeats == 1 and now - last_seen >= MEMORY_UNSEEN:
		ctx.remembered = true
	return ctx


## {} = событие жителя не трогает. npc: {stat, fear_off, temp_off}
## c.nature: "fight" | "argue" | "flee": его тронули лично, характер уже решил (npc_brain._verdict)
static func decide(npc: Variant, s: Dictionary, c := {}) -> Dictionary:
	var kind: String = s.kind
	var k: Dictionary = KINDS.get(kind, {})
	var stat: Dictionary = NpcStats.LIST.get(npc.stat, {})
	if k.is_empty() or stat.is_empty():
		return {}
	var victim: bool = s.get("is_victim", false)
	var dist: float = s.dist if s.get("dist") != null else 0.0
	# жертву тронули лично: спад по расстоянию только для свидетелей
	var threat: float = k.threat * (1.0 if victim else falloff(kind, s.get("dist"), s.get("seen")))
	var insult: float = k.insult if victim else 0
	var repeats := maxi(c.get("repeats", 1), 1)
	if repeats > 1:
		threat += 10 * (repeats - 1) * (1.0 if victim else 0.5) # чужие удары пугают вполовину
		if victim:
			insult += 20 * (repeats - 1)
	elif c.get("remembered", false):
		threat += 20
	var fear: float = stat.fear + npc.fear_off
	var temper: float = stat.temper + npc.temp_off
	if c.get("friends", 0) >= 2:
		temper += 15
		fear -= 15
	var state := ""
	var rule := 0
	# 0. рефлекс (power = секунд до удара)
	if kind == "carRush":
		if s.get("power", 0.0) > DODGE_TIME:
			return {}
		state = "Dodge"
	elif kind == "siren" or kind == "horn": # угрозы не несут
		return {}
	elif kind == "bump" and not victim:
		return {}
	elif stat.flags.has("duty"):
		state = "Duty"
		rule = 1
	elif kind == "aim" and dist < HANDS_UP_DIST:
		state = "HandsUp"
		rule = 2
	elif c.get("nature", "") != "":
		state = {fight = "Fight", argue = "Argue", flee = "Flee"}[c.nature]
		rule = {fight = 4, argue = 6, flee = 3}[c.nature]
	elif fear + threat >= 100:
		state = "Flee"
		rule = 3
	elif victim and temper + insult >= 100:
		state = "Fight"
		rule = 4
	elif threat >= 60:
		state = "Cower"
		rule = 5
	elif victim:
		state = "Argue"
		rule = 6
	elif stat.law >= 60:
		state = "Report"
		rule = 7
	else:
		state = "Watch"
		rule = 8
	var out := {state = state, rule = rule, threat = threat, insult = insult,
		call = CALL.get(kind, "102") if state == "Report" else "", duration = 0.0}
	if DURATION.has(state):
		var d: Array = DURATION[state]
		out.duration = d[0] + (d[1] - d[0]) * c.get("roll", 0.5)
	return out

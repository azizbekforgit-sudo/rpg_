class_name NpcRoles
## Роли и дела (shared/Npc/NpcRoles.luau). Чистый: точки, час и случайность приходят параметрами.

## дело: потребность, вид точки Poi, шаги, часы [с, до]
const JOBS := {
	sit = {need = "tired", poi = "bench", steps = [["play", "sit", 30]]},
	meet = {need = "social", poi = "bench", steps = [["play", "sit", 20]]},
	hang = {need = "social", poi = "stop", steps = [["wait", 20]]},
	eat = {need = "hunger", poi = "stall", steps = [["say", "buy"], ["play", "eat", 8]], hours = [7, 22]},
	shop = {need = "hunger", poi = "door", steps = [["enter"]], hours = [8, 22]},
	office = {need = "work", poi = "door", steps = [["enter"]], hours = [7, 17]},
	gohome = {need = "home", poi = "home", steps = [["enter"]]},
	bus = {need = "home", poi = "stop", steps = [["wait", 30]]},
	trade = {need = "work", poi = "stall", steps = [["play", "arrange", 10], ["say", "call"], ["wait", 20]], hours = [7, 20]},
	fare = {need = "work", poi = "taxi", steps = [["wait", 15], ["say", "call"], ["play", "wave", 3], ["wait", 15]]},
	sweep = {need = "work", poi = "bin", steps = [["play", "sweep", 12]], hours = [5, 19]},
	deliver = {need = "work", poi = "door", steps = [["play", "knock", 3]], hours = [8, 18]},
	post = {need = "work", poi = "post", steps = [["wait", 30]]},
	patrol = {need = "work", poi = "stop", steps = [["wait", 6]]},
	photo = {need = "social", poi = "photo", steps = [["play", "photo", 5], ["wait", 6]], hours = [8, 21]},
	exercise = {need = "work", poi = "sport", steps = [["play", "stretch", 15]], hours = [6, 21]},
	music = {need = "work", poi = "music", steps = [["play", "music", 40]], hours = [17, 23]},
	listen = {need = "social", poi = "music", steps = [["play", "clap", 20]], hours = [17, 23]},
	build = {need = "work", poi = "post", steps = [["play", "hammer", 20], ["wait", 8]], hours = [8, 18]},
}
const ROLES := {
	police = {patrol = 1.0, post = 0.7, sit = 0.1},
	guard = {post = 1.0, patrol = 0.3},
	medic = {post = 0.6, sit = 0.5, eat = 0.3},
	fireman = {post = 0.8, sit = 0.4, exercise = 0.3},
	seller = {trade = 1.0, eat = 0.3, sit = 0.2, gohome = 0.6},
	buyer = {shop = 1.0, eat = 0.6, bus = 0.6, gohome = 0.8, sit = 0.3},
	taxi = {fare = 1.0, eat = 0.3, sit = 0.2},
	builder = {build = 1.0, sit = 0.4, eat = 0.4, gohome = 0.6},
	janitor = {sweep = 1.0, sit = 0.2, gohome = 0.5},
	postman = {deliver = 1.0, post = 0.2, sit = 0.2, gohome = 0.5},
	official = {office = 1.0, eat = 0.6, bus = 0.5, gohome = 1.0, sit = 0.2},
	student = {meet = 1.0, sit = 0.6, hang = 0.7, listen = 0.6, eat = 0.4, gohome = 0.6},
	pensioner = {sit = 1.0, meet = 0.8, listen = 0.4, shop = 0.2, gohome = 0.5},
	athlete = {exercise = 1.0, sit = 0.3, gohome = 0.4},
	tourist = {photo = 1.0, hang = 0.3, eat = 0.5, sit = 0.4, listen = 0.4},
	musician = {music = 1.0, sit = 0.2, eat = 0.2, gohome = 0.4},
	criminal = {hang = 1.0, sit = 0.6, meet = 0.4},
}
## кто помнит обидчика 10 минут: у него свой пост
const ON_POST := ["police", "guard", "seller", "taxi", "janitor", "musician"]


static func memory_time(role: String) -> float:
	return 600.0 if role in ON_POST else 180.0


static func in_hours(hours: Variant, hour: float) -> bool:
	if hours == null:
		return true
	var a: float = hours[0]
	var b: float = hours[1]
	if a <= b:
		return hour >= a and hour < b
	return hour >= a or hour < b


## потребности растут сами (0..100)
static func grow(needs: Dictionary, dt: float, hour: float) -> void:
	var rate := {tired = 6.0, hunger = 5.0, social = 8.0, work = 15.0, home = 30.0 if hour >= 19 or hour < 5 else -10.0}
	for key: String in rate:
		needs[key] = clampf(needs.get(key, 0.0) + rate[key] * dt / 60.0, 0.0, 100.0)


static func _steps(job: Dictionary, point: Dictionary) -> Array:
	if job.poi == "bench":
		return [{op = "goto", pos = point.pos, bench = true}, {op = "sit", time = job.steps[0][2]}]
	var out := [{op = "goto", pos = point.pos}]
	if point.get("yaw") != null:
		out.append({op = "face", yaw = point.yaw})
	for s: Array in job.steps:
		match s[0]:
			"play": out.append({op = "play", anim = s[1], time = s[2]})
			"say": out.append({op = "say", line = s[1]})
			"wait": out.append({op = "wait", time = s[1]})
			_: out.append({op = s[0]})
	return out


## балл = потребность × роль ÷ (1 + расстояние / 150 м), ±20 %; два последних дела не повторять
## find: (kind, pos, r) -> [точки]; {} если делать нечего
static func choose(npc: Variant, hour: float, find: Callable, random: Callable, recent: Array) -> Dictionary:
	var list: Dictionary = ROLES.get(npc.role, ROLES.buyer)
	var names := list.keys()
	names.sort()
	var found := {}
	for skip in [2, 1, 0]: # дел у роли мало: запрет смягчается
		var best := ""
		var best_score := 0.0
		var best_point := {}
		for name: String in names:
			var job: Dictionary = JOBS[name]
			var banned := false
			for i in range(maxi(0, recent.size() - skip), recent.size()):
				banned = banned or recent[i] == name
			if banned or not in_hours(job.get("hours"), hour):
				continue
			if not found.has(job.poi):
				var got: Array = find.call(job.poi, npc.pos, 250.0)
				found[job.poi] = got[0] if not got.is_empty() else {}
			var point: Dictionary = found[job.poi]
			if point.is_empty():
				continue
			var need: float = 10 + npc.needs.get(job.need, 0.0)
			var score: float = need * list[name] / (1.0 + point.pos.distance_to(npc.pos) / 150.0) * (0.8 + 0.4 * random.call())
			if score > best_score:
				best = name
				best_score = score
				best_point = point
		if best != "":
			return {kind = best, poi = best_point.id, target = best_point.pos, steps = _steps(JOBS[best], best_point)}
	return {}


## дело сделано: потребность сброшена, в истории два последних
static func done(npc: Variant, kind: String, recent: Array) -> void:
	if JOBS.has(kind):
		npc.needs[JOBS[kind].need] = 0.0
		recent.append(kind)
		while recent.size() > 2:
			recent.pop_front()


## снова видит обидчика: робкий обходит, вспыльчивый кричит, охрана смотрит
static func recall(stat_name: String, stat: Dictionary) -> String:
	if stat_name == "guard" or stat_name == "cop":
		return "watch"
	if stat.fear >= 60:
		return "avoid"
	if stat.temper >= 55:
		return "shout"
	return ""

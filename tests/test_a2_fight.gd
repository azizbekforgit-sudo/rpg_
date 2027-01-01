extends RefCounted
## Автоприцел: ближайший враг впереди в 4 м, прохожий только вплотную.


class World extends RefCounted:
	var time := 10.0
	var bodies := {}
	var events: Array = []

	func now() -> float:
		return time

	func body(key: String) -> Dictionary:
		return bodies.get(key, {})

	func near(_pos: Vector3, _r: float) -> Array:
		return bodies.keys()

	func blocked(_a: Vector3, _b: Vector3) -> bool:
		return false

	func push(key: String, dir: Vector3, dist: float) -> bool:
		bodies[key].pos += dir * dist
		return false

	func hurt(key: String, dmg: float, _from: String) -> void:
		bodies[key].hp -= dmg

	func emit(fx: Dictionary) -> void:
		events.append(fx)
		if fx.key == "p1" and fx.what == "swing" and fx.turn != null: # герой подбежал
			bodies.p1.pos += (fx.turn - bodies.p1.pos).normalized() * fx.step


func _man(z: float, hostile := false) -> Dictionary:
	return {pos = Vector3(0, 0, z), look = Vector3.FORWARD, hp = 100.0, seated = false, running = false, weakness = 1.0, stat = "", hostile = hostile}


func test_aim(t: Object) -> void:
	var w := World.new()
	w.bodies = {p1 = _man(0), n1 = _man(-1.0), n2 = _man(-3.5, true), n3 = _man(-3.0, true)}
	var rules := CombatRules.new(w)
	t.ok(rules.aim("p1").key == "n3", "ближний враг важнее прохожего")
	w.bodies.n2.pos.z = -4.5
	w.bodies.erase("n3")
	t.ok(rules.aim("p1").key == "n1", "дальше 4 м не берём")
	w.bodies = {p1 = _man(0), n1 = _man(-3.0)}
	t.ok(rules.aim("p1").is_empty(), "к прохожему не подбегает")
	w.bodies.n1 = _man(-3.0, true)
	rules.rec("n1").f.safe_until = 11.0
	t.ok(rules.aim("p1").is_empty(), "лежащего не бьём")


func test_step_hits_and_third_throws(t: Object) -> void:
	var w := World.new()
	w.bodies = {p1 = _man(0), n1 = _man(-2.0, true)}
	w.bodies.n1.look = Vector3.BACK # лицом к герою: в спину урон больше
	var rules := CombatRules.new(w)
	for i in 3:
		rules.request("p1", "light")
		for k in 48:
			w.time += 1.0 / 60.0
			rules.tick()
	t.near(w.bodies.n1.hp, 100 - 12 - 15 - 22, 0.01, "шагнул, все три попали")
	var last: Dictionary = w.events.filter(func(e: Dictionary) -> bool: return e.what == "react")[-1]
	t.ok(last.react == "knock" and last.push > 1.5, "третий отбросил")


func test_step_is_short(t: Object) -> void:
	var w := World.new()
	w.bodies = {p1 = _man(0), n1 = _man(-3.5, true)}
	var rules := CombatRules.new(w)
	rules.request("p1", "light")
	t.near(w.events[0].step, CombatRules.STEP_MOST, 0.001, "один шаг, а не подбег")
	t.ok(w.events[0].contact >= CombatRules.STEP_TIME, "сначала шаг, потом удар")
	for k in 48:
		w.time += 1.0 / 60.0
		rules.tick()
	t.near(w.bodies.n1.hp, 100, 0, "издалека не достал")


func test_shove_fades(t: Object) -> void:
	const Fight := preload("res://scripts/people/combat.gd")
	t.ok(Fight.shove_of({react = "fall", push = 2.2}) == [Fight.KNOCK_MOST, Fight.KNOCK_TIME], "сбили: не дальше 0,6 м")
	t.ok(Fight.shove_of({react = "step", push = 0.42})[0] == Fight.FLINCH_MOST, "отшатнулся: не дальше 0,3 м")
	t.ok(Fight.eased(0.5) > 0.7 and is_equal_approx(Fight.eased(1.0), 1.0), "к концу затухает")


func _wait(w: World, rules: CombatRules, seconds: float) -> void:
	for k in int(seconds * 60.0):
		w.time += 1.0 / 60.0
		rules.tick()


func test_kick_lying(t: Object) -> void:
	var w := World.new()
	w.bodies = {p1 = _man(0), n1 = _man(-1.1, true)}
	w.bodies.n1.look = Vector3.BACK
	w.bodies.p1.hp = 40.0
	var rules := CombatRules.new(w)
	rules.rec("n1").heavy = true
	t.ok(not rules.npc_kick(1), "стоящего не пинает")
	rules.npc_strike(1, 12.0)
	var fall: Dictionary = w.events[-1]
	t.ok(fall.react == "fall" and fall.rise == "GetUp_Slow", "сбит, побитый встаёт медленно: %s" % [fall])
	t.near(w.bodies.p1.hp, 28, 0.01, "после удара")
	w.bodies.p1.pos = Vector3(0, 0, 0.5) # в игре отлёт не дальше 0,6 м
	t.ok(not rules.npc_kick(1), "пока летит, не пинает")
	_wait(w, rules, 0.5)
	t.ok(rules.npc_kick(1), "лежит: пинок")
	_wait(w, rules, 0.4)
	t.near(w.bodies.p1.hp, 20, 0.01, "пинок 8")
	t.ok(not rules.can_kick(), "второй за то же падение уже не успеет")
	rules.npc_strike(1, 12.0)
	t.near(w.bodies.p1.hp, 20, 0.01, "обычным ударом лежащего не бьют")
	_wait(w, rules, 2.0)
	t.ok(rules.down("p1"), "ещё встаёт")
	_wait(w, rules, 0.5)
	t.ok(not rules.down("p1"), "встал")


func test_kick_never_kills(t: Object) -> void:
	var w := World.new()
	w.bodies = {p1 = _man(0), n1 = _man(-1.1, true)}
	w.bodies.p1.hp = 5.0
	var rules := CombatRules.new(w)
	var p := rules.rec("p1")
	p.down_at = w.time - 0.5
	p.down_until = w.time + 1.0
	p.up_at = w.time + 2.0
	t.ok(rules.npc_kick(1), "пинок пошёл")
	_wait(w, rules, 0.5)
	t.near(w.bodies.p1.hp, 1, 0.01, "единица остаётся")


func test_fall_clips(t: Object) -> void:
	var fx := {react = "fall", kind = "hit", with = "heavy", hp = 40.0}
	t.ok(ReactClip.pick(fx, false) == "Fall_Back", "в голову: на спину")
	t.ok(ReactClip.pick(fx.merged({with = "hook"}, true), false) == "Fall_Spin", "сбоку: закрутило")
	t.ok(ReactClip.pick(fx.merged({with = "kick"}, true), false) == "Fall_Knees", "в живот: на колени")
	t.ok(ReactClip.pick(fx.merged({hp = 20.0}, true), false) == "Fall_Knees", "еле живой: на колени")
	t.ok(ReactClip.pick({react = "fall", with = "kick"}, false) == "Fall_Back", "машина: на спину, как раньше")

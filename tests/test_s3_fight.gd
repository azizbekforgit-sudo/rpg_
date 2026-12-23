extends RefCounted
## FightModel против эталона из старого Luau и правила драки на подставном мире.


func _f(x: Variant) -> String:
	if x is bool:
		return "1" if x else "0"
	if x is float or x is int:
		return "%.3f" % x
	return str(x)


func _run(steps: Array) -> Array:
	var who := {}
	var res := []
	for s: Array in steps:
		var op: String = s[0]
		var row := []
		if s.size() > 1 and s[1] is String and not who.has(s[1]):
			who[s[1]] = FightModel.fighter()
		match op:
			"swing":
				var w := FightModel.swing(who[s[1]], s[2], s[3], s[4])
				if not w.is_empty():
					row = [w.name, _f(w.contact_at), _f(w.end_at), _f(w.scale)]
			"set":
				who[s[1]]["act_at" if s[2] == "actAt" else s[2]] = s[3]
			"stamina":
				row = [_f(FightModel.stamina(who[s[1]], s[2]))]
			"block":
				FightModel.block(who[s[1]], s[2], s[3])
			"dodge":
				row = [_f(FightModel.dodge(who[s[1]], s[2]))]
			"contact":
				var r := FightModel.contact(who[s[1]], FightModel.STRIKES[s[2]], s[3], s[4], s[5], s[6], s[7])
				row = [r.kind, _f(r.damage), r.react, _f(r.stun), _f(r.push)]
			"regen":
				row = [_f(FightModel.regen(s[1], s[2], s[3], s[4]))]
			"heal":
				row = [_f(FightModel.heal(s[1], s[2]))]
			"hits":
				row = [_f(float(FightModel.hits_to_down(s[1])))]
			"side":
				var side := FightModel.side(s[1], s[2], s[3], s[4])
				row = [_f(side[0]), _f(side[1])]
		res.append(" ".join(row))
	return res


func test_model_like_roblox(t: Object) -> void:
	var ref: Array = JSON.parse_string(FileAccess.get_file_as_string("res://tests/s3_fight_ref.json"))
	t.near(ref.size(), 12, 0, "случаев")
	for i in ref.size():
		var got := _run(ref[i].steps)
		t.ok(got == ref[i].out, "случай %d: %s вместо %s" % [i + 1, got, ref[i].out])


class World extends RefCounted:
	var time := 10.0
	var bodies := {}
	var events: Array = []
	var wall := false

	func now() -> float:
		return time

	func body(key: String) -> Dictionary:
		return bodies.get(key, {})

	func near(_pos: Vector3, _r: float) -> Array:
		return bodies.keys()

	func blocked(_a: Vector3, _b: Vector3) -> bool:
		return wall

	func push(key: String, dir: Vector3, dist: float) -> bool:
		if not wall:
			bodies[key].pos += dir * dist
		return wall

	func hurt(key: String, dmg: float, _from: String) -> void:
		bodies[key].hp = maxf(0.0, bodies[key].hp - dmg * bodies[key].weakness)

	func emit(fx: Dictionary) -> void:
		events.append(fx)


func _pair(stat := "street") -> World:
	var w := World.new()
	w.bodies.p1 = {pos = Vector3.ZERO, look = Vector3.FORWARD, hp = 100.0, seated = false, running = false, weakness = 1.0, stat = ""}
	w.bodies.n1 = {pos = Vector3(0, 0, -1.2), look = Vector3.BACK, hp = 100.0, seated = false, running = false, weakness = 1.0, stat = stat}
	return w


func _play(w: World, rules: CombatRules, seconds: float) -> void:
	var left := seconds
	while left > 0:
		w.time += 1.0 / 60.0
		left -= 1.0 / 60.0
		rules.tick()


func test_hit_lands_on_contact(t: Object) -> void:
	var w := _pair()
	var rules := CombatRules.new(w)
	rules.request("p1", "light")
	t.ok(w.events[0].what == "swing" and w.events[0].clip == "Jab", "замах %s" % [w.events])
	_play(w, rules, 0.1)
	t.near(w.bodies.n1.hp, 100, 0, "рука ещё не дошла")
	_play(w, rules, 0.1)
	t.near(w.bodies.n1.hp, 88, 0.01, "джеб 12")
	t.ok(rules.busy(), "в драке")


func test_combo_and_fall(t: Object) -> void:
	var w := _pair()
	var rules := CombatRules.new(w)
	var clips := []
	for i in 12:
		rules.request("p1", "light")
		_play(w, rules, 0.6)
		w.bodies.n1.pos = Vector3(0, 0, -1.2)
	for e: Dictionary in w.events:
		if e.what == "swing":
			clips.append(e.clip)
	t.ok(clips.slice(0, 3) == ["Jab", "Cross", "Hook"], "серия %s" % [clips.slice(0, 3)])
	t.near(w.bodies.n1.hp, 0, 0, "упал")
	t.ok(w.events.any(func(e: Dictionary) -> bool: return e.get("react", "") == "down"), "событие падения")


func test_far_and_wall(t: Object) -> void:
	var w := _pair()
	w.bodies.n1.pos = Vector3(0, 0, -5)
	var rules := CombatRules.new(w)
	rules.request("p1", "light")
	_play(w, rules, 0.5)
	t.near(w.bodies.n1.hp, 100, 0, "не дотянулся")
	w.bodies.n1.pos = Vector3(0, 0, -1.2)
	w.wall = true
	_play(w, rules, 1.0)
	rules.request("p1", "light")
	_play(w, rules, 0.5)
	t.near(w.bodies.n1.hp, 100, 0, "за стеной")


func test_npc_blocks_and_dodges(t: Object) -> void:
	var w := _pair("tough")
	var rules := CombatRules.new(w)
	rules.random = func() -> float: return 0.0
	var r := rules.rec("n1")
	r.taken = 2
	r.taken_at = w.time
	rules.request("p1", "light")
	_play(w, rules, 0.3)
	t.near(w.bodies.n1.hp, 100 - 12 * FightModel.BLOCK, 0.01, "крепкий закрылся")
	var s := _pair("sport")
	var rs := CombatRules.new(s)
	rs.random = func() -> float: return 0.0
	rs.request("p1", "light")
	_play(s, rs, 0.3)
	t.near(s.bodies.n1.hp, 100, 0, "спортсмен ушёл")


func test_npc_hits_player(t: Object) -> void:
	var w := _pair()
	var rules := CombatRules.new(w)
	rules.npc_swing(1, false, 0.45)
	t.ok(rules.npc_strike(1, 6.0), "удар жителя")
	t.near(w.bodies.p1.hp, 94, 0.01, "игрок получил 6")

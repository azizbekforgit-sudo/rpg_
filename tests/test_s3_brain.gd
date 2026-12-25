extends RefCounted
## Мозг жителей: решения, роли, события, бой, бегство, звонок, службы.


static func _npc(stat: String, extra := {}) -> Dictionary:
	var n := {stat = stat, fear_off = 0, temp_off = 0}
	n.merge(extra, true)
	return n


func test_decide(t) -> void:
	# по таблицам: страх и характер берутся из NpcStats
	var hit := {kind = "hit", is_victim = true, dist = 2.0, seen = true}
	for stat: String in NpcStats.LIST:
		var s: Dictionary = NpcStats.LIST[stat]
		var got := NpcDecide.decide(_npc(stat), hit, {roll = 0.5})
		var want := "Duty" if s.flags.has("duty") else "Flee" if s.fear + 30 >= 100 else "Fight" if s.temper + 45 >= 100 else "Argue"
		t.ok(got.state == want, "удар по %s: %s, ждали %s" % [stat, got.state, want])
	t.ok(NpcDecide.decide(_npc("cop"), {kind = "horn"}).is_empty(), "гудок не трогает")
	t.ok(NpcDecide.decide(_npc("old"), {kind = "carRush", power = 3.0}).is_empty(), "машина далеко")
	t.ok(NpcDecide.decide(_npc("old"), {kind = "carRush", power = 0.5}).state == "Dodge", "машина близко")
	t.near(NpcDecide.falloff("hit", 25 * NpcDecide.M, true), 0.5, 0.001, "на краю угроза половинная")
	var memory := [{who = {kind = "player", id = 1}, what = "hit", at = 0.0, seen_at = 0.0, count = 1}]
	t.ok(NpcDecide.context(memory, {kind = "hit", source = {kind = "player", id = 1}}, 5.0).repeats == 2, "повторный удар")


func test_roles(t) -> void:
	var needs := {}
	NpcRoles.grow(needs, 60.0, 12.0)
	t.near(needs.work, 15.0, 0.001, "работа растёт")
	t.near(needs.home, 0.0, 0.001, "днём домой не хочется")
	t.ok(NpcRoles.in_hours([17, 5], 2.0) and not NpcRoles.in_hours([7, 17], 2.0), "часы")
	var find := func(kind: String, pos: Vector3, _r: float) -> Array: return [{id = 1, pos = pos + Vector3(10, 0, 0)}] if kind == "bin" else []
	var job := NpcRoles.choose({role = "janitor", pos = Vector3.ZERO, needs = {}}, 12.0, find, func() -> float: return 0.5, [])
	t.ok(job.get("kind") == "sweep" and job.steps[0].op == "goto" and job.steps[1].op == "play", "дворник метёт: %s" % job)


class Town extends Node3D: ## житель без графики
	signal stimulus(kind: String, pos: Vector3, data: Dictionary)
	signal despawned(id: int)
	const PRIORITY := preload("res://scripts/people/people.gd").PRIORITY
	const MAX_HP := 100.0
	var t := 0.0
	var list_: Array = []
	var goals := {}
	var said: Array = []
	var played: Array = []

	func now() -> float:
		return t

	func set_brain(_c: Callable) -> void:
		pass

	func add(stat: String, pos: Vector3, role := "buyer") -> Variant:
		var n := N.new()
		n.id = list_.size() + 1
		n.stat = stat
		n.role = role
		n.pos = pos
		list_.append(n)
		return n

	func get_npc(id: int) -> Variant:
		return list_[id - 1] if id > 0 and id <= list_.size() else null

	func list() -> Array:
		return list_

	func all() -> Array:
		return list_

	func near(pos: Vector3, r: float) -> Array:
		return list_.filter(func(n: Variant) -> bool: return n.pos.distance_to(pos) <= r)

	func set_state(id: int, s: String) -> void:
		get_npc(id).state = s

	func move_to(id: int, points: Array, speed: float) -> void:
		goals[id] = {pos = points[-1], speed = speed}

	func stop(id: int) -> void:
		goals.erase(id)

	func moving(id: int) -> bool:
		return goals.has(id)

	func face(_id: int, _pos: Vector3) -> void:
		pass

	func play(_id: int, anim: String) -> void:
		played.append(anim)

	func say(_id: int, reason: String, _n: int) -> void:
		said.append(reason)

	func hour() -> float:
		return 12.0

	func despawn(id: int) -> void:
		despawned.emit(id)

	func hit(_id: int, _dmg: float, _from: Dictionary) -> void:
		pass


class N:
	var id := 0
	var stat := ""
	var role := ""
	var pos := Vector3.ZERO
	var yaw := 0.0
	var hp := 100.0
	var state := "Walk"
	var state_since := 0.0
	var fear_off := 0
	var temp_off := 0
	var needs := {}
	var memory: Array = []
	var group: Variant = null
	var objective: Variant = null
	var node := 0
	var story := false
	var afraid_until := 0.0
	var no_cross_until := 0.0
	var scare := Vector3.INF


static func _brain(town: Town) -> Node3D:
	var brain: Node3D = preload("res://scripts/people/npc_brain.gd").new()
	brain.setup(town)
	brain.director.enabled = false
	return brain


static func _run(brain: Node3D, town: Town, seconds: float) -> void:
	for i in int(seconds * 10):
		town.t += 0.1
		brain.sweep()
		for n: Variant in town.list_.duplicate():
			brain.step_npc(n, 0.1)


func test_hit_stagger_then_react(t) -> void:
	var town := Town.new()
	var brain := _brain(town)
	brain.bus.random = func() -> float: return 0.5 # задержка реакции без случайности
	var victim: Variant = town.add("shy", Vector3.ZERO)
	var witness: Variant = town.add("sensible", Vector3(4, 0, 0))
	witness.yaw = PI / 2 # смотрит на -X, в сторону удара
	brain.emit("hit", Vector3.ZERO, {source = {kind = "player", id = 1}, victim = {kind = "npc", id = 1}})
	_run(brain, town, 0.7)
	t.ok(victim.state == "Stagger", "сначала пошатнулся: " + victim.state)
	_run(brain, town, 0.7)
	var want: String = NpcDecide.decide(_npc("shy"), {kind = "hit", is_victim = true, dist = 0.0}).state
	t.ok(victim.state == want, "потом решил: %s, ждали %s" % [victim.state, want])
	t.ok(witness.state in ["Flee", "Cower", "Report", "Watch"], "свидетель: " + witness.state)
	t.ok(witness.memory.size() == 1, "запомнил")
	brain.free()
	town.free()


func test_two_attackers(t) -> void:
	var town := Town.new()
	var brain := _brain(town)
	var enemy := {kind = "player", id = 1}
	var a: Variant = town.add("tough", Vector3.ZERO)
	var b: Variant = town.add("tough", Vector3(1, 0, 0))
	var c: Variant = town.add("tough", Vector3(2, 0, 0))
	t.ok(brain.take_slot(a, enemy), "один бьёт")
	t.ok(not brain.take_slot(b, enemy) and not brain.take_slot(c, enemy), "остальные ждут")
	brain.free_slot(a)
	t.ok(brain.take_slot(c, enemy), "место освободилось")
	brain.free()
	town.free()


func test_story_hold(t) -> void:
	var town := Town.new()
	var brain := _brain(town)
	var man: Variant = town.add("sensible", Vector3.ZERO)
	brain.hold(man.id, {punch = 2.0})
	brain.emit("shot", Vector3(1, 0, 0), {source = {kind = "player", id = 1}})
	_run(brain, town, 2.0)
	t.ok(man.state == "Walk" and brain.punch_of(man) == 2.0, "человек главы не пугается: " + man.state)
	brain.release(man.id)
	brain.emit("shot", Vector3(1, 0, 0), {source = {kind = "player", id = 1}})
	_run(brain, town, 1.0)
	t.ok(man.state != "Walk", "отпущен: " + man.state)
	brain.free()
	town.free()


func test_down_and_revive(t) -> void:
	var town := Town.new()
	var brain := _brain(town)
	var man: Variant = town.add("sensible", Vector3.ZERO)
	man.hp = 0.0
	_run(brain, town, 0.2)
	t.ok(man.state == "Down" and town.played.has("down"), "лежит")
	t.ok(brain.revive(man.id) and man.state == "Walk" and man.hp == 50.0, "медик поднял")
	brain.free()
	town.free()


func test_flee_and_cool(t) -> void:
	var town := Town.new()
	var brain := _brain(town)
	var man: Variant = town.add("old", Vector3.ZERO)
	brain.force(man, "Flee", {pos = Vector3(2, 0, 0)})
	_run(brain, town, 0.3)
	t.ok(man.state == "Flee" and town.moving(man.id), "бежит")
	man.pos = Vector3(-50, 0, 0)
	town.stop(man.id)
	_run(brain, town, 7.0)
	t.ok(man.state == "Walk" and man.afraid_until > town.t, "успокоился, настороже: " + man.state)
	brain.free()
	town.free()


func test_duty(t) -> void:
	var town := Town.new()
	var brain := _brain(town)
	var medic: Variant = town.add("medic", Vector3.ZERO, "medic")
	var lying: Variant = town.add("sensible", Vector3(1, 0, 0))
	lying.hp = 0.0
	_run(brain, town, 0.2)
	brain.duty(medic.id, {type = "medic", player = false, npc = lying.id, pos = lying.pos})
	_run(brain, town, 4.5)
	t.ok(lying.hp == 50.0 and lying.state != "Down" and town.played.has("heal"), "поднял за 4 с: " + lying.state)
	brain.free()
	town.free()


## настоящие жители с мозгом: гуляют, делают дела, пугаются выстрела и успокаиваются
func test_real_town(t) -> void:
	seed(11)
	var p: Node = preload("res://scripts/people/people.gd").new()
	var brain: Node3D = preload("res://scripts/people/npc_brain.gd").new()
	brain.setup(p)
	brain.director.enabled = false
	FootGraph.ensure()
	var viewer := {pos = Game.SPAWN, look = Vector3.FORWARD}
	var nodes: Array = []
	for i in range(1, FootGraph.pos.size()):
		if FootGraph.pos[i].distance_to(Game.SPAWN) < 85.0 and not FootGraph.neighbors(i).is_empty():
			nodes.append(i)
	for i in 80:
		p.spawn(1 + i % 80, FootGraph.pos[nodes[i % nodes.size()]], {keep = true})
	var states := {}
	var scared := 0
	for i in 3600:
		if i == 1200:
			brain.emit("shot", Game.SPAWN, {source = {kind = "player", id = 1}})
		brain.sweep()
		p.step(0.05, [viewer])
		if i % 20 == 0:
			for n in p.all():
				states[n.state] = states.get(n.state, 0) + 1
		if i == 1240:
			scared = p.all().filter(func(n) -> bool: return n.state in ["Flee", "Cower", "Report"]).size()
	var calm: int = p.all().filter(func(n) -> bool: return n.state in ["Walk", "Job", "Talk", "Watch"]).size()
	print("состояния за 3 мин: ", states)
	t.ok(scared > 3, "испугались выстрела: %d" % scared)
	t.ok(states.get("Job", 0) > 0 and states.get("Walk", 0) > 0, "гуляют и делают дела")
	t.ok(calm >= p.all().size() - 3, "успокоились: %d из %d" % [calm, p.all().size()])
	brain.free()
	p.free()


## игрок без номера (посадка, аварии) не должен ронять выбор места у врага
func test_source_without_id(t) -> void:
	var town := Town.new()
	var brain := _brain(town)
	var man: Variant = town.add("tough", Vector3.ZERO)
	t.ok(brain.take_slot(man, {kind = "player"}), "место у врага занято без ошибки")
	brain.free()
	town.free()


func test_hint_text(t) -> void:
	t.ok(preload("res://scripts/people/npc_brain.gd").hint_text(true, false) == "T — поговорить", "на ПК с клавишей")
	t.ok(preload("res://scripts/people/npc_brain.gd").hint_text(true, true) == "Поговорить" and preload("res://scripts/people/npc_brain.gd").hint_text(false, true) == "Gaplashish", "на телефоне без клавиши")


class Traffic:
	var stolen := 0

	func steal(_id: int) -> bool:
		stolen += 1
		return true


class Registry:
	func get_one(id: int) -> Dictionary:
		return {id = id, real = false, pos = Vector3(3, 0, 0), vel = Vector3(1, 0, 0)}


## угонщик дошёл до медленной машины: угнал и уехал
func test_carjack(t) -> void:
	var town := Town.new()
	var brain := _brain(town)
	var traffic := Traffic.new()
	brain.director.traffic = traffic
	brain.director.registry = Registry.new()
	var thief: Variant = town.add("criminal", Vector3(3, 0, 1), "criminal")
	var gone := [0]
	town.despawned.connect(func(id: int) -> void: gone[0] = id)
	brain.director.jobs[thief.id] = {kind = "carjack", victim = -1, car = 5, from = -10.0, follow = 5.0, stage = "follow", move_at = 0.0, rewarded = false}
	brain.director.allowed = func(_p: Vector3) -> bool: return true
	brain.director._step_job(thief.id, brain.director.jobs[thief.id])
	t.ok(traffic.stolen == 1 and gone[0] == thief.id and brain.director.jobs.is_empty(), "угнал и уехал: %d" % traffic.stolen)
	brain.free()
	town.free()


## лежащий или сидящий в машине рядом не мешает заговорить со следующим
func test_talk_past_lying(t: Object) -> void:
	var lying := {ride = null, state = "Down"}
	var rider := {ride = 7, state = "Walk"}
	var free := {ride = null, state = "Walk"}
	t.ok(preload("res://scripts/people/npc_brain.gd").talkable([lying, rider, free]) == free, "говорим со следующим")
	t.ok(preload("res://scripts/people/npc_brain.gd").talkable([lying, rider]) == null, "говорить не с кем")

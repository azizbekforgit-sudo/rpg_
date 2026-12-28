extends PoliceTask
## Потерялся ребёнок: мама у участка говорит, во что он одет. В парке трое детей, подходит один. Привести за руку.

# ===== что можно крутить =====
const TALK := 2.4 ## м
const SEE := 60.0 ## м
const WRONG := 0.1
const HOME := 3.5 ## м до мамы
const BY_CAR := 60.0 ## м: дальше везём на машине
# ==============================

var mum := 0
var kids: Array = [] ## [{id, right, asked}]
var kid := 0
var _wait := 0.0


func begin() -> void:
	setup()
	steps(7)
	phase = "mum"
	mum = actor("woman_40", work.ground(station("street")))
	game.sys("people").face(mum, station("door"))
	for i in data.kids.size():
		var k: Dictionary = data.kids[i]
		var id_ := actor(str(k.look), spot(k.at), {wear = str(k.get("wear", "")), scale = 0.72})
		if id_:
			kids.append({id = id_, right = i == int(data.right), asked = false, at = spot(k.at)})
	for k: Dictionary in kids:
		on_ground(k.id)
	guide(1, "g_mum", station("street"), 300.0)


func act(dt: float) -> void:
	_play(dt)
	match phase:
		"go":
			if arrived(_park(), SEE):
				phase = "look"
				part = 0.3
		"look": # круг у ближнего, кого ещё не спросил: тот ли это, решает игрок по одежде
			var one := {}
			for k: Dictionary in kids:
				if not k.asked and npc(k.id) != null and (one.is_empty() or flat(npc(k.id).pos, hero()) < flat(npc(one.id).pos, hero())):
					one = k
			if not one.is_empty():
				guide(3, "g_kid_look", npc(one.id).pos, 240.0)
		"home":
			var n: Variant = npc(kid)
			if n == null:
				return
			var car := work.car()
			match arrest.state(kid):
				"stand":
					guide(clampi(step_no, 4, 7), "g_kid_take", n.pos)
				"led": # далеко: к машине; рядом с мамой или без машины: пешком
					if car != null and flat(n.pos, npc(mum).pos) > BY_CAR and flat(n.pos, car.global_position) < CAR_NEAR:
						guide(4, "g_to_car", by_door(car))
					else:
						guide(7, "g_kid_home", npc(mum).pos, 480.0)
				"seated":
					if is_instance_valid(n.ride):
						bring(n.ride, 5, "g_kid_home", drive_to.bind(5, "g_kid_home", station("street")))
			if arrest.state(kid) == "led" and flat(n.pos, npc(mum).pos) < HOME:
				_meet()


func _park() -> Vector3:
	var sum := Vector3.ZERO
	for k: Dictionary in kids:
		sum += k.at
	return sum / maxi(1, kids.size())


## дети бегают у своих мест
func _play(dt: float) -> void:
	_wait -= dt
	if _wait > 0.0 or phase not in ["go", "look"]:
		return
	_wait = 2.5
	var people := game.sys("people")
	for k: Dictionary in kids:
		if k.id != kid and not talking() and not people.moving(k.id):
			var a := randf() * TAU
			people.move_to(k.id, [k.at + Vector3(cos(a), 0, sin(a)) * randf_range(0.5, 2.2)], 1.6)


func mine(pos: Vector3) -> Dictionary:
	if talking():
		return {}
	if phase == "mum" and npc(mum) != null:
		var far := flat(npc(mum).pos, pos)
		return {dist = far, at = npc(mum).pos, text = work.text_of("e_talk"), call = _ask_mum} if far < TALK else {}
	if phase != "look":
		return {}
	var best := {}
	for k: Dictionary in kids:
		var n: Variant = npc(k.id)
		if n == null or k.asked:
			continue
		var far := flat(n.pos, pos)
		if far < TALK and (best.is_empty() or far < best.dist):
			best = {dist = far, at = n.pos, text = work.text_of("e_kid"), call = _call.bind(k)}
	return best


func _ask_mum() -> void:
	game.sys("people").face(mum, hero())
	talk([[str(mum), "kid_mum_1"], [str(mum), "kid_%s" % data.id], ["player", "kid_promise"]], func() -> void:
		phase = "go"
		part = 0.15
		drive_to(2, "g_kid_go", _park(), 480.0))


func _call(k: Dictionary) -> void:
	k.asked = true
	var people := game.sys("people")
	people.stop(k.id)
	people.face(k.id, hero())
	if not k.right:
		price = maxf(0.4, price - WRONG)
		talk([[str(k.id), "kid_wrong_%d" % randi_range(1, 2)]])
		return
	kid = k.id
	talk([["player", "kid_ask"], [str(kid), "kid_yes"]], func() -> void:
		phase = "home"
		part = 0.6
		arrest.take_hand(kid))


func _meet() -> void:
	phase = "done"
	stage("done", 30.0)
	arrest.let_stand()
	game.sys("people").face(kid, npc(mum).pos)
	game.sys("people").face(mum, npc(kid).pos)
	work.aim(null)
	talk([[str(kid), "kid_mama"], [str(mum), "kid_thanks"]], finish.bind(price))


func _on_seated(_id: int) -> void:
	pass


func to_station() -> void:
	pass


func _follow() -> void:
	pass


func bot_goal() -> Variant:
	match phase:
		"mum":
			return npc(mum).pos
		"look":
			for k: Dictionary in kids:
				if k.right:
					return npc(k.id).pos
		"home":
			return npc(kid).pos if arrest.state(kid) == "stand" else npc(mum).pos
	return super()


func bot(action: String) -> void:
	super(action)
	if action == "дошёл" and phase == "home" and arrest.state(kid) == "led": # тест не водит ребёнка полкилометра
		npc(kid).base = hero()
		npc(kid).pos = hero()

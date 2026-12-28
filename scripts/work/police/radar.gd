extends PoliceTask
## Радар: пост у дороги, над машинами видна скорость. Нарушителю E жезлом, пока он в 65–15 м. Честному: извинился, минус.
## Свои машины едут по линии (rail.gd) мимо поста одна за другой, поток на это время здесь не появляется.

const Rail := preload("res://scripts/work/police/rail.gd")
# ===== что можно крутить =====
const NEED := 5 ## нарушителей
const MOST := 16 ## машин всего
const EVERY := [5.0, 8.0] ## с между машинами
const ALLOWED := 60 ## км/ч: выше нарушает
const HONEST := [42, 58]
const FAST := [76, 104]
const BAD_SHARE := 0.55
const FROM := 170.0 ## м до поста
const PAST := 130.0 ## м после
const WAVE := [15.0, 65.0] ## м до поста по дороге: можно махнуть
const POST := 9.0 ## м: стоять у поста
const WRONG := 0.15
const MISSED := 0.05
const KINDS := ["sedan", "city", "coupe", "oila_sedani", "xetchbek", "krossover", "pickup", "biznes_sedan"]
const COLORS := ["#d8dce0", "#7d1f24", "#1f3557", "#2c2f33", "#c9b26a", "#3f6b4c"]
const LOOKS := ["man_40", "man_20", "man_60"]
const HERO_WAVES := {RightShoulder = Vector3(150, 0, 14), RightElbow = Vector3(12, 0, 0)}
# ==============================

var post := Vector3.ZERO
var path := PackedVector3Array()
var line_ := PackedFloat32Array()
var post_at := 0.0 ## м линии напротив поста
var fleet: Array = [] ## [{rail, car, driver, kmh, label, state}]
var fined := 0
var sent := 0
var _next := 0.0
var _arm := 0.0
var _stopped := {} ## кто стоит у поста
var _baton: Node3D


func begin() -> void:
	setup()
	steps(2)
	phase = "go"
	post = spot(data.at)
	path = Rail.through([data.from, data.to])
	if path.size() < 4:
		fail("car_lost")
		return
	line_ = Rail.Convoy.lengths(path)
	var best := INF
	var s := 0.0
	while s < line_[-1]:
		var d := flat(Rail.Convoy.point(path, line_, s)[0], post)
		if d < best:
			best = d
			post_at = s
		s += 2.0
	guide(1, "g_radar_go", post, 420.0) # без прямоугольника: машина на дороге закрыла бы полосу нарушителям


func act(dt: float) -> void:
	if phase == "go":
		if near(post, POST) and not game.sys("player").seated():
			phase = "watch"
			guide(2, "g_radar", post, 330.0)
			_take_baton()
			work.goal("g_radar", 0, NEED)
			work.radio("radar_start")
			var traffic := game.sys("traffic")
			if traffic:
				traffic.quiet(post, 150.0, 300.0)
		return
	if phase != "watch":
		return
	_next -= dt
	if _next <= 0.0 and sent < MOST and _stopped.is_empty() and fleet.size() < 4:
		_next = randf_range(EVERY[0], EVERY[1])
		_send()
	if _arm > 0.0:
		_arm -= dt
		if _arm <= 0.0:
			_arms({})
	for f: Dictionary in fleet.duplicate():
		_drive(f, dt)
	if phase == "watch" and (fined >= NEED or sent >= MOST and fleet.is_empty()):
		phase = "done"
		if fined == 0:
			fail("radar_none")
		else:
			finish(price * fined / NEED)


func _take_baton() -> void:
	_baton = part_mesh("baton")
	var player := game.sys("player")
	if _baton == null or player == null:
		return
	var hand := BoneAttachment3D.new()
	hand.bone_name = "RightWrist"
	player.person.add_child(hand)
	own(hand)
	hand.add_child(_baton)
	_baton.position = Vector3(0, -0.4, -0.3)
	_baton.scale = Vector3.ONE / player.person.scale.x


func _arms(pose: Dictionary) -> void:
	var things := game.sys("things")
	if things and things.get("hands"):
		things.hands.arms(pose)


func _send() -> void:
	var cars := game.sys("cars")
	var start := maxf(4.0, post_at - FROM)
	var at: Vector3 = Rail.Convoy.point(path, line_, start)[0]
	var registry := game.sys("registry")
	if cars == null or registry and not registry.near(at, 9.0).is_empty():
		return
	sent += 1
	var left := MOST - sent
	var bad := randf() < BAD_SHARE or left <= NEED - fined
	var kmh := randi_range(FAST[0], FAST[1]) if bad else randi_range(HONEST[0], HONEST[1])
	var car := own_car(cars.spawn(KINDS.pick_random(), at, 0.0, {color = Color.html(COLORS.pick_random())}))
	car.set_meta("story_locked", true)
	var rail := Rail.new()
	rail.setup(game, car, path, kmh / 3.6)
	rail.place(start)
	rail.speed = kmh / 3.6
	var driver := actor(LOOKS.pick_random(), at)
	if driver:
		game.sys("people").ride(driver, car, car.driver_seat())
		car.driver = str(driver)
	var label := Label3D.new()
	label.text = str(kmh)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 96
	label.outline_size = 24
	label.pixel_size = 0.011
	label.no_depth_test = true
	label.modulate = Color(1.0, 0.32, 0.25) if kmh > ALLOWED else Color(0.75, 1.0, 0.75)
	label.position = Vector3(0, car.half.y + 1.7, 0)
	car.add_child(label)
	fleet.append({rail = rail, car = car, driver = driver, kmh = kmh, label = label, state = "drive", time = 0.0})


func _drive(f: Dictionary, dt: float) -> void:
	if not is_instance_valid(f.car):
		if is_same(_stopped, f): # разбили у поста: пускаем следующих
			_stopped = {}
		fleet.erase(f)
		return
	var rail: PoliceRail = f.rail
	f.time += dt
	match f.state:
		"drive", "leave":
			rail.step(dt, f.kmh / 3.6 if f.state == "drive" else 13.0)
			if f.state == "drive" and rail.at > post_at + 12.0 and f.kmh > ALLOWED and not f.has("missed"):
				f.missed = true
				price = maxf(0.4, price - MISSED)
			if rail.at > post_at + PAST or rail.left() < 3.0:
				_away(f)
		"stopping":
			rail._want_side = maxf(0.0, rail.edges(rail.at).y)
			rail.step(dt, sqrt(maxf(0.0, post_at + 1.0 - rail.at) * 9.0))
			if rail.moving() < 0.6 and f.time > 1.0 or f.time > 12.0:
				f.state = "talk"
				rail.car.halt()
				_talk_with(f)


func _away(f: Dictionary) -> void:
	fleet.erase(f)
	_cars.erase(f.car)
	var people := game.sys("people")
	if f.driver:
		free_npc(f.driver)
		people.despawn(f.driver)
	f.car.driver = ""
	f.label.queue_free()
	game.sys("cars").remove(f.car)


## машина, которой сейчас можно махнуть
func _target() -> Dictionary:
	var best := {}
	for f: Dictionary in fleet:
		var far: float = post_at - f.rail.at
		if f.state == "drive" and far >= WAVE[0] and far <= WAVE[1] and (best.is_empty() or far < post_at - best.rail.at):
			best = f
	return best


func mine(pos: Vector3) -> Dictionary:
	if phase != "watch":
		return {}
	if not _stopped.is_empty():
		if _stopped.state == "wait" and is_instance_valid(_stopped.car):
			return {dist = 1.0, at = _stopped.car.global_position, text = work.text_of("e_fine"), call = _fine}
		return {}
	var f := _target()
	if f.is_empty() or flat(pos, post) > POST * 2.0:
		return {}
	return {dist = 1.0, at = f.car.global_position, text = "%s (%d)" % [work.text_of("e_wave"), f.kmh], call = _wave.bind(f)}


func _wave(f: Dictionary) -> void:
	_idle_t = 0.0
	_arms(HERO_WAVES)
	_arm = 1.6
	f.state = "stopping"
	f.time = 0.0
	f.rail.dodges = false
	_stopped = f


func _talk_with(f: Dictionary) -> void:
	var who := str(f.driver)
	if f.kmh > ALLOWED:
		talk([["player", "radar_stop"], [who, "radar_bad_%d" % randi_range(1, 4)]], func() -> void: f.state = "wait")
	else:
		price = maxf(0.4, price - WRONG)
		talk([[who, "radar_ok_%d" % randi_range(1, 2)], ["player", "radar_sorry"]], _let_go)


func _fine() -> void:
	if _stopped.is_empty() or _stopped.state != "wait":
		return
	_stopped.state = "fined"
	_idle_t = 0.0
	fined += 1
	part = float(fined) / NEED
	work.goal("g_radar", fined, NEED)
	talk([["player", "radar_fine"]], _let_go)


func _let_go() -> void:
	if not _stopped.is_empty():
		_stopped.state = "leave"
		_stopped.rail._want_side = 0.0
		_stopped.rail.dodges = true
	_stopped = {}


func lost_car() -> void:
	pass # одной машиной меньше


func end() -> void:
	super()
	_arms({})
	var traffic := game.sys("traffic")
	if traffic:
		traffic.quiet(post, 0.0, 0.0)

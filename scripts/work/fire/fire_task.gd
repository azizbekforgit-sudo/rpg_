extends WorkTask
## Общее для семи задач пожарных: вода, лестница, люди, удержание E, цепочка за героем, хлопки, робот для проверки.

const Water := preload("res://scripts/work/fire/water.gd")
const Ladder := preload("res://scripts/work/fire/ladder.gd")
const Props := preload("res://scripts/game/mission_props.gd")
const Site := preload("res://scripts/work/fire/site.gd")
# ===== что можно крутить =====
const TAKE := 2.5 ## м: подсказка E
const HOLD := 4.0 ## с: удержание E
const STEP_BACK := 1.3 ## м между людьми в цепочке
const FOLLOW := 5.0 ## м/с
const CLAP := 3.0 ## с
const LAND := 60.0 ## м: здесь район уже загружен, вещи и люди встают точно на землю
# ==============================

var water: Node3D
var ladder: Node3D
var time := 0.0 ## с с начала задачи
var chain: Array[int] = [] ## номера жителей, идут за героем
var _trail: Array[Vector3] = [] ## где прошёл герой: по нему идёт цепочка, сквозь двери и повороты
var _hold := 0.0
var _hold_on := false
var _hold_done := Callable()
var _ending_in := -1.0
var _pay := 1.0
var _said := {}
var _loose: Array = [] ## [узел или номер жителя, м над землёй, где мерить землю]: поставлены, пока район не загружен


func truck() -> Car:
	return work.car()


func hero() -> Node3D:
	return game.sys("player")


func make_water() -> void:
	water = Water.new()
	water.game = game
	own(water)


func make_ladder(target := Vector3.INF) -> void:
	ladder = Ladder.new()
	ladder.game = game
	ladder.work = work
	ladder.car = truck()
	ladder.target = target
	own(ladder)
	if water:
		water.ladder = ladder


static func v3(p: Array) -> Vector3:
	return Vector3(p[0], p[1], p[2])


## человек задачи: стоит, пока не позовут
func put(look: String, pos: Vector3, to := Vector3.INF, opts := {}) -> int:
	var all := {story = true, safe = true, role = "resident"}
	if to != Vector3.INF:
		all.yaw = atan2(pos.x - to.x, pos.z - to.z)
	all.merge(opts, true)
	var id_ := work.person(look, pos, all)
	if id_ == 0:
		return 0
	own_npc(id_)
	var brain := game.sys("brain")
	if brain:
		brain.hold(id_)
	return id_


func npc(id_: int) -> Variant:
	return game.sys("people").get_npc(id_)


## вещь или человек стоит на земле: высоту уточним, когда герой подъедет
## probe: точка рядом, если под самой вещью луч упрётся в её же крышу
func on_ground(what: Variant, above := 0.0, probe := Vector3.INF) -> void:
	_loose.append([what, above, probe])


func _land() -> void:
	if _loose.is_empty() or not data.has("at") or not near(Vector3(data.at[0], 0, data.at[-1]), LAND):
		return
	for l: Array in _loose:
		if l[0] is int:
			var n: Variant = npc(l[0])
			if n != null:
				game.sys("people").place(l[0], work.ground(n.pos), n.yaw)
		elif is_instance_valid(l[0]):
			var node: Node3D = l[0]
			node.global_position.y = work.ground(node.global_position if l[2] == Vector3.INF else l[2]).y + l[1]
	_loose.clear()


## реплика один раз за задачу
func once(who: String, line: String) -> void:
	if not _said.has(line):
		_said[line] = true
		work.say(who, line)


# ---------- ход ----------

func step(dt: float) -> void:
	time += dt
	_land()
	if ladder and not is_instance_valid(ladder.car):
		ladder.car = truck()
	if water:
		water.step(dt)
	_holding(dt)
	_lead()
	if _ending_in >= 0.0:
		_ending_in -= dt
		if _ending_in < 0.0:
			finish(_pay)
		return
	play(dt)


## пишет наследник
func play(_dt: float) -> void:
	pass


## пишет наследник: подсказка у цели
func use(_pos: Vector3) -> Dictionary:
	return {}


func ask(pos: Vector3) -> Dictionary:
	if _ending_in >= 0.0:
		return {}
	var a := use(pos)
	if a.is_empty() and ladder:
		a = ladder.ask(pos)
	return a


func e_at(pos: Vector3, at: Vector3, line: String, call: Callable, wait := false) -> Dictionary:
	var d := pos.distance_to(at)
	return {} if d > TAKE else {dist = d, at = at, text = work.text_of(line), call = (func() -> void: pass) if wait else call, wait = wait}


func buttons() -> Dictionary:
	return water.buttons() if water else {}


func end() -> void:
	if water:
		water.close()
	if ladder:
		ladder.close()
	var things := game.sys("things")
	if things and things.hands and things.hands.held == null:
		things.hands.arms({})


## E держать HOLD секунд. Отпустил: сначала
func hold(done: Callable) -> void:
	_hold_on = true
	_hold = 0.0
	_hold_done = done


func _holding(dt: float) -> void:
	if not _hold_on:
		return
	if not (Game.testing or Input.is_action_pressed("interact")):
		_hold_on = false
		work.goal("hold", 0, int(HOLD))
		return
	_hold += dt
	work.goal("hold", mini(int(_hold) + 1, int(HOLD)), int(HOLD))
	if _hold >= HOLD:
		_hold_on = false
		_hold_done.call()


# ---------- люди за героем ----------

func follow(id_: int) -> void:
	if id_ != 0 and id_ not in chain:
		if chain.is_empty():
			_trail = [hero().global_position]
		chain.append(id_)


func let_go(id_: int, to: Vector3) -> void:
	chain.erase(id_)
	game.sys("people").move_to(id_, [to], 2.0)


func _lead() -> void:
	if chain.is_empty():
		return
	var me := hero().global_position
	if _trail.is_empty() or _trail[-1].distance_to(me) > 0.5:
		_trail.append(me)
		if _trail.size() > 90:
			_trail.pop_front()
	var people := game.sys("people")
	for i in chain.size():
		var n: Variant = npc(chain[i])
		if n == null or n.pos.distance_to(me) < STEP_BACK * (i + 1):
			if n != null and people.moving(chain[i]):
				people.stop(chain[i])
			continue
		var path := _path(n.pos, STEP_BACK * (i + 1))
		if not path.is_empty() and (not people.moving(chain[i]) or n.path[-1].distance_to(path[-1]) > 0.8):
			people.move_to(chain[i], path, FOLLOW)


## по следу героя от ближней к человеку точки, back метров до героя не доходя
func _path(from: Vector3, back: float) -> Array:
	var first := 0
	var best := INF
	for i in _trail.size():
		var d := _trail[i].distance_to(from)
		if d <= best:
			best = d
			first = i
	var last := _trail.size() - 1
	var left := back
	while last > first and left > 0.0:
		left -= _trail[last].distance_to(_trail[last - 1])
		last -= 1
	return _trail.slice(first + 1 if last > first else first, last + 1)


# ---------- конец ----------

## хлопают и через CLAP секунд платят
func thanks(people_: Array, k := 1.0) -> void:
	_pay = k
	part = 1.0
	_ending_in = CLAP
	stage("thanks", 20.0)
	work.aim(null)
	for id_: int in people_:
		if npc(id_) != null:
			game.sys("people").face(id_, hero().global_position)
			game.sys("people").play(id_, "clap")
	var sounds := game.sys("sounds")
	var clap := Site.wav("clap")
	if sounds and clap and not people_.is_empty():
		sounds._shot(clap, hero().global_position, 30.0, 0.9, &"World", 1.0)


## проверка без окна: дошёл до цели, потушил, нажал
func bot(_action: String) -> void:
	var player := hero()
	var burning: Array = water.alive() if water else []
	if not burning.is_empty():
		player.global_position = burning[0].at + Vector3(0, 0, 3.0)
		water.soak(burning[0], 40.0)
		return
	var to: Variant = work.goal_at()
	if to == null or _hold_on:
		return
	player.global_position = to
	var a := ask(to)
	if not a.is_empty() and not a.get("wait", false):
		a.call.call()

extends WorkTask
## Общее для семи задач пожарных: вода, лестница, люди, удержание E, цепочка за героем, хлопки, робот для проверки.

const Water := preload("res://scripts/work/fire/water.gd")
const Ladder := preload("res://scripts/work/fire/ladder.gd")
const Props := preload("res://scripts/game/mission_props.gd")
const Words := preload("res://scripts/game/words.gd")
const Site := preload("res://scripts/work/fire/site.gd")
# ===== что можно крутить =====
const TAKE := 2.5 ## м: подсказка E
const HOLD := 4.0 ## с: удержание E
const STEP_BACK := 1.3 ## м между людьми в цепочке
const FOLLOW := 5.0 ## м/с
const CLAP := 3.0 ## с
const TRUCK := Vector2(3.6, 10.0) ## м: синий прямоугольник, машина 2,7 на 8,9
const ARRIVE := 45.0 ## м: отсюда уже показываем, куда ставить машину
const DOUSE := 3.0 ## м от огня до круга: огнетушитель достаёт, а не жжёт
# ==============================

var water: Node3D
var ladder: Node3D
var time := 0.0 ## с с начала задачи
var act := "" ## шаг задачи: имя короче строки на экране
var chain: Array[int] = [] ## номера жителей, идут за героем
var _trail: Array[Vector3] = [] ## где прошёл герой: по нему идёт цепочка, сквозь двери и повороты
var _hold := 0.0
var _hold_on := false
var _hold_done := Callable()
var _hold_from := Vector3.ZERO ## где герой начал держать: отошёл, сначала
var _ending_in := -1.0
var _pay := 1.0
var _said := {}
var _high_up: Array[int] = [] ## стоят в кабине колеса: их на землю не ставим
var _spot_for := {} ## огонь, для которого стоит круг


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


## реплика один раз за задачу
func once(who: String, line: String) -> void:
	if not _said.has(line):
		_said[line] = true
		work.say(who, line)


# ---------- ход ----------

func step(dt: float) -> void:
	time += dt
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
	if a.is_empty() and ladder and act in ["climb", "leave"]:
		a = ladder.ask(pos, act == "leave")
	return a


func e_at(pos: Vector3, at: Vector3, line: String, call: Callable, wait := false, r := TAKE) -> Dictionary:
	var d := pos.distance_to(at)
	return {} if d > r else {dist = d, at = at, text = work.text_of(line), call = (func() -> void: pass) if wait else call, wait = wait}


## шаг i: act для кода, key для экрана
func go(act_: String, i: int, key: String, limit := 180.0) -> void:
	act = act_
	_spot_for = {}
	step_to(i, key, limit)
	_keys()


## счётчик в строке шага: «3 из 3 · Туши из пушки: 1 из 2»
func count(key: String, n: int, of: int) -> void:
	work.goal(key, n, of)
	_keys()


## {water} в строке это ЛКМ или кнопка «ВОДА»
func _keys() -> void:
	var touch := game.sys("touch")
	work.line_goal[0] = Words.keys(str(work.line_goal[0]), touch != null and touch.on)


# ---------- машина и лестница: одинаково во всех задачах ----------

func park_at() -> Vector3:
	return spot([data.park[0], data.park[1]])


## шаг «поставь машину»: синий прямоугольник, любым концом
func go_park(i: int, key := "park") -> void:
	go("park", i, key, 240.0)
	park_zone(park_at(), deg_to_rad(float(data.park[2])), TRUCK, true)


## едем: цель это место машины. true: приехали, пора ставить
func arrived() -> bool:
	if not near(park_at(), ARRIVE):
		return false
	_free_people()
	return true


## район загружен: кто оказался в стене или на заборе, встаёт рядом на свободное место
func _free_people() -> void:
	for id_: int in _npcs:
		var n: Variant = npc(id_)
		if n == null or n.seat >= 0 or not near(n.pos, LOADED) or reach(n.pos) or id_ in _high_up:
			continue
		for r: float in [1.0, 2.0, 3.0]:
			for i in 8:
				var p := floor_at(n.pos + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 8.0) * r)
				if reach(p) and absf(p.y - n.pos.y) < 1.5 and _sees(p, n.pos + Vector3.UP): # не за стену
					game.sys("people").place(id_, p, n.yaw)
					break
			if reach(n.pos):
				break


## шаг «поднимись»: круг у заднего борта
func go_ladder(i: int, key: String, limit := 180.0) -> void:
	go("climb", i, key, limit)
	walk_zone(ladder.foot())


## машину увезли от места, пока лестница не нужна: true, снова ставим
func strayed() -> bool:
	return ladder.phase == "" and (not ladder.ready_car() or not ladder.reaches())


## круг в DOUSE м от огня, куда можно встать; ближний к герою. Огонь потух: круг у следующего
func go_near_fire(f: Dictionary) -> void:
	if f.is_empty() or is_same(_spot_for, f):
		return
	_spot_for = f
	var me := hero().global_position
	var best := Vector3.INF
	for i in 16:
		var p: Vector3 = f.at + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 16.0) * DOUSE
		p = floor_at(Vector3(p.x, me.y if absf(me.y - f.at.y) < 3.0 else f.at.y, p.z))
		if reach(p) and _sees(p, f.at) and (best == Vector3.INF or p.distance_to(me) < best.distance_to(me)):
			best = p
	walk_zone(best if best != Vector3.INF else f.at)


## между героем в точке и огнём нет стены
func _sees(p: Vector3, at: Vector3) -> bool:
	var cars := game.sys("cars") as Node3D
	if cars == null or not cars.is_inside_tree():
		return true
	var from := p + Vector3.UP * 1.3
	return cars.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, at.move_toward(from, 0.8), Layers.CITY)).is_empty()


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
	_hold_from = hero().global_position
	_hold_done = done


func _holding(dt: float) -> void:
	if not _hold_on:
		return
	if not (Game.testing or Input.is_action_pressed("interact")) or hero().seated() or not near(_hold_from, 1.0):
		_hold_on = false
		return
	_hold += dt
	ring(_hold / HOLD)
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
		if _trail.size() > 160:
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
	act = "thanks"
	stage("thanks", 20.0)
	no_zone()
	work.aim(null)
	if ladder:
		ladder.fold()
	for id_: int in people_:
		if npc(id_) != null:
			game.sys("people").face(id_, hero().global_position)
			game.sys("people").play(id_, "clap")
	var sounds := game.sys("sounds")
	var clap := Site.wav("clap")
	if sounds and clap and not people_.is_empty():
		sounds._shot(clap, hero().global_position, 30.0, 0.9, &"World", 1.0)


## только для быстрых проверок логики без города (tests/test_fire_tasks.gd). Можно ли дойти и нажать, проверяет tools/play_bot.gd
func bot(_action: String) -> void:
	var player := hero()
	if ladder and ladder.phase != "" and not ladder.top():
		ladder._physics_process(0.1)
		return
	if ground_zone.get("kind") == "park" and truck():
		truck().global_transform = Transform3D(Basis(Vector3.UP, ground_zone.yaw), ground_zone.pos + Vector3.UP * truck().height)
		return
	var burning: Array = water.alive() if water else []
	if not burning.is_empty() and act not in ["drive", "climb"]:
		water.soak(burning[0], 40.0)
		return
	var to: Variant = work.goal_at()
	if to == null or _hold_on:
		return
	if ladder == null or not ladder.top():
		player.global_position = to
	var a := ask(player.global_position)
	if not a.is_empty() and not a.get("wait", false):
		a.call.call()

class_name PoliceTask
extends WorkTask
## Общее для задач полицейского: задержание (arrest.gd), беглец пешком, путь «в машину, на участок, дежурному», бот для тестов.
## Наследник ставит людей и зовёт to_station() или backup().

const Arrest := preload("res://scripts/work/police/arrest.gd")
const S := U.STUD
# ===== что можно крутить =====
const RUN := 6.6 ## м/с: беглец; герой бегом 7,1
const TIRED := 2.6 ## м/с: устал
const GRAB := 2.2 ## м: догнал, E
const RUN_FAR := [60.0, 100.0] ## м до усталости
const CAR_NEAR := 90.0 ## м: служебная дальше, значит увозит фургон
const AWAY := 60.0 ## м до места: ближе можно и пешком, за руль не зовём
const DRIVE_LIMIT := 420.0 ## с на дорогу до участка
# ==============================

var arrest: PoliceArrest
var phase := "" ## до задержания у каждого своё, потом: cuffs, car, drive, unload, desk, van
var gentle := true ## за побои платят половину; в драке с грабителями нет
var price := 1.0 ## доля платы: побои, наезды
var runner := {} ## {id, left, node, rest, time}
var done_line := ""
var cuff_at := 3 ## номер шага «надень наручники»
var car_at := 4 ## номер шага «веди к машине»; дальше: на участок, вывести, к стойке
var _ride := {} ## шаг «езжай»: {i, key, at, draw}
var _shown := "" ## что уже показано на земле
var _talk: Array = [] ## [[кто, строка]] подряд
var _talk_left := 0.0
var _talk_end := Callable()


## первой строкой в begin() наследника
func setup() -> void:
	arrest = Arrest.new()
	own(arrest)
	arrest.setup(self)
	arrest.cuffed.connect(_on_cuffed)
	arrest.seated.connect(_on_seated)
	arrest.delivered.connect(_on_delivered)
	arrest.all_taken.connect(_on_taken)


func step(dt: float) -> void:
	_step_talk(dt)
	if not runner.is_empty():
		_step_runner(dt)
	act(dt)
	if over:
		return
	arrest.step(dt)
	_follow()
	if over:
		return
	_seat_first()
	_lock_car()


## шаг наследника
func act(_dt: float) -> void:
	pass


func end() -> void:
	if arrest:
		if arrest.home and work.car():
			work.car().set_meta("story_locked", null)
		arrest.close()


func ask(pos: Vector3) -> Dictionary:
	var a := arrest.ask(pos)
	if a.is_empty() and not runner.is_empty():
		var n: Variant = npc(runner.id)
		if n != null and flat(n.pos, pos) < GRAB:
			return {dist = 0.5, at = n.pos, text = work.text_of("e_grab"), call = grab}
	return a if not a.is_empty() else mine(pos)


## подсказка наследника
func mine(_pos: Vector3) -> Dictionary:
	return {}


# ---------- помощники ----------

func npc(id_: int) -> Variant:
	var people := game.sys("people")
	return people.get_npc(id_) if people else null


static func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func hero() -> Vector3:
	return game.focus().global_position


## точка участка из place.json
func station(n: String) -> Vector3:
	var site: Node = work.worlds.get("police")
	if site:
		return site.spot(n)
	var p: Array = _place().get(n, [0, 0, 6])
	return work.at("police", p)


static var _points := {}


static func _place() -> Dictionary:
	if _points.is_empty():
		var got: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/work/police/place.json"))
		_points = got.points if got is Dictionary else {door = [0, 0, 6]}
	return _points


## правая полоса дороги рядом с точкой: {pos, yaw}, {} дороги нет. Районы ещё не загружены, поэтому по графу
static func curb(at: Vector3) -> Dictionary:
	var g := PoliceRail.G
	var link: Dictionary = g.nearest_link(at / S)
	var best := {}
	if link.is_empty():
		return best
	for dir: int in [1, -1]:
		var lanes: int = g.lane_count(link.link, dir)
		if lanes == 0:
			continue
		var lane: Array = g.lane_point(link.link, dir * lanes, clampf(link.t if dir > 0 else 1.0 - link.t, 0.05, 0.95))
		var pos: Vector3 = lane[0] * S
		if best.is_empty() or flat(pos, at) < flat(best.pos, at):
			best = {pos = pos, yaw = atan2(-lane[1].x, -lane[1].z)}
	return best


## шаг и место на земле. pos: точка (жёлтый круг) или машина (метка едет за ней); bare: только метка, без круга.
## Зови хоть каждый кадр: новое рисуется, когда сменился шаг или цель сдвинулась на метр
func guide(i: int, key: String, pos: Variant, limit := 180.0, bare := false) -> void:
	if step_no != i or step_key != key:
		step_to(i, key, limit)
		_shown = ""
	var now: String = str(pos.get_instance_id()) if pos is Object else str((pos as Vector3).snappedf(1.0))
	if now == _shown:
		return
	_shown = now
	if pos is Vector3 and not bare:
		walk_zone(pos)
	else:
		no_zone()
		work.aim(pos)


## шаг «поставь машину у дороги рядом с точкой»
func drive_to(i: int, key: String, at: Vector3, limit := 420.0) -> void:
	drive_step(i, key, at, limit, func() -> void:
		var road := curb(at)
		if road.is_empty():
			walk_zone(at)
		else:
			park_zone(road.pos, road.yaw, _room(), true))


## шаг за рулём; draw рисует место для машины
func drive_step(i: int, key: String, at: Vector3, limit: float, draw: Callable) -> void:
	step_to(i, key, limit)
	_shown = ""
	_ride = {i = i, key = key, at = at, limit = limit, draw = draw}
	draw.call()


## пешком далеко от места: сначала круг у двери служебной, сел: снова место для машины
func _seat_first() -> void:
	if _ride.is_empty():
		return
	if step_no != _ride.i or step_key not in [_ride.key, "g_sit"]: # шаг уже другой
		_ride = {}
		return
	var car := work.car()
	var enter := game.sys("enter")
	var away: bool = car != null and not game.sys("player").seated() and not (enter and enter.busy()) and flat(hero(), _ride.at) > AWAY and flat(car.global_position, _ride.at) > AWAY
	if away: # машину сдвинули: круг за ней
		guide(_ride.i, "g_sit", by_door(car, true), _ride.limit)
	elif step_key == "g_sit":
		drive_step(_ride.i, _ride.key, _ride.at, _ride.limit, _ride.draw)


## с задержанным у участка: за руль не сесть и обратно не посадить, веди к стойке
func _lock_car() -> void:
	var car := work.car()
	if car == null:
		return
	var on := phase == "desk" and arrest.led != 0 and flat(hero(), station("steps")) < Arrest.STATION + 8.0
	if on != arrest.home:
		arrest.home = on
		if on:
			car.set_meta("story_locked", true)
		else:
			car.set_meta("story_locked", null)


func _room() -> Vector2:
	var car := work.car()
	return Vector2(maxf(3.4, car.half.x * 2.0 + 1.2), car.half.z * 2.0 + 2.4) if car else Vector2(3.4, 8.0)


## поставил машину в прямоугольник или пришёл пешком
func arrived(at: Vector3, r: float) -> bool:
	return parked() or not game.sys("player").seated() and (near(at, r) or ground_zone.has("pos") and near(ground_zone.pos, 4.0))


## где встать у задней двери (front: у водительской): слева, а если там стена, справа
func by_door(car: Car, front := false) -> Vector3:
	var back: float = car.seats[car.driver_seat()].pos.z if front else 0.0
	for s: Dictionary in ([] if front else car.seats):
		back = maxf(back, s.pos.z)
	var out := Vector3.ZERO
	for side: float in [1.0, -1.0]: # последней остаётся левая
		var p := car.to_global(Vector3(side * (car.half.x + 0.9), -car.height, back))
		if side < 0.0 and out != Vector3.ZERO and not reach(p):
			break
		out = p
	return out


## человек задачи: стоит, драк и машин не боится
func actor(look: String, at: Vector3, opts := {}) -> int:
	var all := {story = true, safe = true}
	all.merge(opts, true)
	var id_ := own_npc(work.person(look, at, all))
	var brain := game.sys("brain")
	if brain and id_ != 0:
		brain.hold(id_)
	return id_


func restored(id_: int) -> void:
	var brain := game.sys("brain")
	if brain:
		brain.hold(id_)


## модель части с участка: baton, wallet, radar
func part_mesh(n: String) -> MeshInstance3D:
	var site: Node = work.worlds.get("police")
	return site.part(n) if site else null


## реплики подряд: [["boss", "x"], [str(id), "y"]], потом then
func talk(rows: Array, then := Callable()) -> void:
	_talk = rows.duplicate()
	_talk_left = 0.0
	_talk_end = then


func talking() -> bool:
	return not _talk.is_empty() or _talk_left > 0.0


func _step_talk(dt: float) -> void:
	if _talk_left > 0.0:
		_talk_left -= dt
	if _talk_left > 0.0:
		return
	if not _talk.is_empty():
		var row: Array = _talk.pop_front()
		_talk_left = work.say(row[0], row[1]) + 0.25
	elif _talk_end.is_valid():
		var f := _talk_end
		_talk_end = Callable()
		f.call()


# ---------- беглец пешком ----------

## бежит от героя по тротуарам, устаёт через 60–100 м и сдаётся
func run_away(id_: int, far := 0.0) -> void:
	var n: Variant = npc(id_)
	if n == null:
		return
	n.anim = ""
	n.look = null
	FootGraph.ensure()
	runner = {id = id_, left = far if far > 0.0 else randf_range(RUN_FAR[0], RUN_FAR[1]), to = null, node = FootGraph.nearest(n.pos), last = 0, time = 0.0}
	arrest.yields(id_, false)


func _step_runner(dt: float) -> void:
	var r := runner
	var n: Variant = npc(r.id)
	if n == null:
		return
	r.time += dt
	if n.hp <= 0 or n.state == "Down": # уложил: остаётся подойти
		runner = {}
		caught(r.id, true)
		return
	if n.state == "Fall":
		return
	if r.to == null or flat(n.pos, r.to) < 0.4:
		var next := _next_node(r.node, r.last)
		if next == 0: # бежать некуда
			_give_up(r.id)
			return
		r.last = r.node
		r.node = next
		r.to = FootGraph.pos[next]
	var pace: float = lerpf(TIRED, RUN, clampf(r.left / 18.0, 0.0, 1.0))
	arrest._go(n, r.to, pace, dt)
	r.left -= pace * dt
	if r.left <= 0.0 or r.time > 45.0:
		_give_up(r.id)


## сосед подальше от героя; назад только если больше некуда
func _next_node(node: int, last: int) -> int:
	var me := hero()
	var best := 0
	var score := -INF
	for nb: int in FootGraph.neighbors(node):
		var way := (FootGraph.pos[nb] - FootGraph.pos[node]).normalized()
		var away := (FootGraph.pos[node] - me).normalized()
		var k := way.dot(away) - (3.0 if nb == last else 0.0) - (0.6 if FootGraph.neighbors(nb).size() < 2 else 0.0)
		if FootGraph.is_crossing(FootGraph.link_between(node, nb)):
			k -= 0.4
		if k > score:
			best = nb
			score = k
	return best


func _give_up(id_: int) -> void:
	runner = {}
	surrender(id_)
	caught(id_, false)


## поднял руки и ждёт
func surrender(id_: int) -> void:
	var people := game.sys("people")
	people.stop(id_)
	people.face(id_, hero())
	arrest.yields(id_)


## догнал и схватил
func grab() -> void:
	if runner.is_empty():
		return
	var id_: int = runner.id
	runner = {}
	surrender(id_)
	caught(id_, false)
	arrest._cuff(id_)


## беглец больше не бежит. beaten: герой уложил его ударом
func caught(_id: int, _beaten: bool) -> void:
	phase = "caught"


# ---------- в машину, на участок, дежурному ----------

func _on_cuffed(id_: int) -> void:
	if gentle and arrest.hurt.get(id_, false):
		price = minf(price, 0.5) # избил: половина
	if arrest.held.size() > 1:
		if arrest.all_cuffed():
			backup()
		return
	to_station()


func to_station() -> void:
	var car := work.car()
	if car == null or car.health <= 0.0 or flat(car.global_position, arrest._middle()) > CAR_NEAR:
		backup()
		return
	phase = "car"
	work.radio("to_station")


func backup() -> void:
	phase = "van"
	step_to(steps_of, "st_van", 90.0)
	_shown = ""
	work.aim(null)
	work.radio("backup")
	arrest.call_van()


func _on_seated(_id: int) -> void:
	phase = "drive"
	part = 0.6


func _on_delivered(_id: int) -> void:
	phase = "done"
	finish(price, "")


func _on_taken() -> void:
	phase = "done"
	finish(price, "")


## шаг и место на земле следуют за тем, где сейчас задержанный
func _follow() -> void:
	if over or arrest.held.is_empty():
		return
	var id_: int = arrest.held.keys()[0]
	var n: Variant = npc(id_)
	if n == null:
		return
	var now := arrest.state(id_)
	match phase:
		"caught":
			if now == "free":
				guide(cuff_at, "g_cuff", n.pos, 150.0)
		"car":
			var car := work.car()
			if now == "seated":
				phase = "drive"
			elif now in ["led", "stand"] and flat(n.pos, station("steps")) < Arrest.STATION: # поймал у самого участка
				phase = "desk"
			elif car == null or now == "stand" and car.global_position.distance_to(n.pos) > CAR_NEAR:
				backup()
			elif now == "led":
				guide(car_at, "g_to_car", by_door(car), 150.0)
			elif now == "stand":
				guide(car_at, "g_take", n.pos)
		"drive":
			if now in ["stand", "led"]:
				var home := flat(n.pos, station("steps")) < Arrest.STATION + 8.0
				phase = "desk" if home else "car"
				if home:
					part = 0.8
			elif now == "seated" and is_instance_valid(n.ride):
				bring(n.ride, car_at + 1, "g_station", _to_yard)
		"desk":
			if now == "led":
				guide(car_at + 3, "g_desk", station("hall"), 150.0)
			elif now == "stand":
				guide(car_at + 3, "g_take", n.pos)
			elif now in ["boarding", "seated"]: # посадил обратно
				phase = "drive"


## довезти до участка и там вывести из машины. there: рисует, куда ставить машину
func bring(car: Car, i: int, key: String, there: Callable) -> void:
	var home := flat(car.global_position, station("steps")) < Arrest.STATION - 1.0
	if home and step_key != "e_out" and (parked() or not game.sys("player").seated()):
		guide(i + 1, "e_out", by_door(car), 120.0)
	elif (step_key not in [key, "g_sit"] or step_no != i) and not (home and step_key == "e_out"):
		there.call()


func _to_yard() -> void:
	var at := station("park")
	drive_step(car_at + 1, "g_station", at, DRIVE_LIMIT, func() -> void: park_zone(at, work.place("police").basis.get_euler().y + PI / 2.0, _room(), true))


# ---------- бот ----------

## «дошёл»: к цели, «нажал»: E, «победил»: закончить драку или погоню
func bot(action: String) -> void:
	var player: Node3D = game.sys("player")
	match action:
		"дошёл":
			var to: Variant = bot_goal()
			if to != null:
				player.teleport(to + Vector3(0.9, 0, 0.3), player.yaw)
				var car := work.car()
				if phase == "drive" and car:
					car.place(Transform3D(car.basis, station("park") + Vector3(0, car.height, 0)))
					player.teleport(car.global_position + car.global_basis.x * (car.half.x + 0.9) + car.global_basis.z * 0.6, 0.0)
				elif phase == "car" and car and arrest.led != 0:
					player.teleport(car.global_position + car.global_basis.x * (car.half.x + 0.9) + car.global_basis.z * 0.6, 0.0)
		"нажал":
			var a := ask(player.global_position)
			if not a.is_empty():
				a.call.call()
		"победил":
			win()


func bot_goal() -> Variant:
	if not runner.is_empty() and npc(runner.id) != null:
		return npc(runner.id).pos
	for id_: int in arrest.held:
		if arrest.can_cuff(id_) or arrest.state(id_) == "stand":
			return npc(id_).pos
	return work.goal_at()


## наследник: бот побеждает
func win() -> void:
	pass

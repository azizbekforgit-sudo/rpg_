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
const DRIVE_LIMIT := 420.0 ## с на дорогу до участка
# ==============================

var arrest: PoliceArrest
var phase := "" ## до задержания у каждого своё, потом: cuffs, car, drive, unload, desk, van
var gentle := true ## за побои платят половину; в драке с грабителями нет
var price := 1.0 ## доля платы: побои, наезды
var runner := {} ## {id, left, node, rest, time}
var done_line := ""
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


## шаг наследника
func act(_dt: float) -> void:
	pass


func end() -> void:
	if arrest:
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
	stage("cuffs", 120.0)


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
	stage("car", 150.0)
	work.radio("to_station")


func backup() -> void:
	phase = "van"
	stage("van", 90.0)
	work.radio("backup")
	arrest.call_van()


func _on_seated(_id: int) -> void:
	phase = "drive"
	part = 0.6
	stage("drive", DRIVE_LIMIT)
	work.aim(station("drop"), "g_station")


func _on_delivered(_id: int) -> void:
	phase = "done"
	finish(price, "")


func _on_taken() -> void:
	phase = "done"
	finish(price, "")


## метка и строка задачи следуют за тем, где сейчас задержанный
func _follow() -> void:
	if over or arrest.held.is_empty():
		return
	var id_: int = arrest.held.keys()[0]
	match phase:
		"car":
			var car := work.car()
			if car == null or arrest.state(id_) == "stand" and car.global_position.distance_to(npc(id_).pos) > CAR_NEAR:
				backup()
			elif arrest.led != 0:
				_aim(car, "g_to_car")
			elif arrest.state(id_) == "stand":
				_aim(npc(id_).pos, "g_take")
		"drive":
			if arrest.state(id_) in ["stand", "led"]:
				var home := flat(npc(id_).pos, station("steps")) < Arrest.STATION + 8.0
				phase = "desk" if home else "car"
				if home:
					part = 0.8
					stage("desk", 150.0)
		"desk":
			if arrest.led != 0:
				_aim(station("desk"), "g_desk")
			elif arrest.state(id_) == "stand":
				_aim(npc(id_).pos, "g_take")
			elif arrest.state(id_) in ["boarding", "seated"]: # посадил обратно
				phase = "drive"
				work.aim(station("drop"), "g_station")


var _aimed := ""


## не чаще, чем сменилась цель: дальность цели считается от этой минуты
func _aim(pos: Variant, line: String) -> void:
	var key := line + (str(pos.get_instance_id()) if pos is Object else str((pos as Vector3).snappedf(1.0)))
	if key != _aimed:
		_aimed = key
		work.aim(pos, line)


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
					car.place(Transform3D(car.basis, station("drop") + Vector3(0, car.height, 0)))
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

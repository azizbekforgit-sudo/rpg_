extends "res://scripts/work/fire/fire_task.gd"
## Горит class5 на первом этаже школы, люди в соседнем class4. Пять шагов: доехать, поставить машину и потушить окна пушкой,
## зайти через главный вход и потушить класс, вывести людей, довести до двора. Ночью в школе один сторож.
## Все точки из SchoolStd: в fire.json только имя школы и место машины.

# ===== что можно крутить =====
const FAST := 300.0 ## с у школы без вычета
const MINUS := 0.12 ## доли платы за каждую минуту дольше
const LEAST := 0.4
const DAY := [7.0, 19.0]
const SAFE := 4.0 ## м до точки сбора
const LATE := 45.0 ## с во дворе: отставшего подводим
# ==============================

var _school := {}
var _yard := Vector3.ZERO
var _group: Array[int] = []
var _saved: Array[int] = []
var _spent := 0.0
var _here := 0.0 ## с герой во дворе
var _smoke: CPUParticles3D
var _route: Array[Vector3] = [] ## через какие двери идти: круг переходит на следующую сам


func room(name_: String) -> Dictionary:
	return SchoolStd.room(_school.kind, 1, name_)


func p(local: Vector3) -> Vector3:
	return SchoolStd.point(_school, local)


func begin() -> void:
	_school = SchoolStd.find(str(data.get("school", "")))
	if _school.is_empty():
		push_error("[fire] нет школы " + str(data.get("school", "")))
		fail("car_lost")
		return
	make_water()
	var hot := room("class5")
	var c: Vector3 = hot.center
	var side := signf(c.z)
	for x: float in SchoolStd.WINDOWS.slice(1): # два дальних от коридорной двери окна
		water.add(p(Vector3(c.x + x, c.y + 1.5, side * (SchoolStd.ZF + 0.3))), true, 0.5)
	water.add(p(c + Vector3(0.6, 0.4, side * 1.4)), false, 0.34)
	water.add(p(c + Vector3(3.0, 0.4, side * 0.6)), false, 0.34)
	water.smoke.append([p(c), 5.0])
	_smoke = CarExtras.puffs(Color(0.1, 0.1, 0.11, 0.35), 16, 3.0, 0.5, 0.5, false)
	own(_smoke)
	_smoke.global_position = p(c + Vector3.UP * 1.9)
	_yard = p(room("yard").center)
	_people()
	var traffic := game.sys("traffic")
	if traffic:
		traffic.quiet(park_at(), 40.0, 600.0)
	steps(5)
	go("drive", 1, "school_drive", 480.0)
	work.aim(park_at())


## учительница у двери class4, дети за ней вдоль доски
func _people() -> void:
	var hour: float = game.sys("people").hour()
	var night := hour < DAY[0] or hour >= DAY[1]
	var door: Vector3 = room("class4").door
	var side := signf(door.z)
	var looks := ["man_60"] if night else ["woman_40", "boy", "girl", "boy", "girl"]
	for i in looks.size():
		var at := door + (Vector3(0.2, 0, side * 1.5) if i == 0 else Vector3(-0.4 + 0.7 * (i % 2), 0, side * (2.0 + i * 0.55)))
		var n := put(looks[i], p(at), p(door))
		_group.append(n)
		on_ground(n)
		if i > 0 and n != 0:
			game.sys("people").set_state(n, "Cower")


func play(dt: float) -> void:
	if act not in ["drive", "park"] and not hiding:
		_spent += dt
	var windows: Array = water.alive(true)
	var rooms: Array = water.alive(false)
	if rooms.is_empty():
		water.smoke.clear()
		_smoke.emitting = false
	part = clampf((4.0 - windows.size() - rooms.size()) / 4.0 * 0.6 + (0.3 if act == "lead" else 0.0), 0.0, 1.0)
	_walk_on()
	match act:
		"drive":
			if arrived():
				if _group.size() > 1:
					once("teacher", "school_window")
				go_park(2, "school_park")
		"park":
			if parked() or windows.is_empty():
				go("windows", 2, "school_cannon", 240.0)
		"windows":
			if windows.is_empty():
				work.radio("school_in")
				go("rooms", 3, "school_inside", 300.0)
				var class5: Vector3 = room("class5").door
				var way := [room("porch").center, room("hall").center * Vector3(1, 1, 0.55), Vector3(class5.x, class5.y, 0.0), class5 + Vector3(0, 0, signf(class5.z) * 0.9)]
				if _school.front > 1: # забор: сначала ворота
					way.push_front(Vector3(0, 0, SchoolStd.FENCE_Z))
				_go_through(way)
			else:
				work.aim(Water.nearest(windows, game.focus().global_position).at)
				count("school_cannon", 2 - windows.size(), 2)
		"rooms":
			count("school_inside", 2 - rooms.size(), 2)
			if rooms.is_empty():
				go("people", 4, "school_people", 240.0)
				var class5: Vector3 = room("class5").door
				var class4: Vector3 = room("class4").door
				_go_through([Vector3(class5.x, class5.y, 0.0), Vector3(class4.x, class4.y, 0.0), class4 + Vector3(0.2, 0, signf(class4.z) * 0.9)])
			elif _route.is_empty():
				go_near_fire(Water.nearest(rooms, hero().global_position))
		"lead":
			_deliver(dt)


## круг у ближних дверей пути; прошёл дверь, круг у следующей. Последняя точка остаётся
func _go_through(points: Array) -> void:
	_route.assign(points.map(p))
	walk_zone(_route[0], 1.2)


func _walk_on() -> void:
	if _route.is_empty():
		return
	var me := hero().global_position
	if hero().seated():
		return
	for i in range(_route.size() - 1, -1, -1): # срезал угол: дальние точки тоже считаются
		var q := _route[i]
		if absf(me.y - q.y) < 1.2 and Vector2(me.x - q.x, me.z - q.z).length() < 1.2:
			_route = _route.slice(i + 1)
			if not _route.is_empty():
				walk_zone(_route[0], 1.2)
			return


func use(pos: Vector3) -> Dictionary:
	if act != "people" or npc(_group[0]) == null:
		return {}
	return e_at(pos, npc(_group[0]).pos, "ask_lead", _lead_out)


func _lead_out() -> void:
	for id_ in _group:
		if npc(id_) != null:
			game.sys("people").set_state(id_, "Walk")
			follow(id_)
	work.say(str(_group[0]), "school_go" if _group.size() > 1 else "school_guard")
	go("lead", 5, "school_yard", 240.0)
	var class4: Vector3 = room("class4").door
	var out: Vector3 = room("yard").door
	_go_through([Vector3(class4.x, class4.y, 0.0), Vector3(0, out.y, 0), out + Vector3(0, 0, 1.0), room("yard").center])


func _deliver(dt: float) -> void:
	var people := game.sys("people")
	count("school_yard", _saved.size(), _group.size())
	if not near(_yard, SAFE):
		return
	_here += dt
	for id_ in _group:
		if id_ in _saved:
			continue
		var n: Variant = npc(id_)
		if n == null or n.pos.distance_to(_yard) < SAFE + 2.5:
			_saved.append(id_)
			let_go(id_, floor_at(_yard + _school.xf.basis * Vector3((_saved.size() - 3) * 1.0, 0, -1.2)))
	if _saved.size() == _group.size():
		work.say(str(_group[0]), "school_thanks" if _group.size() > 1 else "school_guard_thanks")
		thanks(_group, maxf(LEAST, 1.0 - MINUS * maxf(0.0, ceilf((_spent - FAST) / 60.0))))
	elif _here > LATE: # отстал и стоит: подводим
		for id_ in _group:
			if id_ not in _saved and npc(id_) != null:
				people.place(id_, floor_at(_yard), 0.0)


func restored(id_: int) -> void:
	if id_ in _group and act in ["rooms", "windows", "park", "drive"] and id_ != _group[0]:
		game.sys("people").set_state(id_, "Cower")

extends "res://scripts/work/fire/fire_task.gd"
## Горит крайний класс школы: два окна тушит пушка, два огня внутри огнетушитель. Из соседнего класса вывести учительницу
## и четверых детей во двор, ночью там один сторож. Точки школы посчитаны в fire.json (tools/work/fire/book.py).

# ===== что можно крутить =====
const FAST := 300.0 ## с у школы без вычета
const MINUS := 0.12 ## доли платы за каждую минуту дольше
const LEAST := 0.4
const DAY := [7.0, 19.0]
const SAFE := 5.0 ## м до точки сбора
# ==============================

var _out: Vector3
var _yard: Vector3
var _group: Array[int] = []
var _saved: Array[int] = []
var _spent := 0.0
var _smoke: CPUParticles3D


func begin() -> void:
	make_water()
	for p: Array in data.windows:
		water.add(v3(p), true, 0.5)
	for p: Array in data.inside:
		water.add(v3(p), false, 0.34)
	water.smoke.append([v3(data.smoke), 6.0])
	_smoke = CarExtras.puffs(Color(0.1, 0.1, 0.11, 0.35), 16, 3.0, 0.5, 0.5, false)
	own(_smoke)
	_smoke.global_position = v3(data.smoke) + Vector3.UP * 1.9
	_out = spot(data.at)
	_yard = spot(data.yard)
	var hour: float = game.sys("people").hour()
	var night := hour < DAY[0] or hour >= DAY[1]
	var looks := ["man_60"] if night else ["woman_40", "boy", "girl", "boy", "girl"]
	for i in looks.size():
		var at := v3(data.people[i])
		var n := put(looks[i], at, v3(data.door))
		_group.append(n)
		if i > 0 and n != 0:
			game.sys("people").set_state(n, "Cower")
	var traffic := game.sys("traffic")
	if traffic:
		traffic.quiet(_out, 40.0, 600.0)
	stage("drive", 480.0)
	work.aim(_out, "school_drive")


func play(dt: float) -> void:
	if stage_name != "drive":
		_spent += dt
	var windows: Array = water.alive(true)
	var rooms: Array = water.alive(false)
	if rooms.is_empty():
		water.smoke.clear()
		_smoke.emitting = false
	part = clampf((4.0 - windows.size() - rooms.size()) / 4.0 * 0.6 + (0.3 if stage_name == "lead" else 0.0), 0.0, 1.0)
	match stage_name:
		"drive":
			if near(_out, 32.0):
				once("teacher", "school_window")
				stage("windows", 240.0)
				work.aim(windows[0].at if not windows.is_empty() else _out, "school_cannon")
		"windows":
			work.goal("school_cannon", 2 - windows.size(), 2)
			if windows.is_empty():
				work.radio("school_in")
				stage("rooms", 300.0)
				work.aim(v3(data.door), "school_inside")
		"rooms":
			work.goal("school_inside", 2 - rooms.size(), 2)
			if not rooms.is_empty() and near(v3(data.door), 14.0):
				work.aim(rooms[0].at)
			if rooms.is_empty():
				stage("people", 240.0)
				work.aim(v3(data.people[0]), "school_people")
		"lead":
			_deliver()


func use(pos: Vector3) -> Dictionary:
	if stage_name not in ["rooms", "people"]:
		return {}
	var hot: bool = not water.alive(false).is_empty()
	return e_at(pos, v3(data.people[0]), "ask_fire_first" if hot else "ask_lead", _lead_out, hot)


func _lead_out() -> void:
	for id_ in _group:
		if npc(id_) != null:
			game.sys("people").set_state(id_, "Walk")
			follow(id_)
	work.say(str(_group[0]), "school_go" if _group.size() > 1 else "school_guard")
	stage("lead", 240.0)
	work.aim(_yard, "school_yard")


func _deliver() -> void:
	var people := game.sys("people")
	work.goal("school_yard", _saved.size(), _group.size())
	if not near(_yard, SAFE):
		return
	for id_ in _group:
		if id_ in _saved:
			continue
		var n: Variant = npc(id_)
		if n == null or n.pos.distance_to(_yard) < SAFE + 2.5 or Game.testing:
			_saved.append(id_)
			let_go(id_, _yard + Vector3((_saved.size() - 3) * 1.0, 0, 1.2))
	if _saved.size() == _group.size():
		work.say(str(_group[0]), "school_thanks" if _group.size() > 1 else "school_guard_thanks")
		thanks(_group, maxf(LEAST, 1.0 - MINUS * maxf(0.0, ceilf((_spent - FAST) / 60.0))))
	elif _time > 45.0: # отстал и стоит: подводим
		for id_ in _group:
			if id_ not in _saved and npc(id_) != null and not people.moving(id_):
				people.place(id_, _yard, 0.0)


func restored(id_: int) -> void:
	if id_ in _group and stage_name in ["rooms", "windows", "drive"] and id_ != _group[0]:
		game.sys("people").set_state(id_, "Cower")

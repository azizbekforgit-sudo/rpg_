extends "res://scripts/work/fire/fire_task.gd"
## Колесо обозрения встало, трое в кабине. Лестницей по одному вниз: человек спускается сразу за героем.

# ===== что можно крутить =====
const LOOKS := ["woman_60", "boy", "man_40"]
const BEHIND := 1.0 ## м по лестнице между героем и спасённым
# ==============================

var _high := Vector3.ZERO
var _low := Vector3.ZERO
var _group: Array[int] = []
var _saved := 0
var _now := 0 ## кого ведём


func begin() -> void:
	_high = v3(data.cabin)
	_low = spot(data.at)
	var out := Vector3(_low.x - _high.x, 0, _low.z - _high.z).normalized()
	for i in LOOKS.size():
		_group.append(put(LOOKS[i], _high + out.cross(Vector3.UP) * (i - 1) * 0.45, _low))
	_high_up.assign(_group)
	make_ladder(_high + Vector3.UP * 0.4)
	steps(3)
	go("drive", 1, "wheel_drive", 540.0)
	work.aim(park_at())


func play(_dt: float) -> void:
	part = _saved / 3.0
	match act:
		"drive":
			if arrived():
				once(str(_group[1]), "wheel_kid")
				go_park(2)
		"park":
			if parked():
				_next()
		"climb":
			if ladder.top():
				go("take", 3, "wheel_climb")
				work.aim(_high)
				count("wheel_climb", _saved, 3)
			elif strayed():
				go_park(2)
		"take":
			if not ladder.top(): # машину увезли, герой снова на земле
				if ladder.ready_car():
					_next()
				else:
					go_park(2)
		"down":
			_bring()


func _next() -> void:
	go_ladder(3, "wheel_climb")
	count("wheel_climb", _saved, 3)


func use(pos: Vector3) -> Dictionary:
	return e_at(pos, _high, "ask_person", _take) if act == "take" else {}


## взял за руку: дальше оба спускаются сами
func _take() -> void:
	_now = _group[_saved]
	_high_up.erase(_now)
	work.say(str(_now), "wheel_%d" % (_saved + 1))
	go("down", 3, "wheel_down")
	count("wheel_down", _saved, 3)
	if _saved == 2:
		ladder.fold()
	ladder.down()


func _bring() -> void:
	var people := game.sys("people")
	if ladder.on: # спускается на шаг выше героя
		var n: Variant = npc(_now)
		if n != null:
			people.place(_now, ladder.at(minf(ladder.s + BEHIND, ladder.length())), hero().yaw)
		return
	people.place(_now, floor_at(hero().global_position + Basis(Vector3.UP, hero().yaw) * Vector3(0.8, 0, 0.3)), hero().yaw)
	people.move_to(_now, [_low + Vector3((_saved - 1) * 1.1, 0, 0)], 2.0)
	_saved += 1
	part = _saved / 3.0
	if _saved == 3:
		work.say(str(_group[0]), "wheel_thanks")
		thanks(_group)
	else:
		_next()

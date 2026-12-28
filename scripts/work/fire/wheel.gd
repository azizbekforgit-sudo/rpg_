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
	make_ladder(_high + Vector3.UP * 0.4)
	stage("drive", 540.0)
	work.aim(_low, "wheel_drive")


func play(_dt: float) -> void:
	part = _saved / 3.0
	match stage_name:
		"drive":
			if near(_low, 30.0):
				once(str(_group[1]), "wheel_kid")
			if near(_high, Ladder.NEAR) and (truck() == null or ladder.reaches()):
				stage("raise", 180.0)
				work.aim(ladder.panel() if truck() else _high, "wheel_raise")
		"raise":
			if ladder.ready_car() and not ladder.up():
				if ladder.want < 1.0:
					work.aim(ladder.panel(), "wheel_raise" if ladder.reaches() else "cat_near")
			else:
				_next()
		"climb":
			if ladder.ready_car() and ladder.want < 1.0:
				stage("raise", 180.0)
		"down":
			_bring()


func _next() -> void:
	stage("climb", 180.0)
	work.aim(_high)
	work.goal("wheel_climb", _saved, 3)


func use(pos: Vector3) -> Dictionary:
	return e_at(pos, _high, "ask_person", _take) if stage_name == "climb" else {}


func _take() -> void:
	_now = _group[_saved]
	work.say(str(_now), "wheel_%d" % (_saved + 1))
	stage("down", 180.0)
	work.aim(_low)
	work.goal("wheel_down", _saved, 3)


func _bring() -> void:
	var people := game.sys("people")
	if ladder.on: # спускается на шаг выше героя
		var n: Variant = npc(_now)
		if n != null:
			people.place(_now, ladder.at(minf(ladder.s + BEHIND, ladder.length())), hero().yaw)
		return
	if hero().global_position.y > _low.y + 2.0:
		return
	var foot: Vector3 = work.ground(hero().global_position)
	people.place(_now, foot + Vector3(0.8, 0, 0), hero().yaw)
	people.move_to(_now, [_low + Vector3((_saved - 1) * 1.1, 0, 0)], 2.0)
	_saved += 1
	part = _saved / 3.0
	if _saved == 3:
		work.say(str(_group[0]), "wheel_thanks")
		thanks(_group)
	else:
		_next()

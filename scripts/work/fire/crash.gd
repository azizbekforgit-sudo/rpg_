extends "res://scripts/work/fire/fire_task.gd"
## Авария: машина дымит, дверь заклинило. Держать E четыре секунды, вынести водителя на 8 м, потушить мотор.

# ===== что можно крутить =====
const AWAY := 8.0 ## м от машины
const BOOM := 55.0 ## с: столько мотор тлеет, потом огонь больше
# ==============================

var _car: Car
var _man := 0
var _carry := false
var _away := Vector3.ZERO
var _spent := 0.0
var _big := false


func begin() -> void:
	make_water()
	var at := spot(data.at)
	_car = game.sys("cars").spawn(str(data.get("kind", "sedan")), at, deg_to_rad(float(data.yaw)))
	_car.set_meta("story_locked", true)
	own_car(_car)
	on_ground(_car, _car.height)
	_car.ask_smoke(2)
	var who: Dictionary = game.sys("life").look_of("man_40")
	_man = game.sys("people").seat(int(who.model), _car, 0)
	own_npc(_man)
	_away = work.ground(at + (_car.global_basis.z if _car.is_inside_tree() else Vector3.BACK) * (AWAY + _car.half.z))
	_away = Vector3(_away.x, at.y, _away.z)
	var traffic := game.sys("traffic")
	if traffic:
		traffic.quiet(at, 30.0, 420.0)
	stage("drive", 480.0)
	work.aim(_car, "crash_drive")


func _door() -> Vector3:
	var p := _car.seat_position(0)
	return p - _car.global_basis.x * 0.9


func _hood() -> Vector3:
	return _car.global_transform * Vector3(0, 0.35, -_car.half.z * 0.75)


func play(dt: float) -> void:
	if not is_instance_valid(_car):
		return
	if stage_name != "drive":
		_spent += dt
	if _spent > BOOM and not _big:
		_big = true
		if stage_name != "engine" and stage_name != "thanks":
			water.add(_hood(), true, 0.4)
			work.radio("crash_burn")
	match stage_name:
		"drive":
			if near(_car.global_position, 14.0):
				once(str(_man), "crash_help")
				stage("door", 240.0)
				work.aim(_door(), "crash_door")
		"carry":
			_hold_man()
			if hero().global_position.distance_to(_car.global_position) >= AWAY and near(_away, 4.0):
				_lay()
		"engine":
			if water.alive().is_empty():
				_car.ask_smoke(0)
				if npc(_man) != null:
					game.sys("people").set_state(_man, "Walk")
				work.say(str(_man), "crash_thanks")
				thanks([], 0.85 if _big else 1.0)


func use(pos: Vector3) -> Dictionary:
	if stage_name != "door" or _hold_on or not is_instance_valid(_car):
		return {}
	return e_at(pos, _door(), "ask_door", func() -> void: hold(_open))


func _open() -> void:
	_car.door("FL", true)
	part = 0.4
	var people := game.sys("people")
	people.unseat(_man, _door())
	_car.driver = ""
	if npc(_man) != null:
		npc(_man).keep = true
	people.set_state(_man, "Down")
	_carry = true
	var things := game.sys("things")
	if things and things.hands:
		things.hands.arms(things.hands.CARRY)
	once("player", "crash_hold")
	stage("carry", 120.0)
	work.aim(_away, "crash_carry")


## водитель на руках: лежит перед героем на высоте груди
func _hold_man() -> void:
	var player := hero()
	var turn := Basis(Vector3.UP, player.yaw)
	var people := game.sys("people")
	people.place(_man, player.global_position + turn * Vector3(0.75, 0.85, -0.5), player.yaw + PI / 2)
	people.set_state(_man, "Down")


func _lay() -> void:
	_carry = false
	part = 0.7
	var things := game.sys("things")
	if things and things.hands:
		things.hands.arms({})
	game.sys("people").place(_man, work.ground(hero().global_position + Basis(Vector3.UP, hero().yaw) * Vector3(0, 0, -0.9)), hero().yaw + PI / 2)
	game.sys("people").set_state(_man, "Down")
	if water.alive().is_empty():
		water.add(_hood(), true, 0.4)
	stage("engine", 200.0)
	work.aim(_hood(), "crash_engine")


func restored(id_: int) -> void:
	if id_ != _man:
		return
	if stage_name in ["drive", "door"] and is_instance_valid(_car):
		game.sys("people").ride(_man, _car, 0)
	else:
		game.sys("people").set_state(_man, "Down")

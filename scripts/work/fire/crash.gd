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
var _put_down := false ## сел в машину с водителем на руках: тот ждёт на земле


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
	steps(5)
	go("drive", 1, "crash_drive", 480.0)
	work.aim(park_at())


func _door() -> Vector3:
	var p := _car.seat_position(0)
	return p - _car.global_basis.x * 0.9


func _hood() -> Vector3:
	return _car.global_transform * Vector3(0, 0.35, -_car.half.z * 0.75)


func play(dt: float) -> void:
	if not is_instance_valid(_car):
		return
	if act not in ["drive", "park"] and not hiding:
		_spent += dt
	if _spent > BOOM and not _big:
		_big = true
		if act not in ["engine", "thanks"]:
			water.add(_hood(), true, 0.4)
			work.radio("crash_burn")
	match act:
		"drive":
			if arrived():
				once(str(_man), "crash_help")
				go_park(2)
		"park":
			if parked():
				_car.halt() # стоит как вкопанная: дверь не уедет от круга
				go("door", 3, "crash_door", 240.0)
				walk_zone(_door())
		"door":
			var gone: Vector3 = _door() - ground_zone.pos
			if Vector2(gone.x, gone.z).length() > 0.7: # машину всё-таки толкнули: круг за дверью
				walk_zone(_door())
		"carry":
			if not _hold_man():
				return
			if hero().global_position.distance_to(_car.global_position) >= AWAY * 0.8 and near(ground_zone.pos, 1.5):
				_lay()
		"engine":
			var left: Array = water.alive()
			if left.is_empty():
				_car.ask_smoke(0)
				var wanted := game.sys("wanted")
				if npc(_man) != null and wanted: # лежит и ждёт скорую, а не уходит пешком
					wanted.call_service("103", npc(_man).pos)
				work.say(str(_man), "crash_thanks")
				thanks([], 0.85 if _big else 1.0)
			else:
				go_near_fire(left[0])


func use(pos: Vector3) -> Dictionary:
	if act != "door" or not is_instance_valid(_car):
		return {}
	var a := e_at(pos, _door(), "ask_door", func() -> void: hold(_open), _hold_on)
	if not a.is_empty():
		a.hold = true
		a.wait = false
	return a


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
	go("carry", 4, "crash_carry", 120.0)
	walk_zone(_free_away())


## куда отнести: в AWAY м от машины, где свободно; ближе к тому, что сзади
func _free_away() -> Vector3:
	var back := _car.global_basis.z
	for turn: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.4, -2.4, PI]:
		var p := floor_at(_car.global_position + back.rotated(Vector3.UP, turn) * (AWAY + 1.0))
		if reach(p) and _sees(p, _car.global_position + Vector3.UP):
			return p
	return _away


## водитель на руках: лежит перед героем на высоте груди. false: лежит на земле, герой за рулём или ещё не вернулся
func _hold_man() -> bool:
	var player := hero()
	var turn := Basis(Vector3.UP, player.yaw)
	var people := game.sys("people")
	var n: Variant = npc(_man)
	if n == null:
		return false
	if player.seated():
		if not _put_down:
			_put_down = true
			people.place(_man, floor_at(n.pos), n.yaw)
			people.set_state(_man, "Down")
		walk_zone(n.pos)
		return false
	if _put_down:
		if not near(n.pos, 1.6):
			return false
		_put_down = false
		walk_zone(_free_away())
	people.place(_man, player.global_position + turn * Vector3(0.75, 0.85, -0.5), player.yaw + PI / 2)
	people.set_state(_man, "Down")
	return true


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
	go("engine", 5, "crash_engine", 200.0)


func restored(id_: int) -> void:
	if id_ != _man:
		return
	if act in ["drive", "park", "door"] and is_instance_valid(_car):
		game.sys("people").ride(_man, _car, 0)
	else:
		game.sys("people").set_state(_man, "Down")

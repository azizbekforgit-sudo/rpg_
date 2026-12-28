extends "res://scripts/work/fire/fire_task.gd"
## Пожар в городе: балкон (с лестницы), прилавок, баки, машина, кухня кафе, трансформаторная будка (огнетушителем).
## Огонь растёт и два раза перекидывается, если ждать.

const Draw := preload("res://scripts/world/film_street.gd").Draw
# ===== что можно крутить =====
const SEEN := 70.0 ## м: с этого места идёт время огня
const SPREAD := 28.0 ## с до каждого переноса
const GROW := 1.2 ## в секунду из 100
const MINUS := 0.12 ## доли платы за перенос
# ==============================

var _at := Vector3.ZERO
var _ground := Vector3.ZERO
var _spread := 0
var _clock := 0.0
var _count := 0
var _owner := 0
var _crowd: Array[int] = []


func begin() -> void:
	make_water()
	_ground = spot(data.at)
	_scene(str(data.kind))
	for p: Array in data.fires:
		_fire(p)
	_at = water.fires[0].at
	_owner = put(str(data.get("owner", "man_40")), work.ground(v3h(data.owner_at)), _at)
	for i in 2:
		_crowd.append(put(["woman_40", "man_20"][i], work.ground(v3h(data.owner_at) + Vector3(1.4 + i, 0, 0.6 * i)), _at))
	for id_: int in _crowd + [_owner]:
		on_ground(id_)
	if data.kind == "balcony":
		make_ladder(_at)
	stage("drive", 480.0)
	work.aim(_ground, "fire_drive")


func v3h(p: Array) -> Vector3:
	return spot(p)


## [x, y, z, out]: y над землёй у прилавка, баков, машины и будки; у балкона и кафе от нуля карты
func _fire(p: Array) -> void:
	var y: float = p[1] if data.kind in ["balcony", "cafe"] else _ground.y + float(p[1])
	water.add(Vector3(p[0], y, p[2]), bool(p[3]), 0.42 if data.kind != "cafe" else 0.36)
	_count += 1


func _scene(kind: String) -> void:
	var root: Node3D
	var d := Draw.new()
	var yaw := deg_to_rad(float(data.get("yaw", 0.0)))
	match kind:
		"stall":
			root = Props.build("stall", "MEVALAR", "")
			own(root)
		"bins":
			root = Node3D.new()
			own(root)
			for i in 3:
				var x := (i - 1) * 1.5
				d.box(Vector3(x, 0.62, 0), Vector3(1.2, 1.05, 1.0), [Color8(52, 118, 74), Color8(60, 96, 140), Color8(52, 118, 74)][i])
				d.box(Vector3(x, 1.18, 0), Vector3(1.26, 0.07, 1.06), Color8(44, 48, 52))
				for s: float in [-0.45, 0.45]:
					d.box(Vector3(x + s, 0.05, 0.3), Vector3(0.12, 0.12, 0.12), Color8(30, 30, 32))
			d.box(Vector3(0, 0.5, 0.95), Vector3(5.0, 1.0, 0.1), Color8(170, 166, 156))
			root.add_child(Props._mesh(d))
			Props._solid(root, Vector3(5.0, 1.2, 1.4), Vector3(0, 0.6, 0.2))
		"booth":
			root = Node3D.new()
			own(root)
			d.box(Vector3(0, 1.3, 0), Vector3(2.6, 2.6, 2.2), Color8(196, 188, 168))
			d.box(Vector3(0, 2.68, 0), Vector3(3.0, 0.16, 2.6), Color8(110, 112, 116))
			d.box(Vector3(0, 1.05, -1.12), Vector3(1.5, 2.0, 0.06), Color8(92, 100, 108))
			d.box(Vector3(0, 1.05, -1.16), Vector3(0.03, 2.0, 0.03), Color8(50, 54, 58))
			d.box(Vector3(0, 1.55, -1.17), Vector3(0.4, 0.4, 0.02), Color8(250, 206, 40))
			root.add_child(Props._mesh(d))
			Props._solid(root, Vector3(2.6, 2.6, 2.2), Vector3(0, 1.3, 0))
			Props._sign(root, "10 kV", Vector3(0, 2.3, -1.16), 34, Color8(200, 40, 36))
		"car":
			var car: Car = game.sys("cars").spawn("sedan", _ground, yaw)
			car.set_meta("story_locked", true)
			own_car(car)
			on_ground(car, car.height)
	if root:
		root.global_transform = Transform3D(Basis(Vector3.UP, yaw), _ground)
		on_ground(root, 0.0, _ground + (v3h(data.owner_at) - _ground) * 0.8)


func play(dt: float) -> void:
	var left: Array = water.alive()
	part = clampf(1.0 - float(left.size()) / maxf(1.0, _count), 0.0, 1.0)
	if near(_ground, SEEN):
		_clock += dt
		water.grow(GROW * dt)
		if _clock >= SPREAD * (_spread + 1) and _spread < data.spread.size() and not left.is_empty():
			_fire(data.spread[_spread])
			_spread += 1
			work.radio("fire_spread")
	match stage_name:
		"drive":
			if near(_ground, 30.0):
				once(str(_owner), "fire_" + str(data.kind))
				stage("fight", 300.0)
				work.aim(_at, "fire_" + ("ladder" if ladder else ("foot" if left.is_empty() or not left[0].out else "cannon")))
		"fight":
			if left.is_empty():
				work.say(str(_owner), "fire_thanks")
				thanks(_crowd + [_owner], maxf(0.5, 1.0 - MINUS * _spread))
				return
			var line := "fire_foot"
			var to: Vector3 = left[0].at
			if ladder and ladder.ready_car() and not ladder.up():
				line = "fire_raise" if ladder.reaches() else "fire_ladder"
				to = ladder.panel() if ladder.reaches() else _ground
			elif ladder:
				line = "fire_climb"
			elif left[0].out:
				line = "fire_cannon"
			work.aim(to)
			work.goal(line, _count - left.size(), _count)


func lost_car() -> void:
	if stage_name != "thanks": # горящую машину убрали: тушить нечего
		finish(maxf(part, 0.5))

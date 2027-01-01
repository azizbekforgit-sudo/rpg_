extends "res://scripts/work/fire/fire_task.gd"
## Кот на высоте: дерево, балкон, крыша гаража. 4 шага: доехать, поставить машину, подняться (E) и взять (E), отдать (E).

# ===== что можно крутить =====
const CROWD := ["man_60", "woman_40", "man_20"]
# ==============================

var _cat: Node3D
var _high := Vector3.ZERO
var _low := Vector3.ZERO
var _kid := 0
var _crowd: Array[int] = []
var _with := false
var _phase := 0.0


func begin() -> void:
	_high = v3(data.cat)
	_low = spot(data.at)
	_build(str(data.get("prop", "")))
	_cat = Props.build("cat")
	stays(_cat)
	_cat.global_position = _high
	_kid = put("girl" if data.get("girl", false) else "boy", _low, _high)
	on_ground(_kid)
	var side := Vector3(_high.x - _low.x, 0, _high.z - _low.z).normalized().cross(Vector3.UP)
	for i in CROWD.size():
		_crowd.append(put(CROWD[i], work.ground(_low + side * (1.5 + i * 1.1) * (-1.0 if i == 1 else 1.0)), _high))
	for id_ in _crowd:
		on_ground(id_)
	make_ladder(_high)
	steps(4)
	go("drive", 1, "cat_drive", 420.0)
	work.aim(park_at())


## сук, на котором видно кота, или гараж
func _build(kind: String) -> void:
	if kind == "":
		return
	var d := preload("res://scripts/world/film_street.gd").Draw.new()
	var root := Node3D.new()
	own(root)
	if kind == "branch":
		var trunk := v3(data.trunk)
		var way := Vector3(_high.x - trunk.x, 0, _high.z - trunk.z)
		root.global_transform = Transform3D(Basis.looking_at(way.normalized(), Vector3.UP), Vector3(trunk.x, _high.y - 0.07, trunk.z))
		d.box(Vector3(0, 0, -way.length() / 2 - 0.25), Vector3(0.13, 0.13, way.length() + 0.5), Color8(104, 78, 54))
	else:
		root.global_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(float(data.get("yaw", 0.0)))), work.ground(Vector3(_high.x, 0.3, _high.z)))
		var h: float = _high.y - root.global_position.y
		d.box(Vector3(0, h / 2 - 0.31, 0), Vector3(3.6, h + 0.38, 5.6), Color8(176, 168, 154))
		d.box(Vector3(0, h - 0.06, 0), Vector3(4.0, 0.12, 6.0), Color8(120, 124, 128))
		d.box(Vector3(0, 1.1, -2.82), Vector3(2.6, 2.2, 0.06), Color8(66, 110, 96))
		for i in 4:
			d.box(Vector3(0, 0.35 + i * 0.5, -2.86), Vector3(2.5, 0.04, 0.03), Color8(48, 84, 74))
		Props._solid(root, Vector3(3.6, h, 5.6), Vector3(0, h / 2, 0))
	root.add_child(Props._mesh(d))


func play(dt: float) -> void:
	_phase += dt
	if not _with:
		_cat.rotation.y = sin(_phase * 0.7) * 0.8
		Props.wag(_cat, _phase * 3.0, 0.08)
	match act:
		"drive":
			if near(_low, ARRIVE):
				once(str(_kid), "cat_kid")
			if arrived():
				part = 0.3
				go_park(2)
		"park":
			if parked():
				go_ladder(3, "cat_climb")
		"climb":
			if strayed():
				go_park(2)
			elif ladder.top():
				go("take", 3, "cat_climb")
				work.aim(_high)
				once("player", "cat_calm")
		"take":
			if not ladder.top(): # машину увезли, герой снова на земле
				go_ladder(3, "cat_climb") if ladder.ready_car() else go_park(2)
		"down":
			if ladder.phase == "" and ground_zone.is_empty(): # спустился
				var n: Variant = npc(_kid)
				walk_zone(n.pos if n != null else _low)


func use(pos: Vector3) -> Dictionary:
	if act == "take":
		return e_at(pos, _high, "ask_cat", _take)
	if act == "down" and ladder.phase == "":
		return e_at(pos, npc(_kid).pos if npc(_kid) != null else _low, "ask_give", _give)
	return {}


func _take() -> void:
	_with = true
	part = 0.7
	var things := game.sys("things")
	if things and things.hands:
		things.hands.carry(_cat)
	go("down", 4, "cat_down")
	work.aim(_low)
	ladder.fold()
	ladder.down()


func _give() -> void:
	var things := game.sys("things")
	if things and things.hands and things.hands.held == _cat:
		things.hands.give()
		add_child(_cat)
	if not is_instance_valid(_cat): # взял в руки другое, и кот пропал
		_cat = Props.build("cat")
		stays(_cat)
	var n: Variant = npc(_kid)
	_cat.global_position = (n.pos if n != null else _low) + Vector3(0.5, 0, 0)
	work.say(str(_kid), "cat_thanks")
	thanks(_crowd + [_kid])

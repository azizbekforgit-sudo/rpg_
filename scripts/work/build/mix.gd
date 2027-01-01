extends BuildTask
## Раствор: песок, цемент, вода, мешалка, тачка по доскам, опалубка. Три раза.

const SPIN := 5.0 ## с держать у мешалки
const OFF := 0.9 ## м от середины досок: дальше разольёт
const OFF_FOR := 0.35 ## с
const PUSH := {LeftShoulder = Vector3(28, 0, 0), RightShoulder = Vector3(28, 0, 0), LeftElbow = Vector3(12, 0, 0), RightElbow = Vector3(12, 0, 0)}

## порядок шагов, их строки и где стоять
const ORDER := ["sand", "cement", "bag", "water", "spin", "barrow", "roll"]
const LINE := {sand = "sand", cement = "take_cement", bag = "put_cement", water = "pour_water", spin = "spin", barrow = "take_barrow", roll = "roll_goal"}
const PLACE := {sand = "sand_stand", cement = "cement", bag = "mixer_use", water = "water", spin = "mixer_use"}
const W := preload("res://scripts/work/work_words.gd")

var phase := "sand"
var barrows := 3
var poured := 0
var sand := 0
var need_sand := 3
var amount := 1.0
var total := 0.0

var _barrow: Node3D
var _mortar: Node3D
var _back: Tween ## пустую тачку увозят назад
var _fill: Node3D
var _spin := 0.0
var _off := 0.0
var _pause := 0.0
var _path := PackedVector2Array()
var _leg := 1 ## к какому углу досок ведёт круг


func begin() -> void:
	site = find_site()
	where = site.pick(int(data.get("site", 0)))
	barrows = int(data.get("n", 3))
	need_sand = int(data.get("sand", 3))
	var base := site.xf(where)
	for p: Array in site.data.points.planks:
		_path.append(Vector2(p[0], p[1]))
	for i in _path.size() - 1:
		var a := _path[i]
		var way := _path[i + 1] - a
		var n := maxi(1, roundi(way.length() / 3.1))
		for k in n:
			var c := a + way * ((k + 0.5) / n)
			var plank := stays(site.prop("plank")) as Node3D
			plank.global_transform = base * Transform3D(Basis(Vector3.UP, atan2(way.x, way.y)), Vector3(c.x, 0.1, c.y))
	_put("form", at("form"))
	_fill = _put("form_fill", at("form"))
	_fill.visible = false
	_barrow = _put("barrow", _stand())
	_mortar = site.prop("mortar")
	_barrow.add_child(_mortar)
	_mortar.position = Vector3(0, 0.74, -0.35)
	_mortar.visible = false
	steps(ORDER.size())
	_go("sand")


func _put(what: String, p: Vector3) -> Node3D:
	var one := stays(site.prop(what)) as Node3D
	one.global_transform = Transform3D(site.xf(where).basis, p)
	return one


## тачка у мешалки
func _stand() -> Vector3:
	return at([3.0, 0.1, 13.2])


func _go(to: String) -> void:
	phase = to
	step_to(ORDER.find(to) + 1, LINE[to], 90.0 if to != "roll" else 150.0)
	_leg = 1
	walk_zone(_stand() if to == "barrow" else at([_path[1].x, 0.1, _path[1].y]) if to == "roll" else at(PLACE[to]))
	_say_step()


## «Кинуть лопату песка: 1 из 3» или «Налить воды. Тачек: 1 из 3»
func _say_step() -> void:
	if phase == "sand":
		work.goal(step_key, sand, need_sand)
	else:
		show_text("%s. %s: %s" % [work.text_of(step_key), work.text_of("barrows"), W.f("%d из %d", [poured + 1, barrows])])


func ask(pos: Vector3) -> Dictionary:
	match phase:
		"sand":
			return prompt(pos, at("sand"), "sand", _sand)
		"cement":
			return prompt(pos, at("cement"), "take_cement", _cement)
		"bag":
			return prompt(pos, at("mixer_use"), "put_cement", _cement_in)
		"water":
			return prompt(pos, at("water"), "pour_water", _water)
		"spin":
			return prompt(pos, at("mixer_use"), "spin", nothing, REACH, true)
		"barrow":
			return prompt(pos, _barrow.global_position, "take_barrow", _grab)
	return prompt(pos, at("form"), "pour", _pour) if _leg >= _path.size() - 1 else {}


func _sand() -> void:
	if _pause > 0.0:
		return
	_pause = 0.7
	sand += 1
	if not carrying():
		take("shovel")
		var heap := site.prop("shovel_sand")
		bag.add_child(heap)
	sound("land", at("sand"), 0.5)
	_say_step()
	if sand >= need_sand:
		put_away()
		_go("cement")


func _cement() -> void:
	take("cement")
	_go("bag")


func _cement_in() -> void:
	put_away()
	sound("land", at("mixer"), 0.6)
	_go("water")


func _water() -> void:
	sound("hose", at("water"), 0.6)
	_spin = 0.0
	_go("spin")


func _grab() -> void:
	amount = 1.0
	_off = 0.0
	if _back:
		_back.kill()
	_mortar.visible = true
	_mortar.scale = Vector3.ONE
	var h := hands()
	if h:
		h.arms(PUSH)
	_go("roll")


## пустая тачка уезжает по доскам к мешалке (везёт подручный), а не прыгает туда
func _take_back() -> void:
	_back = create_tween()
	for i in range(_path.size() - 2, 0, -1):
		_back.tween_property(_barrow, "global_position", at([_path[i].x, 0.1, _path[i].y]), 1.5)
	_back.tween_property(_barrow, "global_position", _stand(), 1.5)


## м от середины досок
func off_plank(p: Vector2) -> float:
	var best := INF
	for i in _path.size() - 1:
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, _path[i], _path[i + 1])))
	return best


func _pour() -> void:
	total += amount
	poured += 1
	part = total / barrows
	_mortar.visible = false
	_fill.visible = true
	_fill.position = site.xf(where) * (Vector3(site.data.points.form[0], 0.1 + 0.1 * poured, site.data.points.form[2]))
	sound("land", at("form"), 0.7)
	var h := hands()
	if h:
		h.arms({})
	if poured >= barrows:
		site.add(where)
		finish(maxf(0.2, total / barrows))
		return
	_take_back()
	work.say(mate(), "mix_more")
	sand = 0
	_go("sand")


func go(dt: float) -> void:
	_pause = maxf(0.0, _pause - dt)
	if phase == "bag" and not carrying():
		_go("cement")
	slow(phase in ["bag", "roll"], HEAVY if phase == "bag" else 0.7)
	if phase == "spin" and beside(at("mixer_use")) and holding():
		_spin += dt
		site.drum(where).rotate_object_local(Vector3.UP, dt * 5.0)
		ring(_spin / SPIN)
		if _spin >= SPIN:
			work.say(mate(), "mix_ready")
			_go("barrow")
	if phase == "roll":
		_roll(dt)


func _roll(dt: float) -> void:
	var player := game.sys("player")
	if player.seated() or not site.here(player.global_position) == where: # сел в машину, ушёл или увезла милиция: тачка снова у мешалки
		_barrow.global_transform = Transform3D(site.xf(where).basis, _stand())
		_mortar.visible = false
		_go("barrow")
		return
	var turn := Basis(Vector3.UP, player.yaw)
	_barrow.global_transform = Transform3D(turn, player.global_position - turn.z * 0.75)
	var l := site.local(where, player.global_position)
	var p := Vector2(l.x, l.z)
	if _leg < _path.size() - 1 and p.distance_to(_path[_leg]) < 1.5: # угол пройден: круг дальше по доскам
		_leg += 1
		walk_zone(at([_path[_leg].x, 0.1, _path[_leg].y]))
	if p.x < _path[0].x + 0.5 and p.distance_to(_path[0]) < 4.0 or p.distance_to(_path[-1]) < 2.6: # у мешалки и у опалубки досок нет
		_off = 0.0
		return
	_off = _off + dt if off_plank(p) > OFF else 0.0
	if _off > OFF_FOR and amount > 0.9:
		amount = 0.5
		_mortar.scale = Vector3(1, 0.5, 1)
		sound("land", player.global_position, 0.7)
		work.say(mate(), "mix_spill")

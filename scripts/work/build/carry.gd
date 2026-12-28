extends BuildTask
## Грузчик: вещи из кузова на поддон. Мастер носит по две.

const STACK := 3 ## вещей в одном слое
const LIFT := {cement = 0.2, tile = 0.29, pipes = 0.24}

var truck: Car
var total := 8
var done := 0
var item := "cement"
var in_hand := 0

var _bed: Array = []
var _truck_at := Vector3.ZERO ## где стоял грузовик, когда рисовали круг


func begin() -> void:
	site = find_site()
	where = site.pick(int(data.get("site", 0)))
	total = int(data.get("n", 8))
	item = str(data.get("item", "cement"))
	truck = _truck()
	var pallet := own(site.prop("pallet")) as Node3D
	pallet.global_transform = Transform3D(site.xf(where).basis, at("carry_to"))
	for i in total:
		var one := site.prop(item)
		truck.add_child(one)
		own(one)
		one.position = Vector3(-0.6 + (i % 3) * 0.6 if item != "pipes" else 0.0, 1.2 - truck.height + (i / 3) * float(LIFT[item]) if item != "pipes" else 1.2 - truck.height + i * 0.22, 3.2 - (i % 3) * 0.15)
		_bed.append(one)
	steps(2)
	_next()


## служебный грузовик на площадке, иначе свой стоит под разгрузкой
func _truck() -> Car:
	var mine := work.car()
	if mine and mine.kind == "truck" and site.here(mine.global_position) == where:
		return mine
	var spot := at("truck")
	var cars := game.sys("cars")
	if cars.nearest(spot, 6.0) != null:
		spot = at("zone")
	var car: Car = cars.spawn("truck", spot, site.yaw(where, 90.0))
	car.set_meta("story_locked", true)
	return own_car(car)


## ближняя к герою точка у бортов грузовика
func _side(pos: Vector3) -> Vector3:
	var l := truck.global_transform.affine_inverse() * pos
	var h: Vector3 = truck.half
	return truck.global_transform * Vector3(clampf(l.x, -h.x, h.x), 0.0, clampf(l.z, 0.0, h.z))


## где стоять у грузовика: сзади, а если там стена, то сбоку
func _stand() -> Vector3:
	var h: Vector3 = truck.half
	for l: Vector3 in [Vector3(0, 0, h.z + 0.9), Vector3(-h.x - 0.9, 0, h.z * 0.5), Vector3(h.x + 0.9, 0, h.z * 0.5)]:
		var p := work.ground(truck.global_transform * l)
		if reach(p):
			return p
	return work.ground(truck.global_transform * Vector3(0, 0, h.z + 0.9))


## с грузом в руках в грузовик не сесть: второе нажатие E подряд сажало за руль, и вещь терялась
func _lock(on: bool) -> void:
	if not is_instance_valid(truck):
		return
	if on:
		truck.set_meta("story_locked", true)
	elif truck == work.car():
		truck.set_meta("story_locked", null)


func stop() -> void:
	_lock(false)


func _next() -> void:
	_lock(in_hand > 0)
	if in_hand > 0:
		step_to(2, "st_put", 180.0)
		walk_zone(at("carry_stand"))
	else:
		step_to(1, "st_take", 180.0)
		_truck_at = truck.global_position
		walk_zone(_stand())
	work.goal(step_key, done, total)


func ask(pos: Vector3) -> Dictionary:
	if not is_instance_valid(truck):
		return {}
	if in_hand > 0:
		return prompt(pos, at("carry_to"), "put_item", _put)
	return prompt(pos, _side(pos), "take_item", _take, 2.2) if done < total else {}


func _take() -> void:
	in_hand = mini(2 if work.rank("build") >= 2 else 1, total - done)
	if in_hand == 2 and done == 0:
		work.say(mate(), "carry_two")
	take(item, in_hand, LIFT[item])
	for i in in_hand:
		(_bed[total - 1 - done - i] as Node3D).visible = false
	sound("land", hero(), 0.5)
	_next()


func _put() -> void:
	put_away()
	for i in in_hand:
		var one := own(site.prop(item)) as Node3D
		var k := done + i
		var side := 0.0 if item == "pipes" else ((k % 2) - 0.5) * 0.66
		var layer := k if item == "pipes" else k / 2
		one.global_transform = Transform3D(site.xf(where).basis, at("carry_to")) * Transform3D(Basis.IDENTITY, Vector3(side, 0.14 + layer * float(LIFT[item]), 0))
	var was := done
	done += in_hand
	in_hand = 0
	part = float(done) / total
	sound("land", at("carry_to"), 0.6)
	if was * 2 < total and done * 2 >= total:
		work.say(mate(), "carry_half")
	if done >= total:
		site.add(where)
		finish()
		return
	_next()


func go(_dt: float) -> void:
	if not is_instance_valid(truck): # вещи были в его кузове
		lost_car()
		return
	if in_hand > 0 and not carrying(): # уронил: вещь снова в кузове
		for i in in_hand:
			(_bed[total - 1 - done - i] as Node3D).visible = true
		in_hand = 0
		_next()
	elif in_hand == 0 and truck.global_position.distance_to(_truck_at) > 1.0 and truck.linear_velocity.length() < 0.5: # отъехал: круг за ним
		_next()
	slow(in_hand > 0, HEAVY if in_hand < 2 else HEAVY * 0.85)

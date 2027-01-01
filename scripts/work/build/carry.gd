extends BuildTask
## Грузчик: вещи из кузова на поддон. Мастер носит по две. Сзади открыт борт и лежит доска: брать с земли у края или зайти в кузов.
## Рядом носит напарник: свои вещи из глубины кузова на свой поддон, в счёт героя они не идут.

const STACK := 3 ## вещей в одном слое
const LIFT := {cement = 0.2, tile = 0.29, pipes = 0.24}
const DEEP := {cement = 0.45, tile = 0.45, pipes = 1.6} ## м: шаг рядов в кузове
const MATE := 4 ## вещей у напарника
const MATE_TO := [-7.6, 0.1, 1.0] ## его поддон
const MATE_STAND := [-7.6, 0.1, 2.1]
const NEAR := 50.0 ## м: ближе район загружен, доску можно класть
const REST := 1.0 ## с: столько грузовик стоит, прежде чем снова положить доску
const FAR_EDGE := 2.2 ## м до края кузова или вещи

var truck: Car
var total := 8
var done := 0
var item := "cement"
var in_hand := 0

var ramp: TruckRamp
var porters: BuildPorters
var _bed: Array = []
var _hers: Array = [] ## вещи напарника: [{bed, pile, what, state}]
var _rest := 0.0
var _truck_at := Vector3.ZERO ## где стоял грузовик, когда рисовали круг


func begin() -> void:
	site = find_site()
	where = site.pick(int(data.get("site", 0)))
	total = int(data.get("n", 8))
	item = str(data.get("item", "cement"))
	truck = _truck()
	var pallet := stays(site.prop("pallet")) as Node3D
	pallet.global_transform = Transform3D(site.xf(where).basis, at("carry_to"))
	ramp = TruckRamp.new()
	ramp.game = game
	own(ramp)
	for i in total:
		_bed.append(_load(total - 1 - i, total)) # последняя в списке лежит у края: её берут первой
	_mate_load()
	steps(2)
	_next()


## вещь в кузове: k от заднего края, два столбца у бортов по два слоя, посередине проход
func _load(k: int, n: int, from := 0.0) -> Node3D:
	var one := site.prop(item)
	truck.add_child(one)
	own(one)
	var row := k / 4
	var spot_ := k % 4 # 0, 1 верхние, 2, 3 нижние
	var above := spot_ < 2 and row * 4 + spot_ + 2 < n # под верхней лежит нижняя
	one.position = Vector3(-0.76 if spot_ % 2 == 0 else 0.76, TruckRamp.FLOOR - truck.height + (float(LIFT[item]) if above else 0.0),
		3.6 - float(DEEP[item]) / 2.0 - from - row * float(DEEP[item]))
	if item == "pipes": # трубы вдоль кузова
		one.rotation.y = PI / 2.0
	return one


## вещи напарника в глубине кузова и его поддон. Трубам места на двоих мало: там он только подбадривает
func _mate_load() -> void:
	var deep := ceilf(total / 4.0) * float(DEEP[item]) + 0.3
	if 3.6 - deep - float(DEEP[item]) < TruckRamp.FRONT:
		return
	var pallet := stays(site.prop("pallet")) as Node3D
	pallet.global_transform = Transform3D(site.xf(where).basis, at(MATE_TO))
	for k in MATE:
		var pile := stays(site.prop(item)) as Node3D
		pile.global_transform = pallet.global_transform * _on_pallet(k) # складывает снизу вверх
		pile.visible = false
		_hers.append({bed = _load(k, MATE, deep), pile = pile, what = item, state = 0})


func _on_pallet(k: int) -> Transform3D:
	var side := 0.0 if item == "pipes" else ((k % 2) - 0.5) * 0.66
	return Transform3D(Basis.IDENTITY, Vector3(side, 0.14 + (k if item == "pipes" else k / 2) * float(LIFT[item]), 0))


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


## откуда берёт герой: с земли задний край кузова, в кузове от края до следующей вещи
func _side(pos: Vector3) -> Vector3:
	var l := truck.global_transform.affine_inverse() * pos
	var h: Vector3 = truck.half
	var next: float = (_bed[total - 1 - done] as Node3D).position.z if ramp.hero_inside() else h.z - 0.3
	return truck.global_transform * Vector3(clampf(l.x, -h.x, h.x), 0.0, clampf(l.z, next, h.z))


## где стоять у грузовика: сбоку от доски, круг достаёт и до её низа, и до края кузова. Доски нет: сзади, а если там стена, то сбоку
func _stand() -> Vector3:
	var h: Vector3 = truck.half
	if ramp.up:
		var s := -porters.side() if porters else 1.0 # напарник ждёт с другой стороны доски
		for x: float in [s, -s]:
			var p := work.ground(ramp.beside(x, h.z + 2.2))
			if reach(p):
				return p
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
	_mate_stop()
	ramp.close()


## доска лежит, пока грузовик стоит и сзади есть место. Уехал: убралась, встал: легла снова
func _ramp(dt: float) -> void:
	var was := ramp.up
	ramp.tick()
	if porters:
		porters.tick(dt)
	if was and not ramp.up:
		_mate_stop()
	_rest = _rest + dt if truck.linear_velocity.length() < TruckRamp.STILL and truck.driver == "" else 0.0
	if ramp.up or _rest < REST or not near(truck.global_position, NEAR):
		return
	_rest = 0.0 # места нет: спросим снова через REST
	if not ramp.open(truck):
		return
	_start_mate()
	if in_hand == 0: # круг переезжает к доске
		_next()


func _start_mate() -> void:
	var left := _hers.filter(func(i: Dictionary) -> bool: return i.state != 2)
	if left.is_empty() or site.here(truck.global_position) != where:
		return
	porters = BuildPorters.new()
	porters.site = site
	porters.ramp = ramp
	porters.where = where
	porters.limit = 0.0
	porters.wait_hero = true
	own(porters)
	porters.begin(site.workers(where, 1), left, at(MATE_STAND))


func _mate_stop() -> void:
	if porters:
		porters.stop()
		porters.queue_free()
		porters = null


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
	return prompt(pos, _side(pos), "take_item", _take, FAR_EDGE) if done < total else {}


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
		var one := stays(site.prop(item)) as Node3D
		var k := done + i
		one.global_transform = Transform3D(site.xf(where).basis, at("carry_to")) * _on_pallet(k)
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


func go(dt: float) -> void:
	if not is_instance_valid(truck): # вещи были в его кузове
		lost_car()
		return
	_ramp(dt)
	if in_hand > 0 and not carrying(): # уронил: вещь снова в кузове
		for i in in_hand:
			(_bed[total - 1 - done - i] as Node3D).visible = true
		in_hand = 0
		_next()
	elif in_hand == 0 and truck.global_position.distance_to(_truck_at) > 1.0 and truck.linear_velocity.length() < 0.5: # отъехал: круг за ним
		_next()
	slow(in_hand > 0, HEAVY if in_hand < 2 else HEAVY * 0.85)

extends PoliceTask
## Сопровождение: герой впереди с сиреной, за ним скорая или свадьба. Линия дороги готовая, метка героя бежит по ней впереди.
## Колонна едет, пока герой впереди и ближе 80 м. Отстала надолго: провал.

const Rail := preload("res://scripts/work/police/rail.gd")
const Wedding := preload("res://scripts/life/convoy.gd")
# ===== что можно крутить =====
const START := 25.0 ## м: герой подъехал, поехали
const PACE := {ambulance = 15.0, wedding = 11.0} ## м/с
const QUIET := 0.7 ## без сирены медленнее
const LEAD := 55.0 ## м: метка впереди колонны, ближе GAP: едешь к ней, значит не оторвался
const LEAD_STEP := 8.0 ## м: так часто метка уходит вперёд
const FRONT := 6.0 ## м от носа первой до прямоугольника
const GAP := 80.0 ## м: колонна отстала
const LOST := 14.0 ## с
const BETWEEN := 5.0 ## м между машинами
const COLORS := ["#f4f4f0", "#20232a", "#c0c6cc"]
const HIT := 0.1
# ==============================

var rails: Array = [] ## первая ведёт
var _mark_at := 0.0
var _gap := 0.0
var _warned_gap := false
var _still := 0.0


func begin() -> void:
	setup()
	steps(2)
	phase = "go"
	var path := Rail.through(data.road)
	var cars := game.sys("cars")
	if path.size() < 6 or cars == null:
		fail("car_lost")
		return
	var wedding: bool = data.kind == "wedding"
	var kinds: Array = ["biznes_sedan", "oila_sedani", "sedan"] if wedding else ["van"]
	var back := 0.0
	var friends := []
	for i in kinds.size():
		var car := own_car(cars.spawn(kinds[i], path[0], 0.0, {color = Color.html(COLORS[i])}))
		car.set_meta("story_locked", true)
		friends.append(car)
		var rail := Rail.new()
		rail.setup(game, car, path, PACE[data.kind])
		rail.friends = friends
		rails.append(rail)
		back += car.half.z * 2.0 + BETWEEN
	var at := back
	for i in rails.size():
		rails[i].place(at)
		rails[i].car.halt()
		at -= rails[i].car.half.z * 2.0 + BETWEEN
		var driver := actor("man_40", rails[i].car.global_position)
		if driver:
			game.sys("people").ride(driver, rails[i].car, rails[i].car.driver_seat())
			rails[i].car.driver = str(driver)
		if wedding:
			Wedding.dress(rails[i].car, i == 0)
	if not wedding:
		_ambulance(rails[0].car)
	var mine_car := work.car()
	if mine_car:
		mine_car.crashed.connect(func(_c: Car, other: Object, _z: String, _dv: float) -> void:
			if friends.has(other):
				price = maxf(0.4, price - HIT))
	var first: PoliceRail = rails[0]
	var size := _room()
	var ahead: Array = Rail.Convoy.point(first.path, first.sums, minf(first.at + first.car.half.z + FRONT + size.y / 2.0, first.sums[-1]))
	drive_step(1, "g_escort_go", ahead[0], 420.0, park_zone.bind(ahead[0], atan2(-ahead[1].x, -ahead[1].z), size))


## красные полосы на белом фургоне
func _ambulance(car: Car) -> void:
	for x: float in [-1.0, 1.0]:
		var strip := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.02, 0.16, car.half.z * 1.5)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.82, 0.08, 0.1)
		box.material = mat
		strip.mesh = box
		strip.position = Vector3(x * (car.half.x + 0.01), car.half.y * 0.4, 0)
		car.add_child(strip)


func act(dt: float) -> void:
	if phase == "go":
		if parked() or _in_front() or work.car() == null and near(rails[0].car.global_position, START):
			phase = "lead"
			step_to(2, "g_escort", 420.0)
			_next_mark()
			work.radio("escort_go")
		return
	if phase != "lead":
		return
	_lead(dt)


## встал впереди колонны, но мимо прямоугольника: тоже годится
func _in_front() -> bool:
	var car: Car = rails[0].car
	var to := car.to_local(hero())
	return work.in_car() and work.car().linear_velocity.length() < PARK_STILL and to.z < -car.half.z and to.z > -START and absf(to.x) < 5.0


func _lead(dt: float) -> void:
	var first: PoliceRail = rails[0]
	if not is_instance_valid(first.car):
		return
	var far := flat(hero(), first.car.global_position)
	var ahead: bool = (hero() - first.car.global_position).dot(Rail.Convoy.point(first.path, first.sums, first.at)[1]) > -2.0
	var top: float = PACE[data.kind]
	var car := work.car()
	if car and car.extras and not car.extras.siren:
		top *= QUIET
	if far > GAP or not ahead: # без машины впереди еле едет
		_gap += dt
		top = 3.0
		if _gap > LOST * 0.4 and not _warned_gap:
			_warned_gap = true
			work.radio("escort_slow")
		if _gap > LOST and far > GAP:
			fail("escort_lost")
			return
	else:
		_gap = maxf(0.0, _gap - dt * 2.0)
	first.step(dt, minf(top, sqrt(maxf(0.0, first.left() - 2.0) * 5.0)))
	for i in range(1, rails.size()):
		var r: PoliceRail = rails[i]
		if not is_instance_valid(r.car):
			continue
		var front: PoliceRail = rails[i - 1]
		var room: float = front.at - r.at - front.car.half.z - r.car.half.z
		r.step(dt, clampf(front.speed + (room - BETWEEN) * 0.8, 0.0, top * 1.3))
	part = first.at / first.sums[-1]
	if first.at > _mark_at - LEAD + LEAD_STEP and _mark_at < first.sums[-1]:
		_next_mark()
	# упёрлась и не едет: точка линии ждёт, машину ставим на неё
	_still = _still + dt if first.moving() < 0.5 and not first.ghost and top > 3.5 and first.left() > 6.0 else 0.0
	if _still > 6.0:
		_still = 0.0
		for r: PoliceRail in rails:
			r.side = 0.0
			r.place(r.at)
	if first.left() < 4.0:
		phase = "done"
		first.car.halt()
		talk([[first.car.driver, "escort_thanks_%s" % data.kind]], finish.bind(price))
		stage("done", 20.0)


func _next_mark() -> void:
	var first: PoliceRail = rails[0]
	_mark_at = minf(first.at + LEAD, first.sums[-1])
	work.aim(Rail.Convoy.point(first.path, first.sums, _mark_at)[0])


func bot_goal() -> Variant:
	if phase == "go":
		return rails[0].car.global_position
	if phase == "lead":
		var r: PoliceRail = rails[0]
		return Rail.Convoy.point(r.path, r.sums, minf(r.at + 30.0, r.sums[-1]))[0]
	return super()

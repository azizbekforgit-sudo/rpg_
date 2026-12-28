extends BuildTask
## Рейс: погрузка, дорога с грузом, разгрузка в жёлтом прямоугольнике. Обратный груз с той же площадки.

# ===== что можно крутить =====
const LOAD := 6.0 ## с
const UNLOAD := 8.0
const TILT := 35.0 ## градусов: груз сыплется
const HIT := 25.0 ## км/ч: удар сильнее роняет часть груза
const LOSE := [12.0, 25.0] ## % груза за удар
const TILT_LOSE := 12.0 ## % за секунду на боку
const FAST_LOSE := 4.0 ## % за секунду, если окна везут быстрее предела
const AWAY := 12.0 ## м до места: ближе за руль не зовём
const FEW := 20.0 ## %: меньше этого не платят
const NIGHT := 1.15 ## ночью платят больше
# ==============================
## груз: сетка и места в кузове (x, z в осях машины, м)
const CARGO := {
	brick = ["load_brick", [[0, -1.1], [0, 0.1], [0, 1.3], [0, 2.5], [0, 3.4]]],
	sand = ["load_sand", [[0, -1.0], [0, 0.3], [0, 1.6], [0, 2.9]]],
	rebar = ["load_rebar", [[-0.7, 1.07], [0, 1.07], [0.7, 1.07]]],
	slab = ["load_slab", [[0, -0.6], [0, 2.4]]],
	window = ["load_window", [[0, -1.0], [0, 0.2], [0, 1.4], [0, 2.6], [0, 3.6]]],
	trash = ["load_trash", [[-0.5, -1.0], [0.5, 0.2], [-0.5, 1.4], [0.5, 2.6], [0, 3.4]]],
	scaf = ["load_scaf", [[-0.6, -0.3], [0.6, -0.3], [-0.6, 2.5], [0.6, 2.5]]],
}

var truck: Car
var from := 0
var to := 1
var kind := "brick"
var cargo := 100.0
var phase := "load"

var _t := 0.0
var _bed: Array = []
var _fork_load: Node3D
var _hit := 0.0 ## с до следующего удара в счёт
var _said := 0.0 ## с до следующего упрёка
var _forklift_from := Vector3.ZERO


func begin() -> void:
	site = find_site()
	truck = work.car()
	if truck == null or truck.kind != "truck":
		var spot := site.at(0, "truck")
		truck = own_car(game.sys("cars").spawn("truck", spot, site.yaw(0, 90.0)))
	from = maxi(0, site.here(truck.global_position))
	where = from
	to = clampi(int(data.get("to", 1)), 0, site.count() - 1)
	kind = str(data.get("cargo", "brick"))
	if site.last_haul == from and from != 0: # второй рейс: обратно на главную с мусором
		kind = str(data.get("back", "trash"))
		to = 0
	elif to == from:
		to = 0 if from != 0 else 1
	site.last_haul = -1
	truck.crashed.connect(_on_crash)
	var c: Array = CARGO[kind]
	for p: Array in c[1]:
		var one := site.prop(c[0])
		truck.add_child(one)
		own(one)
		one.position = Vector3(p[0], 1.2 - truck.height, p[1])
		one.visible = false
		_bed.append(one)
	steps(4)
	step_to(1, "go_load", 240.0)
	park_here(from, "truck", truck)


func _in_lot(i: int) -> bool:
	var l := site.local(i, truck.global_position)
	return absf(l.x) < 20.0 and absf(l.z) < 20.0


## в прямоугольник встаёт грузовик рейса, даже если он не служебный
func parking_car() -> Car:
	return truck


func go(dt: float) -> void:
	if not is_instance_valid(truck):
		lost_car()
		return
	_guide()
	_hit = maxf(0.0, _hit - dt)
	_said = maxf(0.0, _said - dt)
	match phase:
		"load":
			_loading(dt)
		"drive":
			_drive(dt)
		"unload":
			_unloading(dt)


## пешком далеко от прямоугольника: сначала круг у двери грузовика, сел: снова прямоугольник
func _guide() -> void:
	var enter := game.sys("enter")
	if phase == "unload" or _t > 0.0 or enter == null:
		return
	var goal := site.at(from, "truck") if phase == "load" else site.at(to, "zone")
	var away: bool = enter.car_of_player() != truck and not enter.busy() and truck.global_position.distance_to(goal) > AWAY
	if away and step_key != "sit_truck":
		step_to(step_no, "sit_truck", 420.0)
		walk_zone(work.ground(truck.global_transform * Vector3(-truck.half.x - 0.9, 0, truck.seats[truck.driver_seat()].pos.z)))
	elif not away and step_key == "sit_truck":
		if phase == "load":
			step_to(1, "go_load", 240.0)
			park_here(from, "truck", truck)
		else:
			_go_zone()


# ---------- погрузка ----------

func _loading(dt: float) -> void:
	if not parked():
		if _t > 0.0: # сдвинулся: погрузка с начала, прямоугольник на месте
			_t = 0.0
			_drop_fork()
			for one: Node3D in _bed:
				one.visible = false
			step_to(1, "go_load", 240.0)
			park_here(from, "truck", truck)
		return
	if _t == 0.0:
		step_to(2, "loading", 60.0)
		park_here(from, "truck", truck)
		work.say("loader", "loader_2")
		if from == 0 and site.forklift:
			_forklift_from = site.forklift.position
			_fork_load = site.prop(CARGO[kind][0])
			site.fork.add_child(_fork_load)
			_fork_load.position = Vector3(0, 0.15, -1.3)
		else:
			for id: int in site.workers(from, 3):
				game.sys("people").move_to(id, [work.ground(truck.global_transform * Vector3(truck.half.x + 1.0, 0, 1.5))])
	_t += dt
	var k := minf(1.0, _t / LOAD)
	_move_forklift(k)
	var shown := int(clampf((k - 0.5) / 0.4, 0.0, 1.0) * _bed.size())
	for i in _bed.size():
		_bed[i].visible = i < shown
	if k < 1.0:
		return
	_drop_fork()
	site.back_to_work(from)
	part = 0.2
	phase = "drive"
	where = to
	_t = 0.0
	sound("land", truck.global_position, 0.8)
	var limit := float(data.get("max", 0)) > 0.0 and kind == "window"
	work.say("loader", "loader_1")
	work.radio("haul_window" if limit else ("haul_back" if kind in ["trash", "scaf"] else ("haul_night" if data.get("night", false) else "haul_go")))
	_go_zone()


## к борту, вилы вверх, назад на место
func _move_forklift(k: float) -> void:
	if from != 0 or site.forklift == null:
		return
	var l := site.local(0, truck.global_position)
	var side := Vector3(l.x + 1.0, _forklift_from.y, l.z + (3.6 if _forklift_from.z > l.z else -3.6))
	var way := smoothstep(0.0, 0.4, k) if k < 0.6 else 1.0 - smoothstep(0.65, 1.0, k)
	site.forklift.position = _forklift_from.lerp(side, way)
	var d := side - _forklift_from
	site.forklift.rotation.y = lerp_angle(deg_to_rad(site.data.points.forklift[3]), atan2(-d.x, -d.z), clampf(way * 4.0, 0.0, 1.0))
	site.fork.position.y = 1.3 * (smoothstep(0.35, 0.5, k) - smoothstep(0.62, 0.72, k))
	if is_instance_valid(_fork_load):
		_fork_load.visible = k < 0.55


func _drop_fork() -> void:
	if is_instance_valid(_fork_load):
		_fork_load.queue_free()
	_fork_load = null
	site.park_forklift()


# ---------- дорога ----------

func _go_zone() -> void:
	step_to(3, "to_zone", 700.0)
	park_here(to, "zone", truck)
	_count()


func _count() -> void:
	show_text("%s: %d %%. %s" % [work.text_of("cargo"), roundi(cargo), work.text_of("to_zone")])


func _on_crash(_car: Car, _other: Object, _zone: String, dv: float) -> void:
	if phase == "drive" and _hit <= 0.0 and dv * 3.6 > HIT:
		_hit = 1.5
		lose(randf_range(LOSE[0], LOSE[1]))


## часть груза упала
func lose(n: float) -> void:
	cargo = maxf(0.0, cargo - n)
	var left := ceili(_bed.size() * cargo / 100.0)
	for i in _bed.size():
		if _bed[i].visible and i >= left:
			_bed[i].visible = false
			sound("prop_bin", truck.global_position, 0.9)
	if _said <= 0.0:
		_said = 8.0
		work.radio("haul_drop")
	if step_key == "to_zone":
		_count()
	if cargo < FEW:
		fail("cargo_lost")


func _drive(dt: float) -> void:
	var tilt := rad_to_deg(acos(clampf(truck.global_basis.y.normalized().y, -1.0, 1.0)))
	if tilt > TILT:
		lose(TILT_LOSE * dt)
	var top := float(data.get("max", 0.0))
	if not over and kind == "window" and top > 0.0 and absf(truck.speed) * 3.6 > top + 3.0:
		cargo_shake(dt)
	if over:
		return
	part = 0.2 + 0.5 * cargo / 100.0 if _in_lot(to) else 0.2
	if parked():
		phase = "unload"
		_t = 0.0
		step_to(4, "unloading", 90.0)
		park_here(to, "zone", truck)
		work.say("worker", "unload_1")
		_send(true)


## стекло на скорости бьётся понемногу
func cargo_shake(dt: float) -> void:
	if _said <= 0.0:
		var hud := game.sys("hud")
		if hud:
			hud.toast(work.text_of("slow"), 3.0)
	lose(FAST_LOSE * dt)


# ---------- разгрузка ----------

## трое носят от борта к складу
func _send(first: bool) -> void:
	var people := game.sys("people")
	var ids: Array = site.workers(to, 3)
	for k: int in ids.size():
		if not first and people.moving(ids[k]):
			continue
		var side := work.ground(truck.global_transform * Vector3(-truck.half.x - 0.9, 0, 0.5 + k * 1.3))
		people.move_to(ids[k], [side, site.at(to, [-9.0 + k * 1.5, 0.1, 2.0]), side], 2.4)


func _unloading(dt: float) -> void:
	if not parked(): # уехал: доедет, продолжим
		phase = "drive"
		_go_zone()
		return
	_t += dt
	_send(false)
	var left := ceili(_bed.size() * cargo / 100.0 * (1.0 - _t / UNLOAD))
	for i in _bed.size():
		if _bed[i].visible and i >= left:
			_bed[i].visible = false
			sound("land", truck.global_position, 0.6)
	if _t < UNLOAD:
		return
	work.say("worker", "unload_2")
	site.last_haul = to
	site.add(to)
	finish(cargo / 100.0 * (NIGHT if data.get("night", false) else 1.0))


func stop() -> void:
	_drop_fork()
	if is_instance_valid(truck) and truck.crashed.is_connected(_on_crash):
		truck.crashed.disconnect(_on_crash)
	site.back_to_work(from)


func bot(action: String) -> void:
	if action == "дошёл" and phase == "drive":
		var z: Array = site.data.points.zone
		truck.global_transform = site.xf(to) * Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3(z[0], truck.height, z[2]))
		game.sys("player").global_position = truck.global_position + Vector3(3, 0, 0)

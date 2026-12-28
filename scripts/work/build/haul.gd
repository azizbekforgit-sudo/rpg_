extends BuildTask
## Рейс: погрузка, дорога с грузом, разгрузка в жёлтом прямоугольнике. Обратный груз с той же площадки.

# ===== что можно крутить =====
const LOAD := 6.0 ## с
const DUMP := 6.0 ## с: кузов поднялся, песок съехал
const DUMP_TILT := 38.0 ## градусов
const STORE := [-9.0, 0.1, 2.0] ## склад площадки, если за машиной всё занято
const TILT := 35.0 ## градусов: груз сыплется
const HIT := 25.0 ## км/ч: удар сильнее роняет часть груза
const LOSE := [12.0, 25.0] ## % груза за удар
const TILT_LOSE := 12.0 ## % за секунду на боку
const FAST_LOSE := 4.0 ## % за секунду, если окна везут быстрее предела
const AWAY := 12.0 ## м до места: ближе за руль не зовём
const FEW := 20.0 ## %: меньше этого не платят
const NIGHT := 1.15 ## ночью платят больше
# ==============================
const W := preload("res://scripts/work/work_words.gd")
const Porters := preload("res://scripts/work/build/porters.gd")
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
var ramp: TruckRamp
var porters: BuildPorters
var _pile: Array = [] ## вещи штабеля этой ходки
var _nag := 0.0 ## с до следующего «мало места»
var _back: MeshInstance3D ## полоса на земле: где у машины зад
var _look := 0.0
var _tray: Node3D ## поднятый кузов с песком
var _heap: Node3D
var _sand: Array = [] ## [[вещь, её место]]: что ещё не съехало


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
	ramp = TruckRamp.new()
	ramp.game = game
	own(ramp)
	_back = MeshInstance3D.new()
	var strip := BoxMesh.new()
	strip.size = Vector3(1.0, 0.01, TruckRamp.NEED)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	strip.material = mat
	_back.mesh = strip
	_back.visible = false
	_back.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	own(_back)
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
	_nag = maxf(0.0, _nag - dt)
	ramp.tick()
	if porters:
		porters.tick(dt)
	_show_back(dt)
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

## на главной грузит погрузчик сбоку, на других площадках носят рабочие по доске
func _by_fork() -> bool:
	return from == 0 and site.forklift != null


func _loading(dt: float) -> void:
	if not parked() or porters and not ramp.up: # доску убрало: машину качнули
		if _t > 0.0: # сдвинулся: погрузка с начала, прямоугольник на месте
			_t = 0.0
			_drop_fork()
			_end_porters()
			for one: Node3D in _bed:
				one.visible = false
			step_to(1, "go_load", 240.0)
			park_here(from, "truck", truck)
		return
	if _t == 0.0:
		if not _by_fork() and not ramp.open(truck):
			_cramped()
			return
		step_to(2, "loading", 60.0)
		park_here(from, "truck", truck)
		work.say("loader", "loader_2")
		if _by_fork():
			_forklift_from = site.forklift.position
			_fork_load = site.prop(CARGO[kind][0])
			site.fork.add_child(_fork_load)
			var size := (_fork_load as MeshInstance3D).mesh.get_aabb().size
			_fork_load.rotation.y = PI / 2.0 if size.z > size.x + 0.5 else 0.0 # длинное лежит на вилах поперёк
			_fork_load.position = Vector3(0, 0.15, -1.3)
		else:
			_start_porters(from, true)
	_t += dt
	if porters:
		if not porters.finished():
			return
		_end_porters()
	else:
		var k := minf(1.0, _t / LOAD)
		_move_forklift(k)
		var shown := int(clampf((k - 0.5) / 0.15, 0.0, 1.0) * _bed.size())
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


## подъехал боком к борту, вилы выше борта, груз над кузовом, назад тем же путём.
## Корпус погрузчика (0,68 м вперёд) до борта (1,2 м) не достаёт и при криво вставшей машине
func _move_forklift(k: float) -> void:
	if not _by_fork():
		return
	var l := site.local(0, truck.global_position)
	var s := 1.0 if _forklift_from.z > l.z else -1.0
	var side := Vector3(l.x + 1.0, _forklift_from.y, l.z + 3.5 * s)
	var way := smoothstep(0.0, 0.3, k) if k < 0.6 else 1.0 - smoothstep(0.72, 1.0, k)
	var reach_ := smoothstep(0.4, 0.5, k) - smoothstep(0.58, 0.66, k)
	site.forklift.position = _forklift_from.lerp(side, way) + Vector3(0, 0, -1.1 * s * reach_)
	var d := side - _forklift_from
	var ahead := lerp_angle(atan2(-d.x, -d.z), 0.0 if s > 0.0 else PI, smoothstep(0.7, 1.0, way)) # к борту встаёт прямо
	site.forklift.rotation.y = lerp_angle(deg_to_rad(site.data.points.forklift[3]), ahead, clampf(way * 4.0, 0.0, 1.0))
	site.fork.position.y = 1.95 * (smoothstep(0.3, 0.4, k) - smoothstep(0.66, 0.74, k))
	if is_instance_valid(_fork_load):
		_fork_load.visible = k < 0.52


func _drop_fork() -> void:
	if is_instance_valid(_fork_load):
		_fork_load.queue_free()
	_fork_load = null
	site.park_forklift()


# ---------- носильщики ----------

## сзади нет места для доски: говорим, пока не подвинется
func _cramped() -> void:
	var hud := game.sys("hud")
	if hud and _nag <= 0.0:
		_nag = 5.0
		hud.toast(W.t("Сзади мало места, проедь вперёд"), 4.0)


func _start_porters(i: int, load_up: bool) -> void:
	var beds: Array = _bed.filter(func(b: Node3D) -> bool: return load_up or b.visible)
	beds.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.position.z < b.position.z if load_up else a.position.z > b.position.z)
	var what: String = CARGO[kind][0]
	var pile := _pile_place(i, what, beds.size())
	var items: Array = []
	_pile = []
	for k in beds.size():
		var one := site.prop(what)
		site.add_pile(i, one, pile.at[beds.size() - 1 - k if load_up else k]) # берут сверху, кладут снизу
		_pile.append(one)
		items.append({bed = beds[k], pile = one, what = what})
	porters = Porters.new()
	porters.site = site
	porters.ramp = ramp
	porters.where = i
	porters.loading = load_up
	own(porters)
	porters.begin(site.workers(i, 3), items, pile.drop, pile.box)


## где штабель: сзади слева, сзади справа, сзади прямо. {at: места вещей, drop: где стоять, box: обойти}
func _pile_place(i: int, what: String, n: int) -> Dictionary:
	var a := site.part(what).get_aabb()
	var cols := 1 if a.size.x > 1.2 else (3 if n > 4 else 2)
	var rows := ceili(float(n) / cols)
	var tall := a.size.y > 1.0 # окна ставят в ряд, а не друг на друга
	var size := Vector2(cols * (a.size.x + 0.1), rows * (a.size.z + 0.1) if tall else a.size.z)
	var foot := ramp.foot_z()
	var z := maxf(truck.half.z + 0.6 + size.y / 2.0, foot - 0.3)
	var x := 1.35 + size.x / 2.0
	var mid := site.at(i, STORE)
	var drop := site.at(i, [STORE[0], 0.1, STORE[2] + size.y / 2.0 + 0.5])
	var turn := site.xf(i).basis
	for p: Array in [[-x, z, -1.0, foot], [x, z, 1.0, foot], [0.0, foot + 1.7 + size.y / 2.0, 0.0, foot + 1.3]]:
		var c := ramp.beside(p[0], p[1])
		if _pile_free(c, size):
			mid = c
			drop = ramp.beside(p[2], p[3])
			turn = Basis(Vector3.UP, truck.global_rotation.y)
			break
	var out := {at = [], drop = drop, box = BuildDetour.box(Transform3D(turn, mid), size / 2.0, 0.2, 0.45)}
	var c := a.get_center()
	for k in n:
		var row := k / cols
		var l := Vector3((k % cols - (cols - 1) / 2.0) * (a.size.x + 0.1) - c.x, 0.0 if tall else row * a.size.y,
			((row - (rows - 1) / 2.0) * (a.size.z + 0.1) if tall else 0.0) - c.z)
		out.at.append(Transform3D(turn, mid + turn * l))
	return out


func _pile_free(at_: Vector3, size: Vector2) -> bool:
	if site.pile_near(at_, 1.0 + maxf(size.x, size.y) / 2.0):
		return false
	var box := BoxShape3D.new()
	box.size = Vector3(size.x, 1.2, size.y)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.collision_mask = Layers.SOLID_MASK
	q.transform = Transform3D(Basis(Vector3.UP, truck.global_rotation.y), at_ + Vector3.UP * 0.95)
	return truck.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## люди на землю, доску убрать. Чего не донесли до штабеля, там нет; штабель под погрузку уходит с машиной
func _end_porters() -> void:
	if porters:
		porters.stop()
		porters.queue_free()
		porters = null
		for one: Variant in _pile:
			if is_instance_valid(one) and (phase == "load" or not one.visible):
				one.queue_free()
		_pile = []
	if ramp:
		ramp.close()


## синяя полоса за прямоугольником: сюда ляжет доска. Красная: занято, встань другой стороной
func _show_back(dt: float) -> void:
	var on: bool = ground_zone.get("kind") == "park" and not ramp.up and _tray == null and (phase == "drive" or not _by_fork()) and near(ground_zone.pos, 40.0)
	_back.visible = on
	if not on:
		return
	var turn := Basis(Vector3.UP, ground_zone.yaw)
	if turn.z.dot(truck.global_basis.z) < 0.0: # встаёт другой стороной
		turn = Basis(Vector3.UP, ground_zone.yaw + PI)
	var pos: Vector3 = truck.global_position if parked() else ground_zone.pos + Vector3.UP * truck.height
	if parked():
		turn = Basis(Vector3.UP, truck.global_rotation.y)
	_back.global_transform = Transform3D(turn, Vector3(pos.x, ground_zone.pos.y + 0.07, pos.z) + turn.z * (truck.half.z + TruckRamp.NEED / 2.0))
	_look -= dt
	if _look <= 0.0:
		_look = 0.4
		var mat := (_back.mesh as BoxMesh).material as StandardMaterial3D
		mat.albedo_color = Color(0.2, 0.55, 1.0, 0.35) if TruckRamp.room(truck, Transform3D(turn, pos)) else Color(0.95, 0.2, 0.15, 0.4)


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
		if not (TruckRamp.room(truck, truck.global_transform) if kind == "sand" else ramp.open(truck)):
			_cramped()
			return
		phase = "unload"
		_t = 0.0
		step_to(4, "unloading", 90.0)
		park_here(to, "zone", truck)
		work.say("worker", "unload_1")
		if kind == "sand":
			_raise()
		else:
			_start_porters(to, false)


## стекло на скорости бьётся понемногу
func cargo_shake(dt: float) -> void:
	if _said <= 0.0:
		var hud := game.sys("hud")
		if hud:
			hud.toast(work.text_of("slow"), 3.0)
	lose(FAST_LOSE * dt)


# ---------- разгрузка ----------

func _unloading(dt: float) -> void:
	if not parked() or porters and not ramp.up: # уехал: доедет, продолжим. Что не сняли, осталось в кузове
		_end_porters()
		_lower()
		phase = "drive"
		_go_zone()
		return
	_t += dt
	if porters:
		if not porters.finished():
			return
		_end_porters()
	else:
		_dump(minf(1.0, _t / DUMP))
		if _t < DUMP:
			return
		_lower()
	work.say("worker", "unload_2")
	site.last_haul = to
	site.add(to)
	finish(cargo / 100.0 * (NIGHT if data.get("night", false) else 1.0))


## песок: кузов отдельной деталью в модели не сделан, поэтому поднимается железный поддон во весь кузов
func _raise() -> void:
	truck.extras.lid_open = true
	_tray = Node3D.new()
	truck.add_child(_tray)
	own(_tray)
	_tray.position = Vector3(0, TruckRamp.FLOOR - truck.height + 0.03, TruckRamp.EDGE)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("6d747b")
	mat.metallic = 0.4
	mat.roughness = 0.5
	var long := TruckRamp.EDGE - TruckRamp.FRONT - 0.1
	for b: Array in [[Vector3(2.16, 0.05, long), Vector3(0, 0, -long / 2.0)], [Vector3(0.05, 0.5, long), Vector3(-1.06, 0.25, -long / 2.0)],
			[Vector3(0.05, 0.5, long), Vector3(1.06, 0.25, -long / 2.0)], [Vector3(2.16, 0.5, 0.05), Vector3(0, 0.25, -long)]]:
		var one := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = b[0]
		box.material = mat
		one.mesh = box
		one.position = b[1]
		_tray.add_child(one)
	_sand = _bed.filter(func(b: Node3D) -> bool: return b.visible).map(func(b: Node3D) -> Array: return [b, b.position])
	_heap = site.prop(CARGO[kind][0])
	var back := truck.global_transform * Vector3(0, 0, truck.half.z + 1.3)
	site.add_pile(to, _heap, Transform3D(Basis(Vector3.UP, truck.global_rotation.y), work.ground(back)))
	_heap.visible = false
	sound("door_open", back, 0.8)


## k 0..1: поднялся, песок съехал в кучу сзади, опустился
func _dump(k: float) -> void:
	if _tray == null:
		return
	_tray.rotation.x = deg_to_rad(DUMP_TILT) * (smoothstep(0.0, 0.3, k) - smoothstep(0.78, 1.0, k))
	var slide := 6.5 * smoothstep(0.2, 0.75, k)
	var gone := 0
	for s: Array in _sand:
		var l: Vector3 = s[1] - _tray.position + Vector3(0, 0, slide)
		var one: Node3D = s[0]
		var was := one.visible
		one.transform = _tray.transform * Transform3D(Basis(), l)
		one.visible = l.z < 0.1
		if not one.visible:
			gone += 1
			if was:
				sound("land", _heap.global_position, 0.7)
	_heap.visible = gone > 0
	if gone > 0:
		var share := float(gone) / _bed.size()
		_heap.scale = Vector3(1.2 + 1.0 * share, 0.6 + 1.0 * share, 1.2 + 0.7 * share)


## опустить сразу: что осталось, лежит на своём месте
func _lower() -> void:
	if _tray == null:
		return
	for s: Array in _sand:
		if is_instance_valid(s[0]):
			(s[0] as Node3D).transform = Transform3D(Basis(), s[1])
	_sand = []
	_tray.queue_free()
	_tray = null
	if is_instance_valid(truck):
		truck.extras.lid_open = false


func stop() -> void:
	_drop_fork()
	_end_porters()
	_lower()
	if is_instance_valid(truck) and truck.crashed.is_connected(_on_crash):
		truck.crashed.disconnect(_on_crash)
	site.back_to_work(from)


func bot(action: String) -> void:
	if action == "дошёл" and phase == "drive":
		var z: Array = site.data.points.zone
		truck.global_transform = site.xf(to) * Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3(z[0], truck.height, z[2]))
		game.sys("player").global_position = truck.global_position + Vector3(3, 0, 0)

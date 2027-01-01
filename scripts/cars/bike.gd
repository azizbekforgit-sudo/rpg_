class_name Bike
extends CharacterBody3D
## Велосипед, скутер, самокат, скейт (PLAN.md, пункт 16). Не Car: два колеса на физике машины падают.
## Начало тела: на земле посередине между колёсами, вперёд -Z. Скорость здесь в м/с.
##
## Договор: create(kind, color), control(gas, steer, brake), rider, kind, speed, can_ride(), throw_rider(power).
## Ездока сажает тот, кто зовёт: mount(who), потом who.sit(bike, bike.seat). Слезть: dismount().

signal thrown(who: Node, power: float) ## ездок упал; power: км/ч удара
signal kicked ## толчок ногой (самокат, скейт), для звука
signal jumped
signal bumped(kmh: float) ## стукнулся без падения
signal rang ## гудок или звонок
signal pulled(who: Node, at: Vector3) ## игрок стащил ездока: владелец ставит жителя в at и пишет set_meta("victim", id)

const Parts := preload("res://scripts/cars/bike_parts.gd")
const KINDS := ["bike", "moped", "kick", "skate"]
const GROUP := "bikes" ## здесь все велики: enter.gd и traffic.gd ищут по группе
const NAMES := {bike = "Велосипед", moped = "Скутер", kick = "Самокат", skate = "Скейт"}
## top и sprint в км/ч, accel м/с², lean градусы
const CFG := {
	bike = {top = 24.0, sprint = 32.0, accel = 3.0, lean = 28.0},
	moped = {top = 55.0, sprint = 55.0, accel = 4.5, lean = 28.0},
	kick = {top = 20.0, sprint = 20.0, accel = 2.5, lean = 28.0},
	skate = {top = 22.0, sprint = 22.0, accel = 2.5, lean = 12.0},
}
## где у ездока опора: сиденье или доска, [высота, назад от середины], м
const SEAT := {bike = [0.93, 0.2], moped = [0.77, 0.25], kick = [0.155, 0.08], skate = [0.115, 0.0]}
const BRAKE := 8.0 ## м/с²
const ROLL := 0.8 ## м/с²: накат без педали
const BACK := 1.0 ## м/с: назад ногами
const RADIUS_MIN := 1.6 ## м: самый крутой поворот
const CURB := 0.18 ## м: на такой заезжает
const CURB_LOSS := 0.8 ## доля скорости после бордюра
const JUMP := 0.5 ## м, только скейт
const FALL_KMH := 18.0 ## удар сильнее: ездок падает
const FALL_MOST := 10.0 ## урон не больше
## доля скорости машины, с которой тот же удар валит человека: легче, значит слабее
const PUNCH := {bike = 0.7, moped = 0.85, kick = 0.6, skate = 0.55}
const Hero := preload("res://scripts/people/player.gd")
const WATER_TOP := 1.5 ## м/с: в воде
const WATER_DEEP := 0.6 ## м
const SPRINT_TIME := 6.0 ## с, велосипед
const REST_TIME := 4.0
const STAND_LEAN := 8.0 ## градусы: на подножке
const LYING := 80.0

var kind := "bike"
var rider: Node = null
var speed := 0.0 ## м/с вперёд
var sprint := false ## клавиша спринта
var tired := 0.0 ## с: ещё отдыхает после спринта
var stride := 0.0 ## рад: угол педалей или толчка, по нему поза ездока
var steer_now := 0.0 ## -1..1, вправо плюс
var lying := false ## уронили
var lights := false
var puppet := false ## скутер потока: его двигает mopeds.gd, своей езды нет, сбить может только машина игрока
var seat: Node3D ## сюда player.sit: его корень встаёт на 1.5 * K ниже этой точки

var _gas := 0.0
var _steer := 0.0
var _brake := false
var _sprint_used := 0.0
var _up := 0.0 ## м/с по вертикали
var _lean := 0.0
var _pitch := 0.0
var _tilt: Node3D ## наклон и тангаж: модель и сиденье
var _model: Node3D
var _wheels: Array[Node3D] = []
var _steer_node: Node3D
var _crank: Node3D
var _blink := 0.0
var _shove := Vector3.ZERO ## толкнула машина: летит и гаснет
var _blinks: Array = []
var _settled := false
var _tick := 0
var _marks := {} ## id жителя -> когда его задели или спугнули



static func create(k: String, color: Variant = null) -> Bike:
	var b := Bike.new()
	b._build(k, color)
	return b


func _build(k: String, color: Variant) -> void:
	kind = k if k in KINDS else "bike"
	name = "Bike_" + kind
	add_to_group(GROUP)
	process_physics_priority = -1 # раньше игрока: сиденье уже на новом месте, когда он садится на него
	collision_layer = Layers.PEOPLE # игрок упирается, машины проходят и толкают сами (_cars)
	collision_mask = Layers.CITY | Layers.CARS | Layers.PROPS
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING # высоту ведём сами по лучам под колёсами
	var half: float = Parts.SIZE[kind].half
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	# низ выше бордюра: на него заезжаем лучами
	box.size = Vector3(0.3, 0.7, half * 2.0 + Parts.SIZE[kind].radius)
	shape.shape = box
	shape.position.y = CURB + 0.05 + box.size.y / 2.0
	add_child(shape)
	_tilt = Node3D.new()
	add_child(_tilt)
	_model = Parts.build(kind, color)
	_tilt.add_child(_model)
	for id: String in ["WheelF", "WheelR"]:
		_wheels.append(_model.find_child(id, true, false) as Node3D)
	_steer_node = _model.find_child("Steer", true, false) as Node3D
	_crank = _model.find_child("Crank", true, false) as Node3D
	_blinks = _model.find_children("Blink*", "MeshInstance3D", true, false)
	seat = Node3D.new()
	# таз ездока на 2.2k выше его ступней, sit ставит ступни на 1.5k ниже точки (как в enter.seat_top)
	var k_fig := PersonMesh.TALL / PersonMesh.BASE_HEIGHT * U.STUD
	var at: Array = SEAT[kind]
	var y: float = at[0] - 0.7 * k_fig if kind in ["bike", "moped"] else at[0] + 1.5 * k_fig
	seat.position = Vector3(0, y, at[1])
	_tilt.add_child(seat)
	_pose(1.0)


func control(gas: float, steer: float, brake := false) -> void:
	_gas = clampf(gas, -1.0, 1.0)
	_steer = clampf(steer, -1.0, 1.0)
	_brake = brake


## прыжок скейта на пробел
func jump() -> void:
	if kind == "skate" and rider != null and _up == 0.0:
		_up = sqrt(2.0 * U.GRAVITY * JUMP)
		jumped.emit()


func can_ride() -> bool:
	return rider == null and absf(speed) < 1.0


func mount(who: Node) -> void:
	rider = who
	lying = false
	control(0.0, 0.0)
	if who is PhysicsBody3D:
		add_collision_exception_with(who)
	if kind == "moped":
		var game: Variant = who.get("game") if who else null
		var city: Node = game.sys("city") if game else null
		set_lights(city != null and city.get("dark") != null and city.dark > 0.5)


## слез сам; куда ставить ездока, решает зовущий
func dismount() -> Node:
	var who := rider
	rider = null
	sprint = false
	control(0.0, 0.0)
	set_lights(false)
	if who is PhysicsBody3D:
		# не сразу: иначе кузов вытолкнет ездока
		var id := who.get_instance_id()
		get_tree().create_timer(0.5).timeout.connect(func() -> void:
			var body := instance_from_id(id) as PhysicsBody3D
			if body and rider != body:
				remove_collision_exception_with(body))
	return who


## ездок падает. power: км/ч удара
func throw_rider(power: float) -> void:
	if rider == null:
		return
	var who := rider
	var ahead := -global_basis.z * speed
	dismount()
	lying = kind != "skate"
	speed *= 0.3
	if who.has_method("stand"): # игрок: то же падение, что при прыжке из машины
		var side := global_basis.x * 0.6
		who.stand(global_position + side + Vector3.UP * 0.1)
		who.velocity = ahead * 0.5
		who.hurt(clampf((power - FALL_KMH) * 0.3, 1.0, FALL_MOST), self)
		who.show_pose("Down")
		var game: Variant = who.get("game")
		var state: Node = game.sys("state") if game else null
		if state:
			state.hold("bail", "PLAY")
			var id := who.get_instance_id()
			get_tree().create_timer(1.0).timeout.connect(func() -> void:
				state.release("bail")
				var p := instance_from_id(id) as Node
				if p and not p.seated():
					p.stop_pose())
	thrown.emit(who, power)


func ring() -> void:
	rang.emit()


func set_lights(on: bool) -> void:
	if kind != "moped":
		return
	lights = on
	for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		var mesh := mi.mesh as ArrayMesh
		for i in mesh.get_surface_count():
			if mesh.surface_get_name(i) == "lamp":
				var m: StandardMaterial3D = Parts.own("lamp")
				m.emission_enabled = on
				mi.set_surface_override_material(i, m)


## поворотники: side -1 левый, 1 правый, 0 погасить
func _blinkers(side: int, dt: float) -> void:
	_blink = fmod(_blink + dt, 0.8) if side != 0 else 0.0
	for mi: MeshInstance3D in _blinks:
		var mine := -1 if mi.name.begins_with("BlinkL") else 1
		var on := side == mine and _blink < 0.4
		var m := mi.get_surface_override_material(0) as StandardMaterial3D
		if m == null:
			m = Parts.own("blink")
			mi.set_surface_override_material(0, m)
		m.emission_enabled = on


func top_speed() -> float:
	var cfg: Dictionary = CFG[kind]
	return (cfg.sprint if sprint and tired <= 0.0 else cfg.top) / 3.6


func _physics_process(dt: float) -> void:
	_tick += 1
	if not _settled:
		_settled = true
		var y: Variant = _ground(global_position, 3.0)
		if y != null:
			global_position.y = y
	if (_tick % 4 == 0 or rider != null) and _cars():
		return
	if puppet:
		_pose(dt)
		return
	if _shove != Vector3.ZERO:
		velocity = _shove
		move_and_slide()
		_shove = _shove.move_toward(Vector3.ZERO, 12.0 * dt)
		var y: Variant = _ground(global_position)
		if y != null:
			global_position.y = y
	if rider == null and speed == 0.0 and _up == 0.0:
		_pose(dt) # стоит: только подножка
		return
	var from := global_position
	_drive(dt)
	_water(dt)
	_roll(dt)
	_people(from, dt)
	_pose(dt)


## в воде ползёт и уходит вниз вместе с ездоком
func _water(dt: float) -> void:
	var deep := Hero.water_at(global_position)
	_tilt.position.y = move_toward(_tilt.position.y, -WATER_DEEP * deep, dt)
	if deep > 0.3:
		speed = clampf(speed, -WATER_TOP, WATER_TOP)


## игрок едет на людей: отпрыгивают или падают, как от машины, но удар слабее. Ездок тоже валится
func _people(from: Vector3, dt: float) -> void:
	if rider == null or not rider.has_method("hurt") or dt <= 0.0:
		return
	var game: Variant = rider.get("game")
	var people: Node = game.sys("people") if game else null
	if people == null:
		return
	var kmh := absf(speed) * 3.6
	var punch: float = absf(speed) * PUNCH[kind]
	var half := Vector3(0.3, 0.6, Parts.SIZE[kind].half)
	var source := {kind = "player", id = 1}
	var now := Time.get_ticks_msec() / 1000.0
	for n: Variant in people.near(global_position, 3.0 + absf(speed)):
		if n.state in ["Down", "Fall"] or n.story or n.safe or n.seat >= 0 or now - _marks.get(n.id, -INF) < 1.0:
			continue
		var got: Dictionary = people.car_path(from, global_position, n.pos, dt, half)
		if got.has("hit") and punch >= people.FALL_SPEED:
			_marks[n.id] = now
			people._run_over(n, got, half, punch, {pos = global_position, driver = source})
			_crash(kmh)
			return
		if got.has("time"):
			_marks[n.id] = now - 0.5 # раз в полсекунды
			people.stimulus.emit("carRush", got.line, {source = source, victim = {kind = "npc", id = n.id}, power = got.time})


func _drive(dt: float) -> void:
	var cfg: Dictionary = CFG[kind]
	_sprint(dt)
	steer_now = move_toward(steer_now, _steer if rider != null else 0.0, dt / 0.15)
	var gas := _gas if rider != null else 0.0
	var brake := _brake and rider != null and kind != "skate" # у скейта пробел это прыжок
	if _up == 0.0 or kind != "skate":
		if brake or gas * speed < 0.0:
			speed = move_toward(speed, 0.0, BRAKE * dt)
		elif gas > 0.0:
			var top := top_speed()
			speed = move_toward(speed, top * gas, (cfg.accel if speed < top * gas else ROLL * 2.0) * dt)
		elif gas < 0.0:
			speed = move_toward(speed, -BACK, BACK * 2.0 * dt)
		else:
			speed = move_toward(speed, 0.0, (ROLL if rider != null else 3.0) * dt)
	# угол педалей и толчков: толчок раз в круг
	if gas > 0.0 and speed > 0.1:
		var was := stride
		stride = fmod(stride + dt * (speed * 1.4 if kind == "bike" else 5.0), TAU)
		if kind in ["kick", "skate"] and stride < was:
			kicked.emit()
	# поворот: чем быстрее, тем шире, иначе наклон больше предела
	var radius := maxf(RADIUS_MIN, speed * speed / (U.GRAVITY * tan(deg_to_rad(cfg.lean))))
	rotate_y(-steer_now * speed / radius * dt)


func _sprint(dt: float) -> void:
	if kind != "bike":
		return
	if tired > 0.0:
		tired -= dt
		return
	if sprint and rider != null and _gas > 0.0:
		_sprint_used += dt
		if _sprint_used >= SPRINT_TIME:
			_sprint_used = 0.0
			tired = REST_TIME
	else:
		_sprint_used = maxf(0.0, _sprint_used - dt)


func _ground(at: Vector3, deep := 1.0) -> Variant:
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.6, at + Vector3.DOWN * deep, Layers.WHEEL_MASK)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return null if hit.is_empty() else hit.position.y


func _roll(dt: float) -> void:
	var half: float = Parts.SIZE[kind].half
	var fwd := -global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	# стена впереди: земля под носом выше, чем можно заехать
	if _up == 0.0 and absf(speed) > 0.05:
		var way := fwd * signf(speed)
		var probe: Variant = _ground(global_position + way * (half + absf(speed) * dt + 0.05))
		if probe != null and probe - global_position.y > CURB + absf(speed) * dt * 0.3:
			_crash(absf(speed) * 3.6)
			return
	velocity = fwd * speed
	var before := velocity
	move_and_slide()
	for i in get_slide_collision_count():
		var normal := get_slide_collision(i).get_normal()
		if absf(normal.y) > 0.5:
			continue
		var into := -before.dot(normal) # вдоль стены скользим, в лоб: стоп
		if into > 2.0:
			_crash(into * 3.6)
			return
	speed = signf(speed) * minf(absf(speed), Vector2(get_real_velocity().x, get_real_velocity().z).length())
	_heights(dt, fwd, half)
	if global_position.y < -30.0:
		speed = 0.0
		global_position.y = 1.0


## земля под двумя колёсами: высота, тангаж, бордюр, падение с уступа
func _heights(dt: float, fwd: Vector3, half: float) -> void:
	var front: Variant = _ground(global_position + fwd * half)
	var back: Variant = _ground(global_position - fwd * half)
	if front == null and back == null:
		_up -= U.GRAVITY * dt
		global_position.y += _up * dt
		return
	var f: float = front if front != null else back
	var b: float = back if back != null else front
	var ground := (f + b) / 2.0
	if _up != 0.0 or global_position.y > ground + 0.05: # в воздухе
		_up -= U.GRAVITY * dt
		global_position.y += _up * dt
		if global_position.y <= ground and _up <= 0.0:
			global_position.y = ground
			_up = 0.0
		return
	var rise := ground - global_position.y
	if rise > 0.035: # заехал на бордюр: половина на каждое колесо, поэтому раз на колесо
		speed *= sqrt(CURB_LOSS)
		bumped.emit(absf(speed) * 3.6)
	global_position.y = ground
	_pitch = atan2(f - b, half * 2.0)


func _crash(kmh: float) -> void:
	if kmh > FALL_KMH and rider != null:
		throw_rider(kmh)
	elif kmh > 3.0:
		bumped.emit(kmh)
	speed = 0.0


## машина рядом: стоящий велик отлетает от неё, ездока на ходу сбивает. true: сбила
func _cars() -> bool:
	if has_meta("child"):
		return false # ребёнка не сбить и не оттолкнуть
	var shape := SphereShape3D.new()
	shape.radius = Parts.SIZE[kind].half + 0.15
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis(), global_position + Vector3.UP * 0.6)
	q.collision_mask = Layers.CARS
	for hit: Dictionary in get_world_3d().direct_space_state.intersect_shape(q, 2):
		var car := hit.collider as RigidBody3D
		if car == null:
			continue
		var push := car.linear_velocity
		push.y = 0.0
		if push.length() < 0.5:
			continue
		if puppet and not (car is Car and (car as Car).driver == "player"):
			continue # копии потока разъезжаются сами
		var closing := (push + global_basis.z * speed).length() * 3.6
		if rider != null:
			if closing <= FALL_KMH:
				continue # тихо: move_and_slide сам не даст въехать
			throw_rider(closing)
		var away := global_position - car.global_position
		away.y = 0.0
		_shove = push * 1.1 + away.normalized()
		speed = 0.0
		lying = kind != "skate" and push.length() > 2.0
		return true
	return false


func _roll_wheels(dt: float) -> void:
	for wheel in _wheels:
		if wheel:
			wheel.rotate_x(-speed / Parts.SIZE[kind].radius * dt)


func _pose(dt: float) -> void:
	_roll_wheels(dt)
	var want := 0.0 # плюс: верх уходит влево
	if lying:
		want = deg_to_rad(LYING)
	elif rider == null:
		want = 0.0 if kind == "skate" or absf(speed) > 1.0 else deg_to_rad(STAND_LEAN)
	else:
		var most := deg_to_rad(CFG[kind].lean)
		var radius := maxf(RADIUS_MIN, speed * speed / (U.GRAVITY * tan(most)))
		want = -steer_now * minf(most, atan(speed * speed / (radius * U.GRAVITY)))
	_lean = lerpf(_lean, want, minf(1.0, dt * 8.0))
	_tilt.basis = Basis(Vector3.RIGHT, _pitch) * Basis(Vector3.BACK, _lean)
	if _steer_node:
		_steer_node.rotation.y = -steer_now * 0.5 if rider != null else 0.25
	if _crank:
		_crank.rotation.x = -stride
	if kind == "moped":
		_blinkers(int(signf(steer_now)) if rider != null and absf(steer_now) > 0.6 else 0, dt)

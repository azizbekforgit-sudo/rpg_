class_name Heli
extends CharacterBody3D
## Вертолёт (docs/heli/PLAN.md). Начало тела: земля под осью винта, нос в -Z. Метры и м/с.
## Тело всегда стоит ровно и крутится только по Y, крен и наклон носа живут в _tilt.
## Сажает и высаживает enter.gd: board(who), control(gas, turn, lift), leave(). Ставит на место helis.gd.

signal bumped(ms: float) ## удар: сколько м/с потеряно

const Sounds := preload("res://scripts/game/sounds.gd")
const RoadGraph := preload("res://scripts/cars/road_graph.gd")
const GROUP := "helis" ## traffic.gd ищет по группе
# ===== полёт: что можно крутить =====
const TOP := 55.0 ## м/с вперёд
const BACK := 15.0
const ACCEL := 9.0 ## м/с²
const BRAKE := 12.0
const COAST := 7.0 ## сам, без кнопок
const UP := 10.0 ## м/с
const DOWN := 8.0
const LIFT := 6.0 ## м/с²: набор и потеря вертикальной скорости
const LAND := 2.0 ## м/с: у самой земли вниз не быстрее
const LAND_FROM := 6.0 ## м: отсюда спуск начинает стихать
const TURN := [1.2, 0.5] ## рад/с: на месте и на полной скорости
const TURN_SOFT := 3.0
const SIDE_SOFT := 2.5 ## как быстро гаснет скорость вбок
const NOSE_DOWN := 14.0 ## градусы
const NOSE_UP := 12.0
const BANK := 28.0
const CEILING := {pc = 120.0, phone = 80.0} ## м: выше виден край загруженного города
const CEILING_SOFT := 10.0
const EDGE := 300.0 ## м: столько можно улететь за последнюю дорогу
const EDGE_SOFT := 150.0 ## м: на последних метрах разворачивает
const SPIN_UP := 3.5 ## с: раскрутка
const SPIN_DOWN := 6.0
const FLY_POWER := 0.8 ## с таких оборотов отрывается
const ROTOR := 28.0 ## рад/с
const TAIL := 60.0
const SOFT_HIT := 4.0 ## м/с: удар слабее без последствий
const HIT_DAMAGE := 6.0
const HIT_GAP := 0.4 ## с
const SMOKE_HP := 40.0
const DEAD_SINK := 14.0 ## м/с: мотор заглох
const Hero := preload("res://scripts/people/player.gd")
const GROUND := 0.3 ## м: ниже считается, что стоит
const FAR_DOWN := 200.0 ## м: луч вниз
const SIT := 0.9 ## рост пилота в кабине
const DOOR := 68.0 ## градусы
const DOOR_TIME := 0.35
const PIVOT := Vector3(0, 1.6, 0) ## вокруг чего кренится
const DUST_FROM := 6.0 ## м
const HEARD := 250.0 ## м
# ====================================

var game: Game
var driver: Node = null
var speed := 0.0 ## м/с по горизонтали
var height_above := 0.0 ## м до того, что под лыжами
var power := 0.0 ## обороты 0..1
var hp := 100.0
var grounded := true
var lights := false ## прожектор
var cabin := false ## камера внутри: мотор глуше. Ставит game_camera.gd
var seat: Node3D ## сюда player.sit
var eye: Node3D

var _gas := 0.0
var _steer := 0.0
var _lift := 0.0
var _turn := 0.0 ## рад/с, вправо плюс
var _solid := false ## под вертолётом есть земля
var _touch := false ## в прошлом шаге коснулся опоры снизу
var _hit_at := -INF
var _dead_from := INF ## м: на какой высоте отказал мотор; INF: цел или уже упал
var _clock := 0.0
var _tilt: Node3D
var _nose := 0.0 ## рад, вверх плюс
var _bank := 0.0 ## рад, вправо плюс
var _air := 0.0 ## 0 на земле, 1 в воздухе: покачивание
var _rotor: Node3D
var _tail: Node3D
var _stick: Node3D
var _beacon: Node3D
var _blur: Array = [] ## [материал, его непрозрачность]
var _discs: Array[Node3D] = []
var _doors := {}
var _door_tween := {}
var _rotor_shape: CollisionShape3D
var _lamp: SpotLight3D
var _sound: AudioStreamPlayer3D
var _smoke: CPUParticles3D
var _dust: CPUParticles3D

static var _box := Rect2() ## где есть дороги, м


static func create() -> Heli:
	var h := Heli.new()
	h._build()
	return h


func _build() -> void:
	name = "Heli"
	add_to_group(GROUP)
	process_physics_priority = -1 # раньше игрока: сиденье уже на новом месте
	collision_layer = Layers.CARS
	collision_mask = Layers.CITY | Layers.CARS | Layers.PROPS
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	_add_box(Vector3(2.2, 0.25, 3.2), Vector3(0, 0.125, -0.6)) # лыжи: у модели они от -2.4 до 1.2
	_add_box(Vector3(1.8, 1.9, 4.4), Vector3(0, 1.45, -0.3))
	_add_box(Vector3(0.5, 0.7, 4.6), Vector3(0, 1.95, 4.8))
	var disc := CylinderShape3D.new()
	disc.radius = 5.3
	disc.height = 0.2
	_rotor_shape = _add_shape(disc, Vector3(0, 3.25, 0))
	_rotor_shape.disabled = true
	_tilt = Node3D.new()
	_tilt.name = "Tilt"
	add_child(_tilt)
	var model := (load("res://assets/heli/helicopter.glb") as PackedScene).instantiate() as Node3D
	_tilt.add_child(model)
	_rotor = _part(model, "HeliRotor")
	_tail = _part(model, "HeliTailRotor")
	_stick = _part(model, "HeliStick")
	_beacon = _part(model, "HeliLight_Beacon")
	_doors = {R = _part(model, "HeliDoorR"), L = _part(model, "HeliDoorL")}
	for id: String in ["HeliRotorBlur", "HeliTailBlur"]:
		_own_blur(_part(model, id))
	eye = _part(model, "Eye")
	# пилот: таз на 0,1 м выше подушки. sit ставит ступни на 1.5k ниже точки, таз на 2.2k * рост выше ступней (как enter.seat_top)
	seat = Node3D.new()
	var k := PersonMesh.TALL / PersonMesh.BASE_HEIGHT * U.STUD
	seat.position = _part(model, "SeatPilot").position + Vector3(-0.04, 0.35 * U.STUD + (1.5 - 2.2 * SIT) * k, 0)
	_tilt.add_child(seat)
	_lamp = SpotLight3D.new()
	_lamp.position = Vector3(0, 0.55, -2.6)
	_lamp.rotation.x = deg_to_rad(-28.0)
	_lamp.spot_range = 130.0
	_lamp.spot_angle = 24.0
	_lamp.light_energy = 14.0
	_lamp.light_color = Color(1.0, 0.96, 0.86)
	_lamp.visible = false
	_tilt.add_child(_lamp)
	_smoke = _cloud(Color(0.12, 0.12, 0.12, 0.55), 26, 1.8, 0.9)
	_smoke.position = _part(model, "Smoke").position
	_smoke.direction = Vector3.UP
	_smoke.spread = 20.0
	_smoke.initial_velocity_min = 1.5
	_smoke.initial_velocity_max = 3.0
	_tilt.add_child(_smoke)
	var stream := Sounds.files("heli_rotor")
	if not stream.is_empty():
		_sound = AudioStreamPlayer3D.new()
		_sound.stream = stream[0]
		_sound.bus = &"Cars"
		_sound.unit_size = 22.0
		_sound.max_distance = HEARD
		_sound.position = Vector3(0, 3.0, 0)
		add_child(_sound)
	set_physics_process(false)


func _part(model: Node3D, id: String) -> Node3D:
	return model.find_child(id, true, false) as Node3D


func _add_shape(shape: Shape3D, at: Vector3) -> CollisionShape3D:
	var node := CollisionShape3D.new()
	node.shape = shape
	node.position = at
	add_child(node)
	return node


func _add_box(size: Vector3, at: Vector3) -> void:
	var box := BoxShape3D.new()
	box.size = size
	_add_shape(box, at)


## размытый винт: свои материалы, чтобы менять прозрачность
func _own_blur(disc: Node3D) -> void:
	disc.visible = false
	_discs.append(disc)
	var mi := disc as MeshInstance3D
	if mi == null:
		return
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(i) as BaseMaterial3D
		if m:
			m = m.duplicate()
			mi.set_surface_override_material(i, m)
			_blur.append([m, m.albedo_color.a])


## мягкие клубы: дым и пыль
func _cloud(color: Color, amount: int, life: float, size: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.amount = amount
	p.lifetime = life
	p.gravity = Vector3.ZERO
	var fade := Gradient.new()
	fade.set_color(0, Color.WHITE)
	fade.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = fade
	tex.width = 64
	tex.height = 64
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = tex
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	quad.material = m
	p.mesh = quad
	var ramp := Gradient.new()
	ramp.set_color(0, Color(color, 0.0))
	ramp.set_color(1, Color(color, 0.0))
	ramp.add_point(0.2, color)
	p.color_ramp = ramp
	var grow := Curve.new()
	grow.max_value = 2.0
	grow.add_point(Vector2(0, 0.6))
	grow.add_point(Vector2(1, 2.0))
	p.scale_amount_curve = grow
	return p


# ===== договор =====

## people.gd _viewers: это не бегущий человек
func seated() -> bool:
	return true


## gas вперёд плюс, turn вправо плюс, lift вверх плюс; -1..1
func control(gas: float, turn: float, lift: float) -> void:
	_gas = clampf(gas, -1.0, 1.0)
	_steer = clampf(turn, -1.0, 1.0)
	_lift = clampf(lift, -1.0, 1.0)


func board(who: Node) -> void:
	driver = who
	control(0.0, 0.0, 0.0)
	set_physics_process(true)


func leave() -> void:
	driver = null
	cabin = false
	control(0.0, 0.0, 0.0)
	set_lights(false)
	set_physics_process(true)


func can_board() -> bool:
	return driver == null and hp > 0.0 and grounded


## стоит на чём-то твёрдом: можно выходить
func parked() -> bool:
	return grounded and velocity.length() < 1.0


## точка на земле (или крыше) под вертолётом
func under() -> Vector3:
	return global_position - Vector3.UP * height_above


func ceiling() -> float:
	return CEILING.get(Game.quality, CEILING.pc)


func set_lights(on: bool) -> void:
	lights = on
	_lamp.visible = on


## side: "R" или "L"
func door(side: String, open: bool) -> void:
	var node: Node3D = _doors.get(side)
	if node == null:
		return
	if _door_tween.has(side) and _door_tween[side].is_valid():
		_door_tween[side].kill()
	var goal := deg_to_rad(DOOR if side == "R" else -DOOR) if open else 0.0
	var t := node.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	t.tween_property(node, "rotation:y", goal, DOOR_TIME).set_trans(Tween.TRANS_SINE)
	_door_tween[side] = t


## целый, заглушенный, на этом месте
func reset(at: Transform3D) -> void:
	global_transform = at
	velocity = Vector3.ZERO
	hp = 100.0
	power = 0.0
	speed = 0.0
	height_above = 0.0
	grounded = true
	_touch = false
	_turn = 0.0
	_nose = 0.0
	_bank = 0.0
	_air = 0.0
	for side: String in _doors:
		door(side, false)
	set_lights(false)
	_look(0.0)
	reset_physics_interpolation()
	set_physics_process(driver != null)


# ===== кадр =====

func _physics_process(dt: float) -> void:
	_clock += dt
	_measure()
	_engine(dt)
	_fly(dt)
	_fallen()
	_look(dt)
	if driver == null and grounded and power <= 0.0 and speed < 0.05:
		velocity = Vector3.ZERO
		set_physics_process(false)


## высота над тем, что под лыжами: середина и четыре угла. Под картой пусто: опорой считаем ноль
func _measure() -> void:
	var space := get_world_3d().direct_space_state
	var skip: Array[RID] = [get_rid()]
	if driver is CollisionObject3D:
		skip.append((driver as CollisionObject3D).get_rid())
	var best := INF
	for p: Vector3 in [Vector3(0, 0, -0.6), Vector3(-1, 0, -2), Vector3(1, 0, -2), Vector3(-1, 0, 0.9), Vector3(1, 0, 0.9)]:
		var from := global_transform * (p + Vector3.UP * 0.5)
		var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * FAR_DOWN, collision_mask)
		q.exclude = skip
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			best = minf(best, from.y - 0.5 - hit.position.y)
	_solid = best < INF or _touch
	height_above = maxf(0.0, best if best < INF else global_position.y)
	if _touch: # лыжа на заборе или краю крыши: лучи прошли мимо
		height_above = 0.0
	grounded = height_above < GROUND


## разбитый дотянул до земли: пилоту как при падении героя с той же высоты
func _fallen() -> void:
	if hp > 0.0:
		_dead_from = INF
		return
	if _dead_from == INF and not grounded:
		_dead_from = global_position.y
	elif _dead_from < INF and grounded:
		var harm := Hero.fall_damage(_dead_from - global_position.y, Hero.water_at(global_position) > 0.0)
		_dead_from = INF
		if driver and driver.has_method("hurt") and harm > 0.0:
			driver.hurt(harm, "fell")


func _engine(dt: float) -> void:
	if driver != null and hp > 0.0:
		power = minf(1.0, power + dt / SPIN_UP)
	else: # в падении винт крутит встречный воздух
		power = maxf(0.0 if grounded else minf(power, 0.35), power - dt / SPIN_DOWN)
	_rotor_shape.disabled = power <= 0.02


func _fly(dt: float) -> void:
	var alive := hp > 0.0
	var can := alive and driver != null and power >= FLY_POWER
	var share := 1.0 if alive else 0.5
	var lift := _lift if can else 0.0
	var free := not grounded # на земле не едет и не крутится
	var gas := _gas * share if free and driver != null else 0.0
	var steer := _steer * share if free and driver != null else 0.0
	# поворот
	var flat := Vector3(velocity.x, 0, velocity.z)
	var edge := _edge()
	if edge != Vector3.ZERO and free:
		var home := -edge.normalized()
		var off := angle_difference(atan2(-home.x, -home.z), global_rotation.y) # плюс: домой вправо
		steer = lerpf(steer, clampf(off * 1.5, -1.0, 1.0), edge.length())
	var most := lerpf(TURN[0], TURN[1], clampf(speed / TOP, 0.0, 1.0))
	_turn = lerpf(_turn, steer * most, 1.0 - exp(-TURN_SOFT * dt)) if free else 0.0
	rotation.y = wrapf(rotation.y - _turn * dt, -PI, PI)
	# вперёд и вбок
	var nose := -global_basis.z
	var right := global_basis.x
	var ahead := flat.dot(nose)
	var side := flat.dot(right) * exp(-SIDE_SOFT * dt)
	if not free:
		ahead = move_toward(ahead, 0.0, 20.0 * dt)
		side = move_toward(side, 0.0, 20.0 * dt)
	elif gas > 0.0:
		ahead = move_toward(ahead, TOP * gas, (BRAKE if ahead < 0.0 else (ACCEL if ahead < TOP * gas else COAST)) * dt)
	elif gas < 0.0:
		ahead = move_toward(ahead, BACK * gas, (BRAKE if ahead > 0.0 else ACCEL) * dt)
	else:
		ahead = move_toward(ahead, 0.0, COAST * dt)
	flat = nose * ahead + right * side
	if edge != Vector3.ZERO: # чем ближе к краю, тем медленнее наружу
		var out := edge.normalized()
		var over := flat.dot(out) - TOP * (1.0 - edge.length())
		if over > 0.0:
			flat -= out * minf(over, 25.0 * dt)
	# вверх и вниз
	var climb := velocity.y
	if grounded and lift <= 0.0:
		climb = -0.5 if _solid else 0.0 # держит лыжи на опоре; земли ещё нет: не проваливается
	else:
		var want := lift * (UP if lift > 0.0 else DOWN)
		if not can:
			want = -DEAD_SINK if not alive else -3.0
		want = minf(want, clampf((ceiling() - global_position.y) / CEILING_SOFT, -0.3, 1.0) * UP)
		climb = move_toward(climb, want, LIFT * dt)
		var low := -lerpf(LAND, DOWN, clampf(height_above / LAND_FROM, 0.0, 1.0))
		if climb < low and alive:
			climb = move_toward(climb, low, 30.0 * dt)
	velocity = flat + Vector3.UP * climb
	var before := velocity
	move_and_slide()
	_touch = false
	var hit := Vector3.ZERO
	for i in get_slide_collision_count():
		var normal := get_slide_collision(i).get_normal()
		if normal.y > 0.7 and before.y <= 0.0:
			_touch = true
		if before.dot(normal) < before.dot(hit) or hit == Vector3.ZERO:
			hit = normal
	if hit != Vector3.ZERO:
		_bump((before - velocity).length(), hit)
	speed = Vector2(velocity.x, velocity.z).length()
	_pose(dt, gas, ahead)


func _bump(lost: float, normal: Vector3) -> void:
	if lost <= SOFT_HIT:
		return
	velocity += normal * minf(lost * 0.25, 4.0) # отскок: винт не прилипает к стене
	if _clock - _hit_at < HIT_GAP:
		return
	_hit_at = _clock
	hp = maxf(0.0, hp - (lost - SOFT_HIT) * HIT_DAMAGE)
	bumped.emit(lost)


## за край дорог: куда наружу, длина 0..1; ноль внутри
func _edge() -> Vector3:
	if not _box.has_area():
		var first := true
		for n: Variant in RoadGraph.nodes:
			if n == null:
				continue
			var at := Vector2(n.pos.x, n.pos.z) * U.STUD
			_box = Rect2(at, Vector2.ZERO) if first else _box.expand(at)
			first = false
		if not _box.has_area():
			return Vector3.ZERO
	var inner := _box.grow(EDGE - EDGE_SOFT)
	var me := Vector2(global_position.x, global_position.z)
	var out := (me - me.clamp(inner.position, inner.end)) / EDGE_SOFT
	return Vector3(out.x, 0, out.y).limit_length(1.0)


# ===== вид =====

func _pose(dt: float, gas: float, ahead: float) -> void:
	var nose := 0.0
	var bank := 0.0
	if not grounded:
		if gas > 0.0:
			nose = -NOSE_DOWN * gas
		elif gas < 0.0:
			nose = NOSE_UP * -gas * (clampf(ahead / 10.0, 0.5, 1.0))
		else: # сам тормозит: нос чуть вверх
			nose = NOSE_UP * 0.5 * clampf(ahead / 15.0, -1.0, 1.0)
		bank = BANK * clampf(_turn / TURN[1], -1.0, 1.0) * clampf(speed / 25.0, 0.12, 1.0)
	var k := 1.0 - exp(-(6.0 if grounded else 2.5) * dt)
	_nose = lerpf(_nose, deg_to_rad(nose), k)
	_bank = lerpf(_bank, deg_to_rad(bank), k)
	_air = move_toward(_air, 0.0 if grounded else 1.0, dt)


func _look(dt: float) -> void:
	# висит и чуть покачивается, на ходу этого не видно
	var sway := _air * (1.0 - clampf(speed / 15.0, 0.0, 0.8))
	var wave := _clock * TAU / 3.0
	var turn := Basis(Vector3.RIGHT, _nose + deg_to_rad(0.6) * sin(wave) * sway) * Basis(Vector3.BACK, -_bank + deg_to_rad(0.6) * sin(wave * 0.73 + 1.0) * sway)
	_tilt.transform = Transform3D(turn, PIVOT - turn * PIVOT + Vector3.UP * 0.04 * sin(wave * 0.87) * sway)
	_rotor.rotation.y = fposmod(_rotor.rotation.y + ROTOR * power * dt, TAU)
	_tail.rotation.x = fposmod(_tail.rotation.x + TAIL * power * dt, TAU)
	var seen := clampf((power - 0.6) / 0.4, 0.0, 1.0)
	for disc in _discs:
		disc.visible = seen > 0.0
	for b: Array in _blur:
		b[0].albedo_color.a = b[1] * seen
	var hand := 1.0 - exp(-8.0 * dt)
	_stick.rotation.x = lerpf(_stick.rotation.x, deg_to_rad(-12.0) * _gas, hand)
	_stick.rotation.z = lerpf(_stick.rotation.z, deg_to_rad(-12.0) * _steer, hand)
	_beacon.visible = power <= 0.0 or fmod(_clock, 1.0) < 0.2
	var burns := hp < SMOKE_HP
	if _smoke.emitting != burns:
		_smoke.emitting = burns
	_blow()
	_hear()


## пыль от винта: кольцо на земле, на телефоне нет
func _blow() -> void:
	var on := power > FLY_POWER and height_above < DUST_FROM and Game.quality != "phone"
	if _dust == null:
		if not on:
			return
		_dust = _cloud(Color(0.72, 0.66, 0.56, 0.28), 60, 1.3, 1.8)
		_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		_dust.emission_ring_axis = Vector3.UP
		_dust.emission_ring_radius = 5.0
		_dust.emission_ring_inner_radius = 2.5
		_dust.emission_ring_height = 0.2
		_dust.direction = Vector3.UP
		_dust.spread = 60.0
		_dust.initial_velocity_min = 0.3
		_dust.initial_velocity_max = 0.9
		_dust.radial_accel_min = 4.0
		_dust.radial_accel_max = 7.0
		add_child(_dust)
	if _dust.emitting != on:
		_dust.emitting = on
	_dust.position.y = 0.3 - height_above


func _hear() -> void:
	if _sound == null:
		return
	if power <= 0.02:
		if _sound.playing:
			_sound.stop()
		return
	if not _sound.playing and is_inside_tree():
		_sound.play()
	var hard := 1.06 if _lift > 0.0 or _gas > 0.9 and speed > TOP * 0.8 else 1.0
	_sound.pitch_scale = lerpf(_sound.pitch_scale, (0.5 + 0.5 * power) * hard, 0.08)
	_sound.volume_db = linear_to_db(maxf(power, 0.01)) + (-7.0 if cabin else 0.0)
	_sound.attenuation_filter_cutoff_hz = Sounds.CAB_CUTOFF if cabin else Sounds.AIR_CUTOFF

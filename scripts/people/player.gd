extends CharacterBody3D
## Игрок: таксист (модель 21). Ходьба, бег, прыжок, здоровье. Числа Humanoid старой игры.

signal died
signal landed_hit(target)

const MODEL := 21
const RADIUS := 0.33
const HEIGHT := 1.68
const WALK := 16.0 * U.STUD ## 4.48 м/с
const SPRINT := 1.6
const JUMP_HEIGHT := 7.2 * U.STUD ## 2.0 м
const STEP := 0.35
const ACCEL := 120.0 ## м/с²: у Roblox разгон почти мгновенный
const TURN := 14.0 ## рад/с
const BLEND := 0.12
const DEAD_TIME := 3.0

var game: Game
var active := true ## false: видео, меню
var hp := FightModel.HP
var person: Skeleton3D
var yaw := 0.0

var _shape: CollisionShape3D
var _phase := 0.0
var _clock := 0.0
var _last_hurt := -INF
var _kind := "" ## какая поза идёт: смена запускает смешивание
var _from: Array = []
var _from_pos := Vector3.ZERO
var _blend := BLEND
var _show := "" ## поза, заданная снаружи
var _show_opts := {}
var _car: Node3D
var _seat: Variant
var _dead := 0.0
var _fade: ColorRect
var _cam: Camera3D


func _ready() -> void:
	_shape = CollisionShape3D.new()
	var c := CapsuleShape3D.new()
	c.radius = RADIUS
	c.height = HEIGHT
	_shape.shape = c
	_shape.position.y = HEIGHT / 2
	add_child(_shape)
	person = PersonMesh.build(MODEL)
	add_child(person)
	floor_snap_length = STEP
	if game:
		position = game.spawn_point()
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_fade)


func teleport(pos: Vector3, to_yaw := 0.0) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	yaw = to_yaw
	rotation = Vector3(0, yaw, 0)
	reset_physics_interpolation()


## seat: Node3D (его место и поворот это верх сиденья) или Transform3D / Vector3 внутри машины
func sit(car: Node3D, seat: Variant = null) -> void:
	_car = car
	_seat = seat
	velocity = Vector3.ZERO
	_shape.disabled = true
	if _show == "":
		show_pose("car_drive")


func stand(pos: Vector3) -> void:
	var y := global_rotation.y
	_car = null
	_seat = null
	_shape.disabled = false
	stop_pose()
	teleport(pos, y)


func seated() -> bool:
	return _car != null


func show_pose(pose: String, opts := {}) -> void:
	_show = pose
	_show_opts = opts


func stop_pose() -> void:
	_show = ""
	_show_opts = {}


func hurt(dmg: float, _from_who: Variant = null) -> void:
	if _dead > 0 or not dmg > 0:
		return
	hp = maxf(0.0, hp - dmg)
	_last_hurt = _clock
	if hp <= 0:
		_dead = DEAD_TIME
		velocity = Vector3.ZERO
		died.emit() # штраф за больницу берёт economy по этому сигналу


func heal(n: float) -> void:
	hp = FightModel.heal(hp, n)


func _physics_process(dt: float) -> void:
	_clock += dt
	if game and not game.is_ready:
		return
	if _car:
		_ride()
	elif _dead <= 0:
		_move(dt)
	if _dead > 0:
		_die(dt)
	else:
		hp = FightModel.regen(hp, _last_hurt, _clock, dt)
	_animate(dt)


func _ride() -> void:
	if not is_instance_valid(_car):
		stand(global_position)
		return
	var at: Transform3D
	if _seat is Node3D and is_instance_valid(_seat):
		at = (_seat as Node3D).global_transform
	elif _seat is Transform3D:
		at = _car.global_transform * (_seat as Transform3D)
	else:
		at = _car.global_transform * Transform3D(Basis.IDENTITY, _seat if _seat is Vector3 else Vector3.ZERO)
	var b := at.basis.orthonormalized()
	# корень Roblox на 1.5k выше сиденья и на 3k выше ступней
	var k := 6.0 / PersonMesh.BASE_HEIGHT * U.STUD
	global_transform = Transform3D(b, at.origin - b.y * 1.5 * k)
	yaw = b.get_euler().y


func _move(dt: float) -> void:
	var dir := Vector3.ZERO
	var jump := false
	var speed := WALK
	if active:
		var v := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		var cam := get_viewport().get_camera_3d()
		var fwd := Vector3.FORWARD
		if cam:
			var f := -cam.global_basis.z
			f.y = 0
			if f.length() > 0.01:
				fwd = f.normalized()
		var right := fwd.cross(Vector3.UP)
		dir = (right * v.x - fwd * v.y).limit_length(1.0)
		jump = Input.is_action_pressed("jump")
		if Input.is_action_pressed("sprint"):
			speed *= SPRINT
	var flat := Vector3(velocity.x, 0, velocity.z).move_toward(dir * speed, ACCEL * dt)
	velocity.x = flat.x
	velocity.z = flat.z
	if dir.length() > 0.1:
		yaw = rotate_toward(yaw, atan2(-dir.x, -dir.z), TURN * dt)
	rotation = Vector3(0, yaw, 0)
	var on_floor := is_on_floor()
	if on_floor and jump:
		velocity.y = sqrt(2.0 * U.GRAVITY * JUMP_HEIGHT)
		on_floor = false
	# половина тяжести до шага и половина после: высота прыжка не зависит от частоты кадров
	if not on_floor:
		velocity.y -= U.GRAVITY * dt / 2
	if on_floor:
		_step_up(flat * dt)
	move_and_slide()
	if not is_on_floor():
		velocity.y -= U.GRAVITY * dt / 2
	if global_position.y < -30: # провалился: вернуть на площадь
		teleport(game.spawn_point() if game else Vector3.UP)


## бордюры и ступеньки до STEP без остановки
func _step_up(motion: Vector3) -> void:
	if motion.length() < 0.001:
		return
	var from := global_transform
	if not test_move(from, motion):
		return
	var up := Vector3.UP * STEP
	if test_move(from, up):
		return
	var ahead := motion.normalized() * maxf(motion.length(), 0.1)
	var raised := from.translated(up)
	if test_move(raised, ahead):
		return
	var col := KinematicCollision3D.new()
	if test_move(raised.translated(ahead), -up, col):
		var y := raised.origin.y + col.get_travel().y
		if y > from.origin.y + 0.01:
			global_position = Vector3(from.origin.x + ahead.x, y, from.origin.z + ahead.z)


func _die(dt: float) -> void:
	_dead -= dt
	_fade.color.a = clampf((DEAD_TIME - _dead) / 1.5, 0, 1)
	if _dead > 0:
		return
	_fade.color.a = 0
	hp = FightModel.HP
	var story: Node = game.sys("story") if game else null
	if story and story.has_method("player_down") and story.busy():
		story.player_down() # во время главы решает сюжет
		return
	if game:
		var city: City = game.sys("city")
		if city:
			city.jump()
		teleport(game.spawn_point())


func _animate(dt: float) -> void:
	var speed := Vector2(velocity.x, velocity.z).length() / U.STUD # studs/с
	_phase += speed * dt / Pose.cycle_length(speed) * TAU
	var custom := {}
	var lift := 0.0
	var kind := "walk"
	var state := "Walk"
	var anim := ""
	if _dead > 0:
		kind = "down"
		state = "Down"
		speed = 0
	elif _show != "":
		kind = _show
		speed = 0
		custom = CarPoses.get_pose(_show, _show_opts.get("car", ""), _show_opts.get("steer", 0.0))
		if custom.is_empty():
			if _show in ["HandsUp", "Cower", "Down", "Stagger", "Dodge", "Fight", "Argue", "Talk", "Report", "Job"]:
				state = _show
			else:
				anim = _show
	elif not is_on_floor() and not _car and absf(velocity.y) > 1.0:
		# прыжок и падение: в старой игре это делал сам Roblox
		kind = "jump" if velocity.y > 0 else "fall"
		custom = jump_pose(kind)
	elif speed > Pose.IDLE_BELOW:
		kind = "run" if speed > Pose.RUN_FROM else "walk"
	else:
		kind = "idle"
	if kind != _kind:
		_snapshot()
		_kind = kind
		_blend = 0.0
	if custom.is_empty():
		Pose.apply(person, state, speed, _phase, _clock, anim)
	else:
		for b in person.get_bone_count():
			var a: Vector3 = custom.get(person.get_bone_name(b), Vector3.ZERO)
			person.set_bone_pose_rotation(b, Quaternion(Basis.from_euler(a * PI / 180.0, EULER_ORDER_XYZ)))
		person.set_bone_pose_position(0, person.get_bone_rest(0).origin + Vector3(0, lift, 0))
	if _blend < BLEND and not _from.is_empty():
		_blend += dt
		var k := clampf(_blend / BLEND, 0, 1)
		for b in person.get_bone_count():
			person.set_bone_pose_rotation(b, (_from[b] as Quaternion).slerp(person.get_bone_pose_rotation(b), k))
		person.set_bone_pose_position(0, _from_pos.lerp(person.get_bone_pose_position(0), k))


func _snapshot() -> void:
	_from.clear()
	for b in person.get_bone_count():
		_from.append(person.get_bone_pose_rotation(b))
	_from_pos = person.get_bone_pose_position(0)


static func jump_pose(kind: String) -> Dictionary:
	if kind == "jump":
		return {LeftShoulder = Vector3(30, 0, -110), RightShoulder = Vector3(30, 0, 110), LeftElbow = Vector3(25, 0, 0), RightElbow = Vector3(25, 0, 0),
			LeftHip = Vector3(55, 0, 0), RightHip = Vector3(35, 0, 0), LeftKnee = Vector3(-90, 0, 0), RightKnee = Vector3(-65, 0, 0)}
	return {LeftShoulder = Vector3(15, 0, -75), RightShoulder = Vector3(15, 0, 75), LeftElbow = Vector3(20, 0, 0), RightElbow = Vector3(20, 0, 0),
		LeftHip = Vector3(30, 0, -5), RightHip = Vector3(8, 0, 5), LeftKnee = Vector3(-45, 0, 0), RightKnee = Vector3(-20, 0, 0)}


func _process(_dt: float) -> void:
	# ВРЕМЕННО: пока нет камеры S2 (game_camera.gd), смотрим сзади, иначе экран пустой
	if game == null or game.sys("camera") != null:
		return
	if _cam == null:
		if get_viewport().get_camera_3d() != null:
			return
		_cam = Camera3D.new()
		_cam.top_level = true
		_cam.far = 1500
		add_child(_cam)
		_cam.make_current()
	_cam.look_at_from_position(global_position + Vector3(0, 2.4, 4.6), global_position + Vector3(0, 1.3, 0))

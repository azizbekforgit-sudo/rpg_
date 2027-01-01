class_name Pose
## Перенос src/shared/Npc/Models/Pose.luau один в один. Углы в градусах, скорость в studs/с.

const RUN_FROM := 9.0
const IDLE_BELOW := 0.3
const ONCE := {punch = 0.6, kick = 0.8, pull = 1.0, knock = 3.0, wave = 3.0, watch = 2.6, look = 3.5}


# ===== плавность: что можно крутить =====
const STEP_FULL := 4.0 ## studs/с: с этой скорости шаг во всю ширину, медленнее мельче
const RUN_BLEND := [7.0, 11.0] ## studs/с: здесь ходьба переходит в бег
const DROP := [0.7, 0.45] ## насколько таз опускается на широком шаге: ходьба, бег
const LEAN := 0.0039 ## наклон тела, рад на 1 м/с² разгона
const LEAN_MAX := 0.17
# ========================================


## [0 стоит .. 1 идёт, 0 шаг .. 1 бег]
static func gait(speed: float) -> Array:
	return [smoothstep(IDLE_BELOW, STEP_FULL, speed), smoothstep(RUN_BLEND[0], RUN_BLEND[1], speed)]


## длина двух шагов в studs: столько же проходят стопы, поэтому они не скользят
static func cycle_length(speed: float) -> float:
	var g := gait(speed)
	return lerpf(4.6, 7.0, g[1]) * lerpf(0.45, 1.0, g[0])


## между двумя фазами стопа коснулась земли (нога впереди: PI/2 левая, 3PI/2 правая)
static func contact(before: float, now: float) -> bool:
	return floori((before - PI / 2) / PI) != floori((now - PI / 2) / PI)


## наклон тела: вперёд при разгоне, назад при остановке, внутрь поворота. accel в м/с² в осях тела
static func lean(accel: Vector3) -> Vector3:
	return Vector3(clampf(accel.z * LEAN, -LEAN_MAX, LEAN_MAX), 0, clampf(-accel.x * LEAN, -LEAN_MAX, LEAN_MAX))


## поставить позу на скелет PersonMesh
static func apply(sk: Skeleton3D, state: String, speed: float, phase: float, t: float, anim := "") -> void:
	var got := compute(state, speed, phase, t, anim)
	var f: Dictionary = got[0]
	for b in sk.get_bone_count():
		var a: Vector3 = f.get(sk.get_bone_name(b), Vector3.ZERO)
		sk.set_bone_pose_rotation(b, Quaternion(Basis.from_euler(a * PI / 180.0, EULER_ORDER_XYZ)))
	sk.set_bone_pose_position(0, sk.get_bone_rest(0).origin + Vector3(0, got[1], 0))


## мах ноги: по земле стопа идёт ровно, а не рывком в середине шага
static func _swing(phase: float) -> float:
	return asin(0.95 * sin(phase)) / asin(0.95)


static func _legs(f: Dictionary, phase: float, amp: float, knee: float) -> void:
	var s := _swing(phase)
	f.LeftHip = Vector3(s * amp, 0, 0)
	f.RightHip = Vector3(-s * amp, 0, 0)
	f.LeftKnee = Vector3(-maxf(0, cos(phase)) * knee, 0, 0)
	f.RightKnee = Vector3(-maxf(0, -cos(phase)) * knee, 0, 0)


static func _arms(f: Dictionary, l: float, r: float, le: float, re: float) -> void:
	f.LeftShoulder = Vector3(l, 0, 0)
	f.RightShoulder = Vector3(r, 0, 0)
	f.LeftElbow = Vector3(le, 0, 0)
	f.RightElbow = Vector3(re, 0, 0)


static func _act(f: Dictionary, anim: String, t: float) -> float:
	var s := sin(t * 6)
	match anim:
		"sit":
			f.LeftHip = Vector3(85, 0, 0); f.RightHip = Vector3(85, 0, 0)
			f.LeftKnee = Vector3(-85, 0, 0); f.RightKnee = Vector3(-85, 0, 0)
			_arms(f, 25, 25, 40, 40)
			return -0.9
		"sweep":
			f.Waist = Vector3(-20, sin(t * 3) * 22, 0)
			_arms(f, 45 + sin(t * 3) * 18, 60 + sin(t * 3) * 18, 30, 45)
		"phone":
			f.RightShoulder = Vector3(45, 0, 8); f.RightElbow = Vector3(130, 0, 0); f.Neck = Vector3(-4, 0, -10)
		"listen": # слушает и кивает
			_arms(f, 4, 4, 12, 12)
			f.Neck = Vector3(-4 + maxf(0.0, sin(t * 1.7)) * sin(t * 6) * 6, 0, 0)
		"watch": # смотрит на часы
			f.LeftShoulder = Vector3(48, 0, -14); f.LeftElbow = Vector3(88, 0, 0); f.Neck = Vector3(-22, 8, 0)
		"look": # посмотрел в телефон и убрал
			f.RightShoulder = Vector3(32, 0, -8); f.RightElbow = Vector3(83, 0, 0); f.Neck = Vector3(-20, 0, 0)
		"glance": # смотрит в телефон
			f.RightShoulder = Vector3(32, 0, -8); f.RightElbow = Vector3(83, 0, 0); f.Neck = Vector3(-20, 0, 0)
		"arrange":
			f.Waist = Vector3(-28, 0, 0)
			_arms(f, 55 + s * 14, 55 - s * 14, 40, 40)
		"eat":
			f.RightShoulder = Vector3(40, 0, 6); f.RightElbow = Vector3(105 + sin(t * 3) * 20, 0, 0); f.Neck = Vector3(sin(t * 6) * 3, 0, 0)
		"wave":
			f.RightShoulder = Vector3(150, 0, sin(t * 9) * 22); f.RightElbow = Vector3(25, 0, 0)
		"knock":
			f.RightShoulder = Vector3(70, 0, 0); f.RightElbow = Vector3(75 + sin(t * 14) * 25, 0, 0)
		"photo":
			_arms(f, 80, 80, 85, 85); f.Neck = Vector3(-4, 0, 0)
		"stretch":
			_arms(f, 170, 170, 8, 8); f.Waist = Vector3(0, 0, sin(t * 1.5) * 22)
		"music":
			_arms(f, 45, 30, 90, 70 + s * 25); f.Neck = Vector3(sin(t * 4) * 7, 0, 0)
		"clap":
			var open := absf(sin(t * 7)) * 18
			f.LeftShoulder = Vector3(60, 0, -open); f.RightShoulder = Vector3(60, 0, open)
			f.LeftElbow = Vector3(65, 0, 0); f.RightElbow = Vector3(65, 0, 0)
		"hammer":
			f.Waist = Vector3(-18, 0, 0)
			_arms(f, 40, 55 + s * 50, 50, 35)
		"punch":
			_arms(f, 55, 95, 100, 5); f.Waist = Vector3(-6, 20, 0)
		"kick":
			f.RightHip = Vector3(85, 0, 0); f.RightKnee = Vector3(-10, 0, 0)
			_arms(f, 35, -20, 50, 50); f.Waist = Vector3(10, 0, 0)
		"heal":
			f.LeftHip = Vector3(80, 0, 0); f.RightHip = Vector3(15, 0, 0)
			f.LeftKnee = Vector3(-100, 0, 0); f.RightKnee = Vector3(-100, 0, 0); f.Waist = Vector3(-35, 0, 0)
			_arms(f, 75 + s * 10, 75 + s * 10, 15, 15)
			return -0.9
		"pull":
			_arms(f, 85, 85, 30 + absf(s) * 40, 30 + absf(s) * 40); f.Waist = Vector3(14, 0, 0)
	return 0.0


static func compute(state: String, speed: float, phase: float, t: float, anim := "") -> Array:
	var f := {}
	var y := 0.0
	var g := gait(speed)
	var go: float = g[0]
	var run: float = g[1]
	var s := _swing(phase)
	var breath := sin(t * 1.7) * (1.0 - go)
	var amp := lerpf(28, 45, run) * go
	_legs(f, phase, amp, lerpf(40, 80, run) * go)
	var arm := s * lerpf(22, 55, run) * go
	var bend := lerpf(lerpf(6, 12, go), 75, run)
	_arms(f, breath * 2 - arm, breath * 2 + arm, bend, bend)
	f.Waist = Vector3(breath * 1.2 - 12 * run, 0, 0)
	y = -2.0 * (1.0 - cos(deg_to_rad(s * amp))) * lerpf(DROP[0], DROP[1], run) # нога 2 единицы, на широком шаге таз ниже
	var still := speed <= IDLE_BELOW
	match state:
		"HandsUp":
			_arms(f, 165, 165, 15, 15)
		"Cower":
			y = -1
			f.LeftHip = Vector3(85, 0, 0); f.RightHip = Vector3(85, 0, 0)
			f.LeftKnee = Vector3(-115, 0, 0); f.RightKnee = Vector3(-115, 0, 0)
			f.LeftAnkle = Vector3(30, 0, 0); f.RightAnkle = Vector3(30, 0, 0)
			f.Waist = Vector3(-35, 0, 0); f.Neck = Vector3(-15, 0, 0)
			_arms(f, 135, 135, 95, 95)
		"Down", "Fall":
			y = -1.5
			f = {Root = Vector3(90, 0, 0), LeftShoulder = Vector3(0, 0, -20), RightShoulder = Vector3(0, 0, 20), LeftHip = Vector3(0, 0, -6), RightHip = Vector3(8, 0, 6)}
		"Stagger":
			f.Waist = Vector3(22, 0, sin(t * 14) * 8)
			_arms(f, 40, 25, 30, 45)
		"Dodge":
			f.Waist = Vector3(-10, 0, 25); f.LeftHip = Vector3(20, 0, -30); f.RightHip = Vector3(-10, 0, -10)
			_arms(f, 70, 30, 40, 40)
		"Fight":
			if still:
				var c := fmod(t, 1.1) / 1.1
				var punch := -25 * c / 0.32 if c < 0.32 else (95.0 if c < 0.45 else 45.0)
				_arms(f, 55, punch, 100, 5 if punch > 80 else 95)
				f.Waist = Vector3(-6, 20 if punch > 80 else -10, 0)
				f.LeftHip = Vector3(18, 0, 0); f.RightHip = Vector3(-14, 0, 0)
		"Argue":
			_arms(f, 30 + sin(t * 7) * 20, 45 + sin(t * 9 + 1) * 30, 70, 60 + sin(t * 8) * 30)
			f.Neck = Vector3(sin(t * 5) * 6, 0, 0)
		"Talk":
			_arms(f, 8, 30 + sin(t * 3) * 14, 15, 65 + sin(t * 4) * 20)
			f.Neck = Vector3(sin(t * 2.5) * 5, 0, 0)
		"Report":
			f.RightShoulder = Vector3(45, 0, 8); f.RightElbow = Vector3(130, 0, 0); f.Neck = Vector3(-4, 0, -10)
	if anim != "" and still and state not in ["Down", "Fall"]:
		y += _act(f, anim, t)
	return [f, y]

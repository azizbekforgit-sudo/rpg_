class_name CarPoses
## Позы в машине: CarConfig.DrivePose, shared/FleetPoses и client/DriverPose. Значения {x, z} в градусах.


static func _v(t: Dictionary) -> Dictionary:
	var out := {}
	for k: String in t:
		out[k] = Vector3(t[k][0], 0, t[k][1])
	return out


static func _fleet(hip: float, knee: float, shoulder: float, spread: float, elbow: float, waist: Variant = null) -> Dictionary:
	var d := {LeftHip = [hip, 0], RightHip = [hip, 0], LeftKnee = [knee, 0], RightKnee = [knee, 0],
		LeftShoulder = [shoulder, spread], RightShoulder = [shoulder, -spread], LeftElbow = [elbow, 0], RightElbow = [elbow, 0]}
	if waist != null:
		d.Waist = [waist, 0]
	return d


## имя позы (car_drive, car_passenger, car_reach, car_half, car_climb, car_grab, car_jack, car_yanked, car_live) → углы суставов; {} если не машинная
## car: имя модели машины для водителя, steer: -1..1, вправо = плюс
static func get_pose(pose: String, car := "", steer := 0.0) -> Dictionary:
	match pose:
		"car_live": # посадка и выход: позу этого шага посчитал play()
			return live
		"car_reach":
			return _v({Waist = [-5, 0], LeftShoulder = [55, 0], LeftElbow = [15, 0]})
		"car_half":
			return _v({Waist = [-25, 0], Neck = [10, 0], LeftHip = [60, 0], RightHip = [60, 0], LeftKnee = [-70, 0], RightKnee = [-70, 0],
				LeftShoulder = [35, 0], RightShoulder = [35, 0], LeftElbow = [40, 0], RightElbow = [40, 0]})
		"car_passenger":
			return _v({Waist = [6, 0], Neck = [-4, 0], LeftHip = [80, 0], RightHip = [80, 0], LeftKnee = [-70, 0], RightKnee = [-70, 0],
				LeftShoulder = [25, 0], RightShoulder = [25, 0], LeftElbow = [35, 0], RightElbow = [35, 0]})
		"car_climb":
			return _v({Waist = [-10, 0], LeftHip = [85, 0], LeftKnee = [-90, 0], LeftShoulder = [110, 0], RightShoulder = [70, 0], LeftElbow = [20, 0]})
		"car_grab": # нагнулся в салон, схватил водителя
			return _v({Waist = [-32, 0], Neck = [14, 0], LeftShoulder = [105, -6], RightShoulder = [105, 6], LeftElbow = [8, 0], RightElbow = [8, 0],
				LeftHip = [22, 0], LeftKnee = [-28, 0], RightHip = [-12, 0], RightKnee = [-14, 0]})
		"car_yanked": # выдернули из машины: согнут, руки вперёд, ноги догоняют
			return _v({Waist = [-28, 0], Neck = [16, 0], LeftShoulder = [70, -22], RightShoulder = [50, 26], LeftElbow = [30, 0], RightElbow = [40, 0],
				LeftHip = [48, 0], LeftKnee = [-55, 0], RightHip = [8, 0], RightKnee = [-45, 0]})
		"car_jack":
			return _v({Waist = [8, 0], LeftShoulder = [80, 0], RightShoulder = [80, 0], LeftElbow = [25, 0], RightElbow = [25, 0]})
		"car_wave_1", "car_wave_2": # водитель машет левой рукой у окна
			var f := get_pose("car_drive", car, steer)
			f.LeftShoulder = Vector3(95, 0, 8 if pose == "car_wave_1" else 34)
			f.LeftElbow = Vector3(70, 0, 0)
			return f
		"car_drive":
			var drive := {Waist = [12, 0], Neck = [-8, 0], LeftHip = [78, 0], RightHip = [78, 0], LeftKnee = [-50, 0], RightKnee = [-50, 0],
				LeftAnkle = [-10, 0], RightAnkle = [-10, 0], LeftShoulder = [55, 15], RightShoulder = [55, -15], LeftElbow = [0, 0], RightElbow = [0, 0]}
			var own := {}
			match car:
				"Sedan": own = _fleet(105, -55, 65, 30, 45)
				"FamilyVan": own = _fleet(90, -55, 50, 30, 67)
				"BeachCruiser": own = _fleet(105, -25, 80, -60, 135, -18)
				"Supercar": own = _fleet(105, 0, 95, -60, 135, -18)
				"MonsterTruck": own = _fleet(80, -55, 35, 30, 45)
				"CargoTruck": own = _fleet(80, -55, 20, 30, 67)
			drive.merge(own, true)
			var f := _v(drive)
			f.LeftShoulder.x -= steer * 14.0 # руки крутят руль: одна вверх, другая вниз
			f.RightShoulder.x += steer * 14.0
			return f
	return {}


# ===== посадка и выход =====
# Корпус и руки даёт клип (Clips.car_clip), таз идёт по дорожке, а стопы и кисть держатся за свои точки:
# пока стопа стоит, она не скользит, и кисть не отстаёт от двери на машине любого размера.
# Точки в осях машины, м. o: сколько наружу от борта. Время t: секунды спокойной посадки

const LIMB := [0.95, 0.73, 0.32] ## бедро, голень, стопа в единицах фигуры
const HIGH := 0.3 ## с: столько прибавляет подножка высокой кабины
const IN := {align = 0.18, reach = 0.39, half = 0.6, drive = 0.38} ## с: шаги посадки на дорожке
const OUT_LEN := 1.38 ## с
const OUT_STAND := 1.06 ## с: уже стоит снаружи, осталось толкнуть дверь
const OUT_OPEN := 0.14 ## с: дверь открывается
const OUT_SHUT := 0.96 ## с: тело вышло, дверь закрывается
const JOINT := 430.0 ## град/с: быстрее сустав не гнётся (в спешке во столько же раз быстрее, во сколько короче)

static var live := {} ## поза героя на следующий шаг


static func _q(v: Vector3) -> Quaternion:
	return Quaternion(Basis.from_euler(v * PI / 180.0, EULER_ORDER_XYZ))


static func _deg(q: Quaternion) -> Vector3:
	return Basis(q).get_euler(EULER_ORDER_XYZ) * 180.0 / PI


static func _of(pose: Dictionary, joint: String) -> Vector3:
	return pose.get(joint, Vector3.ZERO)


static func mix(a: Dictionary, b: Dictionary, k: float) -> Dictionary:
	var out := {}
	for joint: String in a.merged(b):
		out[joint] = _deg(_q(_of(a, joint)).slerp(_q(_of(b, joint)), k))
	return out


## та же поза для двери справа
static func mirror(pose: Dictionary) -> Dictionary:
	var out := {}
	for joint: String in pose:
		var v: Vector3 = pose[joint]
		var other := joint.replace("Left", "Right") if joint.begins_with("Left") else joint.replace("Right", "Left")
		out[other] = Vector3(v.x, -v.y, -v.z)
	return out


static func _clip(name: String, t: float, side: float) -> Dictionary:
	var out := {}
	var got := FightCurve.sample(Clips.car_clip(name), t)
	for joint: String in got:
		out[joint] = Vector3(got[joint][0], got[joint][1], got[joint][2])
	return out if side < 0.0 else mirror(out)


## кисть тянется к точке goal (в единицах фигуры от её ступней); не достаёт: рука прямая и смотрит на неё
static func arm(pose: Dictionary, left: bool, goal: Vector3, w: float) -> void:
	if w <= 0.0:
		return
	var s := "Left" if left else "Right"
	var x := -1.0 if left else 1.0
	var root := Basis(_q(_of(pose, "Root")))
	var chest := root * Basis(_q(_of(pose, "Waist")))
	var to := chest.inverse() * (goal - (Vector3(0, 2, 0) + root * Vector3(0, 0.4, 0) + chest * Vector3(x, 1.1, 0)))
	var c := clampf((clampf(to.length(), 0.95, 1.41) ** 2 - 1.3231) / 0.6825, -1.0, 1.0)
	var bend := acos(c)
	var now := _q(_of(pose, s + "Shoulder"))
	var hand := now * Vector3(x * 0.5, -0.35 - 0.975 * c, -0.975 * sin(bend))
	pose[s + "Shoulder"] = _deg(now.slerp(Quaternion(hand.normalized(), to.normalized()) * now, w))
	pose[s + "Elbow"] = _of(pose, s + "Elbow").lerp(Vector3(rad_to_deg(bend), 0, 0), w)


## подошва встаёт в точку goal, носок повёрнут на yaw от корпуса
static func leg(pose: Dictionary, left: bool, goal: Vector3, yaw: float, w: float) -> void:
	if w <= 0.0:
		return
	var s := "Left" if left else "Right"
	var root := Basis(_q(_of(pose, "Root")))
	var to := root.inverse() * (goal + Vector3(0, LIMB[2], 0) - Vector3(0, 2, 0)) - Vector3(-0.5 if left else 0.5, 0, 0)
	var far := clampf(to.length(), 0.6, LIMB[0] + LIMB[1] - 0.001)
	var c := clampf((far * far - LIMB[0] ** 2 - LIMB[1] ** 2) / (2.0 * LIMB[0] * LIMB[1]), -1.0, 1.0)
	var bend := acos(c)
	var hip := Quaternion(Vector3(0, -LIMB[0] - LIMB[1] * c, LIMB[1] * sin(bend)).normalized(), to.normalized())
	var knee := Quaternion(Vector3.RIGHT, -bend)
	var foot := (Quaternion(root) * hip * knee).inverse() * Quaternion(Vector3.UP, yaw)
	pose[s + "Hip"] = _deg(_q(_of(pose, s + "Hip")).slerp(hip, w))
	pose[s + "Knee"] = _of(pose, s + "Knee").lerp(Vector3(-rad_to_deg(bend), 0, 0), w)
	pose[s + "Ankle"] = _deg(_q(_of(pose, s + "Ankle")).slerp(foot, w))


## нога над порогом: сама поза, без точки опоры. sit 0..1: насколько уже как у сидящего, lift: поднята выше
static func _cross(pose: Dictionary, seat_pose: Dictionary, s: String, sit: float, lift: float) -> void:
	for joint: String in ["Hip", "Knee", "Ankle"]:
		var v := Vector3.ZERO.lerp(_of(seat_pose, s + joint), sit)
		pose[s + joint] = v + Vector3({Hip = 24.0, Knee = -40.0, Ankle = 8.0}[joint] * lift, 0, 0)


## где подошва в этой позе, в единицах фигуры
static func sole(pose: Dictionary, left: bool) -> Vector3:
	var s := "Left" if left else "Right"
	var root := Basis(_q(_of(pose, "Root")))
	var hip := root * Basis(_q(_of(pose, s + "Hip")))
	var knee := hip * Basis(_q(_of(pose, s + "Knee")))
	var foot := knee * Basis(_q(_of(pose, s + "Ankle")))
	return Vector3(0, 2, 0) + root * Vector3(-0.5 if left else 0.5, 0, 0) - hip.y * LIMB[0] - knee.y * LIMB[1] - foot.y * LIMB[2]


## ниже этого стопе нельзя, o от борта: асфальт, порог, пол салона
static func _floor(c: Dictionary, o: float) -> float:
	if o > 0.1:
		return lerpf(c.ground + 0.01, c.sill, smoothstep(0.35, 0.1, o))
	return lerpf(c.sill, c.seat.y - 0.4, smoothstep(-0.05, -0.3, o))


## сустав не быстрее most градусов за шаг: рука не щёлкает, когда точка ушла из-под кисти
static func calm(from: Dictionary, to: Dictionary, most: float) -> Dictionary:
	var out := {}
	for joint: String in to:
		var a := _q(_of(from, joint))
		var b := _q(to[joint])
		var far := rad_to_deg(a.angle_to(b))
		var room := most * (1.1 if joint.contains("Hip") or joint.contains("Knee") or joint.contains("Ankle") else 1.0) # ногам больше: стопа должна успеть встать
		out[joint] = to[joint] if far <= room else _deg(a.slerp(b, room / far))
	return out


static func _ease(a: float, b: float, t: float) -> float:
	return smoothstep(a, b, t)


## ключи [t, значение]: без остановок в каждом ключе, на краях и на повторе стоит
static func _track(keys: Array, i: int, t: float) -> Variant:
	var n := keys.size()
	if t <= keys[0][0]:
		return keys[0][i]
	if t >= keys[n - 1][0]:
		return keys[n - 1][i]
	var a := 0
	while keys[a + 1][0] <= t:
		a += 1
	var d: float = keys[a + 1][0] - keys[a][0]
	var k: float = (t - keys[a][0]) / d
	var v := []
	for j: int in [a, a + 1]:
		if j == 0 and i == 1 and keys[0].size() > 3: # подбежал: не встаёт колом, а гасит ход
			v.append(keys[0][3])
		elif j == 0 or j == n - 1 or keys[j][i] == keys[j - 1][i] or keys[j][i] == keys[j + 1][i]:
			v.append(keys[j][i] * 0.0)
		else:
			v.append((keys[j + 1][i] - keys[j - 1][i]) * (d / (keys[j + 1][0] - keys[j - 1][0])))
	var k2 := k * k
	var k3 := k2 * k
	return keys[a][i] * (2.0 * k3 - 3.0 * k2 + 1.0) + v[0] * (k3 - 2.0 * k2 + k) + keys[a + 1][i] * (3.0 * k2 - 2.0 * k3) + v[1] * (k3 - k2)


## стопа: [где, поворот носка]. moves: [с, по, куда, носок, не ниже этой высоты в середине]
static func _foot(f: Dictionary, t: float) -> Array:
	var at: Vector3 = f.at
	var yaw: float = f.yaw
	for m: Array in f.moves:
		if t <= m[0]:
			break
		var k := _ease(m[0], m[1], t)
		var up: float = maxf(m[4] - (at.y + m[2].y) / 2.0, 0.05)
		at = at.lerp(m[2], k) + Vector3.UP * 4.0 * k * (1.0 - k) * up
		yaw = lerpf(yaw, m[3], k)
		if t < m[1]:
			break
	return [at, yaw]


## точка в осях машины: o наружу от борта
static func _out(c: Dictionary, o: float, y: float, z: float) -> Vector3:
	return Vector3(c.side * (c.hx + o), y, z)


## стопы под тазом at, повёрнутым на yaw (рад): [дальняя от машины, ближняя]
static func _under(c: Dictionary, at: Vector3, yaw: float) -> Array:
	var wide: Vector3 = Basis(Vector3.UP, yaw) * Vector3(0.5 * c.tall, 0, 0) * c.side
	var flat := Vector3(at.x, c.ground, at.z)
	return [flat + wide, flat - wide]


## подножка высокой кабины
static func _rung(c: Dictionary, y: float) -> Vector3:
	return _out(c, 0.06, y, c.seat.z + 0.12)


## посадка. c: {side, hx, hinge и edge (z петли и края двери), ground, duck и stoop (под крышу: насколько гнётся и как высоко таз в проёме), tall и small (м в единице фигуры снаружи и сидя),
## seat (таз сидя), step и ledge (высота ступенек), sill (порог), stand (место у ручки), from, yaw (таз и поворот сейчас), climb, late (дверь уже открыта)}
static func score_in(c: Dictionary) -> Dictionary:
	var h := 0.57 + (HIGH if c.climb else 0.0)
	var up: float = c.ground + 2.0 * c.tall
	var face: float = c.side # внутрь = плюс
	var ask := func(deg: float) -> float: return face * deg_to_rad(deg)
	var start: float = ask.call(82.0) + angle_difference(ask.call(82.0), c.yaw)
	var z: float = c.stand.z
	var near: float = c.seat.z
	var a := Vector3(c.stand.x, up, z)
	var keys := []
	var far_foot := {moves = []}
	var near_foot := {moves = []}
	var mid := lerpf(c.seat.y, up, c.stoop)
	var plants := _under(c, c.from, start)
	far_foot.merge({at = plants[0], yaw = start})
	near_foot.merge({at = plants[1], yaw = start})
	if c.late: # после угона дверь открыта, водитель на земле: стоит и сразу лезет
		a = c.from
		keys = [[0.57, a, start]]
	else:
		keys = [[0.0, c.from, start, (a - c.from) * 2.0], [0.2, a, lerpf(start, ask.call(82.0), 0.6)], [0.36, a + _out(c, 0.07 - c.hx, 0, 0.03), ask.call(74.0)]]
		var at_door := _under(c, a, ask.call(80.0))
		near_foot.moves.append([0.0, 0.11, at_door[1], ask.call(80.0), c.ground + 0.06])
		far_foot.moves.append([0.06, 0.19, at_door[0], ask.call(80.0), c.ground + 0.06])
	var side_step := _out(c, 0.34, c.ground, lerpf(near, minf(z, near + 0.6), 0.3))
	if c.climb: # ближняя нога на подножку, дальняя на порог, ближняя в салон
		var rung := _rung(c, c.step)
		var ledge := _rung(c, c.ledge) + Vector3(c.side * 0.04, 0, -0.1)
		if not c.late:
			keys.append([0.57, _out(c, 0.34, up + 0.04, lerpf(z, near + 0.2, 0.5)), ask.call(64.0)])
		near_foot.moves.append([0.57 if c.late else 0.36, 0.72 if c.late else 0.6, rung, ask.call(60.0), rung.y + 0.06])
		far_foot.moves.append([h - 0.22, h + 0.08, ledge, ask.call(50.0), ledge.y + 0.04])
		keys.append_array([[h - 0.1, _out(c, 0.26, maxf(up + 0.1, rung.y + 1.75 * c.tall), near + 0.24), ask.call(56.0)],
			[h + 0.12, _out(c, 0.12, lerpf(maxf(up, rung.y + 1.9 * c.tall), c.seat.y, 0.6), near + 0.14), ask.call(46.0)],
			[h + 0.36, _out(c, -0.18, c.seat.y + 0.07, near + 0.05), ask.call(24.0)]])
		near_foot.over = [h - 0.04, h + 0.34]
		far_foot.over = [h + 0.15, h + 0.6]
	else:
		if not c.late:
			far_foot.moves.append([0.3, 0.5, side_step, ask.call(40.0), c.ground + 0.07])
			keys.append([0.57, _out(c, 0.33, up - 0.05, lerpf(z, near + 0.1, 0.55)), ask.call(50.0)])
		keys.append([h + (0.33 if c.late else 0.27), _out(c, -0.05, mid, lerpf(near, minf(z, near + 0.6), 0.2)), start * 0.45 if c.late else ask.call(28.0)])
		near_foot.over = [0.57 if c.late else 0.42, h + (0.27 if c.late else 0.22)]
		far_foot.over = [h + 0.15, h + 0.6]
	keys.append([h + 0.6, c.seat, 0.0])
	return {way = "in", c = c, keys = keys, feet = [far_foot, near_foot], half = h, seated = h + IN.half, len = h + IN.half + IN.drive, shut = false}


## выход. c как у посадки; stand: где встанет; bare: бежит, дверь не закрывает
static func score_out(c: Dictionary) -> Dictionary:
	var up: float = c.ground + 2.0 * c.tall
	var ask := func(deg: float) -> float: return -c.side * deg_to_rad(deg) # наружу = плюс
	var b := Vector3(c.stand.x, up, c.stand.z)
	var z: float = c.seat.z
	var plants := _under(c, b, 0.0)
	var first := _rung(c, lerpf(c.step, c.ledge, 0.5)) if c.climb else _out(c, 0.33, c.ground, z + 0.05)
	var low := lerpf(c.seat.y, up, c.stoop)
	var half := _out(c, c.stand.x * c.side - c.hx - 0.05, up - 0.04, lerpf(z, b.z, 0.6))
	var mid_step := _under(c, half, ask.call(20.0))
	var keys := [[0.0, c.seat, 0.0], [0.14, c.seat, 0.0]]
	if c.climb:
		keys.append_array([[0.38, _out(c, -0.24, c.seat.y + 0.04, z), ask.call(46.0)], [0.6, _out(c, 0.14, maxf(first.y + 1.7 * c.tall, lerpf(c.seat.y, up, 0.55)), z + 0.06), ask.call(50.0)],
			[0.82, half, ask.call(24.0)]])
	else:
		keys.append_array([[0.4, _out(c, -0.24, c.seat.y + 0.05, z), ask.call(48.0)], [0.6, _out(c, 0.08, low, lerpf(z, b.z, 0.12)), ask.call(52.0)],
			[0.82, half, ask.call(24.0)]])
	keys.append_array([[OUT_STAND, b, 0.0], [OUT_LEN, b, 0.0]])
	var far_foot := {at = first, yaw = ask.call(50.0), over = [0.14, 0.48], moves = [[0.7, 0.9, plants[0], 0.0, c.ground + 0.07]]}
	var near_foot := {at = mid_step[1], yaw = ask.call(12.0), over = [0.4, 0.74], moves = [[0.88, 1.04, plants[1], 0.0, c.ground + 0.06]]}
	return {way = "out", c = c, keys = keys, feet = [far_foot, near_foot], len = OUT_STAND if c.bare else OUT_LEN, shut = c.bare, open = false}


## шаг дорожки: {at (таз), yaw, unit (м в единице фигуры), inside 0..1: насколько наклонён вместе с кузовом}
static func body(s: Dictionary, t: float) -> Dictionary:
	var k := _ease(s.half, s.half + 0.45, t) if s.way == "in" else 1.0 - _ease(0.36, 0.8, t)
	return {at = _track(s.keys, 1, t), yaw = _track(s.keys, 2, t), unit = lerpf(s.c.tall, s.c.small, k), inside = k}


## поза на время t. xf: тело в мире (ступни), car: машина, seat_pose: как он сидит, hands: {out, pull, rim} точки двери в осях машины
static func play(s: Dictionary, t: float, xf: Transform3D, unit: float, car: Transform3D, seat_pose: Dictionary, hands: Dictionary) -> Dictionary:
	var c: Dictionary = s.c
	var left: bool = c.side < 0.0 # дальняя от машины рука и нога
	var into: bool = s.way == "in"
	var inv := xf.affine_inverse() * car
	var local := func(p: Vector3) -> Vector3: return inv * p / unit
	var clip_t := t
	if into and c.climb:
		clip_t = minf(t, 0.57) if t < s.half else t - HIGH
	var pose := _clip("Car_In" if into else "Car_Out", clip_t, c.side)
	pose.Waist *= Vector3(c.duck, 1, 1)
	var sit := _ease(s.half + 0.36, s.half + 0.6, t) if into else 1.0 - _ease(0.06, 0.38, t)
	pose = mix(pose, seat_pose, sit)
	var wide := [] # кисть дальней руки: [с, по, точка]
	if into:
		var e: float = s.seated
		if not c.late:
			wide.append([0.27, 0.4, "out"])
		wide.append([e + 0.06, e + 0.2, "pull"])
		var lean := _ease(e - 0.08, e + 0.08, t) * (1.0 - _ease(e + 0.16, e + 0.34, t))
		pose.Waist += Vector3(-10, -c.side * 14, -c.side * 9) * lean
	else:
		wide = [[0.22, 0.3, "pull"]]
		if not c.bare:
			wide.append([1.1, 1.2, "rim"])
	for i in 2: # 0 дальняя нога, 1 ближняя
		var f: Dictionary = s.feet[i]
		var spot := _foot(f, t)
		var k: float = clampf((t - f.over[0]) / (f.over[1] - f.over[0]), 0.0, 1.0) # переносит ногу через порог
		_cross(pose, seat_pose, "Left" if left == (i == 0) else "Right", smoothstep(0.0, 0.95, k) if into else 1.0 - smoothstep(0.0, 0.8, k), sin(k * PI))
		var away := k if into else 1.0 - k # стопа в воздухе идёт за телом
		var goal: Vector3 = spot[0] + Vector3(c.side * -0.3 * away * away, c.small * (1.0 - (1.0 - away) ** 3), -0.2 * away * away)
		leg(pose, left == (i == 0), local.call(goal), spot[1] - _track(s.keys, 2, t), 1.0 - smoothstep(0.15, 0.75, k) if into else smoothstep(0.05, 0.7, k))
		if k > 0.0 and k < 1.0: # не сквозь порог и не сквозь асфальт
			var at: Vector3 = inv.affine_inverse() * (sole(pose, left == (i == 0)) * unit)
			var low := _floor(c, at.x * c.side - c.hx)
			if at.y < low:
				at.y = lerpf(at.y, low, minf(1.0, minf(k, 1.0 - k) * 5.0))
				leg(pose, left == (i == 0), local.call(at), spot[1] - _track(s.keys, 2, t), 1.0)
	for m: Array in wide:
		if hands.has(m[2]):
			arm(pose, left, local.call(hands[m[2]]), _ease(m[0] - 0.18, m[0], t) * (1.0 - _ease(m[1], m[1] + 0.2, t)))
	if into and c.climb: # ближняя рука держится за стойку кабины
		var grip := _out(c, -0.04, c.seat.y + 0.75, c.edge + 0.02)
		arm(pose, not left, local.call(grip), _ease(0.42, 0.6, t) * (1.0 - _ease(s.half + 0.12, s.half + 0.3, t)))
	return pose

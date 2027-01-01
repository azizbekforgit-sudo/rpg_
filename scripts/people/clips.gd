class_name Clips
## Клипы драки: shared/Fight/Clips.luau, все ключи. Углы в градусах.
## Знаки: плечо +X вперёд-вверх; локоть +X сгиб; бедро +X вперёд; колено −X сгиб; пояс −X наклон, +Y влево.

const BASE := {
	Root = [0, -18, 0, 0, -0.16, 0], Waist = [-8, 0, 0], Neck = [-2, 18, 0],
	LeftShoulder = [62, 0, -6], LeftElbow = [100, 0, 0], RightShoulder = [48, 0, 8], RightElbow = [112, 0, 0],
	LeftHip = [30, 0, -4], LeftKnee = [-38, 0, 0], LeftAnkle = [8, 0, 0],
	RightHip = [-6, 0, 6], RightKnee = [-32, 0, 0], RightAnkle = [38, 0, 0],
}
## куда целим: точка на передней стороне части противника
const AIM := {Head = Vector3(0, 0, -0.5), UpperTorso = Vector3(0, -0.3, -0.5)}

static var _all := {}


static func get_clip(name: String) -> Dictionary:
	return all().get(name, {})


static func all() -> Dictionary:
	if _all.is_empty():
		_build()
		for name: String in _all:
			_ground(_all[name])
	return _all


## удар: стойка → замах → касание → замерли на 0,06 → (проскок) → стойка
static func _attack(len: float, contact: float, wind_at: float, gap: float, hit_with: Array, wind: Dictionary, hit: Dictionary, over := {}) -> Dictionary:
	var keys := {}
	for joint: String in BASE:
		var base: Array = BASE[joint]
		var w: Array = wind.get(joint, base)
		var h: Array = hit.get(joint, base)
		var list := [_key(0, base, "inout"), _key(wind_at, w, "inout"), _key(contact, h, "snap"), _key(contact + 0.06, h, "linear")]
		if not over.is_empty():
			list.append(_key(contact + 0.16, over.get(joint, h), "out"))
		list.append(_key(len, base, "inout"))
		keys[joint] = list
	return {len = len, contact = contact, gap = gap, hit = hit_with, keys = keys}


static func _key(t: float, v: Array, ease_name: String) -> Array:
	return [t, v[0], v[1], v[2], ease_name, v[3] if v.size() > 3 else 0, v[4] if v.size() > 4 else 0, v[5] if v.size() > 5 else 0]


## кадры [время, поза поверх стойки, "сглаживание"?]; loop: петля; hold: стоит на последнем; free: таз не по полу
static func _seq(len: float, flags: Array, frames: Array) -> Dictionary:
	var keys := {}
	for joint: String in BASE:
		var list := []
		for f: Array in frames:
			list.append(_key(f[0], f[1].get(joint, BASE[joint]), f[2] if f.size() > 2 else "inout"))
		keys[joint] = list
	return {len = len, keys = keys, loop = "loop" in flags, hold = "hold" in flags, free = "free" in flags}


static func _with(a: Dictionary, b: Dictionary) -> Dictionary:
	var out := a.duplicate()
	out.merge(b, true)
	return out


static func _dodge(lean: float, pitch: float, x: float, z: float) -> Dictionary:
	var low := {Root = [pitch * 0.3, -18, lean * 0.4, x, -0.45, z], Waist = [-8 + pitch, 0, lean], Neck = [-pitch * 0.5, 18, -lean * 0.6],
		LeftKnee = [-62, 0, 0], RightKnee = [-58, 0, 0]}
	return _seq(0.35, [], [[0, {}], [0.1, low, "out"], [0.2, low, "linear"], [0.35, {}]])


static func _legs(front: float, side: float, a: float, b: float) -> Dictionary:
	return {LeftHip = [30 + front * a, 0, -4 - side * a], LeftKnee = [-38 - 24 * absf(a), 0, 0],
		RightHip = [-6 + front * b, 0, 6 - side * b], RightKnee = [-32 - 24 * absf(b), 0, 0]}


## приставные шаги: ведущая нога выносится, другая подтягивается
static func _step(front: float, side: float) -> Dictionary:
	return _seq(0.5, ["loop"], [[0, {}], [0.12, _legs(front, side, 1, 0)], [0.25, _legs(front, side, 0.5, -0.5)], [0.37, _legs(front, side, 0, 1)], [0.5, {}]])


static func _hit(first: Dictionary, after: Dictionary) -> Dictionary:
	return _seq(0.45, [], [[0, {}], [0.06, first, "snap"], [0.18, after, "out"], [0.45, {}]])


## лежим на спине
static func _lying(yaw: float) -> Dictionary:
	return {Root = [90, yaw, 0, 0, -1.5, 0.6], Waist = [-4, 0, 0], Neck = [-22, 0, 0],
		LeftShoulder = [8, 0, -55], LeftElbow = [20, 0, 0], RightShoulder = [8, 0, 48], RightElbow = [35, 0, 0],
		LeftHip = [24, 0, -8], LeftKnee = [-34, 0, 0], LeftAnkle = [0, 0, 0],
		RightHip = [6, 0, 8], RightKnee = [-10, 0, 0], RightAnkle = [0, 0, 0]}


static func _build() -> void:
	_all.Stance = {len = 1.2, loop = true, keys = {
		Root = [[0, 0, -18, 0, 0, -0.12, 0], [0.6, 0, -18, 0, 0, -0.2, 0], [1.2, 0, -18, 0, 0, -0.12, 0]],
		Waist = [[0, -8, 0, 0]], Neck = [[0, -2, 18, 0]],
		LeftShoulder = [[0, 62, 0, -6], [0.5, 66, 0, -6], [1.2, 62, 0, -6]], LeftElbow = [[0, 100, 0, 0]],
		RightShoulder = [[0, 48, 0, 8], [0.8, 52, 0, 8], [1.2, 48, 0, 8]], RightElbow = [[0, 112, 0, 0]],
		LeftHip = [[0, 30, 0, -4]], LeftKnee = [[0, -38, 0, 0]], LeftAnkle = [[0, 8, 0, 0]],
		RightHip = [[0, -6, 0, 6]], RightKnee = [[0, -32, 0, 0]], RightAnkle = [[0, 38, 0, 0]],
	}}
	_all.Jab = _attack(0.36, 0.13, 0.05, 3.1, ["LeftHand", "Head"],
		{Waist = [-6, 12, 0], LeftShoulder = [30, 0, -12], LeftElbow = [135, 0, 0]},
		{Root = [0, -20, 0, 0, -0.1, -0.3], Waist = [-5, -34, 0], Neck = [0, 48, 0], LeftShoulder = [135, 0, 0], LeftElbow = [4, 0, 0],
			RightShoulder = [56, 0, 8], RightElbow = [125, 0, 0], LeftHip = [38, 0, -4], LeftKnee = [-46, 0, 0], RightHip = [-16, 0, 6], RightKnee = [-18, 0, 0]},
		{Waist = [-7, -40, 0], LeftShoulder = [100, 0, 3], LeftElbow = [30, 0, 0]})
	_all.Cross = _attack(0.45, 0.18, 0.08, 2.8, ["RightHand", "Head"],
		{Waist = [-8, -30, 0], RightShoulder = [30, 0, 8], RightElbow = [115, 0, 0]},
		{Root = [0, 6, 0, 0, -0.12, -0.3], Waist = [-8, 36, 0], Neck = [0, -40, 0], RightShoulder = [130, 0, -20], RightElbow = [3, 0, 0],
			LeftShoulder = [55, 0, -6], LeftElbow = [120, 0, 0], RightKnee = [-35, 0, 0], RightHip = [-26, 0, 6]},
		{Waist = [-8, 46, 0], RightShoulder = [100, 0, -26], RightElbow = [25, 0, 0]})
	_all.Hook = _attack(0.58, 0.24, 0.12, 2.8, ["LeftHand", "Head"],
		{Waist = [-8, 34, 0], Neck = [-2, -15, 0], LeftShoulder = [55, 0, -55], LeftElbow = [90, 0, 0]},
		{Root = [0, -38, 0, 0, -0.14, -0.2], Waist = [-6, -42, 0], Neck = [0, 75, 0], LeftShoulder = [105, 0, -24], LeftElbow = [80, 0, 0],
			RightShoulder = [80, 90, 15], RightElbow = [95, 0, 0], LeftKnee = [-30, 0, 0]},
		{Waist = [-6, -52, 0], RightShoulder = [80, 90, 15], RightElbow = [95, 0, 0], LeftShoulder = [88, 0, 10]})
	_all.Heavy = _attack(0.85, 0.42, 0.3, 3.4, ["RightHand", "Head"],
		{Root = [-4, -38, 0, 0, -0.35, 0.55], Waist = [16, -58, 0], Neck = [-6, 82, 0], RightShoulder = [-40, 0, 42], RightElbow = [95, 0, 0],
			LeftShoulder = [92, 0, -6], LeftElbow = [35, 0, 0], LeftHip = [34, 0, -4], LeftKnee = [-8, 0, 0], RightHip = [-10, 0, 8], RightKnee = [-58, 0, 0]},
		{Root = [0, 12, 0, 0, -0.32, -0.45], Waist = [-22, 50, 0], Neck = [8, -55, 0], RightShoulder = [154, 0, -8], RightElbow = [0, 0, 0],
			LeftShoulder = [20, 0, -20], LeftElbow = [100, 0, 0], LeftHip = [48, 0, -4], LeftKnee = [-58, 0, 0], RightHip = [-30, 0, 6], RightKnee = [-12, 0, 0]},
		{Waist = [-10, 62, 0], RightShoulder = [95, 0, -25]})
	_all.Kick = _attack(0.75, 0.30, 0.16, 2.6, ["RightFoot", "UpperTorso"],
		{Root = [0, -5, 0, 0, -0.05, 0], Waist = [10, -10, 0], RightHip = [100, 0, 0], RightKnee = [-120, 0, 0], LeftHip = [0, 0, -4], LeftKnee = [-12, 0, 0]},
		{Root = [8, 0, 0, 0, -0.05, -0.3], Waist = [20, 0, 0], Neck = [-22, 0, 0], RightHip = [104, 0, -18], RightKnee = [-6, 0, 0],
			LeftHip = [-8, 0, -4], LeftKnee = [-8, 0, 0], LeftShoulder = [40, 0, -55], LeftElbow = [40, 0, 0], RightShoulder = [20, 0, 55], RightElbow = [40, 0, 0]},
		{RightHip = [70, 0, -8], RightKnee = [-70, 0, 0], Waist = [8, 0, 0]})
	_all.Counter = _attack(0.5, 0.12, 0.055, 2.7, ["RightHand", "Head"],
		{Root = [0, -30, 0, 0, -0.6, 0.25], Waist = [-30, -52, 0], Neck = [14, 62, 0], RightShoulder = [-30, 0, 26], RightElbow = [70, 0, 0],
			LeftShoulder = [70, 0, -6], LeftElbow = [115, 0, 0], LeftHip = [55, 0, -4], LeftKnee = [-72, 0, 0], RightHip = [28, 0, 6], RightKnee = [-76, 0, 0]},
		{Root = [0, 8, 0, 0, 0, -0.35], Waist = [8, 36, 0], Neck = [-10, -38, 0], RightShoulder = [82, 0, -16], RightElbow = [32, 0, 0],
			LeftShoulder = [40, 0, -18], LeftElbow = [110, 0, 0], LeftKnee = [-8, 0, 0], RightKnee = [-6, 0, 0]},
		{Waist = [12, 48, 0], RightShoulder = [135, 0, -30], RightElbow = [40, 0, 0]})

	# защита, шаги, попадания, падения
	var guard := {Waist = [-14, 0, 0], Neck = [-18, 18, 0], LeftShoulder = [82, -90, -15], LeftElbow = [100, 0, 0],
		RightShoulder = [82, 90, 15], RightElbow = [100, 0, 0]}
	_all.Block = _seq(1.0, ["loop"], [[0, guard], [0.5, _with(guard, {Waist = [-16, 0, 0]})], [1.0, guard]])
	_all.Block_Hit = _seq(0.35, [], [[0, guard],
		[0.07, _with(guard, {Root = [0, -18, 0, 0, -0.2, 0.25], Waist = [4, 0, 0], LeftShoulder = [74, -90, -10], RightShoulder = [74, 90, 10]}), "snap"],
		[0.35, guard]])
	_all.Block_Break = _seq(0.8, [], [[0, guard],
		[0.1, {Root = [0, -12, 0, 0, -0.2, 0.4], Waist = [14, 0, 0], Neck = [14, 10, 0], LeftShoulder = [20, 0, -60], LeftElbow = [40, 0, 0], RightShoulder = [20, 0, 60], RightElbow = [40, 0, 0]}, "snap"],
		[0.5, {Waist = [-14, 8, 0], Neck = [-12, 0, 0], LeftShoulder = [18, 0, -12], LeftElbow = [30, 0, 0], RightShoulder = [14, 0, 12], RightElbow = [30, 0, 0]}],
		[0.8, {}]])
	_all.Dodge_L = _dodge(28, -8, -0.5, 0)
	_all.Dodge_R = _dodge(-28, -8, 0.5, 0)
	_all.Dodge_Back = _dodge(0, 30, 0, 0.6)
	_all.Step_F = _step(14, 0)
	_all.Step_B = _step(-14, 0)
	_all.Step_L = _step(0, 12)
	_all.Step_R = _step(0, -12)
	_all.Hit_HeadL = _hit({Neck = [16, 62, -18], Waist = [-2, 16, 0]},
		{Root = [0, -10, 0, -0.1, -0.2, 0.35], Neck = [8, 40, -10], Waist = [8, 26, 6], RightShoulder = [30, 0, 24], LeftShoulder = [40, 0, -24]})
	_all.Hit_HeadR = _hit({Neck = [16, -30, 18], Waist = [-2, -16, 0]},
		{Root = [0, -26, 0, 0.1, -0.2, 0.35], Neck = [8, -10, 10], Waist = [8, -28, -6], RightShoulder = [30, 0, 24], LeftShoulder = [40, 0, -24]})
	_all.Hit_Belly = _hit({Waist = [-34, 0, 0], Neck = [14, 18, 0], Root = [0, -18, 0, 0, -0.2, 0.25]},
		{Waist = [-42, 0, 0], Neck = [-6, 18, 0], Root = [0, -18, 0, 0, -0.35, 0.4], LeftShoulder = [30, 0, 14], LeftElbow = [70, 0, 0], RightShoulder = [30, 0, -14], RightElbow = [70, 0, 0]})
	_all.Hit_Back = _hit({Waist = [20, 0, 0], Neck = [22, 18, 0], Root = [0, -18, 0, 0, -0.16, -0.3]},
		{Waist = [-22, 0, 0], Neck = [-14, 18, 0], Root = [0, -18, 0, 0, -0.3, -0.5], LeftShoulder = [20, 0, -45], RightShoulder = [20, 0, 45], LeftElbow = [40, 0, 0], RightElbow = [40, 0, 0]})

	var buckle := {Root = [14, -18, 0, 0, -0.75, 0.3], Waist = [6, 0, 0], Neck = [-20, 18, 0], LeftShoulder = [55, 0, -35], LeftElbow = [45, 0, 0],
		RightShoulder = [45, 0, 35], RightElbow = [45, 0, 0], LeftHip = [55, 0, -4], LeftKnee = [-85, 0, 0], RightHip = [30, 0, 6], RightKnee = [-80, 0, 0]}
	var seat := _with(buckle, {Root = [40, -10, 0, 0, -1.35, 0.6], LeftHip = [70, 0, -6], RightHip = [55, 0, 8], Waist = [-10, 0, 0]})
	_all.Fall_Back = _seq(0.9, ["hold", "free"], [[0, {}], [0.18, buckle, "in"], [0.42, seat, "in"], [0.68, _lying(0), "in"], [0.9, _lying(0), "out"]])
	# водителя тащат из машины: сидел, схватили, ноги волокутся, упал на спину
	var driving := {Root = [0, 0, 0, 0, -0.1, 0], Waist = [12, 0, 0], Neck = [-8, 0, 0], LeftShoulder = [55, 0, 15], LeftElbow = [0, 0, 0],
		RightShoulder = [55, 0, -15], RightElbow = [0, 0, 0], LeftHip = [78, 0, 0], LeftKnee = [-50, 0, 0], LeftAnkle = [-10, 0, 0],
		RightHip = [78, 0, 0], RightKnee = [-50, 0, 0], RightAnkle = [-10, 0, 0]}
	var dragged := {Root = [-18, 0, 8, 0, -0.5, 0], Waist = [-24, 14, 0], Neck = [18, 0, 0], LeftShoulder = [95, 0, -20], LeftElbow = [35, 0, 0],
		RightShoulder = [80, 0, 25], RightElbow = [50, 0, 0], LeftHip = [58, 0, -6], LeftKnee = [-80, 0, 0], LeftAnkle = [0, 0, 0],
		RightHip = [18, 0, 8], RightKnee = [-65, 0, 0], RightAnkle = [20, 0, 0]}
	_all.Pulled_Out = _seq(1.2, ["hold", "free"], [[0, driving], [0.22, _with(driving, {Waist = [2, 18, 0], LeftShoulder = [110, 0, -25], RightShoulder = [95, 0, 20]})],
		[0.6, dragged], [0.82, buckle, "in"], [0.98, seat, "in"], [1.14, _lying(0), "in"], [1.2, _lying(0), "out"]])
	_all.Fall_Spin = _seq(1.0, ["hold", "free"], [[0, {}],
		[0.14, {Root = [0, 45, 0, 0, -0.2, 0.2], Waist = [6, 40, 0], Neck = [10, 40, 0], LeftShoulder = [40, 0, -50], RightShoulder = [70, 0, 50]}, "snap"],
		[0.36, _with(buckle, {Root = [18, 110, 0, 0, -0.8, 0.3]})],
		[0.56, _with(seat, {Root = [45, 150, 0, 0, -1.35, 0.5]}), "in"],
		[0.8, _lying(165), "in"], [1.0, _lying(165), "out"]])
	var kneel := {Root = [0, -18, 0, 0, -1.0, 0.1], Waist = [-16, 0, 0], Neck = [-26, 0, 0], LeftShoulder = [10, 0, -10], LeftElbow = [20, 0, 0],
		RightShoulder = [10, 0, 10], RightElbow = [20, 0, 0], LeftHip = [10, 0, -4], LeftKnee = [-100, 0, 0], RightHip = [0, 0, 6], RightKnee = [-95, 0, 0]}
	_all.Fall_Knees = _seq(1.2, ["hold", "free"], [[0, {}], [0.3, kneel, "in"], [0.6, _with(kneel, {Waist = [6, 0, 0]})], [0.8, seat, "in"], [1.0, _lying(0), "in"], [1.2, _lying(0), "out"]])
	for g: Array in [["GetUp_Slow", 1.6], ["GetUp_Fast", 0.9]]:
		var len: float = g[1]
		_all[g[0]] = _seq(len, ["free"], [[0, _lying(0)],
			[len * 0.28, _with(seat, {RightShoulder = [-40, 0, 20], RightElbow = [10, 0, 0]})],
			[len * 0.55, _with(kneel, {Root = [-6, -18, 0, 0, -0.95, 0.1], LeftHip = [80, 0, -4], LeftKnee = [-90, 0, 0]})],
			[len * 0.78, _with(buckle, {Root = [-4, -18, 0, 0, -0.55, 0], Waist = [-22, 0, 0]})],
			[len, {}]])
		# тот же подъём после Fall_Spin: там лежит на животе, сначала перекатывается на спину
		_all[g[0] + "_Spin"] = _seq(len, ["free"], [[0, _lying(165)], [len * 0.22, _lying(40)],
			[len * 0.36, _with(seat, {RightShoulder = [-40, 0, 20], RightElbow = [10, 0, 0]})],
			[len * 0.58, _with(kneel, {Root = [-6, -18, 0, 0, -0.95, 0.1], LeftHip = [80, 0, -4], LeftKnee = [-90, 0, 0]})],
			[len * 0.79, _with(buckle, {Root = [-4, -18, 0, 0, -0.55, 0], Waist = [-22, 0, 0]})],
			[len, {}]])

	var come := {Root = [0, -6, 0, 0, -0.1, 0], Waist = [4, 0, 0], Neck = [4, 6, 0], LeftShoulder = [70, 0, -6], LeftElbow = [20, 0, 0], RightShoulder = [8, 0, 14], RightElbow = [30, 0, 0]}
	_all.Taunt_Come = _seq(1.2, [], [[0, {}], [0.25, come], [0.45, _with(come, {LeftElbow = [110, 0, 0]})], [0.65, come], [0.85, _with(come, {LeftElbow = [110, 0, 0]})], [1.2, {}]])
	var arms_down := {LeftShoulder = [6, 0, -12], LeftElbow = [25, 0, 0], RightShoulder = [6, 0, 12], RightElbow = [25, 0, 0], Waist = [2, 0, 0]}
	_all.Taunt_Neck = _seq(1.4, [], [[0, {}], [0.3, _with(arms_down, {Neck = [0, 0, 32]})], [0.75, _with(arms_down, {Neck = [0, 0, -32]})], [1.1, _with(arms_down, {Neck = [-10, 0, 0]})], [1.4, {}]])
	var up := {Root = [0, -4, 0, 0, -0.2, 0.2], Waist = [6, 0, 0], Neck = [-12, 4, 0], LeftShoulder = [120, 0, -35], LeftElbow = [70, 0, 0], RightShoulder = [120, 0, 35], RightElbow = [70, 0, 0]}
	_all.Scared_Hands = _seq(0.8, ["loop"], [[0, up], [0.4, _with(up, {Waist = [10, 0, 0]})], [0.8, up]])
	var tired := {Root = [0, -6, 0, 0, -0.4, 0.2], Waist = [-45, 0, 0], Neck = [20, 6, 0], LeftShoulder = [55, 0, -8], LeftElbow = [15, 0, 0],
		RightShoulder = [55, 0, 8], RightElbow = [15, 0, 0], LeftHip = [45, 0, -10], LeftKnee = [-50, 0, 0], RightHip = [25, 0, 10], RightKnee = [-48, 0, 0]}
	_all.Win_Breath = _seq(2.4, [], [[0, {}], [0.4, tired], [0.9, _with(tired, {Waist = [-38, 0, 0]})], [1.4, tired], [1.9, _with(tired, {Waist = [-38, 0, 0]})], [2.4, {}]])


static var _car := {}


## корпус и руки при посадке и выходе, дверь слева (справа отражает CarPoses). Отдельно от all(): таз и стопы ведёт CarPoses
static func car_clip(name: String) -> Dictionary:
	if _car.is_empty():
		var zero := {}
		for joint: String in BASE:
			zero[joint] = [0, 0, 0]
		var calm := _with(zero, {LeftShoulder = [6, 0, -6], RightShoulder = [6, 0, 6], LeftElbow = [12, 0, 0], RightElbow = [12, 0, 0]})
		var hold := _with(calm, {Waist = [-16, -8, 0], Neck = [4, 0, 0], LeftShoulder = [45, 0, -35], LeftElbow = [20, 0, 0], RightShoulder = [45, 0, 8], RightElbow = [30, 0, 0]})
		_car.Car_In = _seq(1.17, ["hold"], [[0, calm], [0.14, _with(calm, {Waist = [-10, 0, 0], Neck = [-8, 0, 0], LeftShoulder = [60, 0, -6]})],
			[0.34, _with(calm, {Waist = [6, 12, 0], LeftShoulder = [60, 0, -12], LeftElbow = [30, 0, 0], RightShoulder = [-16, 0, 14], RightElbow = [30, 0, 0]})],
			[0.57, hold],
			[0.85, _with(hold, {Waist = [-36, 0, -10], Neck = [-2, 0, 6], LeftShoulder = [25, 0, -28], RightShoulder = [72, 0, -4]})],
			[1.05, _with(hold, {Waist = [-22, 0, -4], Neck = [4, 0, 2], LeftShoulder = [35, 0, -20], RightShoulder = [66, 0, -10]})],
			[1.17, _with(hold, {Waist = [-6, 0, 0], LeftShoulder = [45, 0, -10], RightShoulder = [60, 0, -10]})]])
		_car.Car_Out = _seq(1.38, ["hold"], [[0, _with(hold, {Waist = [8, 0, 0]})], [0.14, _with(hold, {Waist = [4, 16, 4], Neck = [0, 14, 0]})],
			[0.42, _with(hold, {Waist = [-22, 12, 6], Neck = [2, 8, 0], RightShoulder = [20, 0, 14], RightElbow = [35, 0, 0]})],
			[0.6, _with(calm, {Waist = [-36, 0, 4], Neck = [4, 0, 0], LeftShoulder = [30, 0, -24], LeftElbow = [25, 0, 0], RightShoulder = [-14, 0, 20], RightElbow = [25, 0, 0]})],
			[0.82, _with(calm, {Waist = [-10, 4, 0], LeftShoulder = [40, 0, -14]})],
			[1.06, _with(calm, {Waist = [-10, 6, 0], LeftShoulder = [60, 0, -12], LeftElbow = [20, 0, 0], RightShoulder = [-8, 0, 10]})],
			[1.22, _with(calm, {Waist = [-14, -16, 0], LeftShoulder = [58, 0, 10], LeftElbow = [20, 0, 0], RightShoulder = [-14, 0, 12]})],
			[1.38, calm]])
	return _car[name]


## самый нижний угол части: повёрнутая стопа уходит в пол
static func bottom(frames: Dictionary, part: String) -> float:
	var f: Transform3D = frames[part]
	var half := FightKin.size_of(part) / 2
	return f.origin.y - absf(f.basis.x.y * half.x) - absf(f.basis.y.y * half.y) - absf(f.basis.z.y * half.z)


## опорная стопа стоит на полу: высота таза в каждом ключе считается
static func _ground(clip: Dictionary) -> void:
	var joints := {}
	var seen := {}
	for name: String in clip.keys:
		if name != "Root":
			joints[name] = clip.keys[name]
		for key: Array in clip.keys[name]:
			seen[float(key[0])] = true
	for i in 49: # таз идёт дугой: ключи чаще, иначе ноги проваливаются между ними
		seen[clip.len * i / 48.0] = true
	var times := seen.keys()
	times.sort()
	var dense := []
	for t: float in times:
		var root := FightCurve.track(clip.keys.Root, t)
		var pose := FightCurve.sample({len = clip.len, keys = joints}, t)
		pose.Root = root
		var frames := FightKin.solve(pose)
		var low := minf(bottom(frames, "LeftFoot"), bottom(frames, "RightFoot"))
		if clip.get("free", false): # падение: только поднимаем то, что провалилось бы
			for r: Array in PersonMesh.RIG:
				low = minf(low, bottom(frames, r[0]))
			low = minf(low, 0.0)
		dense.append([t, root[0], root[1], root[2], "linear", root[3], root[4] - low, root[5]])
	clip.keys.Root = dense


## насколько кулак или нога не достают в миг касания (противник в стойке на расстоянии gap)
static func reach(clip: Dictionary) -> float:
	var mine := FightKin.solve(FightCurve.sample(clip, clip.contact))
	var other := FightKin.solve(FightCurve.sample(get_clip("Stance"), 0), [0, -clip.gap, 180])
	var at := FightKin.point(other[clip.hit[1]], AIM[clip.hit[1]])
	return at.distance_to(mine[clip.hit[0]].origin)

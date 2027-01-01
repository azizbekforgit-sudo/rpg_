extends RefCounted
## Смерть героя: какой клип падения и поза за рулём. Сами падения лежат в clips.gd, время и место ведёт player.gd (_drop).

const THROWN := "Fall_Spin" ## сбило: разворачивает и кладёт на живот
const WHEEL_TIME := 0.22 ## с: за столько падает на руль
## поверх позы водителя: грудь на руле, голова набок, левая рука повисла
const WHEEL := {Waist = Vector3(-8, 4, 0), Neck = Vector3(-34, 14, 10), LeftShoulder = Vector3(28, 0, -6), LeftElbow = Vector3(14, 0, 0),
	RightShoulder = Vector3(72, 0, -12), RightElbow = Vector3(24, 0, 0)}
## лицом вниз на воде, руки в стороны. Как в клипах: [x, y, z, px, py, pz]
const FLOAT := {Root = [-86, 0, 0, 0, -1.5, 0], Waist = [6, 0, 0, 0, 0, 0], Neck = [-8, 0, 0, 0, 0, 0], LeftShoulder = [70, 0, -75, 0, 0, 0], LeftElbow = [20, 0, 0, 0, 0, 0],
	RightShoulder = [60, 0, 80, 0, 0, 0], RightElbow = [25, 0, 0, 0, 0, 0], LeftHip = [-6, 0, -12, 0, 0, 0], LeftKnee = [-14, 0, 0, 0, 0, 0], RightHip = [4, 0, 12, 0, 0, 0], RightKnee = [-22, 0, 0, 0, 0, 0]}


## why: ключ FAIL_TEXT в hud.gd. thrown: отбросило, back: ударили сзади. Ответ: клип, с какой секунды, во сколько раз быстрее
static func pick(why: String, thrown: bool, back: bool) -> Dictionary:
	if back:
		return {clip = THROWN, from = 0.0, speed = 1.25}
	if why == "fell": # уже у земли: сразу плашмя
		return {clip = "Fall_Back", from = 0.3, speed = 1.6}
	if why == "hit_by_car" or thrown and why == "hurt":
		return {clip = THROWN, from = 0.0, speed = 1.25}
	return {clip = "Fall_Back" if why == "knocked_out" else "Fall_Knees", from = 0.0, speed = 1.25}


## поза падения через t секунд
static func body(fall: Dictionary, t: float) -> Dictionary:
	if fall.clip == "":
		return FLOAT
	return FightCurve.sample(Clips.get_clip(fall.clip), fall.from + t * fall.speed)


## тело уже на земле
static func lies(fall: Dictionary, t: float) -> bool:
	return fall.clip != "" and fall.from + t * fall.speed >= Clips.get_clip(fall.clip).len - 0.2


## упал на руль; sit: поза, в которой сидел
static func wheel(sit: Dictionary, t: float) -> Dictionary:
	var k := clampf(t / WHEEL_TIME, 0.0, 1.0)
	k *= k
	var out := sit.duplicate()
	for joint: String in WHEEL:
		out[joint] = (sit.get(joint, Vector3.ZERO) as Vector3).lerp(WHEEL[joint], k)
	return out

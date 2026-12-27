extends RefCounted
## Цвета машин на улицах (PLAN.md, пункт 15): как в городе, один номер всегда один цвет

## [цвет, доля из 100]
const LIST := [
	[Color(0.90, 0.90, 0.89), 40], # белый
	[Color(0.68, 0.70, 0.72), 14], # серебристый
	[Color(0.05, 0.05, 0.06), 12], # чёрный
	[Color(0.36, 0.37, 0.39), 9], # серый
	[Color(0.08, 0.18, 0.45), 7], # синий
	[Color(0.62, 0.07, 0.07), 6], # красный
	[Color(0.74, 0.66, 0.50), 4], # бежевый
	[Color(0.06, 0.24, 0.15), 3], # тёмно-зелёный
	[Color(0.35, 0.60, 0.82), 3], # голубой
	[Color(0.36, 0.04, 0.10), 2], # вишнёвый
]
const NEVER := ["taxi", "police", "fire"] ## свой вид: не красим
const NEAR := 40.0 ## м
const MOST := 3 ## столько одинаковых (вид и цвет) рядом


## null: эту не красят
static func of(kind: String, id: int) -> Variant:
	if kind in NEVER:
		return null
	var x := posmod(hash(id), 100)
	for one: Array in LIST:
		x -= one[1]
		if x < 0:
			return one[0]
	return LIST[0][0]


## цвет для машины в точке at: если таких рядом уже MOST, берём следующий по списку. others: Car
static func pick(kind: String, id: int, at: Vector3, others: Array) -> Variant:
	var want: Variant = of(kind, id)
	if want == null:
		return null
	var start := 0
	while LIST[start][0] != want:
		start += 1
	for step in LIST.size():
		var colour: Color = LIST[(start + step) % LIST.size()][0]
		var same := 0
		for car: Car in others:
			if car.kind == kind and car.tint == colour and car.position.distance_to(at) < NEAR:
				same += 1
		if same < MOST:
			return colour
	return want

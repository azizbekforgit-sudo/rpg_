class_name PropStrength
## Сколько держит предмет и что остаётся от скорости (из shared/Car/PropStrength, числа один в один).
## Всё в studs, как в старой игре.

const KMH := 0.28 * 3.6 ## studs/с -> км/ч
const THIN_TRUNK := 1.2 ## дерево толще не сносится
const LOOSE := 0.6 ## расшатанный держит на 40 % меньше
const LOOSE_TIME := 20.0

## hold: энергия; fall: как падает; r: где машина его касается; reach: где искать детали
const KINDS := {
	bin = {hold = 0.6, fall = "fly", r = 0.8, reach = 1.6},
	bench = {hold = 2.0, fall = "fly", r = 2.2, reach = 4.0},
	flagpole = {hold = 2.3, fall = "fall", r = 0.4, reach = 4.0},
	lamp_post = {hold = 6.0, fall = "fall", r = 0.5, reach = 2.5},
	lamp_double = {hold = 6.0, fall = "fall", r = 0.5, reach = 4.0},
	traffic_light = {hold = 6.0, fall = "fall", r = 0.5, reach = 3.0},
	lamp_palm = {hold = 9.0, fall = "fall", r = 0.6, reach = 5.0},
	bus_stop = {hold = 20.0, fall = "bend", r = 4.0, reach = 9.0},
	billboard = {hold = 20.0, fall = "bend", r = 2.5, reach = 7.0},
	tree = {hold = 30.0, fall = "fall", r = 0.6, reach = 7.0},
	atm = {hold = 36.0, fall = "tilt", r = 1.2, reach = 2.5},
}


static func hold(kind: String, trunk: float) -> float:
	if not KINDS.has(kind) or (kind == "tree" and trunk >= THIN_TRUNK):
		return INF
	return KINDS[kind].hold


## масса 1.0 = Gentra
static func energy(speed: float, mass: float) -> float:
	return mass * pow(speed * KMH / 10.0, 2)


## новая скорость или -1: не снесли
static func after(speed: float, mass: float, hold_: float) -> float:
	var e := energy(speed, mass)
	if not e > hold_:
		return -1.0
	return speed * sqrt(1.0 - hold_ / e)


## дойдёт ли машина до точки за ahead секунд; right/look: оси кузова на плоскости, half: (полуширина, полудлина)
static func touches(d: Vector2, right: Vector2, look: Vector2, v: Vector2, half: Vector2, r: float, ahead: float) -> bool:
	if d.dot(v) <= 0.0:
		return false # уезжаем
	for i in 6:
		var p := d - v * (ahead * i / 5.0)
		if absf(p.dot(right)) <= half.x + r and absf(p.dot(look)) <= half.y + r:
			return true
	return false


## деталь принадлежит ближайшей записи {kind, at: Vector2}, иначе скамейка заберёт соседнюю урну
static func owner(at: Vector2, records: Array) -> Variant:
	var best: Variant = null
	var best_d := INF
	for p: Dictionary in records:
		var d: float = at.distance_to(p.at)
		if KINDS.has(p.kind) and d <= KINDS[p.kind].reach and d < best_d:
			best = p
			best_d = d
	return best

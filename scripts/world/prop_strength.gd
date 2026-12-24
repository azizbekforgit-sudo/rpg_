class_name PropStrength
## Сколько держит предмет и что остаётся от скорости (из shared/Car/PropStrength, числа один в один).
## Всё в studs, как в старой игре.

const KMH := 0.28 * 3.6 ## studs/с -> км/ч
const THIN_TRUNK := 1.2 ## дерево толще не сносится
const LOOSE := 0.6 ## расшатанный держит на 40 % меньше
const LOOSE_TIME := 20.0
const LIGHT := 100.0 ## кг: до этого предмет летит и катится
const MIDDLE := 220.0 ## кг: до этого падает, тяжелее стоит как стена
const DENSITY := 120.0 ## кг/м³ коробки: предметы внутри почти пустые
const HOLD_LIGHT := 50.0 ## сколько кг лёгкого предмета держат единицу энергии (меньше: крепче)
const HOLD_MIDDLE := 20.0

## hold: энергия; fall: как падает; r: где машина его касается; reach: где искать детали;
## half: полуразмеры вдоль и поперёк (длинный предмет круглым r не описать); kg: масса летящего
const KINDS := {
	bin = {hold = 0.6, fall = "fly", r = 0.8, reach = 1.6, kg = 25.0},
	bench = {hold = 1.2, fall = "fly", r = 2.2, reach = 4.0, half = Vector2(3.3, 1.0), kg = 60.0}, # 15 км/ч хватает и самой лёгкой машине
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

## Предметы objects.gd, у которых масса по коробке неверная: [кг, "fly" | "fall" | "stand"]. Остальным масса по размеру.
const NEW := {
	soyabon_stul = [35.0, "fly"], meva_rastasi = [70.0, "fly"], non_rastasi = [55.0, "fly"], qovunlar = [80.0, "fly"],
	ziravorlar = [50.0, "fly"], tapchan = [95.0, "fly"], qor_odam = [45.0, "fly"], velosiped = [15.0, "fly"],
	yol_tosigi = [30.0, "fly"], yol_belgisi = [15.0, "fly"], bekat_belgisi = [15.0, "fly"], shar_arkasi = [12.0, "fly"],
	antenna = [8.0, "fly"], narvon = [12.0, "fly"], tovuq_uyasi = [50.0, "fly"], ventilyator = [6.0, "fly"], mangal = [40.0, "fly"],
	osh_qozoni = [80.0, "fly"], oyna_stendi = [25.0, "fly"], zambil_arava = [25.0, "fly"], stol_tennisi = [90.0, "fly"],
	reklama_doskasi = [12.0, "fly"], park_chirogi = [90.0, "fall"], svetofor = [110.0, "fall"], basketbol_stendi = [150.0, "fall"],
	tok_sori = [90.0, "fall"], kir_ipi = [40.0, "fall"], panjara = [40.0, "fall"], posilka_shkafi = [170.0, "fall"],
	bayram_chiroqlari = [30.0, "fall"], suv_jomragi = [120.0, "fall"], darvoza = [600.0, "stand"], belanchak = [300.0, "stand"],
	turniklar = [300.0, "stand"], avtobus_bekati = [900.0, "stand"], tandir = [500.0, "stand"], gulzor = [400.0, "stand"], ariq = [900.0, "stand"],
}


## новый предмет по коробкам столкновений [[размер xyz, центр xyz, ...]] в метрах: {kg, fall, hold, box}
static func weigh(name_: String, boxes: Array) -> Dictionary:
	var kg := 0.0
	var box := AABB()
	for i in boxes.size():
		var size := Vector3(boxes[i][0], boxes[i][1], boxes[i][2])
		var one := AABB(Vector3(boxes[i][3], boxes[i][4], boxes[i][5]) - size / 2.0, size)
		box = one if i == 0 else box.merge(one)
		kg += size.x * size.y * size.z * DENSITY
	var fall := "fly" if kg <= LIGHT else ("fall" if kg <= MIDDLE else "stand")
	if NEW.has(name_):
		kg = NEW[name_][0]
		fall = NEW[name_][1]
	var hold_ := INF
	if fall == "fly":
		hold_ = kg / HOLD_LIGHT
	elif fall == "fall":
		hold_ = kg / HOLD_MIDDLE
	return {kg = kg, fall = fall, hold = hold_, box = box}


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

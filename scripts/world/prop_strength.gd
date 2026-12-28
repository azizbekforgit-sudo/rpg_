class_name PropStrength
## С какой скорости машина сбивает предмет и сколько скорости на это уходит (план 7, п. 11).
## Размеры в studs, как в старой игре, пороги в км/ч.

const KMH := 0.28 * 3.6 ## studs/с -> км/ч
# ===== что можно крутить =====
const LIGHT_FROM := 10.0 ## км/ч: урна, скамейка, знак
const POST_FROM := 25.0 ## столб
const TREE_FROM := 40.0 ## дерево с тонким стволом, остановка, щит
const THICK_TRUNK := 0.25 ## м: ствол от этого стоит как стена на любой скорости...
const THICK_KINDS := [TreeModel.CHINAR, TreeModel.KARAGACH] ## ...но только у этих пород. Тополь, шелковица, катальпа, ель падают
const LOST_MOST := 0.4 ## доля скорости, которая уходит, если еле хватило
const LOST_LEAST := 0.1 ## и если скорость больше порога в LOST_EASY раз
const LOST_EASY := 2.5
# ==============================
const LOOSE := 0.8 ## расшатанный предмет падает уже от этой доли порога
const LOOSE_TIME := 20.0
const LIGHT := 100.0 ## кг: до этого предмет летит и катится
const MIDDLE := 220.0 ## кг: до этого падает, тяжелее стоит как стена
const DENSITY := 120.0 ## кг/м³ коробки: предметы внутри почти пустые

## from: км/ч, от которых сбивается; fall: как падает; r: где машина его касается; reach: где искать детали;
## half: полуразмеры вдоль и поперёк (длинный предмет круглым r не описать); kg: масса летящего
const KINDS := {
	bin = {from = LIGHT_FROM, fall = "fly", r = 0.8, reach = 1.6, kg = 25.0},
	bench = {from = LIGHT_FROM, fall = "fly", r = 2.2, reach = 4.0, half = Vector2(3.3, 1.0), kg = 60.0},
	flagpole = {from = POST_FROM, fall = "fall", r = 0.4, reach = 4.0},
	lamp_post = {from = POST_FROM, fall = "fall", r = 0.5, reach = 2.5},
	lamp_double = {from = POST_FROM, fall = "fall", r = 0.5, reach = 4.0},
	lamp_palm = {from = POST_FROM, fall = "fall", r = 0.6, reach = 5.0},
	bus_stop = {from = TREE_FROM, fall = "bend", r = 4.0, reach = 9.0},
	billboard = {from = TREE_FROM, fall = "bend", r = 2.5, reach = 7.0},
	tree = {from = TREE_FROM, fall = "fall", r = 1.1, reach = 7.0},
	atm = {from = TREE_FROM, fall = "tilt", r = 1.2, reach = 2.5},
	signal_new = {from = POST_FROM, fall = "fall", r = 0.5, reach = 1.0, kg = 110.0}, # столбы signal_posts.gd
	signal_mast = {from = TREE_FROM, fall = "fall", r = 0.7, reach = 1.0, kg = 210.0}, # арки signal_posts.gd
	sign_new = {from = LIGHT_FROM, fall = "fall", r = 0.4, reach = 1.0, kg = 15.0},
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


## новый предмет по коробкам столкновений [[размер xyz, центр xyz, ...]] в метрах: {kg, fall, from, box}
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
	return {kg = kg, fall = fall, from = {fly = LIGHT_FROM, fall = POST_FROM}.get(fall, INF), box = box}


## с какой скорости (км/ч) сбивается; INF: стоит как стена. У дерева trunk: толщина ствола (studs), species: порода TreeModel
static func from(kind: String, trunk: float, species := -1) -> float:
	if not KINDS.has(kind):
		return INF
	if kind == "tree":
		return INF if species in THICK_KINDS and trunk * U.STUD >= THICK_TRUNK else TREE_FROM
	return KINDS[kind].from


## новая скорость (studs/с) или -1: не снесли. Тяжёлой машине (mass больше 1.0 = Gentra) хватает меньшей
static func after(speed: float, mass: float, need: float) -> float:
	need /= sqrt(maxf(mass, 1.0))
	var kmh := speed * KMH
	if kmh < need:
		return -1.0
	return speed * (1.0 - lerpf(LOST_MOST, LOST_LEAST, clampf((kmh / need - 1.0) / (LOST_EASY - 1.0), 0.0, 1.0)))


## дойдёт ли машина до точки за ahead секунд; right/look: оси кузова на плоскости, half: (полуширина, полудлина)
static func touches(d: Vector2, right: Vector2, look: Vector2, v: Vector2, half: Vector2, r: float, ahead: float) -> bool:
	if d.dot(v) <= 0.0:
		return false # уезжаем
	for i in 6:
		var p := d - v * (ahead * i / 5.0)
		if absf(p.dot(right)) <= half.x + r and absf(p.dot(look)) <= half.y + r:
			return true
	return false


## толщина ствола (studs) дерева из green.json: такая же, как у модели и столкновения в trees.gd
static func trunk_of(row: PackedFloat64Array, species: int) -> float:
	return 2.0 * TreeModel.TRUNK_R[species] * Trees._place(row, species, false).basis.x.length() / U.STUD


## как далеко (studs) от записи её детали. У стойки карты наверху (high) досягаемость своя и лежит в trunk: рука фонаря длиннее обычной,
## а внизу обычная: там стоят чужая скамейка и забор
static func reach(record: Dictionary, high := true) -> float:
	var usual: float = KINDS[record.kind].reach
	return maxf(usual, record.trunk) if high and record.kind == "lamp_post" else usual


## деталь принадлежит ближайшей записи {kind, at: Vector2}, иначе скамейка заберёт соседнюю урну
static func owner(at: Vector2, records: Array, high := false) -> Variant:
	var best: Variant = null
	var best_d := INF
	for p: Dictionary in records:
		var d: float = at.distance_to(p.at)
		if KINDS.has(p.kind) and d <= reach(p, high) and d < best_d:
			best = p
			best_d = d
	return best

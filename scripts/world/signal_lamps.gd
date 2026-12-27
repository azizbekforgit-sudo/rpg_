class_name SignalLamps
extends RefCounted
## Краски ламп светофора. Старые светофоры карты убраны (план 13), столбы ставит signal_posts.gd.

const OFF := [Color(0.22, 0.05, 0.04), Color(0.2, 0.16, 0.04), Color(0.04, 0.16, 0.08)]
const ON := [Color(1.0, 0.18, 0.12), Color(1.0, 0.72, 0.1), Color(0.15, 1.0, 0.45)]
const SHINE := 1.5 ## во столько раз ярче белого горящая лампа: вокруг неё появляется ореол
const ORDER := {red = 0, yellow = 1, green = 2}
const ENDING := 3.0 ## с: столько зелёный мигает перед жёлтым
const HALF := 0.25 ## с горит, столько же нет

static var _paint: Array = [] ## [цвет][горит] -> материал


static func paint() -> Array:
	if not _paint.is_empty():
		return _paint
	for i in 3:
		var pair: Array = []
		for c: Color in [OFF[i], ON[i]]:
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = c * SHINE if c == ON[i] else c
			pair.append(m)
		_paint.append(pair)
	return _paint


## с до жёлтого, если зелёный уже мигает; 0: горит ровно (рано, не зелёный или служба без way_left)
static func ending(signals: Node, link: int, dir: int) -> float:
	var left: float = signals.way_left(link, dir) if signals and signals.has_method("way_left") else 0.0
	return left if left < ENDING else 0.0


## горит ли мигающая лампа, когда до жёлтого left секунд
static func lit(left: float) -> bool:
	return int(left / HALF) % 2 == 0


## через сколько секунд она переключится: тогда и красить снова, иначе мигает неровно
static func toggle_in(left: float) -> float:
	return fmod(left, HALF) + 0.005


## 0 красная, 1 жёлтая, 2 зелёная: по краске секции карты
static func section(colour: Color) -> int:
	if colour.g > colour.r * 1.5:
		return 2
	return 0 if colour.r > colour.g * 1.8 else 1


## фаза по тому, куда смотрит лампа: вдоль z машины едут по NS
static func phase_of(normal: Vector3) -> String:
	return "NS" if absf(normal.z) >= absf(normal.x) else "EW"

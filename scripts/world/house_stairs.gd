class_name HouseStairs
## Лестница типового дома: только столкновения и путь. Проверено капсулой игрока (docs/plan16/PLAN.md, «Лестница»).
## Местные оси: ноль на уровне земли в середине лестничной клетки, +Z во двор, к входной двери.
## Пандусы вместо ступенек: на ступеньках игрок при спуске всё время «падает». Ступеньки только рисуются.

const W := 2.44 ## ширина клетки внутри, м
const D := 5.3 ## глубина внутри
const RUN := 2.4 ## длина марша по земле
const LOW := 0.9 ## первый этаж выше земли
const LAND := (D - RUN) / 2.0
const T := 0.2 ## толщина плит
const RAIL := 0.06


## -> [[середина, размер, наклон вокруг X], ...]; lobby: вход с улицы под первой площадкой
static func solids(floors: int, h := 2.8, lobby := true) -> Array:
	var out := []
	var fw := (W - RAIL) / 2.0
	var side := fw / 2.0 + RAIL / 2.0
	for f in floors:
		var y := LOW + h * f
		out.append([Vector3(0, y - T / 2, -D / 2 + LAND / 2), Vector3(W, T, LAND), 0.0]) # у квартир, в глубине
		if f == floors - 1:
			out.append([Vector3(side, y + 0.5, -RUN / 2 + 0.03), Vector3(fw, 1.0, RAIL), 0.0]) # перила: выше не пройти
			break
		out.append([Vector3(0, y + h / 2 - T / 2, D / 2 - LAND / 2), Vector3(W, T, LAND), 0.0]) # между этажами, у окна
		out.append(_ramp(Vector3(side, y, -RUN / 2), Vector3(side, y + h / 2, RUN / 2), fw))
		out.append(_ramp(Vector3(-side, y + h, -RUN / 2), Vector3(-side, y + h / 2, RUN / 2), fw))
		out.append([Vector3(0, y + h / 2, 0), Vector3(RAIL, h + 0.9 if f else h, RUN), 0.0]) # перила между маршами
	if lobby: # от двери под площадкой к первому этажу: слева, под вторым маршем
		out.append([Vector3(0, -T / 2, 0.8), Vector3(W, T, D - 1.6), 0.0])
		out.append(_ramp(Vector3(-side, LOW, -RUN / 2), Vector3(-side, 0, -RUN / 2 + 1.8), fw))
	return out


## середины пути от двери до верхнего этажа
static func path(floors: int, h := 2.8) -> Array:
	var x := W / 4.0 + 0.02
	var a := RUN / 2 + LAND * 0.45
	var out := [Vector3(-x, 0, D / 2 - 0.45), Vector3(-x, LOW, -a)]
	for f in floors - 1:
		var y := LOW + h * f
		out += [Vector3(x, y, -a), Vector3(x, y + h / 2, a), Vector3(-x, y + h / 2, a), Vector3(-x, y + h, -a)]
	return out


## пандус: a и b на верхней поверхности, x одинаковый
static func _ramp(a: Vector3, b: Vector3, width: float) -> Array:
	var d := b - a
	var angle := -atan2(d.y, d.z)
	if d.z < 0:
		angle = atan2(d.y, -d.z)
	var up := Vector3(0, cos(angle), sin(angle))
	return [(a + b) / 2 - up * T / 2, Vector3(width, T, d.length()), angle]

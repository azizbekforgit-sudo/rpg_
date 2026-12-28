class_name SchoolStd
## Одна школа для всего города (docs/fix/PLAN.md, задачи 12-14). Тип "T" в blocks.gd, места в assets/blocks/schools.json
## (пишет tools/port/schools.py). Рисунок: docs/fix/pics/1 школа, вид и план.png, источники: docs/fix/REFS.md.
## Оси школы: ноль на земле в середине, +X вдоль, +Z на улицу (там главный вход). Этажи в room() считаются с 1, внутри файла с 0.
## Стены этажа описаны один раз в walls(): по ним и столкновения, и картинка, поэтому проём всегда там, где его видно.
## Мебель: things(), вещи из SchoolFurniture.

const FILE := "res://assets/blocks/schools.json"
const FLOORS := 3
const H := 3.3
const LOW := 0.9 ## пол первого этажа над землёй
const CEIL := 3.1
const PARAPET := 0.75
const WIDTH := 15.6
const BAYS := {"M": 7, "S": 5} ## пролётов по 9 м, средний это вестибюль
const BAY := 9.0
const CELL := 3.6 ## лестница вместе со стеной торца
const OUT := 0.3
const T := 0.15
const ZF := WIDTH / 2.0 ## наружная стена
const ZI := ZF - OUT
const HALL := 1.5 ## половина ширины коридора
const ZR := HALL + T ## отсюда начинаются комнаты
const DEEP := ZI - ZR ## глубина комнаты
const MID := (ZI + ZR) / 2.0
const DOOR_AT := 1.6 ## середина двери класса от стены с доской
const SPLIT := 1.42 ## где делится пролёт на две комнаты, от его середины (между окнами)
const WINDOWS := [-2.85, 0.0, 2.85]
const LEAF := Vector2(1.2, 2.2) ## створка входной двери
const CELL_HOLE := 2.6 ## высота прохода из коридора на лестницу
const STEP_Z := 1.7 ## отсюда начинается марш
const RUN := 3.3
const GAP := 0.1 ## между маршами
const PORCH := Vector2(5.0, 2.6) ## полуширина и глубина площадки крыльца
const PORCH_RUN := 1.5
const GYM := Vector3(24.0, 7.0, 12.0)
const PASSAGE := 3.0
const FENCE_Z := ZF + 12.0
const GATE := 3.0 ## половина ворот
const FENCE_H := 1.5

const WALL := Color8(238, 230, 209)
const SAND := Color8(217, 167, 107)
const BLUE := Color8(46, 109, 180)
const PLINTH := Color8(140, 138, 130)
const STONE := Color8(172, 168, 158)
const INNER_LOW := Color8(214, 198, 168) ## как в школе № 18: низ стен бежевый, верх белый
const INNER_HIGH := Color8(238, 237, 230)
const FLOOR := Color8(176, 170, 158)
const CLASS_FLOOR := Color8(168, 126, 84)
const WET_FLOOR := Color8(190, 196, 196)
const GYM_FLOOR := Color8(196, 146, 88)
const PLATE := Color8(36, 70, 120)
const PLATE_OWN := Color8(150, 46, 42)
const NAMES := {"canteen": "OSHXONA", "director": "DIREKTOR", "teachers": "O'QITUVCHILAR", "med": "TIBBIYOT XONASI", "wc": "HOJATXONA",
	"library": "KUTUBXONA", "assembly": "FAOLLAR ZALI", "computer": "INFORMATIKA", "lab": "KIMYO"}
const CLASS_LIKE := ["computer", "lab"]
## имена комнат по пролётам: спереди и сзади, слева направо. class4 и class5 всегда рядом, справа от входа
const PLAN := {
	"M": [["director", 1, 2, "hall", 3, 4, 5], [6, 7, 8, "canteen", 9, 10, "med"]],
	"S": [["director", 1, "hall", 4, 5], [2, 3, "canteen", 6, "med"]]}

static var _all: Array = []
static var _loaded := false
static var _rooms := {} ## "вид|этаж" -> комнаты


# ---------------------------------------------------------------- договор (docs/fix/PLAN.md, задача 12)

## все новые школы: {id, xf, kind, gym, n, front (0 ничего, 1 площадка и флаг, 2 ещё забор), title, old: [номера старых корпусов],
## rails: [[x0, z0, x1, z1]] в осях школы, остатки старого забора по бокам от прохода ко входу}
static func all() -> Array:
	if not _loaded:
		_loaded = true
		_all = []
		if FileAccess.file_exists(FILE):
			for r: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(FILE)).schools:
				_all.append({id = str(r.id), xf = Transform3D(Basis(Vector3.UP, float(r.yaw)), Vector3(r.x, r.y, r.z)), kind = str(r.kind),
					gym = bool(r.gym), n = int(r.n), front = int(r.front), title = str(r.title), old = r.old, rails = r.get("rails", [])})
	return _all


## номера связей foot_graph.json, которые идут сквозь школы
static func closed_links() -> Array:
	return JSON.parse_string(FileAccess.get_file_as_string(FILE)).get("foot", []) if FileAccess.file_exists(FILE) else []


static func find(id: String) -> Dictionary:
	for s: Dictionary in all():
		if s.id == id:
			return s
	return {}


## комната в осях школы; floor с 1. center и door лежат на полу этажа, door это середина проёма.
## Имена: class1..class10 (2-й этаж class11.., 3-й class21..; у S по шесть: class1..6, 11..16, 21..26), hall, canteen, director,
## teachers, med, wc, library, assembly, computer, lab, corridor, stairs_l, stairs_r, porch, yard, gym. Нет такой: пусто
static func room(kind: String, floor: int, name: String) -> Dictionary:
	var f := floor - 1
	var y := floor_y(f)
	var half := length(kind) / 2.0
	match name:
		"corridor":
			return {center = Vector3(0, y, 0), size = Vector2(2.0 * (half - CELL) - T, 2.0 * HALL), door = Vector3(0, y, ZR)}
		"stairs_l", "stairs_r":
			var s := -1.0 if name == "stairs_l" else 1.0
			return {center = Vector3(s * (half - CELL / 2.0), y, 0), size = Vector2(CELL - OUT, 2.0 * ZI), door = Vector3(s * (half - CELL), y, 0)}
		"porch":
			return {center = Vector3(0, LOW, ZF + PORCH.y / 2.0), size = Vector2(PORCH.x * 2.0, PORCH.y), door = Vector3(0, LOW, ZF)}
		"yard":
			return {center = Vector3(0, 0, -ZF - 5.0), size = Vector2(8.0, 5.0), door = Vector3(0, LOW, -ZF)}
		"gym":
			return {center = Vector3(half - GYM.x / 2.0, LOW, -ZF - PASSAGE - GYM.z / 2.0), size = Vector2(GYM.x, GYM.z), door = Vector3(half - 1.95, LOW, -ZF - PASSAGE)}
	for r: Dictionary in rooms(kind, f):
		if r.name == name:
			return {center = Vector3(r.x, y, r.side * MID), size = Vector2(r.w, DEEP), door = Vector3(r.door, y, r.side * (HALL + T / 2.0))}
	return {}


static func point(school: Dictionary, local: Vector3) -> Vector3:
	return school.xf * local


# ---------------------------------------------------------------- размеры

static func length(kind: String) -> float:
	return BAYS[kind] * BAY + 2.0 * CELL


static func floor_y(f: int) -> float:
	return LOW + H * f


static func top() -> float:
	return floor_y(FLOORS) + PARAPET


## комнаты этажа f (с нуля): {name, type, side: 1 улица, -1 двор, x, w, door, wide (проём), high, n}
static func rooms(kind: String, f: int) -> Array:
	var key := "%s|%d" % [kind, f]
	if _rooms.has(key):
		return _rooms[key]
	var out := []
	for row in 2:
		var side := 1 - 2 * row
		var list: Array = PLAN[kind][row]
		for i in list.size():
			var mid := (i - (list.size() - 1) / 2.0) * BAY
			var a := mid - BAY / 2.0
			var c := mid + BAY / 2.0
			if list[i] is int:
				out.append(_room("class%d" % (f * 10 + list[i]), "class", side, a, c, DOOR_AT, 1.0, 2.1))
				continue
			match list[i]:
				"director":
					if f == 0:
						out.append(_room("teachers", "teachers", side, a, mid + SPLIT, DOOR_AT, 1.0, 2.1))
						out.append(_room("director", "director", side, mid + SPLIT, c, 1.0, 1.0, 2.1))
					else:
						out.append(_room(CLASS_LIKE[f - 1], "class", side, a, c, DOOR_AT, 1.0, 2.1))
				"med":
					out.append(_room("med" if f == 0 else "store", "med" if f == 0 else "teachers", side, a, mid + SPLIT, DOOR_AT, 1.0, 2.1))
					out.append(_room("wc", "wc", side, mid + SPLIT, c, 1.0, 1.0, 2.1))
				"hall":
					if f == 0:
						out.append(_room("hall", "hall", side, a, c, 0.0, 0.0, 2.7))
					else:
						out.append(_room("library", "library", side, a, c, DOOR_AT, 1.0, 2.1))
				"canteen":
					var title := "canteen" if f == 0 else "assembly"
					out.append(_room(title, title, side, a, c, 0.0, 2.4, 2.4))
	_rooms[key] = out
	return out


# at 0: проём посередине, wide 0: во всю комнату
static func _room(name: String, type: String, side: int, a: float, c: float, at: float, wide: float, high: float) -> Dictionary:
	var x0 := a + T / 2.0
	var x1 := c - T / 2.0
	var x := (x0 + x1) / 2.0
	return {name = name, type = type, side = side, x = x, w = x1 - x0, door = x0 + at if at > 0.0 else x,
		wide = wide if wide > 0.0 else x1 - x0, high = high}


## стены этажа: {along: 0 вдоль X, 1 вдоль Z, at: середина толщины, thick, a, c, holes: [[от, до, высота]]}. Высоты от пола
static func walls(kind: String, f: int, gym: bool) -> Array:
	var half := length(kind) / 2.0
	var edge := half - CELL
	var cell := half - 1.95 # середина лестничной клетки
	var front := []
	var back := []
	if f == 0:
		front = [[-LEAF.x, LEAF.x, LEAF.y]]
		for x: float in [-cell, 0.0, cell]:
			back.append([x - LEAF.x / 2.0, x + LEAF.x / 2.0, LEAF.y])
	var out := [
		{along = 0, at = ZF - OUT / 2.0, thick = OUT, a = -half, c = half, holes = front},
		{along = 0, at = -ZF + OUT / 2.0, thick = OUT, a = -half, c = half, holes = back},
		{along = 1, at = -half + OUT / 2.0, thick = OUT, a = -ZI, c = ZI, holes = []},
		{along = 1, at = half - OUT / 2.0, thick = OUT, a = -ZI, c = ZI, holes = []},
		{along = 1, at = -edge, thick = T, a = -ZI, c = ZI, holes = [[-HALL, HALL, CELL_HOLE]]},
		{along = 1, at = edge, thick = T, a = -ZI, c = ZI, holes = [[-HALL, HALL, CELL_HOLE]]}]
	for side: int in [1, -1]:
		var holes := []
		var last := edge
		for r: Dictionary in rooms(kind, f):
			if r.side != side:
				continue
			holes.append([r.door - r.wide / 2.0, r.door + r.wide / 2.0, r.high])
			var right: float = r.x + r.w / 2.0 + T / 2.0
			if right < last - 0.1:
				out.append({along = 1, at = right, thick = T, a = minf(side * ZR, side * ZI), c = maxf(side * ZR, side * ZI), holes = []})
		out.append({along = 0, at = side * (HALL + T / 2.0), thick = T, a = -edge + T / 2.0, c = edge - T / 2.0, holes = holes})
	return out


# ---------------------------------------------------------------- для blocks.gd

static func material() -> ShaderMaterial:
	return HouseKit.material()


static func part(school: Dictionary) -> String:
	return "%s_%d_%d" % [school.kind, int(school.gym), school.front]


## петли входных створок: две главного входа, двор, левый и правый запасный. Створка вдоль +X петли, наружу это +Z.
## Правая половина главного входа отражена
static func doors(kind: String) -> Array:
	var cell := length(kind) / 2.0 - 1.95
	var out := [Transform3D(Basis.IDENTITY, Vector3(-LEAF.x, LOW, ZF - 0.1)),
		Transform3D(Basis.from_scale(Vector3(-1, 1, 1)), Vector3(LEAF.x, LOW, ZF - 0.1))]
	for x: float in [0.0, -cell, cell]:
		out.append(Transform3D(Basis(Vector3.UP, PI), Vector3(x + LEAF.x / 2.0, LOW, -ZF + 0.1)))
	return out


static func door() -> ArrayMesh:
	var b := HouseKit.Build.new()
	var wood := Color8(122, 74, 42)
	b.box(Vector3(LEAF.x / 2.0, LEAF.y / 2.0, 0), Vector3(LEAF.x - 0.02, LEAF.y - 0.02, 0.06), wood, HouseKit.FIXED)
	for turn: int in [1, -1]:
		b.face(turn, 0.2, LEAF.x - 0.25, 1.15, 1.95, 0, SchoolKit.SKY, HouseKit.FIXED, 0, 0.032)
		b.face(turn, LEAF.x - 0.16, LEAF.x - 0.1, 0.9, 1.25, 0, HouseKit.METAL, HouseKit.FIXED, 0, 0.036)
	return b.commit()


# ---------------------------------------------------------------- столкновения

static func _box(out: Array, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> void:
	SchoolKit._box(out, minf(x0, x1), maxf(x0, x1), y0, y1, minf(z0, z1), maxf(z0, z1))


static func _wall_box(out: Array, w: Dictionary, a: float, c: float, y0: float, y1: float) -> void:
	var d: float = w.thick / 2.0
	if w.along == 0:
		_box(out, a, c, y0, y1, w.at - d, w.at + d)
	else:
		_box(out, w.at - d, w.at + d, y0, y1, a, c)


## [[середина, размер, наклон вокруг X], ...]: здание, лестницы, крыльцо, спортзал, забор. Мебель отдельно: things()
static func solids(kind: String, gym: bool, front: int) -> Array:
	var out := []
	var half := length(kind) / 2.0
	var edge := half - CELL
	for f in FLOORS:
		var y := floor_y(f)
		for w: Dictionary in walls(kind, f, gym):
			var from: float = w.a
			var high := H if w.thick == OUT or absf(absf(w.at) - edge) < 0.01 else CEIL
			for h: Array in w.holes:
				_wall_box(out, w, from, h[0], y, y + high)
				_wall_box(out, w, h[0], h[1], y + h[2], y + high)
				from = h[1]
			_wall_box(out, w, from, w.c, y, y + high)
		if f > 0:
			_box(out, -edge, edge, y - 0.2, y, -ZI, ZI)
			for s: float in [-1.0, 1.0]:
				_box(out, s * edge, s * (half - OUT), y - 0.2, y, -ZI, STEP_Z)
	_box(out, -half, half, 0, LOW, -ZF, ZF)
	var roof := floor_y(FLOORS)
	_box(out, -half, half, roof - 0.2, roof, -ZF, ZF)
	for s: float in [-1.0, 1.0]: # бортик крыши
		_box(out, -half, half, roof, roof + PARAPET, s * ZF, s * (ZF - 0.25))
		_box(out, s * half, s * (half - 0.25), roof, roof + PARAPET, -ZF, ZF)
		_stairs_solid(out, s, half)
	# крыльцо, два спуска сзади посередине и у торцов
	_box(out, -PORCH.x, PORCH.x, 0, LOW, ZF, ZF + PORCH.y)
	out.append(HouseStairs._ramp(Vector3(0, LOW, ZF + PORCH.y), Vector3(0, 0, ZF + PORCH.y + PORCH_RUN), PORCH.x * 2.0))
	for x: float in [-4.6, -2.0, 2.0, 4.6]:
		_box(out, x - 0.2, x + 0.2, LOW, LOW + 2.9, ZF + PORCH.y - 0.6, ZF + PORCH.y - 0.2)
	_box(out, -5.3, 5.3, LOW + 2.9, LOW + 3.25, ZF, ZF + PORCH.y + 0.3)
	for x: float in _back_steps(kind, gym):
		_box(out, x - 1.2, x + 1.2, 0, LOW, -ZF - 1.2, -ZF)
		out.append(HouseStairs._ramp(Vector3(x, LOW, -ZF - 1.2), Vector3(x, 0, -ZF - 1.2 - PORCH_RUN), 2.4))
	if gym:
		_gym_solids(out, half)
	if front > 0:
		_box(out, -9.06, -8.94, 0, 8.0, ZF + 6.0, ZF + 6.12)
	if front > 1:
		for s: float in [-1.0, 1.0]:
			_box(out, s * GATE, s * half, 0, FENCE_H, FENCE_Z - 0.05, FENCE_Z + 0.05)
			_box(out, s * half, s * (half - 0.1), 0, FENCE_H, ZF, FENCE_Z)
			_box(out, s * GATE, s * (GATE + 0.4), 0, 3.6, FENCE_Z - 0.2, FENCE_Z + 0.2)
	return out


static func _back_steps(kind: String, gym: bool) -> Array:
	var cell := length(kind) / 2.0 - 1.95
	return [0.0, -cell] if gym else [0.0, -cell, cell]


## половинки клетки: [середина марша вверх (у торца), середина обратного, ширина]
static func _flights(s: float, half: float) -> Array:
	var a := half - CELL + T / 2.0
	var c := half - OUT
	var w := (c - a - GAP) / 2.0
	return [s * (c - w / 2.0), s * (a + w / 2.0), w]


static func _stairs_solid(out: Array, s: float, half: float) -> void:
	var p := _flights(s, half)
	var a := half - CELL + T / 2.0
	var c := half - OUT
	var mid := s * (a + c) / 2.0
	var far := STEP_Z + RUN
	for f in FLOORS - 1:
		var y := floor_y(f)
		_box(out, s * a, s * c, y + H / 2.0 - 0.2, y + H / 2.0, far, ZI)
		out.append(HouseStairs._ramp(Vector3(p[0], y, STEP_Z), Vector3(p[0], y + H / 2.0, far), p[2]))
		out.append(HouseStairs._ramp(Vector3(p[1], y + H, STEP_Z), Vector3(p[1], y + H / 2.0, far), p[2]))
		_box(out, mid - GAP / 2.0, mid + GAP / 2.0, y + (0.9 if f else 0.0), y + H + 0.9, STEP_Z, far)
	_box(out, p[1] - p[2] / 2.0, p[1] + p[2] / 2.0, LOW, LOW + 2.9, STEP_Z + 0.1, STEP_Z + 0.2) # кладовка под маршем
	var up := floor_y(FLOORS - 1)
	_box(out, p[0] - p[2] / 2.0, p[0] + p[2] / 2.0, up, up + 1.0, STEP_Z, STEP_Z + 0.06)


static func _gym_solids(out: Array, half: float) -> void:
	var x0 := half - GYM.x
	var z1 := -ZF - PASSAGE
	var z0 := z1 - GYM.z
	var door := half - 1.95
	var high := LOW + GYM.y
	_box(out, x0, half, 0, LOW, z0, z1)
	_box(out, x0, half, high, high + 0.3, z0, z1)
	_box(out, x0, half, LOW, high, z0, z0 + OUT)
	_box(out, x0, x0 + OUT, LOW, high, z0, z1)
	_box(out, half - OUT, half, LOW, high, z0, z1)
	_box(out, x0, door - 1.0, LOW, high, z1 - OUT, z1)
	_box(out, door + 1.0, half, LOW, high, z1 - OUT, z1)
	_box(out, door - 1.0, door + 1.0, LOW + 2.4, high, z1 - OUT, z1)
	# переход: сбоку выход на улицу
	var a := half - CELL
	_box(out, a, half, 0, LOW, z1, -ZF)
	_box(out, a, half, LOW + 2.9, LOW + 3.1, z1, -ZF)
	_box(out, a, a + T, LOW, LOW + 2.9, z1, -ZF)
	_box(out, half - T, half, LOW, LOW + 2.9, z1, z1 + 0.8)
	_box(out, half - T, half, LOW, LOW + 2.9, -ZF - 0.8, -ZF)
	for i in 4:
		_box(out, half, half + 0.3 * (i + 1), 0, LOW - 0.18 * (i + 1), z1 + 0.7, -ZF - 0.7)


# ---------------------------------------------------------------- сборка картинки

## прямоугольник стены: o точка на полу, along вдоль, n лицом. Ниже split цвет low
static func _rect(b: HouseKit.Build, o: Vector3, along: Vector3, n: Vector3, u0: float, u1: float, y0: float, y1: float, low: Color, high: Color, split: float, mat: int) -> void:
	if u1 - u0 < 0.002:
		return
	for band: Array in [[y0, minf(y1, split), low], [maxf(y0, split), y1, high]]:
		if band[1] - band[0] < 0.002:
			continue
		var p := o + along * u0
		var q := o + along * u1
		var v0: Vector3 = Vector3.UP * band[0]
		var v1: Vector3 = Vector3.UP * band[1]
		b.quad(p + v0, q + v0, q + v1, p + v1, n, band[2], mat)


## стена с дырами [от, до, низ, верх]
static func _sheet(b: HouseKit.Build, o: Vector3, along: Vector3, n: Vector3, u0: float, u1: float, y0: float, y1: float, holes: Array, low: Color, high: Color, split: float, mat: int) -> void:
	var from := u0
	for h: Array in holes:
		_rect(b, o, along, n, from, h[0], y0, y1, low, high, split, mat)
		_rect(b, o, along, n, h[0], h[1], y0, h[2], low, high, split, mat)
		_rect(b, o, along, n, h[0], h[1], h[3], y1, low, high, split, mat)
		from = h[1]
	_rect(b, o, along, n, from, u1, y0, y1, low, high, split, mat)


## середины окон стороны side на этаже f. На первом этаже там, где дверь, окна нет
static func windows(kind: String, f: int, side: int) -> Array:
	var out := []
	var n: int = BAYS[kind]
	for i in n:
		var mid := (i - (n - 1) / 2.0) * BAY
		for w: float in WINDOWS:
			if f > 0 or absf(mid + w) > 1.5:
				out.append(mid + w)
	var cell := length(kind) / 2.0 - 1.95
	if f > 0 or side > 0:
		out.push_front(-cell)
		out.append(cell)
	return out


## lod: 0 окна с рамами и дверные проёмы, 1 окна плоские, 2 полосы окон. part из part()
static func section(_type: String, _floors: int, lod: int, name: String) -> ArrayMesh:
	var p := name.split("_")
	var kind := p[0]
	var gym := p[1] == "1"
	var front := p[2].to_int()
	var b := HouseKit.Build.new()
	var half := length(kind) / 2.0
	var roof := floor_y(FLOORS)
	var n: int = BAYS[kind]
	for side: int in [1, -1]:
		var z := side * ZF
		var out := Vector3(0, 0, side)
		_rect(b, Vector3(0, 0, z), Vector3.RIGHT, out, -half, half, 0, LOW, PLINTH, PLINTH, 0, HouseKit.FIXED)
		for f in FLOORS:
			var y := floor_y(f)
			var holes := []
			var marks := windows(kind, f, side)
			for x: float in marks:
				holes.append([x - 0.9, x + 0.9, 0.9, 2.7])
			var ways := []
			if f == 0:
				for h: Array in walls(kind, 0, gym)[0 if side > 0 else 1].holes:
					ways.append([h[0], h[1], 0.0, h[2]])
			var cut := (holes if lod == 0 else []) + (ways if lod == 0 else [])
			cut.sort_custom(func(l: Array, r: Array) -> bool: return l[0] < r[0])
			_sheet(b, Vector3(0, y, z), Vector3.RIGHT, out, -half, half, 0, H, cut, WALL, WALL, 0, HouseKit.FIXED)
			if lod > 0:
				for w: Array in ways:
					b.face(side, w[0], w[1], y, y + w[3], 0.02, HouseKit.DARK, HouseKit.FIXED, 0, ZF)
			if lod == 2:
				for i in n:
					var mid := (i - (n - 1) / 2.0) * BAY
					if f > 0 or i != n / 2:
						b.face(side, mid - 3.6, mid + 3.6, y + 0.95, y + 2.65, 0.03, Color.WHITE, HouseKit.GLASS, f * 64 + i, ZF)
				continue
			for i in marks.size():
				_window(b, side, marks[i], y, lod, f * 64 + i + (32 if side < 0 else 0))
		_rect(b, Vector3(0, 0, z), Vector3.RIGHT, out, -half, half, roof, roof + PARAPET, BLUE, BLUE, 0, HouseKit.FIXED)
		_rect(b, Vector3(0, 0, z - side * 0.25), Vector3.RIGHT, -out, -half, half, roof, roof + PARAPET, STONE, STONE, 0, HouseKit.FIXED)
		b.flat(-half, half, minf(z, z - side * 0.25), maxf(z, z - side * 0.25), roof + PARAPET, HouseKit.METAL, HouseKit.FIXED)
		for i in n + 1: # песочные лопатки
			b.box(Vector3((i - n / 2.0) * BAY, (LOW + roof) / 2.0, side * (ZF + 0.06)), Vector3(0.6, roof - LOW, 0.12), SAND, HouseKit.FIXED)
	for s: float in [1.0, -1.0]:
		var o := Vector3(s * half, 0, 0)
		var right := Vector3(s, 0, 0)
		_rect(b, o, Vector3.BACK, right, -ZF, ZF, 0, LOW, PLINTH, PLINTH, 0, HouseKit.FIXED)
		_rect(b, o, Vector3.BACK, right, -ZF, ZF, LOW, roof, WALL, WALL, 0, HouseKit.FIXED)
		_rect(b, o, Vector3.BACK, right, -ZF, ZF, roof, roof + PARAPET, BLUE, BLUE, 0, HouseKit.FIXED)
		_rect(b, o - right * 0.25, Vector3.BACK, -right, -ZF, ZF, roof, roof + PARAPET, STONE, STONE, 0, HouseKit.FIXED)
		b.flat(minf(s * half, s * (half - 0.25)), maxf(s * half, s * (half - 0.25)), -ZF, ZF, roof + PARAPET + 0.005, HouseKit.METAL, HouseKit.FIXED)
		for f in FLOORS: # окно коридора в торце
			var y := floor_y(f)
			b.side(s * (half + 0.03), -0.98, 0.98, y + 0.82, y + 2.78, s, HouseKit.WHITE, HouseKit.FIXED)
			b.side(s * (half + 0.04), -0.9, 0.9, y + 0.9, y + 2.7, s, Color.WHITE, HouseKit.GLASS, f * 64 + 50)
	b.flat(-half, half, -ZF, ZF, roof, Color.WHITE, HouseKit.ROOF)
	_porch(b, lod)
	for x: float in _back_steps(kind, gym):
		b.box(Vector3(x, LOW + LEAF.y + 0.4, -ZF - 0.7), Vector3(2.6, 0.14, 1.4), BLUE, HouseKit.FIXED)
		if lod < 2:
			b.box(Vector3(x, LOW / 2.0, -ZF - 0.6), Vector3(2.4, LOW, 1.2), STONE, HouseKit.FIXED)
			_steps(b, x, -1, ZF + 1.2, 1.2)
	if gym:
		_gym_outside(b, half, lod)
	if front > 0:
		_front_yard(b, half, front, lod)
	return b.commit()


static func _window(b: HouseKit.Build, side: int, x: float, y: float, lod: int, slot: int) -> void:
	var u0 := x - 0.9
	var u1 := x + 0.9
	var v0 := y + 0.9
	var v1 := y + 2.7
	if lod > 0:
		b.face(side, u0 - 0.06, u1 + 0.06, v0 - 0.06, v1 + 0.06, 0.02, HouseKit.WHITE, HouseKit.FIXED, 0, ZF)
		b.face(side, u0, u1, v0, v1, 0.03, Color.WHITE, HouseKit.GLASS, slot, ZF)
		return
	var out := side * ZF
	var inn := side * (ZF - 0.12)
	for u: float in [u0, u1]:
		b.quad(Vector3(u, v0, out), Vector3(u, v0, inn), Vector3(u, v1, inn), Vector3(u, v1, out), Vector3(1 if u == u0 else -1, 0, 0), HouseKit.WHITE, HouseKit.FIXED)
	for v: float in [v0, v1]:
		b.quad(Vector3(u0, v, out), Vector3(u1, v, out), Vector3(u1, v, inn), Vector3(u0, v, inn), Vector3(0, 1 if v == v0 else -1, 0), HouseKit.WHITE, HouseKit.FIXED)
	b.face(side, u0, u1, v0, v1, -0.12, Color.WHITE, HouseKit.GLASS, slot, ZF)
	for u: float in [u0, x - 0.03, u1 - 0.06]:
		b.face(side, u, u + 0.06, v0, v1, -0.1, HouseKit.WHITE, HouseKit.FIXED, 0, ZF)
	for v: float in [v0, v0 + 1.25, v1 - 0.06]:
		b.face(side, u0 + 0.06, u1 - 0.06, v, v + 0.06, -0.095, HouseKit.WHITE, HouseKit.FIXED, 0, ZF)
	b.box(Vector3(x, v0 - 0.03, side * (ZF + 0.04)), Vector3(1.96, 0.06, 0.12), HouseKit.METAL, HouseKit.FIXED) # подоконник


## четыре ступени от площадки z0 наружу
static func _steps(b: HouseKit.Build, x: float, side: int, z0: float, wide: float) -> void:
	for i in 4:
		var h := LOW - 0.18 * (i + 1)
		b.box(Vector3(x, h / 2.0, side * (z0 + 0.3 * (i + 0.5))), Vector3(wide * 2.0, h, 0.3), STONE.darkened(0.05 * (i % 2)), HouseKit.FIXED)


static func _porch(b: HouseKit.Build, lod: int) -> void:
	var y := LOW + 2.9
	b.box(Vector3(0, y + 0.175, ZF + (PORCH.y + 0.3) / 2.0), Vector3(10.6, 0.35, PORCH.y + 0.3), BLUE, HouseKit.FIXED)
	b.under(-5.3, 5.3, ZF, ZF + PORCH.y + 0.3, y, HouseKit.WHITE, HouseKit.FIXED)
	b.box(Vector3(0, y + 0.35 + 0.42, ZF + PORCH.y + 0.1), Vector3(10.4, 0.84, 0.1), HouseKit.WHITE, HouseKit.FIXED) # щит вывески
	for x: float in [-4.6, -2.0, 2.0, 4.6]:
		b.box(Vector3(x, (LOW + y) / 2.0, ZF + PORCH.y - 0.4), Vector3(0.4, y - LOW, 0.4), HouseKit.WHITE, HouseKit.FIXED)
	b.box(Vector3(0, LOW / 2.0, ZF + PORCH.y / 2.0), Vector3(PORCH.x * 2.0, LOW, PORCH.y), STONE, HouseKit.FIXED)
	if lod < 2:
		_steps(b, 0, 1, ZF + PORCH.y, PORCH.x)
		for x: float in [-1.7, 1.7]:
			b.box(Vector3(x, LOW + 2.2, ZF + 0.1), Vector3(0.3, 0.4, 0.2), Color8(255, 226, 168), HouseKit.DOORLAMP)


static func _gym_outside(b: HouseKit.Build, half: float, lod: int) -> void:
	var x0 := half - GYM.x
	var z1 := -ZF - PASSAGE
	var z0 := z1 - GYM.z
	var high := LOW + GYM.y + 0.3
	for f: Array in [[Vector3(0, 0, z0), Vector3.RIGHT, Vector3.FORWARD, x0, half], [Vector3(0, 0, z1), Vector3.RIGHT, Vector3.BACK, x0, half],
			[Vector3(x0, 0, 0), Vector3.BACK, Vector3.LEFT, z0, z1], [Vector3(half, 0, 0), Vector3.BACK, Vector3.RIGHT, z0, z1]]:
		var holes := [[half - 1.95 - 1.0, half - 1.95 + 1.0, LOW, LOW + 2.4]] if f[2] == Vector3.BACK and lod == 0 else []
		_sheet(b, f[0], f[1], f[2], f[3], f[4], 0, high - 0.5, holes, PLINTH, WALL, LOW, HouseKit.FIXED)
		_rect(b, f[0], f[1], f[2], f[3], f[4], high - 0.5, high, BLUE, BLUE, 0, HouseKit.FIXED)
	b.flat(x0, half, z0, z1, high, Color.WHITE, HouseKit.ROOF)
	for i in 6: # высокие окна
		var x := x0 + 2.0 + i * 4.0
		for s: Array in [[-1, -z0], [1, z1]]:
			if s[0] == 1 and x > half - CELL - 1.6:
				continue
			b.face(s[0], x - 1.36, x + 1.36, LOW + 2.94, LOW + 5.66, 0.02, HouseKit.WHITE, HouseKit.FIXED, 0, s[1])
			b.face(s[0], x - 1.3, x + 1.3, LOW + 3.0, LOW + 5.6, 0.03, Color.WHITE, HouseKit.GLASS, 200 + i, s[1])
	var a := half - CELL
	b.flat(a, half, z1, -ZF, LOW + 3.1, Color.WHITE, HouseKit.ROOF)
	_rect(b, Vector3(a, 0, 0), Vector3.BACK, Vector3.LEFT, z1, -ZF, 0, LOW + 3.1, PLINTH, WALL, LOW, HouseKit.FIXED)
	var way := [[z1 + 0.8, -ZF - 0.8, LOW, LOW + 2.9]] if lod == 0 else []
	_sheet(b, Vector3(half, 0, 0), Vector3.BACK, Vector3.RIGHT, z1, -ZF, 0, LOW + 3.1, way, PLINTH, WALL, LOW, HouseKit.FIXED)
	if lod < 2:
		for i in 4:
			var h := LOW - 0.18 * (i + 1)
			b.box(Vector3(half + 0.3 * (i + 0.5), h / 2.0, z1 + PASSAGE / 2.0), Vector3(0.3, h, PASSAGE - 1.4), STONE, HouseKit.FIXED)


## площадка для линейки, флагшток, забор с воротами
static func _front_yard(b: HouseKit.Build, half: float, front: int, lod: int) -> void:
	var z0 := ZF + PORCH.y + PORCH_RUN
	b.flat(-12, 12, z0, FENCE_Z - 0.3, 0.03, STONE, HouseKit.FIXED)
	b.flat(-GATE, GATE, FENCE_Z - 0.3, FENCE_Z + 1.0, 0.03, STONE, HouseKit.FIXED)
	if lod == 0:
		for z: float in [z0 + 1.5, FENCE_Z - 1.5]:
			b.flat(-11, 11, z, z + 0.12, 0.04, HouseKit.WHITE, HouseKit.FIXED)
	b.box(Vector3(-9, 4.0, ZF + 6.06), Vector3(0.12, 8.0, 0.12), HouseKit.METAL, HouseKit.FIXED)
	for i in 3: # флаг: голубой, белый, зелёный
		var y := 7.75 - i * 0.4
		for turn: int in [1, -1]:
			b.face(turn, -8.9, -7.1, y - 0.4, y, 0, [Color8(0, 153, 181), HouseKit.WHITE, Color8(30, 181, 58)][i], HouseKit.FIXED, 0, turn * (ZF + 6.06))
	if front < 2:
		return
	for s: float in [-1.0, 1.0]:
		b.box(Vector3(s * (GATE + 0.2), 1.8, FENCE_Z), Vector3(0.4, 3.6, 0.4), HouseKit.WHITE, HouseKit.FIXED)
	b.box(Vector3(0, 3.95, FENCE_Z), Vector3(2.0 * GATE + 1.2, 0.7, 0.4), HouseKit.WHITE, HouseKit.FIXED) # перекладина с номером, как у школы № 13
	b.under(-GATE - 0.6, GATE + 0.6, FENCE_Z - 0.2, FENCE_Z + 0.2, 3.6, HouseKit.WHITE, HouseKit.FIXED)
	if lod == 2:
		return
	var iron := Color8(70, 84, 104)
	for s: float in [-1.0, 1.0]:
		_fence(b, Vector3(s * (GATE + 0.4), 0, FENCE_Z), Vector3(s * half, 0, FENCE_Z), iron, lod)
		_fence(b, Vector3(s * (half - 0.05), 0, FENCE_Z), Vector3(s * (half - 0.05), 0, ZF), iron, lod)


static func _fence(b: HouseKit.Build, p: Vector3, q: Vector3, color: Color, lod: int) -> void:
	var way := q - p
	var thin := Vector3(0.05, 0, 0.05)
	for y: float in [0.25, FENCE_H - 0.15]:
		b.box((p + q) / 2.0 + Vector3.UP * y, way.abs() + thin + Vector3.UP * 0.05, color, HouseKit.FIXED)
	var n := ceili(way.length() / 3.0)
	for i in n + 1:
		b.box(p + way * i / n + Vector3.UP * FENCE_H / 2.0, Vector3(0.1, FENCE_H, 0.1), color, HouseKit.FIXED)
	if lod > 0:
		return
	var dir := way.normalized()
	var across := Vector3(dir.z, 0, -dir.x)
	for i in int(way.length() / 0.2):
		var at := p + dir * (0.1 + i * 0.2)
		for turn: float in [1.0, -1.0]:
			_rect(b, at, dir, across * turn, -0.012, 0.012, 0.1, FENCE_H, color, color, 0, HouseKit.FIXED)


# ---------------------------------------------------------------- внутри

## всё внутри этажа f, высота уже в меше
static func interior(kind: String, f: int, gym: bool) -> ArrayMesh:
	var b := HouseKit.Build.new()
	var half := length(kind) / 2.0
	var edge := half - CELL
	var y := floor_y(f)
	var up := Vector3.UP * y
	var last := f == FLOORS - 1
	b.flat(-edge, edge, -HALL, HALL, y + 0.006, FLOOR, HouseKit.INSIDE)
	b.under(-edge, edge, -HALL, HALL, y + CEIL, HouseKit.WHITE, HouseKit.INSIDE)
	for w: Dictionary in walls(kind, f, gym):
		_inner_wall(b, w, up, H if absf(absf(w.at) - edge) < 0.01 and not last else CEIL, half)
	for r: Dictionary in rooms(kind, f):
		var x0: float = r.x - r.w / 2.0
		var x1: float = r.x + r.w / 2.0
		var z0 := minf(r.side * HALL, r.side * ZI)
		var z1 := maxf(r.side * HALL, r.side * ZI)
		var color := CLASS_FLOOR
		if r.type in ["hall", "med", "canteen"]:
			color = FLOOR
		elif r.type == "wc":
			color = WET_FLOOR
		b.flat(x0, x1, z0, z1, y + 0.005, color, HouseKit.INSIDE)
		b.under(x0, x1, z0, z1, y + CEIL, HouseKit.WHITE, HouseKit.INSIDE)
		if r.wide < 2.0:
			_room_door(b, r, y, f)
	for side: int in [1, -1]:
		for x: float in windows(kind, f, side):
			_pane(b, Vector3(x, y, side * (ZI - 0.01)), Vector3.RIGHT, Vector3(0, 0, -side))
	for s: float in [-1.0, 1.0]:
		_pane(b, Vector3(s * (half - OUT - 0.01), y, 0), Vector3.BACK, Vector3(-s, 0, 0))
		_stairs_mesh(b, s, half, f)
	if f == 0 and gym:
		_gym_inside(b, half)
	return b.commit()


## обе грани стены и откосы проёмов; у наружной стены только грань внутрь
static func _inner_wall(b: HouseKit.Build, w: Dictionary, up: Vector3, high: float, _half: float) -> void:
	var along := Vector3.RIGHT if w.along == 0 else Vector3.BACK
	var n := Vector3.BACK if w.along == 0 else Vector3.RIGHT
	var d: float = w.thick / 2.0
	var holes: Array = w.holes.map(func(h: Array) -> Array: return [h[0], h[1], 0.0, h[2]])
	var full: float = H if w.thick == OUT else high
	for s: float in [1.0, -1.0]:
		if w.thick == OUT and s * w.at > 0.0:
			continue
		_sheet(b, up + n * (w.at + s * d), along, n * s, w.a, w.c, 0.0, full, holes, INNER_LOW, INNER_HIGH, 1.45, HouseKit.INSIDE)
	for h: Array in holes:
		for k in 2:
			var face := along * (1.0 if k == 0 else -1.0)
			_rect(b, up + along * h[k] + n * (w.at - d), n, face, 0.0, w.thick, 0.0, h[3], INNER_HIGH, INNER_HIGH, 0.0, HouseKit.INSIDE)
		var p: Vector3 = up + n * (w.at - d) + Vector3.UP * h[3]
		b.quad(p + along * h[0], p + along * h[1], p + along * h[1] + n * w.thick, p + along * h[0] + n * w.thick, Vector3.DOWN, INNER_HIGH, HouseKit.INSIDE)
		if w.thick == OUT: # порог
			p.y = up.y + 0.006
			b.quad(p + along * h[0], p + along * h[1], p + along * h[1] + n * w.thick, p + along * h[0] + n * w.thick, Vector3.UP, STONE, HouseKit.INSIDE)


## окно изнутри: светлое небо и белая рама
static func _pane(b: HouseKit.Build, at: Vector3, along: Vector3, n: Vector3) -> void:
	_rect(b, at, along, n, -0.9, 0.9, 0.9, 2.7, SchoolKit.SKY, SchoolKit.SKY, 0, HouseKit.INSIDE)
	for u: float in [-0.9, -0.03, 0.84]:
		_rect(b, at + n * 0.005, along, n, u, u + 0.06, 0.9, 2.7, HouseKit.WHITE, HouseKit.WHITE, 0, HouseKit.INSIDE)
	for v: float in [0.9, 2.15, 2.64]:
		_rect(b, at + n * 0.006, along, n, -0.9, 0.9, v, v + 0.06, HouseKit.WHITE, HouseKit.WHITE, 0, HouseKit.INSIDE)


## коробка двери, открытая внутрь створка (без столкновения) и табличка с номером
static func _room_door(b: HouseKit.Build, r: Dictionary, y: float, f: int) -> void:
	var s: float = r.side
	var n := Vector3(0, 0, -s) # в коридор
	var right := Vector3(-s, 0, 0) # вправо для того, кто смотрит из коридора
	var o := Vector3(r.door, y, s * HALL) + n * 0.012
	var wood := SchoolKit.SCHOOL_DOOR
	for u: float in [-0.57, 0.5]:
		_rect(b, o, Vector3.RIGHT, n, u, u + 0.07, 0, 2.17, wood, wood, 0, HouseKit.INSIDE)
	_rect(b, o, Vector3.RIGHT, n, -0.5, 0.5, 2.1, 2.17, wood, wood, 0, HouseKit.INSIDE)
	b.box(Vector3(r.door - 0.47, y + 1.04, s * (ZR + 0.49)), Vector3(0.05, 2.08, 0.98), wood, HouseKit.INSIDE)
	if not r.name.begins_with("class"):
		return
	_rect(b, o, right, n, -0.24, 0.24, 2.22, 2.48, PLATE, PLATE, 0, HouseKit.INSIDE)
	var bars := [[0.0, 0.09, 2.41, 2.43], [0.07, 0.09, 2.35, 2.43], [0.07, 0.09, 2.27, 2.35], [0.0, 0.09, 2.27, 2.29],
		[0.0, 0.02, 2.27, 2.35], [0.0, 0.02, 2.35, 2.43], [0.0, 0.09, 2.34, 2.36]]
	var text := str((f + 1) * 100 + r.name.trim_prefix("class").to_int() - f * 10)
	for i in text.length():
		var x := (i - text.length() / 2.0) * 0.13 + 0.02
		var on: int = SchoolKit.SEGMENTS[text[i].to_int()]
		for k in 7:
			if on & (1 << k):
				_rect(b, o + n * 0.004, right, n, x + bars[k][0], x + bars[k][1], bars[k][2], bars[k][3], HouseKit.WHITE, HouseKit.WHITE, 0, HouseKit.INSIDE)


static func _stairs_mesh(b: HouseKit.Build, s: float, half: float, f: int) -> void:
	var y := floor_y(f)
	var a := minf(s * (half - CELL + T / 2.0), s * (half - OUT))
	var c := maxf(s * (half - CELL + T / 2.0), s * (half - OUT))
	var p := _flights(s, half)
	var far := STEP_Z + RUN
	var last := f == FLOORS - 1
	b.flat(a, c, -ZI, STEP_Z, y + 0.005, FLOOR, HouseKit.INSIDE)
	b.under(a, c, -ZI, ZI if last else STEP_Z, y + CEIL, HouseKit.WHITE, HouseKit.INSIDE)
	if f > 0:
		b.face(1, a, c, y - 0.2, y, 0, STONE, HouseKit.INSIDE, 0, STEP_Z)
	if last:
		HouseKit._rail(b, Vector3(p[0] - p[2] / 2.0, y, STEP_Z), Vector3(p[0] + p[2] / 2.0, y, STEP_Z))
		return
	if f == 0:
		b.flat(a, c, STEP_Z, ZI, y + 0.004, FLOOR, HouseKit.INSIDE)
		b.box(Vector3(p[1], y + 1.45, STEP_Z + 0.15), Vector3(p[2], 2.9, 0.1), INNER_HIGH, HouseKit.INSIDE)
	b.slab(a, c, far, ZI, y + H / 2.0, HouseKit.CONCRETE)
	HouseKit._flight(b, p[0], p[2], y, y + H / 2.0, STEP_Z, far, 11)
	HouseKit._flight(b, p[1], p[2], y + H, y + H / 2.0, STEP_Z, far, 11)
	var mid := (a + c) / 2.0
	HouseKit._rail(b, Vector3(mid + s * 0.03, y, STEP_Z), Vector3(mid + s * 0.03, y + H / 2.0, far))
	HouseKit._rail(b, Vector3(mid - s * 0.03, y + H / 2.0, far), Vector3(mid - s * 0.03, y + H, STEP_Z))


static func _gym_inside(b: HouseKit.Build, half: float) -> void:
	var a := half - CELL
	var z1 := -ZF - PASSAGE
	var up := Vector3.UP * LOW
	b.flat(a, half, z1, -ZF, LOW + 0.006, FLOOR, HouseKit.INSIDE)
	b.under(a, half, z1, -ZF, LOW + 2.9, HouseKit.WHITE, HouseKit.INSIDE)
	_rect(b, Vector3(a + T, LOW, 0), Vector3.BACK, Vector3.RIGHT, z1, -ZF, 0, 2.9, INNER_LOW, INNER_HIGH, 1.45, HouseKit.INSIDE)
	_sheet(b, Vector3(half - T, LOW, 0), Vector3.BACK, Vector3.LEFT, z1, -ZF, 0, 2.9, [[z1 + 0.8, -ZF - 0.8, 0.0, 2.9]], INNER_LOW, INNER_HIGH, 1.45, HouseKit.INSIDE)
	var x0 := half - GYM.x + OUT
	var x1 := half - OUT
	var za := z1 - GYM.z + OUT
	var zb := z1 - OUT
	b.flat(x0, x1, za, zb, LOW + 0.006, GYM_FLOOR, HouseKit.INSIDE)
	b.under(x0, x1, za, zb, LOW + GYM.y, HouseKit.WHITE, HouseKit.INSIDE)
	var door := half - 1.95
	b.flat(door - 1.0, door + 1.0, zb, z1, LOW + 0.006, STONE, HouseKit.INSIDE)
	_rect(b, up + Vector3(0, 0, za), Vector3.RIGHT, Vector3.BACK, x0, x1, 0, GYM.y, BLUE, INNER_HIGH, 1.6, HouseKit.INSIDE)
	_sheet(b, up + Vector3(0, 0, zb), Vector3.RIGHT, Vector3.FORWARD, x0, x1, 0, GYM.y, [[door - 1.0, door + 1.0, 0.0, 2.4]], BLUE, INNER_HIGH, 1.6, HouseKit.INSIDE)
	_rect(b, up + Vector3(x0, 0, 0), Vector3.BACK, Vector3.RIGHT, za, zb, 0, GYM.y, BLUE, INNER_HIGH, 1.6, HouseKit.INSIDE)
	_rect(b, up + Vector3(x1, 0, 0), Vector3.BACK, Vector3.LEFT, za, zb, 0, GYM.y, BLUE, INNER_HIGH, 1.6, HouseKit.INSIDE)
	for i in 6:
		var x := half - GYM.x + 2.0 + i * 4.0
		_rect(b, up + Vector3(x, 0, za + 0.01), Vector3.RIGHT, Vector3.BACK, -1.3, 1.3, 3.0, 5.6, SchoolKit.SKY, SchoolKit.SKY, 0, HouseKit.INSIDE)
	var mid := (za + zb) / 2.0
	for z: float in [za + 1.0, zb - 1.0]: # разметка площадки
		b.flat(x0 + 1.0, x1 - 1.0, z - 0.03, z + 0.03, LOW + 0.012, HouseKit.WHITE, HouseKit.INSIDE)
	for x: float in [x0 + 1.0, (x0 + x1) / 2.0, x1 - 1.0]:
		b.flat(x - 0.03, x + 0.03, za + 1.0, zb - 1.0, LOW + 0.012, HouseKit.WHITE, HouseKit.INSIDE)
	for s: Array in [[x0, 1.0], [x1, -1.0]]: # баскетбольные щиты
		b.box(Vector3(s[0] + s[1] * 0.4, LOW + 3.4, mid), Vector3(0.05, 1.05, 1.8), HouseKit.WHITE, HouseKit.INSIDE)
		b.box(Vector3(s[0] + s[1] * 0.2, LOW + 3.4, mid), Vector3(0.4, 0.08, 0.08), HouseKit.METAL, HouseKit.INSIDE)
		for k: float in [-0.22, 0.22]:
			b.box(Vector3(s[0] + s[1] * 0.65, LOW + 3.05, mid + k), Vector3(0.45, 0.03, 0.03), Color8(214, 92, 40), HouseKit.INSIDE)
		b.box(Vector3(s[0] + s[1] * 0.87, LOW + 3.05, mid), Vector3(0.03, 0.03, 0.47), Color8(214, 92, 40), HouseKit.INSIDE)


# ---------------------------------------------------------------- мебель

## вещи этажа f: вид -> [Transform3D] в осях школы. v: + к окну, - к коридору
static func things(kind: String, f: int, gym := false) -> Dictionary:
	var out := {}
	var y := floor_y(f)
	for r: Dictionary in rooms(kind, f):
		var put := func(what: String, x: float, v: float, turn := 0.0) -> void:
			out.get_or_add(what, []).append(Transform3D(Basis(Vector3.UP, turn), Vector3(r.x + x, y, r.side * (MID + v))))
		var left: float = -r.w / 2.0
		var right: float = r.w / 2.0
		var cross: float = r.side * PI / 2.0 # то, что смотрело в +X, смотрит в коридор
		match r.type:
			"class":
				for row in 5:
					for v: float in [2.3, 0.12, -2.06]:
						var x: float = left + 2.575 + row * 1.4
						put.call("desk", x, v)
						for seat: float in [-0.3, 0.3]:
							put.call("chair", x + 0.42, v + seat)
				put.call("table_t", left + 1.165, 2.3)
				put.call("chair", left + 0.745, 2.3, PI)
				put.call("board", left + 0.03, 0.3)
				put.call("cupboard", left + 0.25, -2.1, PI)
				put.call("stand", right - 0.02, 0.6, PI)
			"hall":
				put.call("table_t", -3.0, 1.2)
				put.call("chair", -3.45, 1.2, PI)
				put.call("stand", left + 0.02, -1.4)
				for v: float in [2.6, 1.0]:
					put.call("rack", 3.1, v)
			"canteen":
				for x: float in [-2.9, 2.2]:
					for v: float in [-1.5, 1.5]:
						put.call("table", x, v)
						for seat: float in [-0.6, 0.6]:
							put.call("bench", x + seat, v)
				put.call("counter", 4.05, 0.0)
			"library":
				for v: float in [-1.9, -0.1, 1.7]:
					put.call("shelf", right - 0.23, v)
				for x: float in [-0.6, 1.8]:
					put.call("table", x, 1.4)
					for seat: float in [-0.6, 0.6]:
						put.call("bench", x + seat, 1.4)
				put.call("table_t", left + 1.165, 2.0)
				put.call("chair", left + 0.745, 2.0, PI)
			"assembly":
				put.call("stage", left + 0.75, 0.0)
				for i in 6:
					for v: float in [-0.7, 1.7]:
						put.call("bench", -1.6 + i * 0.95, v)
			"director":
				put.call("table_t", 0.5, 1.4)
				put.call("chair", 0.95, 1.4)
				put.call("chair", 0.05, 1.4, PI)
				put.call("stand", left + 0.02, 0.8)
			"teachers":
				put.call("table", 0.9, 0.8)
				for v: float in [0.3, 1.3]:
					put.call("chair", 1.5, v)
					put.call("chair", 0.3, v, PI)
				put.call("cupboard", left + 0.25, 1.9, PI)
			"med":
				for x: float in [0.5, right - 0.5]:
					put.call("bed", x, 1.7)
				put.call("table_t", left + 1.2, 2.2)
				put.call("chair", left + 0.75, 2.2, PI)
			"wc":
				for x: float in [-0.96, 0.0, 0.96]:
					put.call("stall", x, 2.25, cross)
		if r.type == "class" and r.side > 0: # лавка и стенд в коридоре
			out.get_or_add("bench", []).append(Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(r.x + 1.2, y, HALL - 0.18)))
			out.get_or_add("stand", []).append(Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(r.x + 3.0, y, HALL - 0.02)))
	if gym and f == 0:
		var half := length(kind) / 2.0
		for x: float in [half - 20.0, half - 16.0, half - 12.0, half - 8.0]:
			out.get_or_add("bench", []).append(Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(x, y, -ZF - PASSAGE - OUT - 0.3)))
	return out


## [текст, место, куда смотрит] надписей этажа: таблички над дверями
static func titles(kind: String, f: int) -> Array:
	var out := []
	for r: Dictionary in rooms(kind, f):
		if NAMES.has(r.name):
			out.append([NAMES[r.name], Vector3(r.door, floor_y(f) + (2.6 if r.wide > 2.0 else 2.35), r.side * (HALL - 0.03)), Vector3(0, 0, -r.side)])
	return out


# ---------------------------------------------------------------- надписи

static func _label(text: String, at: Vector3, n: Vector3, high: float, color: Color, far: float, wide := 0.0) -> Label3D:
	var out := Label3D.new()
	out.text = text
	out.font_size = 96
	out.outline_size = 0
	out.pixel_size = high / 70.0 # заглавная буква при 96 около 70 точек
	if wide > 0.0:
		var now := ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 96).x * out.pixel_size
		out.pixel_size *= minf(1.0, wide / maxf(now, 0.01))
	out.modulate = color
	out.double_sided = false
	out.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	out.visibility_range_end = far
	out.transform = Transform3D(Basis(Vector3.UP, atan2(n.x, n.z)), at)
	return out


## столкновения остатков старого забора. Линия чуть косая, поэтому кусками по 2 м вдоль осей школы
static func rails_solid(school: Dictionary) -> Array:
	var out := []
	for r: Array in school.rails:
		var a := Vector2(r[0], r[1])
		var c := Vector2(r[2], r[3])
		var n := maxi(1, ceili(a.distance_to(c) / 2.0))
		for i in n:
			var p := a.lerp(c, float(i) / n)
			var q := a.lerp(c, float(i + 1) / n)
			_box(out, minf(p.x, q.x) - 0.03, maxf(p.x, q.x) + 0.03, 0, FENCE_H, minf(p.y, q.y) - 0.03, maxf(p.y, q.y) + 0.03)
	return out


## вывеска над входом и номер на воротах, здесь же остатки старого забора: они у каждой школы свои
static func signs(school: Dictionary) -> Node3D:
	var root := Node3D.new()
	var title: String = school.title
	if not school.rails.is_empty():
		var b := HouseKit.Build.new()
		for r: Array in school.rails:
			_fence(b, Vector3(r[0], 0, r[1]), Vector3(r[2], 0, r[3]), Color8(70, 84, 104), 0)
		var fence := MeshInstance3D.new()
		fence.mesh = b.commit()
		fence.material_override = material()
		root.add_child(fence)
	root.add_child(_label(title, Vector3(0, LOW + 2.9 + 0.77, ZF + PORCH.y + 0.17), Vector3.BACK, 0.42, BLUE, 180.0, 10.0))
	if school.front > 1:
		var short := "%d-MAKTAB" % school.n if school.n > 0 else "MAKTAB"
		for n: Vector3 in [Vector3.BACK, Vector3.FORWARD]:
			root.add_child(_label(short, Vector3(0, 3.95, FENCE_Z) + n * 0.22, n, 0.45, BLUE, 120.0, 6.5))
	return root


static func inner_signs(kind: String, f: int) -> Node3D:
	var root := Node3D.new()
	for t: Array in titles(kind, f):
		root.add_child(_label(t[0], t[1], t[2], 0.13, PLATE_OWN, 25.0))
	return root


# ---------------------------------------------------------------- места на карте

## точка (мир) внутри здания или спортзала
static func inside(school: Dictionary, pos: Vector3) -> bool:
	var at: Vector3 = school.xf.affine_inverse() * pos
	var half := length(school.kind) / 2.0
	if absf(at.x) < half and absf(at.z) < ZF and at.y > -0.5 and at.y < top():
		return true
	return school.gym and at.x < half and at.x > half - GYM.x and at.z < -ZF and at.z > -ZF - PASSAGE - GYM.z \
			and at.y > -0.5 and at.y < LOW + GYM.y and (at.z < -ZF - PASSAGE or at.x > half - CELL)


## земля, где не растёт трава и не стоят деревья: контуры в мире
static func ground(school: Dictionary) -> Array:
	var half := length(school.kind) / 2.0
	var boxes := [Rect2(-half - 0.3, -ZF - 0.3, 2.0 * half + 0.6, WIDTH + 0.6), Rect2(-PORCH.x - 0.3, ZF, 2.0 * PORCH.x + 0.6, PORCH.y + PORCH_RUN + 1.0),
		Rect2(-2.0, -ZF - 6.0, 4.0, 6.0)]
	for s: float in [-1.0, 1.0]:
		boxes.append(Rect2(s * (half - 1.95) - 1.5, -ZF - 4.0, 3.0, 4.0))
	if school.gym:
		boxes.append(Rect2(half - GYM.x - 0.3, -ZF - PASSAGE - GYM.z - 0.3, GYM.x + 2.0, GYM.z + 0.6))
		boxes.append(Rect2(half - CELL - 0.3, -ZF - PASSAGE, CELL + 2.0, PASSAGE))
	if school.front > 0:
		boxes.append(Rect2(-12, ZF, 24, FENCE_Z - ZF + 1.0))
	var out := []
	for r: Rect2 in boxes:
		var line := PackedVector2Array()
		for p: Vector2 in [r.position, r.position + Vector2(r.size.x, 0), r.end, r.position + Vector2(0, r.size.y)]:
			var w: Vector3 = school.xf * Vector3(p.x, 0, p.y)
			line.append(Vector2(w.x, w.z))
		out.append(line)
	return out

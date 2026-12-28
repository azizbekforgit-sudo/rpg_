class_name GalleryKit
## Дома с галереями и башней (план 16, задачи 12-14): G7 семиэтажки, K4 у кинотеатра, D8 общежития и Восход.
## Зовётся только из HouseKit. Оси дома те же: ноль на земле, +X вдоль, +Z во двор (галерея там).
## Аргумент tower (16-е поле places.json): +1 башня снаружи торца +X, -1 снаружи торца -X, +2 / -2 внутри длины у этого торца
## (корпус с галереями тогда короче на 5,2). 0 считается как +1.
## Длинный дом (план 19, задача 5): tower = 100 * вход посередине + 10 * торец -X + торец +X, у торца 0 нет башни, 1 снаружи, 2 внутри длины.
## 121: вход посередине, у -X башня внутри, у +X снаружи. Несколько корпусов в ряд сборка пишет одной строкой, одним домом.
## Входы идут вдоль дома: торец -X, середина, торец +X. Номер входа way везде по этому порядку.
## Модели построены для ширины 12 м; шейдер держит всё у своей стены (COLOR.a = ANCHOR), тянется только середина.

const TYPES := ["G7", "K4", "D8"]
const ANCHOR := 0.15
const BAY := 6.0 ## м: модуль "дверь, окно, дверь"
const HALF := 6.0 ## половина ширины модели
const TOWER_W := 5.2 ## вдоль дома
const TOWER_BACK := 0.3 ## z задней стены башни в модели (глубина 5,7)
# в осях башни (x от торца дома, z как в модели)
const CAV0 := 2.56 ## лестничная клетка: CAV0..CAV0 + HouseStairs.W
const STAIR_X := CAV0 + HouseStairs.W / 2.0
const IN0 := 0.5 ## внутренняя задняя стена
const IN1 := 5.8 ## внутренняя передняя стена
const LAND_END := IN0 + HouseStairs.LAND ## площадка у выхода из лестницы: z IN0..LAND_END
const PORCH_X := 1.25 ## K4: проём с крыльца в тамбур
# длинный дом
const CORE := 3.0 ## м: пролёт с лестницей посередине
const GATE := 1.8 ## м: пролёт галереи у башни со ступенями с земли (G7)
const OPEN_W := 1.6 ## проём в перилах над ступенями
const OPEN_H := 2.2
const STEP_RUN := 1.8 ## длина ступеней от стены во двор

const IRON := Color8(40, 40, 44)
const BROWN := Color8(96, 58, 36)
const GREEN := Color8(46, 140, 104)
const BLUE := Color8(58, 150, 196)
const G7_WALL := Color8(162, 153, 139)
const G7_GALLERY := Color8(146, 141, 130)
const G7_TOWER := Color8(184, 175, 156)
const K4_WALL := Color8(238, 230, 212)
const K4_SHEET := Color8(198, 188, 92)
const K4_OLIVE := Color8(156, 158, 92)
const K4_TOWER := Color8(232, 210, 164)
const K4_PORCH := Color8(156, 90, 76)
const SUNWOOD := Color8(108, 74, 50)
const SUNDARK := Color8(70, 46, 32)
const OCHRE := Color8(196, 154, 62)
const DARKBASE := Color8(62, 62, 68)


static func side_of(tower: int) -> float:
	return -1.0 if tower < 0 else 1.0


## [торец -X, торец +X, вход посередине]
static func ends(tower: int) -> Array:
	if absi(tower) > 2:
		return [tower / 10 % 10, tower % 10, tower / 100]
	var kind := maxi(1, absi(tower))
	return [kind, 0, 0] if tower < 0 else [0, kind, 0]


static func long_house(tower: int) -> bool:
	return absi(tower) > 2


## [x0, x1] корпуса с галереями: без башен
static func body(length: float, tower: int) -> Vector2:
	var e := ends(tower)
	return Vector2(-length / 2.0 + (TOWER_W if e[0] == 2 else 0.0), length / 2.0 - (TOWER_W if e[1] == 2 else 0.0))


## входы вдоль дома: -1 башня у торца -X, 0 лестница посередине, 1 башня у торца +X
static func ways(tower: int) -> Array:
	var e := ends(tower)
	var out := []
	if e[0]:
		out.append(-1)
	if e[2]:
		out.append(0)
	if e[1]:
		out.append(1)
	return out


static func depth(type: String) -> float:
	return 1.6 if type == "D8" else 1.4


static func tower_top(type: String, floors: int) -> float:
	var over: float = {"G7": 2.3, "K4": 1.5, "D8": 2.6}[type]
	return HouseKit.LOW + HouseKit.H * floors + over


## цвет и материал стены без окон этого типа
static func _skin(type: String) -> Array:
	if type == "G7":
		return [G7_WALL, HouseKit.PEBBLE]
	if type == "K4":
		return [K4_WALL, HouseKit.FIXED]
	return [Color.WHITE, HouseKit.TILE]


# ---------------------------------------------------------------- расстановка

static func _joint(length: float, tower: int, way: int) -> float:
	var x := body(length, tower)
	return x.x if way < 0 else (x.y if way > 0 else (x.x + x.y) / 2.0)


## середины ступеней с земли на галерею первого этажа, по X. У коротких домов их нет
static func steps_x(type: String, length: float, tower: int) -> Array:
	var out := []
	if not long_house(tower):
		return out
	for way: int in ways(tower):
		if way == 0 or type == "G7":
			out.append(_joint(length, tower, way) - way * GATE / 2.0)
	return out


static func parts(type: String, length: float, width: float, tower: int) -> Array:
	var x := body(length, tower)
	var z := width / HouseKit.WIDTH
	var wide := Basis.from_scale(Vector3(1, 1, z))
	var out := []
	var from := x.x
	var spans := [] # куски галереи между особыми пролётами
	for at: float in steps_x(type, length, tower):
		var core := absf(at - (x.x + x.y) / 2.0) < 0.01
		var half := (CORE if core else GATE) / 2.0
		spans.append([from, at - half])
		from = at + half
		out.append(["core" if core else "gate", Transform3D(wide, Vector3(at, 0, 0))])
		out.append(["well" if core else "steps", Transform3D(Basis.IDENTITY, Vector3(at, 0, width / 2 - HALF))]) # без растяжения: у своей стены
	spans.append([from, x.y])
	for span: Array in spans:
		_bays(out, "mid", span[0], span[1], z) # галерея и крыша
	_bays(out, "mirror", x.x, x.y, z) # задняя сторона
	var e := ends(tower)
	for k in 2:
		var at := Transform3D(wide, Vector3(x[k], 0, 0))
		out.append([["tower_l", "tower"][k] if e[k] else ["end", "end_r"][k], at])
	return out


static func _bays(out: Array, part: String, x0: float, x1: float, z: float) -> void:
	if x1 - x0 < 0.01:
		return
	var n := maxi(1, roundi((x1 - x0) / BAY))
	var each := (x1 - x0) / n
	for i in n:
		out.append([part, Transform3D(Basis.from_scale(Vector3(each / BAY, 1, z)), Vector3(x0 + each * (i + 0.5), 0, 0))])


static func stair_origins(type: String, length: float, width: float, tower: int) -> Array:
	var out := []
	for way: int in ways(tower):
		var x := _joint(length, tower, way) + way * STAIR_X
		var z := width / 2 - HALF + IN1 if way else width / 2 - depth(type)
		out.append(Vector3(x, 0, z - HouseStairs.D / 2))
	return out


static func doors(type: String, length: float, width: float, tower: int) -> Array:
	var at := PORCH_X if type == "K4" else STAIR_X + HouseKit.DOOR_OFF
	var out := []
	for way: int in ways(tower): # посередине створки нет: проём над ступенями
		var x := _joint(length, tower, way) + way * at
		out.append(Transform3D(Basis.IDENTITY, Vector3(x - HouseKit.DOOR_W / 2, 0, width / 2 - 0.1)))
	return out


# ---------------------------------------------------------------- столкновения

static func _bx(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> Array:
	return [Vector3((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), Vector3(x1 - x0, y1 - y0, z1 - z0), 0.0]


## полоса вдоль X с вырезами [x0, x1]: куски по порядку
static func _split(x0: float, x1: float, holes: Array) -> Array:
	var out := []
	for h: Array in holes:
		out.append([x0, h[0]])
		x0 = h[1]
	out.append([x0, x1])
	return out


## тело дома, полы и перила галерей (у D8 стены коридора), башни с выходом на каждый этаж. Лестницу даёт HouseStairs
static func solids(type: String, floors: int, length: float, width: float, tower: int) -> Array:
	var x := body(length, tower)
	var e := ends(tower)
	var roof := HouseKit.LOW + HouseKit.H * floors
	var top := roof + HouseKit.PARAPET
	var w := width / 2
	var g := w - depth(type)
	var mid := (x.x + x.y) / 2.0
	var gates := [] # проёмы первого этажа над ступенями
	for at: float in steps_x(type, length, tower):
		gates.append([at - OPEN_W / 2, at + OPEN_W / 2])
	var out := []
	if e[2]: # лестничная клетка внутри корпуса, открыта на галерею
		var c0 := mid - HouseStairs.W / 2
		var c1 := mid + HouseStairs.W / 2
		var back := g - HouseStairs.D
		out.append(_bx(x.x, c0, 0, top, -w, g))
		out.append(_bx(c1, x.y, 0, top, -w, g))
		out.append(_bx(c0, c1, 0, top, -w, back))
		out.append(_bx(c0, c1, 0, HouseKit.LOW, back, g))
		out.append(_bx(c0, c1, roof, roof + 0.2, back, g))
	else:
		out.append(_bx(x.x, x.y, 0, top, -w, g))
	out.append(_bx(x.x, x.y, 0, HouseKit.LOW, g, w))
	if type == "K4": # первый этаж без галереи, посередине сквозь него проход к лестнице
		for part: Array in _split(x.x, x.y, gates):
			out.append(_bx(part[0], part[1], HouseKit.LOW, HouseKit.LOW + HouseKit.H, g, w))
	for f in range(1, floors):
		var y := HouseKit.LOW + HouseKit.H * f
		out.append(_bx(x.x, x.y, y - 0.2, y, g, w))
	out.append(_bx(x.x, x.y, roof, roof + 0.2, g, w))
	for at: float in steps_x(type, length, tower):
		out.append(HouseStairs._ramp(Vector3(at, 0, w + STEP_RUN), Vector3(at, HouseKit.LOW, w), OPEN_W))
	if type == "D8":
		out.append(_bx(x.x, x.y, HouseKit.LOW + OPEN_H, top, w - 0.2, w))
		for part: Array in _split(x.x, x.y, gates):
			out.append(_bx(part[0], part[1], HouseKit.LOW, HouseKit.LOW + OPEN_H, w - 0.2, w))
	else:
		for f in range(1 if type == "K4" else 0, floors):
			var y := HouseKit.LOW + HouseKit.H * f
			for part: Array in _split(x.x, x.y, gates if f == 0 else []):
				out.append(_bx(part[0], part[1], y, y + 1.05, w - 0.08, w))
	for k in 2:
		var s := -1.0 if k == 0 else 1.0
		if e[k]:
			_tower_solids(out, type, floors, x[k], s, w)
		elif type == "D8":
			out.append(_bx(minf(x[k], x[k] - s * 0.2), maxf(x[k], x[k] - s * 0.2), HouseKit.LOW, top, g, w))
		else:
			for f in range(1 if type == "K4" else 0, floors):
				var y := HouseKit.LOW + HouseKit.H * f
				out.append(_bx(minf(x[k], x[k] - s * 0.08), maxf(x[k], x[k] - s * 0.08), y, y + 1.05, g, w))
	return out


## башня у стыка joint со стороны s
static func _tower_solids(out: Array, type: String, floors: int, joint: float, s: float, w: float) -> void:
	var roof := HouseKit.LOW + HouseKit.H * floors
	var high := tower_top(type, floors)
	var t := [] # башня в своих осях
	var door0 := STAIR_X + HouseKit.DOOR_OFF - HouseKit.DOOR_W / 2
	var door1 := door0 + HouseKit.DOOR_W
	var cav1 := CAV0 + HouseStairs.W
	t.append(_bx(0, TOWER_W, 0, high, TOWER_BACK, IN0))
	t.append(_bx(cav1, TOWER_W, 0, high, IN0, HALF))
	if type == "K4":
		var p0 := PORCH_X - HouseKit.DOOR_W / 2
		var p1 := PORCH_X + HouseKit.DOOR_W / 2
		t.append(_bx(0, p0, 0, high, IN1, HALF))
		t.append(_bx(p1, CAV0, 0, high, IN1, HALF))
		t.append(_bx(p0, p1, 3.0, high, IN1, HALF))
		t.append(_bx(CAV0, cav1, 0, high, IN1, HALF))
		t.append(_bx(0, 3.0, 0, HouseKit.LOW, HALF, 7.0)) # крыльцо
		t.append(_bx(p0, p1, 0, HouseKit.LOW, IN1, HALF))
		t.append(HouseStairs._ramp(Vector3(1.5, 0, 8.8), Vector3(1.5, HouseKit.LOW, 7.0), 3.0))
	else:
		t.append(_bx(0, CAV0, 0, high, IN1, HALF))
		t.append(_bx(CAV0, door0, 0, HouseKit.DOOR_H, IN1, HALF))
		t.append(_bx(door1, cav1, 0, HouseKit.DOOR_H, IN1, HALF))
		t.append(_bx(CAV0, cav1, HouseKit.DOOR_H, high, IN1, HALF))
	t.append(_bx(0, CAV0, 0, HouseKit.LOW, IN0, IN1)) # под тамбуром
	t.append(_bx(CAV0 - 0.12, CAV0, HouseKit.LOW, roof, LAND_END, IN1)) # стенка между тамбуром и лестницей
	for f in floors:
		var y := HouseKit.LOW + HouseKit.H * f
		if f > 0:
			t.append(_bx(0, CAV0, y - 0.2, y, IN0, IN1))
		t.append(_bx(CAV0 - 0.12, CAV0, y + 2.2, y + HouseKit.H, IN0, LAND_END))
	t.append(_bx(0, cav1, roof, roof + 0.2, IN0, IN1))
	for box: Array in t:
		box[0].x = joint + s * box[0].x
		box[0].z += w - HALF
		out.append(box)


## путь для проверки капсулой: от земли у входа way до двери квартиры на верхнем этаже, точки в осях дома
static func walk_path(type: String, floors: int, length: float, width: float, tower: int, way := 0) -> Array:
	var side: int = ways(tower)[way]
	var stair: Vector3 = stair_origins(type, length, width, tower)[way]
	var steps := HouseStairs.path(floors)
	var y := HouseKit.LOW + HouseKit.H * (floors - 1)
	var w := width / 2
	var out: Array = []
	if side == 0:
		var x := stair.x
		var gallery := w - depth(type) / 2.0 - 0.1
		out = [Vector3(x, 0, w + STEP_RUN + 1.0), Vector3(x, HouseKit.LOW, gallery), Vector3(x, HouseKit.LOW, w - depth(type) - 0.6)]
		for p: Vector3 in steps.slice(2):
			out.append(stair + Vector3(-p.x, p.y, -p.z))
		out += [Vector3(x, y, w - depth(type) - 0.6), Vector3(x, y, gallery), Vector3(x + 4.0, y, gallery)]
		return out
	var s := float(side)
	var end := _joint(length, tower, side) # торец корпуса у башни
	var shift := w - HALF
	var at := func(tx: float, h: float, mz: float) -> Vector3: return Vector3(end + s * tx, h, shift + mz)
	if type == "K4":
		out += [at.call(PORCH_X, 0.0, 9.4), at.call(PORCH_X, HouseKit.LOW, 6.7), at.call(PORCH_X, HouseKit.LOW, 4.0)]
		steps = steps.slice(1) # вход сразу на первый этаж
		out.append(at.call(1.8, HouseKit.LOW, 1.3))
	else:
		out.append(at.call(STAIR_X + HouseKit.DOOR_OFF, 0.0, HALF + 1.0))
	for p: Vector3 in steps:
		out.append(stair + Vector3(p.x * s, p.y, p.z))
	var mid := HALF - depth(type) / 2.0 - 0.1
	out += [at.call(1.8, y, 1.3), at.call(1.8, y, mid), at.call(-1.0, y, mid), at.call(-4.0, y, mid)]
	return out


# ---------------------------------------------------------------- модели

static func section(type: String, floors: int, lod: int, part: String) -> ArrayMesh:
	var b := HouseKit.Build.new()
	b.stretch = ANCHOR
	b.flip = part == "tower_l" or part == "end_r"
	match part:
		"mid", "core", "gate":
			_front(b, type, floors, lod, part)
		"steps":
			_steps(b)
		"well":
			_steps(b)
			_well(b, type, floors, lod)
		"mirror":
			_back(b, type, floors, lod)
		"end", "end_r":
			_end(b, type, floors, lod)
		"tower", "tower_l":
			_tower(b, type, floors, lod)
	return b.commit()


## труба или край вдоль всего модуля, видна с обеих сторон и сверху
static func _pipe(b: HouseKit.Build, y: float, color: Color, a := -BAY / 2, z := BAY / 2) -> void:
	b.face(1, a, z, y - 0.03, y + 0.03, -0.02, color, HouseKit.FIXED)
	b.face(-1, a, z, y - 0.03, y + 0.03, 0, color, HouseKit.FIXED, 0, -(HALF - 0.06))
	b.flat(a, z, HALF - 0.06, HALF - 0.02, y + 0.03, color, HouseKit.FIXED)


## двери квартир и окно между ними на стене, утопленной на deep
static func _doors_wall(b: HouseKit.Build, y: float, deep: float, slot: int, lod: int) -> void:
	var d := -deep + 0.01
	b.face(1, -2.2, -1.3, y, y + 2.05, d, IRON, HouseKit.FIXED)
	b.face(1, 1.3, 2.2, y, y + 2.05, d, BROWN, HouseKit.FIXED)
	if lod == 0:
		b.face(1, -0.65, 0.65, y + 0.95, y + 2.25, d, HouseKit.WHITE, HouseKit.FIXED)
	b.face(1, -0.58, 0.58, y + 1.02, y + 2.18, d + 0.01, Color.WHITE, HouseKit.GLASS, slot)
	if lod != 0:
		return
	b.face(1, -0.03, 0.03, y + 1.02, y + 2.18, d + 0.02, HouseKit.WHITE, HouseKit.FIXED)
	for i in 5:
		var u := -0.46 + i * 0.22
		b.face(1, u, u + 0.025, y + 1.0, y + 2.2, d + 0.06, HouseKit.DARK, HouseKit.BARS, slot)


static func _front(b: HouseKit.Build, type: String, floors: int, lod: int, part := "mid") -> void:
	var roof := HouseKit.LOW + HouseKit.H * floors
	var top := roof + HouseKit.PARAPET
	var z: float = {"mid": BAY, "core": CORE, "gate": GATE}[part] / 2.0
	var a := -z
	var deep := depth(type)
	var g := HALF - deep
	b.flat(a, z, -HALF, HALF - 0.25, roof + 0.005, Color.WHITE, HouseKit.ROOF)
	b.face(1, a, z, roof, roof + 0.1, 0.02, HouseKit.LED, HouseKit.CORNICE)
	if type == "D8":
		_front_d8(b, floors, lod, part)
		return
	b.face(1, a, z, 0, HouseKit.LOW, 0, HouseKit.PLINTH, HouseKit.FIXED)
	for f in floors:
		var y := HouseKit.LOW + HouseKit.H * f
		var slot := f * 16
		if type == "K4" and f == 0: # первый этаж без галереи: двери с земли
			if part == "core":
				_passage(b, y, deep, lod)
				continue
			b.face(1, a, z, y, y + HouseKit.H, 0, K4_WALL, HouseKit.FIXED)
			b.face(1, -2.2, -1.3, 0, 2.1, 0.02, BROWN, HouseKit.FIXED)
			b.face(1, 0.2, 1.8, 1.7, 3.0, 0.02, Color.WHITE, HouseKit.GLASS, slot)
			if lod == 0:
				for u: float in [0.2, 0.71, 1.23, 1.74]:
					b.face(1, u, u + 0.06, 1.7, 3.0, 0.03, HouseKit.WHITE, HouseKit.FIXED)
			continue
		if lod == 2:
			b.face(1, a, z, y, y + HouseKit.H - 0.42, 0, K4_SHEET if type == "K4" else G7_GALLERY.darkened(0.25), HouseKit.FIXED)
			b.face(1, a, z, y + HouseKit.H - 0.42, y + HouseKit.H, 0, HouseKit.WHITE, HouseKit.FIXED)
			continue
		var skin := [G7_GALLERY, HouseKit.PEBBLE] if type == "G7" else [K4_WALL, HouseKit.FIXED]
		if part == "core":
			_around(b, HouseStairs.W / 2, y, OPEN_H, y + HouseKit.H, -deep, skin[0], skin[1])
		else:
			b.face(1, a, z, y, y + HouseKit.H, -deep, skin[0], skin[1])
		if part == "mid":
			_doors_wall(b, y, deep, slot, lod)
		b.flat(a, z, g, HALF, y, HouseKit.CONCRETE, HouseKit.FIXED)
		b.under(a, z, g, HALF, y - 0.2, HouseKit.CONCRETE, HouseKit.FIXED)
		if type == "G7":
			b.face(1, a, z, y - 0.42, y, 0, HouseKit.WHITE, HouseKit.FIXED)
			b.face(-1, a, z, y - 0.42, y - 0.2, 0, HouseKit.WHITE, HouseKit.FIXED, 0, -HALF)
			if part != "mid" and f == 0: # проём над ступенями
				continue
			_pipe(b, y + 1.05, GREEN, a, z)
			if lod == 0:
				_pipe(b, y + 0.75, GREEN, a, z)
				b.box(Vector3(a + 0.08, y + 0.34, HALF - 0.05), Vector3(0.14, 1.52, 0.1), HouseKit.CONCRETE, HouseKit.FIXED)
		else: # волнистый лист и голубая труба, бельё
			b.face(1, a, z, y - 0.2, y + 1.0, 0, K4_SHEET, HouseKit.SHEET)
			b.face(-1, a, z, y, y + 1.0, 0, K4_SHEET, HouseKit.SHEET, 0, -(HALF - 0.04))
			_pipe(b, y + 1.06, BLUE, a, z)
			if lod == 0 and part == "mid":
				b.face(1, -2.4, -1.7, y + 1.15, y + 1.85, -0.3, Color8(190, 70, 60), HouseKit.ITEM, slot)
				b.face(1, -1.5, -0.4, y + 1.35, y + 1.85, -0.3, Color8(225, 225, 232), HouseKit.ITEM, slot)
				b.face(1, 0.9, 1.6, y + 1.1, y + 1.85, -0.3, Color8(70, 100, 160), HouseKit.ITEM, slot)
				b.face(1, -2.7, 2.7, y + 1.85, y + 1.87, -0.3, HouseKit.DARK, HouseKit.ITEM, slot)
	# бортик и потолок верхней галереи
	var cap: Color = K4_OLIVE if type == "K4" else G7_WALL
	b.under(a, z, g, HALF, roof, HouseKit.WHITE, HouseKit.FIXED)
	b.face(1, a, z, roof - 0.42, roof, 0, HouseKit.WHITE, HouseKit.FIXED)
	b.face(1, a, z, roof, top, 0, cap, HouseKit.FIXED)
	b.face(-1, a, z, roof, top, 0, HouseKit.CONCRETE, HouseKit.FIXED, 0, -(HALF - 0.25))
	b.flat(a, z, HALF - 0.25, HALF + 0.04, top, HouseKit.METAL, HouseKit.FIXED)


## стена галереи с проёмом посередине: u до half, от y до y + high
static func _around(b: HouseKit.Build, half: float, y: float, high: float, top: float, d: float, color: Color, mat: int) -> void:
	var z := CORE / 2
	b.face(1, -z, -half, y, top, d, color, mat)
	b.face(1, half, z, y, top, d, color, mat)
	b.face(1, -half, half, y + high, top, d, color, mat)


## шахта лестницы посередине дома: стены чуть снаружи стен из HouseKit.stairs, вдали проём закрыт тёмным
static func _well(b: HouseKit.Build, type: String, floors: int, lod: int) -> void:
	if lod == 2:
		return
	HouseKit.entrance_mark(b, 0, 3.35, 0.6, 3.48)
	var g := HALF - depth(type)
	for f in floors:
		var y := HouseKit.LOW + HouseKit.H * f
		b.face(1, -HouseStairs.W / 2, HouseStairs.W / 2, y, y + OPEN_H, -depth(type) - 0.02, HouseKit.DARK, HouseKit.FARDOOR)
	if lod != 0:
		return
	var half := HouseStairs.W / 2 + 0.02
	var back := g - HouseStairs.D - 0.02
	var roof := HouseKit.LOW + HouseKit.H * floors
	b.flat(-half, half, back, g, HouseKit.LOW - 0.01, HouseKit.CONCRETE, HouseKit.INSIDE)
	for turn: float in [1.0, -1.0]:
		b.side(-turn * half, back, g, HouseKit.LOW, roof, turn, HouseKit.WHITE, HouseKit.INSIDE)
	b.face(1, -half, half, HouseKit.LOW, roof, 0, HouseKit.WHITE, HouseKit.INSIDE, 0, back)
	b.under(-half, half, back, g, roof, HouseKit.WHITE, HouseKit.INSIDE)


## K4: проход со ступеней сквозь первый этаж к лестнице
static func _passage(b: HouseKit.Build, y: float, deep: float, lod: int) -> void:
	var half := OPEN_W / 2
	_around(b, half, y, OPEN_H, y + HouseKit.H, 0, K4_WALL, HouseKit.FIXED)
	if lod == 2:
		b.face(1, -half, half, y, y + OPEN_H, 0, HouseKit.DARK, HouseKit.FIXED)
		return
	var g := HALF - deep
	b.flat(-half, half, g, HALF, y, HouseKit.CONCRETE, HouseKit.FIXED)
	b.under(-half, half, g, HALF, y + OPEN_H, HouseKit.WHITE, HouseKit.FIXED)
	for turn: float in [1.0, -1.0]:
		b.side(-turn * half, g, HALF, y, y + OPEN_H, turn, K4_WALL, HouseKit.FIXED)


## ступени с земли на первый этаж
static func _steps(b: HouseKit.Build) -> void:
	var run := STEP_RUN / 6
	for i in 6:
		var h := HouseKit.LOW * (6 - i) / 6.0 - 0.07
		b.box(Vector3(0, h / 2, HALF + run * (i + 0.5)), Vector3(OPEN_W, h, run), HouseKit.CONCRETE, HouseKit.FIXED)


## D8: снаружи охристые полосы и ряды деревянных планок, внутри коридор 1,6 м с дверями
static func _front_d8(b: HouseKit.Build, floors: int, lod: int, part := "mid") -> void:
	var roof := HouseKit.LOW + HouseKit.H * floors
	var top := roof + HouseKit.PARAPET
	var core := part == "core"
	var z := (CORE if core else BAY) / 2.0
	var a := -z
	var g := HALF - depth("D8")
	b.face(1, a, z, 0, 0.6, 0, DARKBASE, HouseKit.FIXED)
	for f in floors:
		var y := HouseKit.LOW + HouseKit.H * f
		var slot := f * 16
		if core and f == 0: # проём над ступенями
			b.face(1, a, z, y - 0.3, y, 0, OCHRE, HouseKit.STRIP)
			_around(b, OPEN_W / 2, y, OPEN_H, y + 2.5, 0, OCHRE, HouseKit.STRIP)
			if lod < 2:
				b.reveal(1, -OPEN_W / 2, OPEN_W / 2, y, y + OPEN_H, 0.2, HouseKit.CONCRETE)
			else:
				b.face(1, -OPEN_W / 2, OPEN_W / 2, y, y + OPEN_H, 0, HouseKit.DARK, HouseKit.FIXED)
		else:
			b.face(1, a, z, y - 0.3, y + 0.9, 0, OCHRE, HouseKit.STRIP)
			b.face(1, a, z, y + 0.9, y + 2.5, 0, SUNWOOD, HouseKit.SUNWOOD)
		if lod == 2:
			continue
		if core:
			if lod == 0:
				_core_d8(b, y, g, f == 0)
			continue
		if lod == 0:
			for i in 15:
				var u := a + 0.1 + i * 0.4
				b.face(1, u, u + 0.08, y + 0.9, y + 2.5, 0.06, SUNDARK, HouseKit.SUNWOOD)
		# белая рама местами: стекло и переплёт, шейдер оставляет не все
		b.face(1, -0.9, 0.9, y + 1.0, y + 2.4, 0.08, Color8(52, 74, 104), HouseKit.LOGGIA, slot)
		for i in 5:
			var u := -0.9 + i * 0.435
			b.face(1, u, u + 0.06, y + 1.0, y + 2.4, 0.09, HouseKit.WHITE, HouseKit.LOGGIA, slot)
		for v: float in [1.0, 2.34]:
			b.face(1, -0.9, 0.9, y + v, y + v + 0.06, 0.09, HouseKit.WHITE, HouseKit.LOGGIA, slot)
		if lod != 0:
			continue
		var high := y + HouseKit.H - 0.2
		b.flat(a, z, g, HALF - 0.2, y, HouseKit.CONCRETE, HouseKit.INSIDE)
		b.under(a, z, g, HALF - 0.2, high, HouseKit.WHITE, HouseKit.INSIDE)
		b.wall(Vector3(a, y, HALF - 0.2), Vector3(z, y, HALF - 0.2), Vector3(z, high, HALF - 0.2), Vector3(a, high, HALF - 0.2),
				0.0, [0.0, 0.0, 2.6, 2.6], -1.0)
		b.wall(Vector3(a, y, g), Vector3(z, y, g), Vector3(z, high, g), Vector3(a, high, g), 0.0, [0.0, 0.0, 2.6, 2.6])
		b.face(1, -2.2, -1.3, y, y + 2.05, -(HALF - g - 0.01), IRON, HouseKit.INSIDE)
		b.face(1, 1.3, 2.2, y, y + 2.05, -(HALF - g - 0.01), BROWN, HouseKit.INSIDE)
		b.face(-1, -0.5, 0.5, y + 1.0, y + 2.1, 0, Color8(170, 205, 235), HouseKit.INSIDE, 1, -(HALF - 0.21))
	b.face(1, a, z, roof - 0.3, top, 0, OCHRE, HouseKit.STRIP)
	b.face(-1, a, z, roof, top, 0, HouseKit.CONCRETE, HouseKit.FIXED, 0, -(HALF - 0.25))
	b.flat(a, z, HALF - 0.25, HALF + 0.04, top, HouseKit.METAL, HouseKit.FIXED)


## D8, пролёт посередине дома: коридор изнутри с проёмом к лестнице, на первом этаже ещё и на улицу
static func _core_d8(b: HouseKit.Build, y: float, g: float, open: bool) -> void:
	var z := CORE / 2
	var high := HouseKit.H - 0.2
	var well := HouseStairs.W / 2
	var gap := OPEN_W / 2
	if not open:
		for i in 7:
			var u := -z + 0.1 + i * 0.4
			b.face(1, u, u + 0.08, y + 0.9, y + 2.5, 0.06, SUNDARK, HouseKit.SUNWOOD)
	b.flat(-z, z, g, HALF, y, HouseKit.CONCRETE, HouseKit.INSIDE)
	b.under(-z, z, g, HALF - 0.2, y + high, HouseKit.WHITE, HouseKit.INSIDE)
	_wall_z(b, g, -z, -well, y, 0, high, 1.0)
	_wall_z(b, g, well, z, y, 0, high, 1.0)
	_wall_z(b, g, -well, well, y, OPEN_H, high, 1.0)
	if open:
		_wall_z(b, HALF - 0.2, -z, -gap, y, 0, high, -1.0)
		_wall_z(b, HALF - 0.2, gap, z, y, 0, high, -1.0)
		_wall_z(b, HALF - 0.2, -gap, gap, y, OPEN_H, high, -1.0)
	else:
		_wall_z(b, HALF - 0.2, -z, z, y, 0, high, -1.0)


## задняя сторона: только окна (у G7 белые пояса, белая краска вокруг окон, кое-где лоджии)
static func _back(b: HouseKit.Build, type: String, floors: int, lod: int) -> void:
	var roof := HouseKit.LOW + HouseKit.H * floors
	var top := roof + HouseKit.PARAPET
	var a := -BAY / 2
	var z := BAY / 2
	var skin := _skin(type)
	b.face(-1, a, z, 0, HouseKit.LOW, 0, DARKBASE if type == "D8" else HouseKit.PLINTH, HouseKit.FIXED)
	b.face(-1, a, z, HouseKit.LOW, top, 0, skin[0], skin[1])
	b.face(-1, a, z, roof, roof + 0.1, 0.02, HouseKit.LED, HouseKit.CORNICE)
	for f in floors:
		var y := HouseKit.LOW + HouseKit.H * f
		if type == "G7":
			b.face(-1, a, z, y - 0.15, y + 0.15, 0.015, HouseKit.WHITE, HouseKit.FIXED)
		for k in 2:
			var c := -1.5 + k * 3.0
			var slot := f * 16 + k + 8
			if lod < 2:
				b.face(-1, c - 0.95, c + 0.95, y + 0.65, y + 2.45, 0.02, HouseKit.WHITE, HouseKit.FIXED)
			b.face(-1, c - 0.75, c + 0.75, y + 0.8, y + 2.3, 0.03, Color.WHITE, HouseKit.GLASS, slot)
			if lod == 2:
				continue
			b.face(-1, c - 0.03, c + 0.03, y + 0.8, y + 2.3, 0.04, HouseKit.WHITE, HouseKit.FIXED)
			for v: float in [0.7, 1.4, 2.38]:
				b.face(-1, c - 0.95, c + 0.95, y + v, y + v + 0.07, 0.07, HouseKit.WHITE, HouseKit.LOGGIA, slot)
			for i in 5:
				var u := c - 0.95 + i * 0.458
				b.face(-1, u, u + 0.07, y + 0.7, y + 2.45, 0.07, HouseKit.WHITE, HouseKit.LOGGIA, slot)
			if lod == 0:
				b.outbox(-1, c + 0.65, y + 0.45, 0.14, Vector3(0.72, 0.46, 0.26), HouseKit.WHITE, HouseKit.AC, slot)
	b.face(1, a, z, roof, top, 0, HouseKit.CONCRETE, HouseKit.FIXED, 0, -(HALF - 0.25))
	b.flat(a, z, -HALF - 0.04, -(HALF - 0.25), top, HouseKit.METAL, HouseKit.FIXED)


## торец напротив башни, смотрит в -X
static func _end(b: HouseKit.Build, type: String, floors: int, lod: int) -> void:
	var roof := HouseKit.LOW + HouseKit.H * floors
	var top := roof + HouseKit.PARAPET
	var g := HALF - depth(type)
	var skin := _skin(type)
	b.side(-0.02, -HALF, HALF, roof, roof + 0.1, -1, HouseKit.LED, HouseKit.CORNICE)
	if type == "D8":
		b.side(0, -HALF, HALF, 0, top, -1, skin[0], skin[1])
		if lod == 0: # изнутри коридора
			for f in floors:
				var y := HouseKit.LOW + HouseKit.H * f
				b.wall(Vector3(0.2, y, g), Vector3(0.2, y, HALF - 0.2), Vector3(0.2, y + 2.6, HALF - 0.2), Vector3(0.2, y + 2.6, g),
						1.0, [0.0, 0.0, 2.6, 2.6])
		return
	b.side(0, -HALF, g, 0, top, -1, skin[0], skin[1])
	b.side(0, g, HALF, 0, HouseKit.LOW, -1, HouseKit.PLINTH, HouseKit.FIXED)
	for f in floors:
		var y := HouseKit.LOW + HouseKit.H * f
		if type == "K4" and f == 0:
			b.side(0, g, HALF, y, y + HouseKit.H, -1, skin[0], skin[1])
			continue
		var edge: Color = K4_SHEET if type == "K4" else HouseKit.WHITE
		b.side(0, g, HALF, y - 0.42 if type == "G7" else y - 0.2, y if type == "G7" else y + 1.0, -1, edge, HouseKit.FIXED)
		for turn: int in [1, -1]:
			b.side(0, g, HALF, y + 1.0, y + 1.08, turn, BLUE if type == "K4" else GREEN, HouseKit.FIXED)
		if type == "K4":
			b.side(0.02, g, HALF, y, y + 1.0, 1, edge, HouseKit.FIXED)
	b.side(0, g, HALF, roof - 0.42, top, -1, K4_OLIVE if type == "K4" else skin[0], HouseKit.FIXED)


## башня у торца +X (tower_l отражается в Build). Снаружи стены, внутри тамбур с выходом на каждый этаж
static func _tower(b: HouseKit.Build, type: String, floors: int, lod: int) -> void:
	var roof := HouseKit.LOW + HouseKit.H * floors
	var high := tower_top(type, floors)
	var skin := _skin(type)
	var color: Color = skin[0]
	var mat := HouseKit.FIXED
	if type == "G7":
		color = G7_TOWER
		mat = HouseKit.PEBBLE
	elif type == "K4":
		color = K4_TOWER
	else:
		mat = HouseKit.TILE
	var cut := 0.35 # срезанные углы
	var flat_x := TOWER_W - cut
	# стена тела дома позади башни
	b.side(0, -HALF, TOWER_BACK, 0, roof + HouseKit.PARAPET, 1, skin[0], skin[1])
	b.face(-1, 0, flat_x, 0, high, 0, color, mat, 0, -TOWER_BACK)
	b.side(TOWER_W, TOWER_BACK + cut, HALF - cut, 0, high, 1, color, mat)
	b.quad(Vector3(flat_x, 0, TOWER_BACK), Vector3(TOWER_W, 0, TOWER_BACK + cut), Vector3(TOWER_W, high, TOWER_BACK + cut),
			Vector3(flat_x, high, TOWER_BACK), Vector3(1, 0, -1).normalized(), color, mat)
	b.quad(Vector3(TOWER_W, 0, HALF - cut), Vector3(flat_x, 0, HALF), Vector3(flat_x, high, HALF),
			Vector3(TOWER_W, high, HALF - cut), Vector3(1, 0, 1).normalized(), color, mat)
	b.side(0, TOWER_BACK, HALF, roof, high, -1, color, mat)
	b.flat(0, TOWER_W, TOWER_BACK, HALF, high, Color.WHITE, HouseKit.ROOF)
	# передняя стена с проёмом входа
	var mid := PORCH_X if type == "K4" else STAIR_X + HouseKit.DOOR_OFF
	var d0 := mid - HouseKit.DOOR_W / 2
	var d1 := mid + HouseKit.DOOR_W / 2
	var v0 := HouseKit.LOW if type == "K4" else 0.0
	var v1 := 3.0 if type == "K4" else HouseKit.DOOR_H
	b.face(1, 0, d0, 0, v1, 0, color, mat)
	b.face(1, d1, flat_x, 0, v1, 0, color, mat)
	b.face(1, d0, d1, 0, v0, 0, color, mat)
	b.face(1, 0, flat_x, v1, high, 0, color, mat)
	if type != "K4":
		b.reveal(1, d0, d1, 0.0, v1, 0.2, HouseKit.CONCRETE)
		b.face(1, d0, d1, 0, v1, -0.12, HouseKit.DARK, HouseKit.FARDOOR)
		b.box(Vector3(mid, v1 + 0.25, HALF + 0.45), Vector3(1.8, 0.12, 0.9), HouseKit.CONCRETE, HouseKit.FIXED)
	if lod < 2:
		if type == "K4":
			HouseKit.entrance_mark(b, mid, 3.12, mid + 0.95, 2.4)
		else:
			HouseKit.entrance_mark(b, mid, v1 + 0.08, d1 + 0.4, 1.7)
	match type:
		"G7": # две щели 0,35 м
			for f in floors:
				var y := 2.7 + HouseKit.H * f
				for u: float in [1.1, 3.75]:
					b.face(1, u, u + 0.35, y, minf(y + 2.45, high - 0.6), 0.02, HouseKit.DARK, HouseKit.SLIT, f * 16 + 2)
		"K4":
			_lattices(b, lod)
			_porch(b)
		"D8":
			var y := 2.7
			var i := 0
			while y < high - 0.5:
				b.face(1, 0.8, 2.0, y, minf(y + 1.4, high - 0.5), 0.02,
						SUNWOOD if i % 2 else Color8(126, 146, 142), HouseKit.FIXED)
				y += 1.4
				i += 1
			if lod < 2: # решётчатый навес на крыше
				for k in 9:
					b.box(Vector3(0.2 + k * 0.6, high + 0.9, 3.15), Vector3(0.1, 0.1, 6.0), Color8(108, 108, 110), HouseKit.FIXED)
				for u: float in [0.3, 4.9]:
					for k: float in [0.6, 5.7]:
						b.box(Vector3(u, high + 0.45, k), Vector3(0.1, 0.9, 0.1), Color8(108, 108, 110), HouseKit.FIXED)
	if lod == 0:
		_vestibule(b, type, floors)


static func _lattices(b: HouseKit.Build, lod: int) -> void:
	for i in 3:
		var y := 3.9 + HouseKit.H * i
		b.face(1, 2.5, 4.6, y, y + 2.35, 0.02, HouseKit.WHITE, HouseKit.SLIT, i * 16 + 2)
		if lod == 2:
			continue
		for row in 6:
			for col in 3:
				var u := 2.6 + col * 0.66 + (0.22 if row % 2 else 0.0)
				var v := y + 0.12 + row * 0.36
				b.face(1, u, u + 0.42, v, v + 0.09, 0.03, IRON, HouseKit.FIXED)
				b.face(1, u + 0.16, u + 0.26, v + 0.09, v + 0.3, 0.03, IRON, HouseKit.FIXED)


## крыльцо 0,9 м, шесть ступеней, козырёк на голубых столбах
static func _porch(b: HouseKit.Build) -> void:
	b.box(Vector3(1.5, HouseKit.LOW / 2, HALF + 0.5), Vector3(3.0, HouseKit.LOW, 1.0), K4_PORCH, HouseKit.FIXED)
	for i in 6:
		var h := HouseKit.LOW * (6 - i) / 7.0
		b.box(Vector3(1.5, h / 2, HALF + 1.15 + 0.3 * i), Vector3(3.0, h, 0.3), K4_PORCH, HouseKit.FIXED)
	b.box(Vector3(1.7, 3.35, HALF + 0.9), Vector3(3.6, 0.15, 1.8), Color8(138, 62, 56), HouseKit.FIXED)
	for u: float in [0.06, 3.1]:
		b.box(Vector3(u, 1.65, HALF + 1.6), Vector3(0.12, 3.3, 0.12), BLUE, HouseKit.FIXED)


## стена тамбура поперёк X (x постоянен) или поперёк Z, низ стен голубой как в подъезде
static func _wall_x(b: HouseKit.Build, x: float, z0: float, z1: float, y: float, h0: float, h1: float, n: float) -> void:
	b.wall(Vector3(x, y + h0, z0), Vector3(x, y + h0, z1), Vector3(x, y + h1, z1), Vector3(x, y + h1, z0), n, [h0, h0, h1, h1])


static func _wall_z(b: HouseKit.Build, z: float, x0: float, x1: float, y: float, h0: float, h1: float, n: float) -> void:
	b.wall(Vector3(x0, y + h0, z), Vector3(x1, y + h0, z), Vector3(x1, y + h1, z), Vector3(x0, y + h1, z), 0.0, [h0, h0, h1, h1], n)


static func _vestibule(b: HouseKit.Build, type: String, floors: int) -> void:
	var g := HALF - depth(type)
	for f in floors:
		var y := HouseKit.LOW + HouseKit.H * f
		var ground := type == "K4" and f == 0
		b.flat(0, CAV0, IN0, IN1, y, HouseKit.CONCRETE, HouseKit.INSIDE)
		b.under(0, CAV0, IN0, IN1, y - 0.2, HouseKit.WHITE, HouseKit.INSIDE)
		_wall_z(b, IN0, 0, CAV0, y, 0, HouseKit.H, 1.0)
		if ground: # вход с крыльца
			var p0 := PORCH_X - HouseKit.DOOR_W / 2
			var p1 := PORCH_X + HouseKit.DOOR_W / 2
			_wall_z(b, IN1, 0, p0, y, 0, HouseKit.H, -1.0)
			_wall_z(b, IN1, p1, CAV0, y, 0, HouseKit.H, -1.0)
			_wall_z(b, IN1, p0, p1, y, 2.1, HouseKit.H, -1.0)
			_wall_x(b, 0.01, IN0, IN1, y, 0, HouseKit.H, 1.0)
		else:
			_wall_z(b, IN1, 0, CAV0, y, 0, HouseKit.H, -1.0)
			_wall_x(b, 0.01, IN0, g, y, 0, HouseKit.H, 1.0)
			_wall_x(b, 0.01, g, IN1, y, 2.2, HouseKit.H, 1.0)
		_wall_x(b, CAV0 - 0.12, LAND_END, IN1, y, 0, HouseKit.H, -1.0)
		_wall_x(b, CAV0 - 0.12, IN0, LAND_END, y, 2.2, HouseKit.H, -1.0)
		_wall_z(b, LAND_END, CAV0 - 0.12, CAV0, y, 0, 2.2, -1.0)
		# лифт: закрытая дверь
		b.face(1, 0.55, 1.75, y, y + 2.1, 0, HouseKit.METAL, HouseKit.INSIDE, 0, IN0 + 0.01)
		b.face(1, 1.14, 1.16, y, y + 2.1, 0, HouseKit.DARK, HouseKit.INSIDE, 0, IN0 + 0.02)
	b.under(0, CAV0, IN0, IN1, HouseKit.LOW + HouseKit.H * floors, HouseKit.WHITE, HouseKit.INSIDE)

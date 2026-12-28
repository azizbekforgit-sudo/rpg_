class_name HouseKit
## Типовые дома Навои кодом (план 16). P5 здесь; G7, K4, D8 (галереи и башня) в gallery_kit.gd, вызываются отсюда же.
## У G7, K4, D8 есть последний аргумент tower (где входы, см. gallery_kit.gd): у коротких домов вход один, у длинных до трёх.
## Оси дома: ноль на земле, +X вдоль дома, +Z во двор. Поворот дома в мир: HouseKit.basis(yaw, yard).
## Модель секции 17,4 x 12 м. Под длину и ширину дома её тянут масштабом из parts(); шейдер тянет все пролёты, кроме лестницы.
## INSTANCE_CUSTOM у каждой секции и торца: (цвет стен r, g, b 0..1, случайное число 0..1).

const SEC := 17.4
const WIDTH := 12.0
const SECTION := SEC ## эти два имени читает blocks.gd
const DEPTH := WIDTH
const H := 2.8
const LOW := 0.9
const PARAPET := 0.75
const BOUNDS := [-8.7, -5.5, -2.3, 0.3, 2.9, 6.1, 8.7] ## пролёты 3,2 3,2 2,6(лестница) 2,6 3,2 2,6
const STAIR_BAY := 2
const BALCONY_BAYS := [0, 1, 4]
const DOOR_OFF := -0.61 ## дверь подъезда от середины лестницы; в зеркальной секции в другую сторону
const DOOR_W := 1.1
const DOOR_H := 2.1

# номера материалов (UV2.x), те же в shaders/house.gdshader
enum { WALL, FIXED, GLASS, FRAME, ITEM, GLAZE, AC, DISH, PAINT, ROOF, IWALL, PARA, INSIDE, IDOOR, BIKE, HEATER, FARDOOR, WFRAME, BARS, LOGGIA, TILE, SUNWOOD, STRIP, PEBBLE, SHEET, CORNICE, STAIRGLASS, SLIT, SMOOTH, PLATE, DOORLAMP }
const TINTED := 32 ## прибавка к номеру стены P5: шейдер подмешивает один из 6 цветов (задача 9)

const WHITE := Color8(232, 232, 228)
const PLINTH := Color8(138, 130, 120)
const DARK := Color8(46, 46, 50)
const METAL := Color8(160, 162, 160)
const CONCRETE := Color8(150, 146, 138)
const BRICK := Color8(164, 84, 60)
const PIPE := Color8(222, 180, 40)
const RAIL_BLUE := Color8(44, 143, 184)
const WOOD := Color8(128, 88, 54)
const LED := Color8(255, 176, 84) ## тёплая линия под карнизом, как у домов плана 15

static var _material: ShaderMaterial


## один материал на все дома; night ставит City.set_night
static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = load("res://shaders/house.gdshader")
	return _material


# ---------------------------------------------------------------- расстановка

static func basis(yaw: float, yard: int) -> Basis:
	return Basis(Vector3.UP, yaw + (PI if yard < 0 else 0.0))


static func count(length: float, sections := 0) -> int:
	return sections if sections > 0 else maxi(1, roundi(length / SEC))


## где окажется точка x модели секции после растяжения в s раз (лестничный пролёт не тянется)
static func _stretch(x: float, s: float, mirrored: bool) -> float:
	var a := -0.3 if mirrored else -2.3
	var k := (SEC * s - 2.6) / (SEC - 2.6)
	var left := -SEC / 2 * s
	if x < a:
		return left + (x + SEC / 2) * k
	var start := left + (a + SEC / 2) * k
	if x < a + 2.6:
		return start + (x - a)
	return start + 2.6 + (x - a - 2.6) * k


## -> [[part, Transform3D в осях дома], ...]: секции (mid и mirror по очереди) и два торца
static func parts(type: String, length: float, width: float, sections := 0, tower := 0) -> Array:
	if type in GalleryKit.TYPES:
		return GalleryKit.parts(type, length, width, tower)
	var n := count(length, sections)
	var each := length / n
	var z := width / WIDTH
	var out := []
	for i in n:
		var at := Vector3(-length / 2 + each * (i + 0.5), 0, 0)
		out.append(["mirror" if i % 2 else "mid", Transform3D(Basis.from_scale(Vector3(each / SEC, 1, z)), at)])
	out.append(["end", Transform3D(Basis.from_scale(Vector3(1, 1, z)), Vector3(length / 2, 0, 0))])
	out.append(["end", Transform3D(Basis(Vector3.UP, PI) * Basis.from_scale(Vector3(1, 1, z)), Vector3(-length / 2, 0, 0))])
	return out


## середины лестничных клеток на земле (ноль для HouseStairs и stairs()), в осях дома
static func stair_origins(type: String, length: float, width: float, sections := 0, tower := 0) -> Array:
	if type in GalleryKit.TYPES:
		return GalleryKit.stair_origins(type, length, width, tower)
	var n := count(length, sections)
	var each := length / n
	var out := []
	for i in n:
		var x := -length / 2 + each * (i + 0.5) + _stretch(1.0 if i % 2 else -1.0, each / SEC, i % 2 == 1)
		out.append(Vector3(x, 0, width / 2 - 0.2 - HouseStairs.D / 2))
	return out


## петли дверей подъезда в осях дома: сюда ставить door(); открыть наружу = повернуть вокруг Y на -PI/2
static func doors(type: String, length: float, width: float, sections := 0, tower := 0) -> Array:
	if type in GalleryKit.TYPES:
		return GalleryKit.doors(type, length, width, tower)
	var out := []
	var at := stair_origins(type, length, width, sections)
	for i in at.size():
		var x: float = at[i].x + DOOR_OFF * (-1.0 if i % 2 else 1.0)
		out.append(Transform3D(Basis.IDENTITY, Vector3(x - DOOR_W / 2, 0, width / 2 - 0.1)))
	return out


## путь от входа way до двери на верхнем этаже у G7, K4, D8 (для проверки капсулой)
static func walk_path(type: String, floors: int, length: float, width: float, _sections := 0, tower := 0, way := 0) -> Array:
	if type in GalleryKit.TYPES:
		return GalleryKit.walk_path(type, floors, length, width, tower, way)
	if type == "N": # первый подъезд: от земли у двери по лестнице до верха
		var stair: Vector3 = stair_origins(type, length, width, _sections)[0]
		var out := [stair + Vector3(DOOR_OFF, 0, HouseStairs.D / 2 + 1.2)]
		for p: Vector3 in HouseStairs.path(floors):
			out.append(stair + p)
		return out
	return []


## коробки снаружи [[середина, размер, наклон X], ...]; лестницы и проёмы дверей свободны (внутри HouseStairs.solids)
static func solids(type: String, floors: int, length: float, width: float, sections := 0, tower := 0) -> Array:
	if type in GalleryKit.TYPES:
		return GalleryKit.solids(type, floors, length, width, tower)
	var top := LOW + H * floors + PARAPET
	var half := HouseStairs.W / 2
	var out := []
	var from := -length / 2
	var stairs_at := stair_origins(type, length, width, sections)
	for i in stairs_at.size():
		var s: Vector3 = stairs_at[i]
		out.append([Vector3((from + s.x - half) / 2, top / 2, 0), Vector3(s.x - half - from, top, width), 0.0]) # квартиры
		from = s.x + half
		var back := s.z - HouseStairs.D / 2 + width / 2
		out.append([Vector3(s.x, top / 2, -width / 2 + back / 2), Vector3(HouseStairs.W, top, back), 0.0])
		var front := width / 2 - 0.125
		var off := DOOR_OFF * (-1.0 if i % 2 else 1.0)
		var lo := off - DOOR_W / 2
		var hi := off + DOOR_W / 2
		out.append([Vector3(s.x + (-half + lo) / 2, DOOR_H / 2, front), Vector3(lo + half, DOOR_H, 0.25), 0.0])
		out.append([Vector3(s.x + (hi + half) / 2, DOOR_H / 2, front), Vector3(half - hi, DOOR_H, 0.25), 0.0])
		out.append([Vector3(s.x, (DOOR_H + top) / 2, front), Vector3(HouseStairs.W, top - DOOR_H, 0.25), 0.0])
		out.append([Vector3(s.x, LOW + H * floors + 0.1, s.z), Vector3(HouseStairs.W, 0.2, HouseStairs.D), 0.0]) # потолок
	out.append([Vector3((from + length / 2) / 2, top / 2, 0), Vector3(length / 2 - from, top, width), 0.0])
	var n := stairs_at.size()
	var each := length / n
	for i in n: # балконы первого этажа на высоте головы
		var mirrored := i % 2 == 1
		for bay: int in BALCONY_BAYS:
			var c: float = (BOUNDS[bay] + BOUNDS[bay + 1]) / 2.0 * (-1.0 if mirrored else 1.0)
			var a := _stretch(c - 1.55, each / SEC, mirrored)
			var b := _stretch(c + 1.55, each / SEC, mirrored)
			var x := -length / 2 + each * (i + 0.5) + (a + b) / 2
			out.append([Vector3(x, 1.35, width / 2 + 0.45), Vector3(b - a, 1.1, 0.9), 0.0])
	return out


# ---------------------------------------------------------------- модели

## lod: 0 всё, 1 стены и балконы, 2 коробка. part: имена из parts() (mid, mirror, end; у галерейных ещё end_r, tower, tower_l, core, gate, steps, well)
static func section(type: String, floors: int, lod: int, part: String) -> ArrayMesh:
	if type in GalleryKit.TYPES:
		return GalleryKit.section(type, floors, lod, part)
	if type == "N":
		return TowerKit.section(floors, lod, part)
	var b := Build.new()
	b.tinted = type == "P5"
	match part:
		"mid", "mirror":
			b.mirrored = part == "mirror"
			b.stretch = 1.0 if b.mirrored else 0.5
			_section(b, floors, lod)
		"end":
			_end(b, floors, lod)
		_:
			return ArrayMesh.new()
	return b.commit()


static func _section(b: Build, floors: int, lod: int) -> void:
	var roof := LOW + H * floors
	var top := roof + PARAPET
	var w := WIDTH / 2
	var x0 := -SEC / 2
	var x1 := SEC / 2
	var sc := 1.0 if b.mirrored else -1.0 # середина лестницы
	var dc := sc + DOOR_OFF * (-1.0 if b.mirrored else 1.0)
	if lod == 2:
		for side: int in [1, -1]:
			b.face(side, x0, x1, 0, top, 0, Color.WHITE, PAINT, floors + (100 if side < 0 else 0))
		b.flat(x0, x1, -w, w, top - 0.1, Color.WHITE, ROOF)
		return
	b.flat(x0, x1, -w, w, roof, Color.WHITE, ROOF)
	for side: int in [1, -1]:
		b.face(side, x0, x1, roof, top, 0, Color(0.93, 0.93, 0.9), WALL) # бортик
		b.flat(x0, x1, side * (w - 0.25), side * (w + 0.04), top, METAL, FIXED)
		b.face(-side, x0, x1, roof, top, 0, CONCRETE, FIXED, 0, -(w - 0.25))
		b.face(side, x0, x1, roof, roof + 0.1, 0.03, LED, CORNICE)
	if lod == 1:
		for side: int in [1, -1]:
			b.face(side, x0, x1, 0, LOW, 0, PLINTH, FIXED)
			b.face(side, x0, x1, LOW, roof, 0, Color.WHITE, PAINT, floors + (100 if side < 0 else 0))
		b.face(1, dc - DOOR_W / 2, dc + DOOR_W / 2, 0, DOOR_H, 0.02, DARK, FIXED)
	for bay in 6:
		var a: float = BOUNDS[bay]
		var z: float = BOUNDS[bay + 1]
		if b.mirrored:
			a = -BOUNDS[bay + 1]
			z = -BOUNDS[bay]
		var c := (a + z) / 2
		for side: int in [1, -1]:
			if lod == 0 and not (side == 1 and bay == STAIR_BAY):
				b.face(side, a, z, 0, LOW, 0, PLINTH, FIXED)
			for f in floors:
				var y := LOW + H * f
				var slot := f * 16 + bay + (8 if side < 0 else 0)
				var balcony: bool = side == 1 and bay in BALCONY_BAYS
				if balcony:
					_balcony(b, c, y, slot, lod)
				if lod == 0 and not (side == 1 and bay == STAIR_BAY):
					_window(b, side, a, z, y, c, slot, f == 0 and not balcony, not balcony)
	if lod == 0:
		_stair_front(b, floors, sc, dc)
		for side: int in [1, -1]: # газовая труба вдоль 1-го этажа
			var y := LOW + 2.55
			if side == 1:
				var left: float = -0.3 if b.mirrored else -2.3
				_pipe(b, side, x0, left, y)
				_pipe(b, side, left + 2.6, x1, y)
			else:
				_pipe(b, side, x0, x1, y)
	# козырёк над входом
	b.box(Vector3(dc, DOOR_H + 0.3, w + 0.5), Vector3(1.8, 0.12, 1.0), CONCRETE, FIXED)
	entrance_mark(b, dc, DOOR_H + 0.11, dc + (-0.83 if b.mirrored else 0.83), 1.7)
	_roof_things(b, roof, sc, lod)
	if lod == 0:
		YardKit.add(b, roof, sc, dc) # скамейка и провода (A4)


## вход видно издалека (план 18, задача 2): лампа над дверью в (u, v) и табличка с номером подъезда в (pu, pv).
## Номер рисует шейдер: blocks.gd кладёт его в целую часть INSTANCE_CUSTOM.a
static func entrance_mark(b: Build, u: float, v: float, pu: float, pv: float) -> void:
	var z := WIDTH / 2
	b.box(Vector3(u, v, z + 0.08), Vector3(0.34, 0.13, 0.14), Color8(255, 226, 168), DOORLAMP)
	var z1 := z + 0.035
	var uv := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	if b.flip: # зеркальная башня: цифра не должна отразиться
		uv = [Vector2(1, 0), Vector2(0, 0), Vector2(0, 1), Vector2(1, 1)]
	b.quad(Vector3(pu - 0.22, pv - 0.17, z1), Vector3(pu + 0.22, pv - 0.17, z1), Vector3(pu + 0.22, pv + 0.17, z1),
			Vector3(pu - 0.22, pv + 0.17, z1), Vector3(0, 0, 1), Color8(28, 62, 120), PLATE, 0, uv)


static func _pipe(b: Build, side: int, u0: float, u1: float, y: float) -> void:
	b.face(side, u0, u1, y, y + 0.08, 0.1, PIPE, FIXED)
	b.ledge(side, u0, u1, y + 0.08, 0.02, 0.1, PIPE, FIXED)


## стена пролёта на этаже с окном 1,5 x 1,5, утопленным на 0,12 м
static func _window(b: Build, side: int, a: float, z: float, y: float, c: float, slot: int, bars: bool, extras: bool) -> void:
	var u0 := c - 0.75
	var u1 := c + 0.75
	var v0 := y + 0.8
	var v1 := y + 2.3
	b.face(side, a, u0, y, y + H, 0, Color.WHITE, WALL)
	b.face(side, u1, z, y, y + H, 0, Color.WHITE, WALL)
	b.face(side, u0, u1, y, v0, 0, Color.WHITE, WALL)
	b.face(side, u0, u1, v1, y + H, 0, Color.WHITE, WALL)
	b.reveal(side, u0, u1, v0, v1, 0.12, WHITE)
	b.face(side, u0, u1, v0, v1, -0.12, Color.WHITE, GLASS, slot)
	var d := -0.1
	b.face(side, u0, u0 + 0.06, v0, v1, d, WHITE, WFRAME, slot)
	b.face(side, u1 - 0.06, u1, v0, v1, d, WHITE, WFRAME, slot)
	b.face(side, u0 + 0.06, u1 - 0.06, v0, v0 + 0.06, d, WHITE, WFRAME, slot)
	b.face(side, u0 + 0.06, u1 - 0.06, v1 - 0.06, v1, d, WHITE, WFRAME, slot)
	b.face(side, c - 0.03, c + 0.03, v0 + 0.06, v1 - 0.06, d, WHITE, WFRAME, slot) # перекладина
	b.ledge(side, u0 - 0.04, u1 + 0.04, v0, -0.12, 0.07, METAL, FIXED) # отлив
	b.face(side, u0 - 0.04, u1 + 0.04, v0 - 0.04, v0, 0.07, METAL, FIXED)
	if bars:
		for i in 6:
			var u := u0 + 0.12 + i * 0.252
			b.face(side, u, u + 0.025, v0, v1, 0.03, DARK, BARS, slot)
		for v: float in [v0 + 0.3, v1 - 0.3]:
			b.face(side, u0, u1, v, v + 0.03, 0.035, DARK, BARS, slot)
	if extras:
		b.outbox(side, c + 0.55, v0 - 0.32, 0.13, Vector3(0.72, 0.46, 0.26), WHITE, AC, slot)
		b.face(side, c + 0.36, c + 0.74, v0 - 0.45, v0 - 0.19, 0.265, DARK, AC, slot)
		for turn: int in [1, -1]: # тарелка видна с обеих сторон
			b.disc(side, c - 0.95, v1 - 0.2, 0.3, 0.3, turn, WHITE, DISH, slot)


## балкон 3,1 x 0,9: стекло, открытый или старые рамы решает шейдер по номеру
static func _balcony(b: Build, c: float, y: float, slot: int, lod: int) -> void:
	var u0 := c - 1.55
	var u1 := c + 1.55
	var w := WIDTH / 2
	var d := 0.9
	b.face(1, u0, u1, y - 0.12, y + 1.0, d, Color.WHITE, PARA, slot)
	for u: float in [u0, u1]:
		var out := -1.0 if u == u0 else 1.0
		b.side(u, w, w + d, y - 0.12, y + 1.0, out, Color.WHITE, PARA, slot)
		b.side(u, w, w + d, y + 1.0, y + 2.5, out, Color.WHITE, GLAZE, slot)
	b.face(1, u0, u1, y + 1.0, y + 2.5, d - 0.03, Color.WHITE, GLAZE, slot)
	b.flat(u0, u1, w, w + d, y + 2.55, WHITE, FRAME, slot)
	if lod != 0:
		return
	b.under(u0, u1, w, w + d, y - 0.12, CONCRETE, FIXED)
	b.flat(u0, u1, w, w + d, y + 0.02, CONCRETE, FIXED)
	b.face(1, u0, u1, y + 2.45, y + 2.55, d, WHITE, FRAME, slot)
	b.face(1, u0, u1, y + 1.0, y + 1.06, d, WHITE, FRAME, slot)
	for i in 5:
		var u := u0 + i * (3.1 - 0.06) / 4.0
		b.face(1, u, u + 0.06, y + 1.06, y + 2.45, d, WHITE, FRAME, slot)
	# бельё на открытом
	b.face(1, u0 + 0.3, u0 + 0.9, y + 1.05, y + 1.85, 0.5, Color8(190, 70, 60), ITEM, slot)
	b.face(1, u0 + 1.0, u0 + 1.9, y + 1.25, y + 1.85, 0.5, Color8(225, 225, 232), ITEM, slot)
	b.face(1, u0 + 2.1, u0 + 2.6, y + 1.0, y + 1.85, 0.5, Color8(70, 100, 160), ITEM, slot)
	b.face(1, u0 + 0.1, u1 - 0.1, y + 1.85, y + 1.87, 0.5, DARK, ITEM, slot)


## пролёт лестницы со двора: дверной проём, окна между этажами
static func _stair_front(b: Build, floors: int, sc: float, dc: float) -> void:
	var a := sc - 1.3
	var z := sc + 1.3
	var roof := LOW + H * floors
	var d0 := dc - DOOR_W / 2
	var d1 := dc + DOOR_W / 2
	b.face(1, a, d0, 0, LOW, 0, PLINTH, FIXED)
	b.face(1, d1, z, 0, LOW, 0, PLINTH, FIXED)
	b.face(1, a, d0, LOW, DOOR_H, 0, Color.WHITE, WALL)
	b.face(1, d1, z, LOW, DOOR_H, 0, Color.WHITE, WALL)
	b.reveal(1, d0, d1, 0.0, DOOR_H, 0.25, CONCRETE)
	b.face(1, d0, d1, 0, DOOR_H, -0.12, DARK, FARDOOR) # закрытая дверь вдали; вблизи шейдер убирает
	var from := DOOR_H
	for f in floors - 1:
		var v0 := LOW + H * f + 1.8
		var v1 := v0 + 1.0
		var u0 := sc - 0.65
		var u1 := sc + 0.65
		b.face(1, a, z, from, v0, 0, Color.WHITE, WALL)
		b.face(1, a, u0, v0, v1, 0, Color.WHITE, WALL)
		b.face(1, u1, z, v0, v1, 0, Color.WHITE, WALL)
		b.reveal(1, u0, u1, v0, v1, 0.12, WHITE)
		b.face(1, u0, u1, v0, v1, -0.12, Color.WHITE, STAIRGLASS, f * 16 + STAIR_BAY)
		for u: float in [u0, sc - 0.03, u1 - 0.06]:
			b.face(1, u, u + 0.06, v0, v1, -0.1, WHITE, FIXED)
		b.face(1, u0, u1, v0 + 0.47, v0 + 0.53, -0.095, WHITE, FIXED)
		from = v1
	b.face(1, a, z, from, roof, 0, Color.WHITE, WALL)


static func _roof_things(b: Build, roof: float, sc: float, lod: int) -> void:
	var m := -1.0 if b.mirrored else 1.0
	# выход на крышу с железной дверью
	var hz := WIDTH / 2 - 2.9
	b.box(Vector3(sc, roof + 0.7, hz), Vector3(1.6, 1.4, 1.35), Color8(206, 196, 172), FIXED)
	b.face(-1, sc - 0.4, sc + 0.4, roof + 0.05, roof + 1.25, 0, DARK, FIXED, 0, -(hz - 0.68))
	for x: float in [-7.0, -3.6, 4.5]:
		b.box(Vector3(x * m, roof + 0.55, -1.8), Vector3(0.5, 1.1, 0.5), BRICK, FIXED)
	if lod != 0:
		return
	for x: float in [-5.0, 6.8]:
		var at := Vector3(x * m, roof, -0.6)
		b.box(at + Vector3(0, 1.1, 0), Vector3(0.05, 2.2, 0.05), DARK, FIXED)
		for h: float in [1.8, 2.15]:
			b.box(at + Vector3(0, h, 0), Vector3(0.8, 0.04, 0.04), DARK, FIXED)
	b.box(Vector3(2.0 * m, roof + 0.75, -3.6), Vector3(1.3, 0.5, 0.5), METAL, HEATER)
	b.box(Vector3(2.0 * m, roof + 0.25, -3.1), Vector3(1.3, 0.08, 1.1), Color8(36, 52, 78), HEATER)


static func _end(b: Build, floors: int, lod: int) -> void:
	var roof := LOW + H * floors
	var top := roof + PARAPET
	var w := WIDTH / 2
	if lod == 2:
		b.side(0, -w, w, 0, top, 1, Color.WHITE, PAINT, floors + 200)
		return
	b.side(0, -w, w, 0, LOW, 1, PLINTH, FIXED)
	for f in floors:
		b.side(0, -w, w, LOW + H * f, LOW + H * (f + 1), 1, Color.WHITE, WALL)
	b.side(0, -w, w, roof, top, 1, Color(0.93, 0.93, 0.9), WALL)
	b.side(-0.25, -w, w, roof, top, -1, CONCRETE, FIXED)
	b.flat(-0.25, 0.04, -w, w, top + 0.005, METAL, FIXED)
	b.side(0.03, -w, w, roof, roof + 0.1, 1, LED, CORNICE)


## створка двери подъезда: петля в нуле, створка вдоль +X
static func door(type: String) -> ArrayMesh:
	if type == "K4": # вход с крыльца без двери
		return ArrayMesh.new()
	var b := Build.new()
	b.box(Vector3(DOOR_W / 2, DOOR_H / 2, 0), Vector3(DOOR_W - 0.02, DOOR_H - 0.02, 0.06), Color8(38, 38, 42), FIXED)
	for turn: int in [1, -1]:
		b.face(turn, DOOR_W - 0.2, DOOR_W - 0.14, 1.0, 1.18, 0, METAL, FIXED, 0, 0.035) # ручка
	b.face(1, DOOR_W - 0.34, DOOR_W - 0.24, 1.3, 1.52, 0, METAL, FIXED, 0, 0.032) # домофон
	return b.commit()


# ---------------------------------------------------------------- внутри подъезда

## один этаж (floor), вход (lobby) или верх (top) лестничной клетки. Середина клетки как у HouseStairs.
## floor и top: ноль на полу этажа, y = LOW + H * этаж (top на этаже floors-1). lobby: ноль на земле.
## В зеркальной секции отразить по X (MeshInstance3D.scale.x = -1).
## core_floor и core_top: лестница посередине длинного галерейного дома, площадка открыта на галерею.
static func stairs(type: String, part := "floor") -> ArrayMesh:
	var b := Build.new()
	var tower := type in GalleryKit.TYPES # в башне нет квартир, сбоку выход в тамбур
	match part:
		"lobby":
			_lobby(b, type != "K4")
		"core_floor", "core_top":
			_floor(b, part == "core_top", true, true)
		"top":
			_floor(b, true, tower)
		_:
			_floor(b, false, tower)
	return b.commit()


static func _floor(b: Build, last: bool, tower := false, core := false) -> void:
	var w := HouseStairs.W / 2
	var d := HouseStairs.D / 2
	var r := HouseStairs.RUN / 2
	var y := 0.0 # ноль на полу этажа
	var mid := y + H / 2
	var high := y + H
	# площадка у квартир
	b.slab(-w, w, -d, -r, y, CONCRETE)
	# стены: синий низ идёт за полом, рисунок в шейдере по UV.y
	for sx: float in [1.0, -1.0]:
		var x := sx * w
		var front := mid
		var back_ramp := y if sx > 0 else high # пол у z = -r (по кругу этажа это одно и то же)
		var from := 2.2 if tower and not core and sx < 0 else 0.0 # проём в тамбур
		b.wall(Vector3(x, y + from, -d), Vector3(x, y + from, -r), Vector3(x, high, -r), Vector3(x, high, -d), -sx, [from, from, H, H])
		b.wall(Vector3(x, y, -r), Vector3(x, y, r), Vector3(x, high, r), Vector3(x, high, -r), -sx,
				[y - back_ramp, y - front, high - front, high - back_ramp])
		b.wall(Vector3(x, y, r), Vector3(x, y, d), Vector3(x, high, d), Vector3(x, high, r), -sx,
				[y - front, y - front, high - front, high - front])
	var open := GalleryKit.OPEN_H if core else 0.0 # проём на галерею
	b.wall(Vector3(-w, y + open, -d), Vector3(w, y + open, -d), Vector3(w, high, -d), Vector3(-w, high, -d), 0.0, [open, open, H, H])
	# передняя стена с окном: от верха двери, окно 1,3 x 1,0 как снаружи
	var lo := y + (DOOR_H - LOW)
	var v0 := y + 1.8
	var v1 := y + 2.8
	var hi := high if last else high + (DOOR_H - LOW)
	if core: # внутри дома окна нет
		_front(b, -w, w, y, high, d, mid)
		if last:
			b.under(-w, w, -d, d, high, WHITE, INSIDE)
	else:
		_stair_window(b, w, d, lo, v0, v1, hi, high, mid, last)
	# четыре двери
	var dz := -d + HouseStairs.LAND / 2
	if not tower:
		_flat_door(b, Vector3(-w, y, dz), Vector3(0, 0, -1), Vector3(1, 0, 0), 0)
		_flat_door(b, Vector3(-0.56, y, -d), Vector3(1, 0, 0), Vector3(0, 0, 1), 1)
		_flat_door(b, Vector3(0.56, y, -d), Vector3(1, 0, 0), Vector3(0, 0, 1), 2)
		_flat_door(b, Vector3(w, y, dz), Vector3(0, 0, 1), Vector3(-1, 0, 0), 3)
	var fw := (HouseStairs.W - HouseStairs.RAIL) / 2.0
	var side := fw / 2.0 + HouseStairs.RAIL / 2.0
	if last:
		_rail(b, Vector3(side - fw / 2, y, -r), Vector3(side + fw / 2, y, -r))
		return
	# межэтажная площадка и два марша по 9 ступенек
	b.slab(-w, w, r, d, mid, CONCRETE)
	_flight(b, side, fw, y, mid, -r, r, 9)
	_flight(b, -side, fw, high, mid, -r, r, 9)
	_rail(b, Vector3(0.03, y, -r), Vector3(0.03, mid, r))
	_rail(b, Vector3(-0.03, mid, r), Vector3(-0.03, high, -r))


## передняя стена клетки с окном 1,3 x 1,0
static func _stair_window(b: Build, w: float, d: float, lo: float, v0: float, v1: float, hi: float, high: float, mid: float, last: bool) -> void:
	_front(b, -w, w, lo, v0, d, mid)
	_front(b, -w, -0.65, v0, minf(v1, hi), d, mid)
	_front(b, 0.65, w, v0, minf(v1, hi), d, mid)
	if last:
		_front(b, -0.65, 0.65, v0, hi, d, mid)
		b.under(-w, w, -d, d, high, WHITE, INSIDE)
	else:
		_front(b, -w, w, v1, hi, d, mid)
		b.face(-1, -0.65, 0.65, v0, v1, 0, Color8(170, 205, 235), INSIDE, 1, -(d - 0.01))
		for u: float in [-0.65, -0.03, 0.59]:
			b.face(-1, u, u + 0.06, v0, v1, 0, WHITE, INSIDE, 0, -(d - 0.02))


static func _front(b: Build, x0: float, x1: float, y0: float, y1: float, z: float, floor_y: float) -> void:
	if y1 - y0 < 0.01:
		return
	b.wall(Vector3(x0, y0, z), Vector3(x1, y0, z), Vector3(x1, y1, z), Vector3(x0, y1, z), 0.0,
			[y0 - floor_y, y0 - floor_y, y1 - floor_y, y1 - floor_y], -1.0)


## дверь квартиры: at порог, along вдоль стены, n от стены внутрь клетки
static func _flat_door(b: Build, at: Vector3, along: Vector3, n: Vector3, slot: int) -> void:
	var up := Vector3.UP
	var put := func(u0: float, u1: float, v0: float, v1: float, d: float, color: Color, mat: int) -> void:
		b.quad(at + along * u0 + up * v0 + n * d, at + along * u1 + up * v0 + n * d,
				at + along * u1 + up * v1 + n * d, at + along * u0 + up * v1 + n * d, n, color, mat, slot)
	put.call(-0.52, 0.52, 0.0, 2.12, 0.012, CONCRETE, INSIDE) # коробка
	put.call(-0.45, 0.45, 0.0, 2.05, 0.02, Color.WHITE, IDOOR)
	put.call(-0.07, 0.07, 1.68, 1.78, 0.028, WHITE, INSIDE) # номер
	put.call(0.27, 0.34, 1.0, 1.04, 0.035, METAL, INSIDE) # ручка
	put.call(0.55, 0.62, 1.35, 1.43, 0.015, DARK, INSIDE) # звонок
	b.quad(at + along * -0.35 + n * 0.08 + up * 0.006, at + along * 0.35 + n * 0.08 + up * 0.006,
			at + along * 0.35 + n * 0.45 + up * 0.006, at + along * -0.35 + n * 0.45 + up * 0.006,
			up, Color8(120, 66, 52), INSIDE, slot) # коврик


## ступеньки от (z0, y0) к (z1, y1) и гладкий низ марша
static func _flight(b: Build, x: float, width: float, y0: float, y1: float, z0: float, z1: float, steps: int) -> void:
	var a := x - width / 2
	var c := x + width / 2
	var rise := (y1 - y0) / steps
	var run := (z1 - z0) / steps
	for i in steps:
		var y := y0 + rise * (i + 0.5)
		var z := z0 + run * i
		b.quad(Vector3(a, y, z), Vector3(c, y, z), Vector3(c, y, z + run), Vector3(a, y, z + run), Vector3.UP, CONCRETE, INSIDE)
		var prev := y - rise # подступенок смотрит в сторону нижней ступеньки
		b.quad(Vector3(a, prev, z), Vector3(c, prev, z), Vector3(c, y, z), Vector3(a, y, z),
				Vector3(0, 0, -signf(rise) * signf(run)), CONCRETE.darkened(0.2), INSIDE)
	b.quad(Vector3(a, y0 - 0.2, z0), Vector3(c, y0 - 0.2, z0), Vector3(c, y1 - 0.2, z1), Vector3(a, y1 - 0.2, z1),
			Vector3.DOWN, WHITE, INSIDE)


## перила: голубые стойки, деревянный верх
static func _rail(b: Build, a: Vector3, c: Vector3) -> void:
	var across := Vector3(c.z - a.z, 0, a.x - c.x).normalized()
	var high := Vector3(0, 0.95, 0)
	var posts := 5
	for i in posts:
		var at := a.lerp(c, (i + 0.5) / posts)
		var along := (c - a).normalized() * 0.02
		for turn: float in [1.0, -1.0]:
			b.quad(at - along, at + along, at + along + high, at - along + high, across * turn, RAIL_BLUE, INSIDE)
	for turn: float in [1.0, -1.0]:
		b.quad(a + high, c + high, c + high + Vector3(0, 0.07, 0), a + high + Vector3(0, 0.07, 0), across * turn, WOOD, INSIDE)
	b.quad(a + high + Vector3(0, 0.07, 0) - across * 0.03, c + high + Vector3(0, 0.07, 0) - across * 0.03,
			c + high + Vector3(0, 0.07, 0) + across * 0.03, a + high + Vector3(0, 0.07, 0) + across * 0.03, Vector3.UP, WOOD, INSIDE)


static func _lobby(b: Build, door := true) -> void:
	var w := HouseStairs.W / 2
	var d := HouseStairs.D / 2
	var r := HouseStairs.RUN / 2
	b.quad(Vector3(-w, 0.01, -r), Vector3(w, 0.01, -r), Vector3(w, 0.01, d), Vector3(-w, 0.01, d), Vector3.UP, CONCRETE, INSIDE)
	for sx: float in [1.0, -1.0]:
		var x := sx * w
		b.wall(Vector3(x, 0, -r), Vector3(x, 0, d), Vector3(x, LOW, d), Vector3(x, LOW, -r), -sx, [0.0, 0.0, LOW, LOW])
	# под площадкой
	b.wall(Vector3(0, 0, -r), Vector3(w, 0, -r), Vector3(w, LOW, -r), Vector3(0, LOW, -r), 0.0, [0.0, 0.0, LOW, LOW])
	var lo := DOOR_OFF - DOOR_W / 2
	var hi := DOOR_OFF + DOOR_W / 2
	_front(b, -w, lo, 0.0, DOOR_H, d, 0.0)
	_front(b, hi, w, 0.0, DOOR_H, d, 0.0)
	if not door:
		_front(b, lo, hi, 0.0, DOOR_H, d, 0.0)
	var fw := (HouseStairs.W - HouseStairs.RAIL) / 2.0
	_flight(b, -(fw / 2.0 + HouseStairs.RAIL / 2.0), fw, LOW, 0.0, -r, -r + 1.8, 6)
	# почтовые ящики и щит счётчиков
	for i in 10:
		var z := 0.2 + (i % 5) * 0.27
		var y := 1.15 + (i / 5) * 0.2
		b.side(w - 0.02, z, z + 0.25, y, y + 0.18, -1, Color8(70, 100, 140), INSIDE)
	b.side(w - 0.02, 1.65, 2.3, 1.1, 1.9, -1, METAL, INSIDE)
	# велосипед у каждого третьего подъезда
	for z: float in [0.3, 1.25]:
		for turn: float in [1.0, -1.0]:
			b.ring(w - 0.28, 0.34, z, 0.32, turn, DARK, BIKE)
	for turn: float in [1.0, -1.0]:
		b.side(w - 0.28, 0.3, 1.25, 0.6, 0.66, turn, Color8(150, 40, 36), BIKE)
		b.side(w - 0.28, 0.55, 0.61, 0.34, 0.85, turn, Color8(150, 40, 36), BIKE)


# ---------------------------------------------------------------- сборщик

class Build:
	var st := SurfaceTool.new()
	var mirrored := false
	var stretch := 0.0 ## COLOR.a: 0 не тянуть, 0.5 секция mid, 1 секция mirror
	var used := false
	var tinted := false
	var flip := false ## отразить по X (башня у другого торца)

	func _init() -> void:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

	func commit() -> ArrayMesh:
		if not used:
			return ArrayMesh.new()
		st.set_material(HouseKit.material())
		return st.commit()

	func tri(p: Array, uv: Array, outward: Vector3, color: Color, mat: int, slot: int) -> void:
		if flip:
			var m := Vector3(-1, 1, 1)
			p = [p[0] * m, p[1] * m, p[2] * m]
			outward *= m
		var n: Vector3 = (p[2] - p[0]).cross(p[1] - p[0])
		var order := [0, 1, 2]
		if n.dot(outward) < 0.0: # лицевая сторона в Godot идёт по часовой
			order = [0, 2, 1]
			n = -n
		n = n.normalized()
		if tinted and (mat == HouseKit.WALL or mat == HouseKit.PAINT or mat == HouseKit.PARA):
			mat += HouseKit.TINTED
		var c := color.srgb_to_linear()
		c.a = stretch
		for i: int in order:
			st.set_color(c)
			st.set_uv(uv[i])
			st.set_uv2(Vector2(mat, slot))
			st.set_normal(n)
			st.add_vertex(p[i])
		used = true

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, color: Color, mat: int, slot := 0, uv := []) -> void:
		if uv.is_empty():
			for v: Vector3 in [a, b, c, d]:
				uv.append(Vector2(v.x if absf(n.x) < 0.5 else v.z, v.y))
		tri([a, b, c], [uv[0], uv[1], uv[2]], n, color, mat, slot)
		tri([a, c, d], [uv[0], uv[2], uv[3]], n, color, mat, slot)

	## кусок фасада: side 1 двор, -1 обратная сторона; d наружу от плоскости стены z0
	func face(side: int, u0: float, u1: float, v0: float, v1: float, d: float, color: Color, mat: int, slot := 0, z0 := WIDTH / 2) -> void:
		if u1 - u0 < 0.001 or v1 - v0 < 0.001:
			return
		var z := side * (z0 + d)
		quad(Vector3(u0, v0, z), Vector3(u1, v0, z), Vector3(u1, v1, z), Vector3(u0, v1, z), Vector3(0, 0, side), color, mat, slot)

	## откосы проёма глубиной deep
	func reveal(side: int, u0: float, u1: float, v0: float, v1: float, deep: float, color: Color) -> void:
		var z := side * WIDTH / 2
		var b := side * (WIDTH / 2 - deep)
		for u: float in [u0, u1]:
			quad(Vector3(u, v0, z), Vector3(u, v0, b), Vector3(u, v1, b), Vector3(u, v1, z),
					Vector3(1 if u == u0 else -1, 0, 0), color, FIXED)
		for v: float in [v0, v1]:
			quad(Vector3(u0, v, z), Vector3(u1, v, z), Vector3(u1, v, b), Vector3(u0, v, b),
					Vector3(0, 1 if v == v0 else -1, 0), color, FIXED)

	## горизонтальная полочка на фасаде от d0 до d1
	func ledge(side: int, u0: float, u1: float, y: float, d0: float, d1: float, color: Color, mat: int) -> void:
		flat(u0, u1, side * (WIDTH / 2 + d0), side * (WIDTH / 2 + d1), y, color, mat)

	func flat(x0: float, x1: float, z0: float, z1: float, y: float, color: Color, mat: int, slot := 0, up := 1) -> void:
		var uv := [Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)]
		quad(Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1), Vector3(0, up, 0), color, mat, slot, uv)

	func under(x0: float, x1: float, z0: float, z1: float, y: float, color: Color, mat: int) -> void:
		flat(x0, x1, z0, z1, y, color, mat, 0, -1)

	## площадка внутри: верх, низ и торец
	func slab(x0: float, x1: float, z0: float, z1: float, y: float, color: Color) -> void:
		flat(x0, x1, z0, z1, y, color, INSIDE)
		flat(x0, x1, z0, z1, y - 0.2, WHITE, INSIDE, 0, -1)
		var edge := z1 if z0 < 0 else z0
		face(1 if z0 < 0 else -1, x0, x1, y - 0.2, y, 0, color, INSIDE, 0, edge if z0 < 0 else -edge)

	## грань поперёк оси X в точке x, смотрит в сторону n
	func side(x: float, z0: float, z1: float, y0: float, y1: float, n: float, color: Color, mat: int, slot := 0) -> void:
		quad(Vector3(x, y0, z0), Vector3(x, y0, z1), Vector3(x, y1, z1), Vector3(x, y1, z0), Vector3(n, 0, 0), color, mat, slot)

	## внутренняя стена: h это высота вершин над полом (для двухцветной покраски)
	func wall(a: Vector3, b: Vector3, c: Vector3, d: Vector3, nx: float, h: Array, nz := 1.0) -> void:
		var n := Vector3(nx, 0, 0) if nx != 0.0 else Vector3(0, 0, nz)
		var uv := []
		var i := 0
		for v: Vector3 in [a, b, c, d]:
			uv.append(Vector2(v.x + v.z, h[i]))
			i += 1
		quad(a, b, c, d, n, Color.WHITE, IWALL, 0, uv)

	## коробка без дна
	func box(at: Vector3, size: Vector3, color: Color, mat: int, slot := 0) -> void:
		var a := at - size / 2
		var z := at + size / 2
		for x: float in [a.x, z.x]:
			side(x, a.z, z.z, a.y, z.y, -1.0 if x == a.x else 1.0, color, mat, slot)
		for k: float in [a.z, z.z]:
			quad(Vector3(a.x, a.y, k), Vector3(z.x, a.y, k), Vector3(z.x, z.y, k), Vector3(a.x, z.y, k),
					Vector3(0, 0, -1 if k == a.z else 1), color, mat, slot)
		flat(a.x, z.x, a.z, z.z, z.y, color, mat, slot)

	## коробка на фасаде: d расстояние её середины от стены
	func outbox(s: int, u: float, v: float, d: float, size: Vector3, color: Color, mat: int, slot: int) -> void:
		box(Vector3(u, v, s * (WIDTH / 2 + d)), size, color, mat, slot)

	## восьмиугольник на фасаде (тарелка), turn: с какой стороны виден
	func disc(s: int, u: float, v: float, d: float, r: float, turn: int, color: Color, mat: int, slot: int) -> void:
		var z := s * (WIDTH / 2 + d)
		var c := Vector3(u, v, z)
		for i in 6:
			var p := c + Vector3(cos(TAU * i / 6), sin(TAU * i / 6), 0) * r
			var q := c + Vector3(cos(TAU * (i + 1) / 6), sin(TAU * (i + 1) / 6), 0) * r
			tri([c, p, q], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], Vector3(0, 0, s * turn), color, mat, slot)

	## колесо в плоскости x
	func ring(x: float, y: float, z: float, r: float, turn: float, color: Color, mat: int) -> void:
		for i in 8:
			var a := Vector3(0, sin(TAU * i / 8), cos(TAU * i / 8))
			var b := Vector3(0, sin(TAU * (i + 1) / 8), cos(TAU * (i + 1) / 8))
			var c := Vector3(x, y, z)
			quad(c + a * r, c + b * r, c + b * (r - 0.05), c + a * (r - 0.05), Vector3(turn, 0, 0), color, mat)

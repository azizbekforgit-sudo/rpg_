class_name SchoolKit
## Школы (тип S) кодом, план 16, задачи 18 и 19. Материал и сборщик те же, что у домов (HouseKit).
## Оси дома: ноль на земле в середине, +X вдоль дома, +Z во двор (там вход, посередине).
## Внутри: коридор вдоль двора, за ним кабинеты по всей длине (floor_rooms), у каждого своя дверь и номер;
## на 1-м этаже гардероб, столовая, учительская и директор. У каждого торца лестница HouseStairs
## (развёрнута на PI, чтобы этажная площадка выходила в коридор). Мебель ставит SchoolFurniture по rooms() и lobby_spot().
## front (не NAN): главная вывеска на стороне -Z, под ней вторая дверь в этом X и проход шириной 2P в коридор.
## Число считает tools/port/blocks.py. От 900 до 1100: дворовой двери нет, дверь под вывеской в X = front - 1000.
## 2000: дверей нет совсем (в корпус входят через соседний). Разбирают yard_door() и sign_x().

const H := 3.3
const LOW := HouseStairs.LOW
const PARAPET := 0.75
const CEIL := 3.1 ## потолок над полом этажа
const OUT := 0.25 ## толщина наружной стены
const T := 0.15 ## толщина перегородки
const ROOM_X := 9.0 ## обычная ширина кабинета, длина делится на кабинеты примерно такой ширины
const ROOM_Z := 6.0 ## наибольшая глубина
const ROOM_MIN := 2.8 ## уже кабинет не делим
const DOOR_AT := 1.1 ## середина двери кабинета от его левой стены (стена +Z, ширина 1,0)
const CORRIDOR := 2.2 ## наименьшая ширина коридора
const BAY := 3.0 ## шаг окон
const PORCH := 0.8 ## площадка крыльца
const RAMP := 1.6 ## спуск с крыльца
const PASS := 1.0 ## половина ширины прохода от двери под вывеской

const FLOOR := Color8(128, 124, 116)
const CLASS_FLOOR := Color8(150, 112, 76)
const SKY := Color8(170, 205, 235)
const SCHOOL_DOOR := Color8(112, 72, 46)
const TILE := Color8(170, 168, 158)
const PLATE := Color8(36, 70, 120) ## табличка класса
const PLATE_OWN := Color8(150, 46, 42) ## табличка столовой, гардероба, учительской и директора

enum { CLASS, CANTEEN, CLOAK, TEACHERS, DIRECTOR }
const SEGMENTS := [0x3F, 0x06, 0x5B, 0x4F, 0x66, 0x6D, 0x7D, 0x07, 0x7F, 0x6F] ## цифры 0..9 семью полосками


static func material() -> ShaderMaterial:
	return HouseKit.material()


## есть ли дверь со двора
static func yard_door(front: float) -> bool:
	return is_nan(front) or front < 500.0


## X двери под вывеской или NAN, если её нет
static func sign_x(front: float) -> float:
	if yard_door(front):
		return front
	return NAN if front > 1500.0 else front - 1000.0


static func floor_y(f: int) -> float:
	return LOW + H * f


## размеры внутри: общие для моделей, столкновений, пути и мебели
static func layout(length: float, width: float) -> Dictionary:
	var x_in := length / 2 - OUT
	var zf := width / 2 - OUT # внутренняя грань дворовой стены
	var zc := zf - clampf(width - 2 * OUT - T - ROOM_Z, CORRIDOR, 3.0) # грань задней стены коридора
	var side := x_in - HouseStairs.W # стена лестничной клетки со стороны клетки
	var xa := -side + 0.2
	var back := -width / 2 + OUT
	return {x_in = x_in, zf = zf, zc = zc, side = side, xa = xa, xb = -xa, deep = minf(ROOM_Z, zc - T - back),
		cell_z = zf - HouseStairs.D / 2, back = back}


## кабинеты этажа f слева направо: [x0, x1, вид]. На 1-м этаже проход от двери под вывеской свободен
static func floor_rooms(l: Dictionary, f: int, front: float) -> Array:
	front = sign_x(front)
	var spans := [[l.xa, l.xb]]
	if f == 0 and not is_nan(front):
		spans = [[l.xa, front - PASS - T], [front + PASS + T, l.xb]]
	var out := []
	for s: Array in spans:
		var span: float = s[1] - s[0]
		if span < ROOM_MIN:
			continue
		var n := maxi(1, roundi(span / ROOM_X))
		var w := (span - (n - 1) * T) / n
		for i in n:
			var x0: float = s[0] + i * (w + T)
			out.append([x0, x0 + w, CLASS])
	if f > 0 or out.is_empty():
		return out
	while out.size() < 4: # короткая школа: делим самый широкий
		var i := _widest(out, CLASS)
		var r: Array = out[i]
		var half: float = (r[1] - r[0] - T) / 2
		if half < ROOM_MIN:
			break
		out[i] = [r[0], r[0] + half, CLASS]
		out.insert(i + 1, [r[0] + half + T, r[1], CLASS])
	out[_widest(out, CLASS)][2] = CANTEEN
	for kind: int in [CLOAK, TEACHERS]: # ближе ко входу со двора
		var best := -1
		var near := INF
		for i in out.size():
			var d := absf((out[i][0] + out[i][1]) / 2)
			if out[i][2] == CLASS and d < near:
				near = d
				best = i
		if best >= 0:
			out[best][2] = kind
	for r: Array in out:
		if r[2] == CLASS:
			r[2] = DIRECTOR
			break
	return out


static func _widest(list: Array, kind: int) -> int:
	var best := 0
	var w := -1.0
	for i in list.size():
		if list[i][2] == kind and list[i][1] - list[i][0] > w:
			w = list[i][1] - list[i][0]
			best = i
	return best


## кабинеты этажа f для мебели (y = 0, этаж даёт floor_y): ноль в середине пола, +X от доски, +Z к коридору.
## Масштаб базиса несёт размер и вид: x ширина / ROOM_X, y 1 + вид, z глубина / ROOM_Z
static func rooms(_type: String, length: float, width: float, _sections := 0, front := NAN, f := 1) -> Array:
	var l := layout(length, width)
	var deep: float = l.deep
	var out := []
	for r: Array in floor_rooms(l, f, front):
		var size := Vector3((r[1] - r[0]) / ROOM_X, 1.0 + r[2], deep / ROOM_Z)
		out.append(Transform3D(Basis.from_scale(size), Vector3((r[0] + r[1]) / 2, 0, l.zc - T - deep / 2)))
	return out


## стенд на 1-м этаже: ноль на полу (y = 0, этаж даёт floor_y(0)) у задней стены коридора, +Z в коридор.
## Сам стенд в 1,8 м правее нуля, на стене самого широкого кабинета мимо его двери
static func lobby_spot(_type: String, length: float, width: float, _sections := 0, front := NAN) -> Transform3D:
	var l := layout(length, width)
	var list := floor_rooms(l, 0, front)
	var x := 0.0
	if not list.is_empty():
		var r: Array = list[_widest(list, CANTEEN)]
		x = (r[0] + DOOR_AT + 0.6 + r[1]) / 2 - 1.8
	return Transform3D(Basis.IDENTITY, Vector3(x, 0, l.zc))


# ---------------------------------------------------------------- расстановка (как у HouseKit)

static func parts(_type: String, length: float, width: float, _sections := 0, front := NAN) -> Array:
	var part := "s_%.2f_%.2f" % [length, width] # у каждой школы своя модель
	if not is_nan(front):
		part += "_%.2f" % front
	return [[part, Transform3D.IDENTITY]]


## середины лестничных клеток на земле
static func stair_origins(_type: String, length: float, width: float, _sections := 0) -> Array:
	var l := layout(length, width)
	var x: float = l.x_in - HouseStairs.W / 2
	return [Vector3(-x, 0, l.cell_z), Vector3(x, 0, l.cell_z)]


## петли входных дверей: посередине двора (если есть) и, если есть дверь под вывеской, (развёрнута, открывается наружу);
## размеры проёма как у HouseKit, порог на floor_y(0)
static func doors(_type: String, _length: float, width: float, _sections := 0, front := NAN) -> Array:
	var out := []
	if yard_door(front):
		out.append(Transform3D(Basis.IDENTITY, Vector3(-HouseKit.DOOR_W / 2, LOW, width / 2 - 0.1)))
	front = sign_x(front)
	if not is_nan(front):
		out.append(Transform3D(Basis(Vector3.UP, PI), Vector3(front + HouseKit.DOOR_W / 2, LOW, -width / 2 + 0.1)))
	return out


static func door(_type: String) -> ArrayMesh:
	var b := HouseKit.Build.new()
	var w := HouseKit.DOOR_W
	var h := HouseKit.DOOR_H
	b.box(Vector3(w / 2, h / 2, 0), Vector3(w - 0.02, h - 0.02, 0.06), SCHOOL_DOOR, HouseKit.FIXED)
	for turn: int in [1, -1]:
		b.face(turn, w - 0.2, w - 0.14, 1.0, 1.18, 0, HouseKit.METAL, HouseKit.FIXED, 0, 0.035)
		b.face(turn, 0.15, w - 0.25, 1.25, 1.85, 0, SKY, HouseKit.FIXED, 0, 0.032)
	return b.commit()


# ---------------------------------------------------------------- столкновения

static func _box(out: Array, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> void:
	if x1 - x0 > 0.01 and y1 - y0 > 0.01 and z1 - z0 > 0.01:
		out.append([Vector3((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), Vector3(x1 - x0, y1 - y0, z1 - z0), 0.0])


## все столкновения: стены, крыша, крыльцо, перегородки, перекрытия и лестницы. Проёмы входов свободны
static func solids(_type: String, floors: int, length: float, width: float, _sections := 0, front := NAN) -> Array:
	var roof := floor_y(floors)
	var top := roof + PARAPET
	var x := length / 2
	var z := width / 2
	var d := HouseKit.DOOR_W / 2
	var out := []
	var yard := yard_door(front)
	front = sign_x(front)
	if is_nan(front):
		_box(out, -x, x, 0, top, -z, -z + OUT)
	else:
		_box(out, -x, front - d, 0, top, -z, -z + OUT)
		_box(out, front + d, x, 0, top, -z, -z + OUT)
		_box(out, front - d, front + d, LOW + HouseKit.DOOR_H, top, -z, -z + OUT)
		_box(out, front - d, front + d, 0, LOW, -z, -z + OUT) # порог
		_box(out, front - 1.3, front + 1.3, 0, LOW, -z - PORCH, -z)
		out.append(HouseStairs._ramp(Vector3(front, LOW, -z - PORCH), Vector3(front, 0, -z - PORCH - RAMP), 2.6))
	_box(out, -x, -x + OUT, 0, top, -z + OUT, z - OUT)
	_box(out, x - OUT, x, 0, top, -z + OUT, z - OUT)
	if yard:
		_box(out, -x, -d, 0, top, z - OUT, z)
		_box(out, d, x, 0, top, z - OUT, z)
		_box(out, -d, d, LOW + HouseKit.DOOR_H, top, z - OUT, z)
	else:
		_box(out, -x, x, 0, top, z - OUT, z)
	_box(out, -x + OUT, x - OUT, 0, LOW, -z + OUT, z - OUT) # пол 1-го этажа
	_box(out, -x + OUT, x - OUT, roof - 0.2, roof, -z + OUT, z - OUT)
	if yard:
		_box(out, -d, d, 0, LOW, z - OUT, z) # порог
		_box(out, -1.3, 1.3, 0, LOW, z, z + PORCH)
		out.append(HouseStairs._ramp(Vector3(0, LOW, z + PORCH), Vector3(0, 0, z + PORCH + RAMP), 2.6))
	out.append_array(_inner(floors, length, width, front))
	return out


## внутри: перегородки, перекрытия, лестницы
static func _inner(floors: int, length: float, width: float, front: float) -> Array:
	var l := layout(length, width)
	var side: float = l.side
	var zf: float = l.zf
	var zc: float = l.zc
	var open := zf - HouseStairs.LAND # проём из клетки в коридор
	var cell_back := zf - HouseStairs.D
	var out := []
	for sx: float in [-1.0, 1.0]:
		var a := minf(sx * side, sx * (side - 0.2))
		var c := maxf(sx * side, sx * (side - 0.2))
		_box(out, a, c, LOW, floor_y(floors), l.back, open)
		for f in floors:
			_box(out, a, c, floor_y(f) + 2.2, floor_y(f) + H, open, zf)
		_box(out, minf(sx * side, sx * l.x_in), maxf(sx * side, sx * l.x_in), LOW, floor_y(floors), l.back, cell_back)
		var at := Vector3(sx * (l.x_in - HouseStairs.W / 2), 0, l.cell_z)
		for s: Array in HouseStairs.solids(floors, H, false):
			var p: Vector3 = s[0]
			out.append([at + Vector3(-p.x, p.y, -p.z), s[1], -s[2]])
	var zb: float = zc - T - l.deep # задняя грань кабинетов
	for f in floors:
		var y := floor_y(f)
		if f > 0:
			_box(out, -side, side, y - 0.2, y, zc - T, zf)
			_box(out, l.xa, l.xb, y - 0.2, y, zb, zc - T)
		var from: float = l.xa
		for h: Array in _holes(l, f, front):
			_box(out, from, h[0], y, y + CEIL, zc - T, zc)
			_box(out, h[0], h[1], y + h[2], y + CEIL, zc - T, zc)
			from = h[1]
		for r: Array in floor_rooms(l, f, front):
			_box(out, r[0] - T, r[0], y, y + CEIL, zb, zc - T)
			_box(out, r[1], r[1] + T, y, y + CEIL, zb, zc - T)
			_box(out, r[0], r[1], y, y + CEIL, zb - T, zb)
		_box(out, from, l.xb, y, y + CEIL, zc - T, zc)
	if not is_nan(front): # боковые стены прохода
		for x0: float in [front - PASS - T, front + PASS]:
			_box(out, x0, x0 + T, LOW, LOW + CEIL, l.back, zc - T)
	return out


## проёмы в задней стене коридора этажа f слева направо: [x0, x1, высота]
static func _holes(l: Dictionary, f: int, front: float) -> Array:
	var out := []
	for r: Array in floor_rooms(l, f, front):
		var mid: float = r[0] + DOOR_AT
		out.append([mid - 0.5, mid + 0.5, 2.1])
	if f == 0 and not is_nan(front):
		out.append([front - PASS, front + PASS, 2.6])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return out


## путь капсулы: по крыльцу (со двора, а с front от двери под вывеской), по левой лестнице наверх, в кабинет
static func walk_path(_type: String, floors: int, length: float, width: float, _sections := 0, front := NAN) -> Array:
	var l := layout(length, width)
	var z := width / 2
	var sx: float = -(l.x_in - HouseStairs.W / 2)
	var row: float = l.zf - 0.72
	var yard := yard_door(front)
	front = sign_x(front)
	var at := 0.0 if is_nan(front) else front
	var side := 1.0 if is_nan(front) and yard else -1.0
	var out := [Vector3(at, 0, side * (z + PORCH + RAMP + 0.6)), Vector3(at, LOW, side * (z + PORCH / 2)), Vector3(at, LOW, row),
		Vector3(l.xa + 0.5, LOW, row), Vector3(sx, LOW, row)]
	for p: Vector3 in HouseStairs.path(floors, H).slice(2):
		out.append(Vector3(sx - p.x, p.y, l.cell_z - p.z))
	var top := floor_y(floors - 1)
	out.append(Vector3(l.xa + 0.5, top, row))
	var list := floor_rooms(l, floors - 1, front)
	if not list.is_empty():
		var door_x: float = list[0][0] + DOOR_AT
		out += [Vector3(door_x, top, l.zc + 0.5), Vector3(door_x, top, l.zc - T - 0.8)]
	return out


# ---------------------------------------------------------------- модели снаружи

## lod: 0 окна с рамами, 1 окна плоские, 2 полосы окон
static func section(_type: String, floors: int, lod: int, part: String) -> ArrayMesh:
	var p := part.split("_")
	if p.size() < 3:
		return ArrayMesh.new()
	var length := p[1].to_float()
	var width := p[2].to_float()
	var b := HouseKit.Build.new()
	var roof := floor_y(floors)
	var top := roof + PARAPET
	var x := length / 2
	var z := width / 2
	var n := maxi(1, roundi(length / BAY))
	if n % 2 == 0: # нечётное число: середина пролёта там, где вход
		n += 1 if length / n > BAY else -1
	n = maxi(1, n)
	var bay := length / n
	var half := minf(0.9, bay / 2 - 0.3)
	var d := HouseKit.DOOR_W / 2
	var sill := LOW + HouseKit.DOOR_H
	var front := p[3].to_float() if p.size() > 3 else NAN
	var at := {} ## сторона -> X двери на ней
	if yard_door(front):
		at[1] = 0.0
	front = sign_x(front)
	if not is_nan(front):
		at[-1] = front
	for s: int in [1, -1]:
		var door_x: float = at.get(s, INF) ## пролёты, задетые дверью, на 1-м этаже без окна
		if lod == 0:
			_front(b, s, -x, x, 0, LOW, z, 0, HouseKit.PLINTH, HouseKit.FIXED)
			for i in n:
				var a := -x + bay * i
				var c := a + bay / 2
				for f in floors:
					var y := floor_y(f)
					if f == 0 and a < door_x + d and a + bay > door_x - d:
						_wall(b, s, a, minf(door_x - d, a + bay), y, y + H, z)
						_wall(b, s, maxf(door_x + d, a), a + bay, y, y + H, z)
						_wall(b, s, maxf(a, door_x - d), minf(a + bay, door_x + d), sill, y + H, z)
					else:
						_window(b, s, a, a + bay, y, c, half, z, f * 64 + i + (32 if s < 0 else 0))
			_wall(b, s, -x, x, roof, top, z)
		else:
			_front(b, s, -x, x, 0, LOW, z, 0, HouseKit.PLINTH, HouseKit.FIXED)
			if at.has(s):
				_wall(b, s, -x, at[s] - d, LOW, sill, z)
				_wall(b, s, at[s] + d, x, LOW, sill, z)
				_wall(b, s, -x, x, sill, top, z)
				_front(b, s, at[s] - d, at[s] + d, 0, sill, z, -0.12, HouseKit.DARK, HouseKit.FARDOOR)
			else:
				_wall(b, s, -x, x, LOW, top, z)
			for f in floors:
				var y := floor_y(f)
				if lod == 2:
					_front(b, s, -x + 0.6, x - 0.6, y + 1.0, y + 2.6, z, 0.02, Color.WHITE, HouseKit.GLASS, f + (8 if s < 0 else 0))
					continue
				for i in n:
					var c := -x + bay * (i + 0.5)
					if f == 0 and c - half < door_x + d and c + half > door_x - d:
						continue
					_front(b, s, c - half, c + half, y + 0.9, y + 2.7, z, 0.02, Color.WHITE, HouseKit.GLASS, f * 64 + i + (32 if s < 0 else 0))
		# бортик изнутри
		_front(b, -s, -x, x, roof, top, z, -(2 * z - 0.25), HouseKit.CONCRETE, HouseKit.FIXED)
		b.flat(-x, x, s * (z - 0.25), s * (z + 0.04), top, HouseKit.METAL, HouseKit.FIXED)
	for s: float in [1.0, -1.0]:
		_end_wall(b, s * x, z, 0, LOW, s, HouseKit.PLINTH, HouseKit.FIXED)
		_end_wall(b, s * x, z, LOW, top, s, Color.WHITE, HouseKit.WALL)
		_end_wall(b, s * (x - 0.25), z, roof, top, -s, HouseKit.CONCRETE, HouseKit.FIXED)
		b.flat(s * (x - 0.25), s * (x + 0.04), -z, z, top + 0.005, HouseKit.METAL, HouseKit.FIXED)
	b.flat(-x, x, -z, z, roof, Color.WHITE, HouseKit.ROOF)
	# козырёк и крыльцо
	for s: int in at:
		var dx: float = at[s]
		b.box(Vector3(dx, sill + 0.35, s * (z + 0.8)), Vector3(3.0, 0.14, 1.6), HouseKit.CONCRETE, HouseKit.FIXED)
		if lod < 2:
			b.box(Vector3(dx, LOW / 2, s * (z + PORCH / 2)), Vector3(2.6, LOW, PORCH), HouseKit.CONCRETE, HouseKit.FIXED)
			for i in 5:
				var h := LOW * (5 - i) / 6.0
				b.box(Vector3(dx, h / 2, s * (z + PORCH + RAMP * (i + 0.5) / 5)), Vector3(2.6, h, RAMP / 5), HouseKit.CONCRETE, HouseKit.FIXED)
	if lod < 2:
		for s: float in [1.0, -1.0]: # выходы на крышу над лестницами и трубы
			b.box(Vector3(s * (x - 1.5), roof + 0.7, z - 3.0), Vector3(1.6, 1.4, 1.35), Color8(206, 196, 172), HouseKit.FIXED)
			b.box(Vector3(s * x * 0.4, roof + 0.55, -z + 2.0), Vector3(0.5, 1.1, 0.5), HouseKit.BRICK, HouseKit.FIXED)
	return b.commit()


## кусок фасада шириной дома width (z = половина ширины), d наружу от стены
static func _front(b: HouseKit.Build, s: int, x0: float, x1: float, y0: float, y1: float, z: float, d: float, color: Color, mat: int, slot := 0) -> void:
	b.face(s, x0, x1, y0, y1, d, color, mat, slot, z)


## крашеная стена цвета дома без панельных швов: UV в точке, где шейдер швов не рисует
static func _wall(b: HouseKit.Build, s: int, x0: float, x1: float, y0: float, y1: float, z: float) -> void:
	if x1 - x0 < 0.001 or y1 - y0 < 0.001:
		return
	var at := s * z
	var uv := [Vector2(0, 2.3), Vector2(0, 2.3), Vector2(0, 2.3), Vector2(0, 2.3)]
	b.quad(Vector3(x0, y0, at), Vector3(x1, y0, at), Vector3(x1, y1, at), Vector3(x0, y1, at), Vector3(0, 0, s), Color.WHITE, HouseKit.WALL, 0, uv)


static func _end_wall(b: HouseKit.Build, x: float, z: float, y0: float, y1: float, n: float, color: Color, mat: int) -> void:
	var uv := [Vector2(0, 2.3), Vector2(0, 2.3), Vector2(0, 2.3), Vector2(0, 2.3)]
	b.quad(Vector3(x, y0, -z), Vector3(x, y0, z), Vector3(x, y1, z), Vector3(x, y1, -z), Vector3(n, 0, 0), color, mat, 0, uv)


## пролёт этажа с окном, утопленным на 0,12 м: рама, две перекладины, отлив
static func _window(b: HouseKit.Build, s: int, a: float, e: float, y: float, c: float, half: float, z: float, slot: int) -> void:
	var u0 := c - half
	var u1 := c + half
	var v0 := y + 0.9
	var v1 := y + 2.7
	_wall(b, s, a, u0, y, y + H, z)
	_wall(b, s, u1, e, y, y + H, z)
	_wall(b, s, u0, u1, y, v0, z)
	_wall(b, s, u0, u1, v1, y + H, z)
	var out := s * z
	var inn := s * (z - 0.12)
	for u: float in [u0, u1]:
		b.quad(Vector3(u, v0, out), Vector3(u, v0, inn), Vector3(u, v1, inn), Vector3(u, v1, out),
				Vector3(1 if u == u0 else -1, 0, 0), HouseKit.WHITE, HouseKit.FIXED)
	for v: float in [v0, v1]:
		b.quad(Vector3(u0, v, out), Vector3(u1, v, out), Vector3(u1, v, inn), Vector3(u0, v, inn),
				Vector3(0, 1 if v == v0 else -1, 0), HouseKit.WHITE, HouseKit.FIXED)
	_front(b, s, u0, u1, v0, v1, z, -0.12, Color.WHITE, HouseKit.GLASS, slot)
	for u: float in [u0, c - 0.03, u1 - 0.06]:
		_front(b, s, u, u + 0.06, v0, v1, z, -0.1, HouseKit.WHITE, HouseKit.FIXED)
	for v: float in [v0, v0 + 1.25, v1 - 0.06]:
		_front(b, s, u0 + 0.06, u1 - 0.06, v, v + 0.06, z, -0.095, HouseKit.WHITE, HouseKit.FIXED)
	_front(b, s, u0 - 0.05, u1 + 0.05, v0 - 0.05, v0, z, 0.06, HouseKit.METAL, HouseKit.FIXED)


# ---------------------------------------------------------------- модели внутри

## лестничная клетка одного этажа, ноль на полу этажа, не развёрнута (как HouseStairs): floor или top
static func stairs(_type: String, part := "floor") -> ArrayMesh:
	var b := HouseKit.Build.new()
	var w := HouseStairs.W / 2
	var d := HouseStairs.D / 2
	var r := HouseStairs.RUN / 2
	var fw := (HouseStairs.W - HouseStairs.RAIL) / 2.0
	var side := fw / 2.0 + HouseStairs.RAIL / 2.0
	b.slab(-w, w, -d, -r, 0.0, HouseKit.CONCRETE)
	if part == "top":
		HouseKit._rail(b, Vector3(side - fw / 2, 0, -r), Vector3(side + fw / 2, 0, -r))
		return b.commit()
	b.slab(-w, w, r, d, H / 2, HouseKit.CONCRETE)
	HouseKit._flight(b, side, fw, 0.0, H / 2, -r, r, 10)
	HouseKit._flight(b, -side, fw, H, H / 2, -r, r, 10)
	HouseKit._rail(b, Vector3(0.03, 0, -r), Vector3(0.03, H / 2, r))
	HouseKit._rail(b, Vector3(-0.03, H / 2, r), Vector3(-0.03, H, -r))
	return b.commit()


## всё внутри одного этажа f в осях дома (высота уже в меше): коридор, стены, кабинеты, марши от этого этажа вверх
static func interior(type: String, f: int, floors: int, length: float, width: float, _sections := 0, front := NAN) -> ArrayMesh:
	var mesh := _storey(type, f, floors, length, width, front)
	var up := HouseKit.Build.new()
	up.st.append_from(mesh, 0, Transform3D(Basis.IDENTITY, Vector3(0, floor_y(f), 0)))
	up.used = true
	return up.commit()


# этаж с полом в y = 0
static func _storey(type: String, f: int, floors: int, length: float, width: float, front: float) -> ArrayMesh:
	var l := layout(length, width)
	var b := HouseKit.Build.new()
	var side: float = l.side
	var zf: float = l.zf
	var zc: float = l.zc
	var x_in: float = l.x_in
	var last := f == floors - 1
	var up := CEIL if last else H
	var open := zf - HouseStairs.LAND
	var cell_back := zf - HouseStairs.D
	# коридор: пол, потолок, дворовая стена с окнами
	b.flat(-side, side, zc, zf, 0.005, FLOOR, HouseKit.INSIDE)
	b.under(l.xa, l.xb, zc, zf, CEIL, HouseKit.WHITE, HouseKit.INSIDE)
	var d := HouseKit.DOOR_W / 2
	var yard := yard_door(front)
	front = sign_x(front)
	if f == 0 and yard:
		_paint(b, Vector2(l.xa, zf), Vector2(-d, zf), 0, CEIL, Vector3(0, 0, -1))
		_paint(b, Vector2(d, zf), Vector2(l.xb, zf), 0, CEIL, Vector3(0, 0, -1))
		_paint(b, Vector2(-d, zf), Vector2(d, zf), HouseKit.DOOR_H, CEIL, Vector3(0, 0, -1))
	else:
		_paint(b, Vector2(l.xa, zf), Vector2(l.xb, zf), 0, CEIL, Vector3(0, 0, -1))
	var x: float = l.xa + 1.6
	while x < l.xb - 1.4:
		if f > 0 or not yard or absf(x) > 1.8:
			_pane(b, x, zf - 0.01, -1.0)
		x += BAY
	# задняя стена коридора: проёмы кабинетов и закрытые двери
	var from: float = l.xa
	for h: Array in _holes(l, f, front):
		for z: Array in [[zc, 1.0], [zc - T, -1.0]]:
			_paint(b, Vector2(from, z[0]), Vector2(h[0], z[0]), 0, CEIL, Vector3(0, 0, z[1]))
			_paint(b, Vector2(h[0], z[0]), Vector2(h[1], z[0]), h[2], CEIL, Vector3(0, 0, z[1]))
		for i in 2:
			b.side(h[i], zc - T, zc, 0, h[2], 1.0 if i == 0 else -1.0, HouseKit.WHITE, HouseKit.INSIDE)
		from = h[1]
	_paint(b, Vector2(from, zc), Vector2(l.xb, zc), 0, CEIL, Vector3(0, 0, 1))
	if f == 0 and not is_nan(front): # проход от двери под вывеской
		var z_in: float = l.back
		var dw := HouseKit.DOOR_W / 2
		b.flat(front - PASS, front + PASS, z_in, zc, 0.005, FLOOR, HouseKit.INSIDE)
		b.under(front - PASS, front + PASS, z_in, zc - T, CEIL, HouseKit.WHITE, HouseKit.INSIDE)
		for s: float in [-1.0, 1.0]:
			_paint(b, Vector2(front + s * PASS, z_in), Vector2(front + s * PASS, zc - T), 0, CEIL, Vector3(-s, 0, 0))
			_paint(b, Vector2(front + s * dw, z_in), Vector2(front + s * PASS, z_in), 0, CEIL, Vector3(0, 0, 1))
		_paint(b, Vector2(front - dw, z_in), Vector2(front + dw, z_in), HouseKit.DOOR_H, CEIL, Vector3(0, 0, 1))
	# кабинеты
	var list := floor_rooms(l, f, front)
	var z1: float = zc - T
	var z0: float = z1 - l.deep
	for i in list.size():
		var x0: float = list[i][0]
		var x1: float = list[i][1]
		var kind: int = list[i][2]
		b.flat(x0, x1, z0, z1, 0.005, TILE if kind == CANTEEN or kind == CLOAK else CLASS_FLOOR, HouseKit.INSIDE)
		b.under(x0, x1, z0, z1, CEIL, HouseKit.WHITE, HouseKit.INSIDE)
		_paint(b, Vector2(x0, z0), Vector2(x1, z0), 0, CEIL, Vector3(0, 0, 1))
		_paint(b, Vector2(x0, z0), Vector2(x0, z1), 0, CEIL, Vector3(1, 0, 0))
		_paint(b, Vector2(x1, z0), Vector2(x1, z1), 0, CEIL, Vector3(-1, 0, 0))
		var panes := maxi(1, int((x1 - x0) / 2.7))
		for k in panes:
			_pane(b, x0 + (x1 - x0) / panes * (k + 0.5), z0 + 0.01, 1.0)
		_room_door(b, x0 + DOOR_AT, zc, (f + 1) * 100 + i + 1, PLATE if kind == CLASS else PLATE_OWN)
	# лестничные клетки
	var cell := stairs(type, "top" if last else "floor")
	for sx: float in [-1.0, 1.0]:
		var inward := Vector3(-sx, 0, 0)
		_paint(b, Vector2(sx * x_in, cell_back), Vector2(sx * x_in, zf), 0, up, inward)
		_paint(b, Vector2(sx * side, zf), Vector2(sx * x_in, zf), 0, up, Vector3(0, 0, -1))
		_paint(b, Vector2(sx * side, cell_back), Vector2(sx * x_in, cell_back), 0, up, Vector3(0, 0, 1))
		# стена между клеткой и коридором с проёмом, обе грани
		for face: Array in [[sx * side, Vector3(sx, 0, 0)], [sx * (side - 0.2), inward]]:
			_paint(b, Vector2(face[0], cell_back), Vector2(face[0], open), 0, up, face[1])
			_paint(b, Vector2(face[0], open), Vector2(face[0], zf), 2.2, up, face[1])
		var at := Vector3(sx * (x_in - HouseStairs.W / 2), 0, l.cell_z)
		if cell.get_surface_count() > 0:
			b.st.append_from(cell, 0, Transform3D(Basis(Vector3.UP, PI), at))
			b.used = true
		if last:
			b.under(at.x - HouseStairs.W / 2, at.x + HouseStairs.W / 2, cell_back, zf, CEIL, HouseKit.WHITE, HouseKit.INSIDE)
	return b.commit()


## дверь кабинета: коробка со стороны коридора, створка открыта внутрь (без столкновения) и номер над дверью
static func _room_door(b: HouseKit.Build, mid: float, zc: float, number: int, plate: Color) -> void:
	for u: float in [mid - 0.57, mid + 0.5]:
		b.face(1, u, u + 0.07, 0, 2.17, 0.012, SCHOOL_DOOR, HouseKit.INSIDE, 0, zc)
	b.face(1, mid - 0.5, mid + 0.5, 2.1, 2.17, 0.012, SCHOOL_DOOR, HouseKit.INSIDE, 0, zc)
	b.box(Vector3(mid - 0.47, 1.04, zc - T - 0.49), Vector3(0.05, 2.08, 0.98), SCHOOL_DOOR, HouseKit.INSIDE)
	b.face(1, mid - 0.24, mid + 0.24, 2.22, 2.48, 0.012, plate, HouseKit.INSIDE, 0, zc)
	# полоски цифры: верх, справа верх и низ, низ, слева низ и верх, середина: [x0, x1, y0, y1]
	var bars := [[0.0, 0.09, 2.41, 2.43], [0.07, 0.09, 2.35, 2.43], [0.07, 0.09, 2.27, 2.35], [0.0, 0.09, 2.27, 2.29],
		[0.0, 0.02, 2.27, 2.35], [0.0, 0.02, 2.35, 2.43], [0.0, 0.09, 2.34, 2.36]]
	var text := str(number)
	for n in text.length():
		var x := mid + (n - text.length() / 2.0) * 0.13 + 0.02
		var on: int = SEGMENTS[text[n].to_int()]
		for k in 7:
			if on & (1 << k):
				b.face(1, x + bars[k][0], x + bars[k][1], bars[k][2], bars[k][3], 0.016, HouseKit.WHITE, HouseKit.INSIDE, 0, zc)


## крашеная внутренняя стена от p до q (x, z): низ голубой до 1,45 м, верх белый (шейдер смотрит на UV.y)
static func _paint(b: HouseKit.Build, p: Vector2, q: Vector2, y0: float, y1: float, n: Vector3) -> void:
	if p.distance_to(q) < 0.01:
		return
	for band: Array in [[y0, minf(y1, 1.45), 0.5], [maxf(y0, 1.45), y1, 2.0]]:
		if band[1] - band[0] < 0.01:
			continue
		var a := p.x + p.y
		var c := q.x + q.y
		var uv := [Vector2(a, band[2]), Vector2(c, band[2]), Vector2(c, band[2]), Vector2(a, band[2])]
		b.quad(Vector3(p.x, band[0], p.y), Vector3(q.x, band[0], q.y), Vector3(q.x, band[1], q.y), Vector3(p.x, band[1], p.y),
				n, Color.WHITE, HouseKit.IWALL, 0, uv)


## окно изнутри: светлое небо и белая рама на стене z, смотрит в сторону n
static func _pane(b: HouseKit.Build, x: float, z: float, n: float) -> void:
	var s := int(n)
	b.face(s, x - 0.8, x + 0.8, 0.9, 2.7, 0, SKY, HouseKit.INSIDE, 0, z * n)
	for u: float in [x - 0.8, x - 0.03, x + 0.74]:
		b.face(s, u, u + 0.06, 0.9, 2.7, 0.005, HouseKit.WHITE, HouseKit.INSIDE, 0, z * n)
	for v: float in [0.9, 2.15, 2.64]:
		b.face(s, x - 0.8, x + 0.8, v, v + 0.06, 0.006, HouseKit.WHITE, HouseKit.INSIDE, 0, z * n)

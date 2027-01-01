class_name Hide
## Где простые дома, дороги и деревья карты спрятаны: assets/districts/hide.json (пишет districts.py).
## {"boxes": [[x0,z0,x1,z1]], "keep": [[x0,z0,x1,z1]]}, метры. Читает City._ready, дальше только чтение (его читают потоки).

const FILE := "res://assets/districts/hide.json"
const BLOCKS := "res://assets/data/road_blocks.json" ## tools/road_audit.py; здесь нужны posts
const LIGHTS := "res://assets/data/signals_hide.json" ## [[x, y, z]]: центры деталей всех светофоров старой карты
const OLD_CARS := "res://assets/data/old_cars_hide.json" ## [[x, y, z]]: центры деталей машин-коробок старой карты (Parked_*)
const SHOP := "res://assets/korzinka/hide.json" ## старая коробка супермаркета: {parts: центры деталей, signs: центры вывесок}
const SHOP_DATA := "res://assets/korzinka/shop.json" ## place: где стоит новый магазин
## земля под новым магазином в его осях, м: зал, крыльцо, кафе, ступень сзади. Тут не растёт трава (meadow.gd)
const SHOP_GROUND := [
	[-15.7, -15.2, -15.7, 2.6, -19.4, 2.6, -19.4, 14.9, -22.8, 17.9, -17.9, 22.6, -15.1, 19.7, -15.1, 19.1, -3.4, 19.1, -3.4, 15.2, 15.7, 15.2, 15.7, -15.2],
	[-3.0, 15.0, -3.0, 20.4, 5.4, 20.4, 5.4, 15.0], [7.3, -17.3, 7.3, -15.1, 11.7, -15.1, 11.7, -17.3]]
const WORK := "res://assets/work/" ## здания профессий: <работа>/place.json (x, z, yaw, ground, sites) и hide.json (parts, signs)
const SCHOOLS := "res://assets/blocks/schools.json" ## {schools, parts: центры деталей, signs: центры вывесок}
const SIGN_SAME := 0.3 ## м
const SAME := 0.06 ## м: деталь с центром ближе к такой точке это она и есть
## столкновение машины-коробки это одна коробка на всю машину, а не её детали: такой размер, центр на CAR_LIFT выше кузова
const CAR_SOLID := Vector3(1.8, 1.4, 4.4) ## м
const CAR_LIFT := 0.1 ## м
const ON_ROAD := 1.2 ## м: деталь ближе к столбу или дереву с полосы это он сам
const POST_WIDE := 3.0 ## м: шире этого уже не столб (асфальт под ним остаётся)
const SLAB_THIN := 0.6 ## м: тоньше этого и шире SLAB_WIDE с обеих сторон это земля, под ней дыра
const SLAB_WIDE := 30.0
const SLAB_TOP := 1.0 ## м: выше центра это уже не земля, а полоса крыши

const CELL := 32.0 ## м: прямоугольников тысячи (сетка 4 м), поэтому ищем по клеткам
const STEP := 4.0 ## м: так проверяем площадь длинной детали

## клетка -> прямоугольники, которые в неё заходят
static var _boxes := {}
static var _keep := {}
## клетка -> точки Vector2 столбов и деревьев на полосах
static var _posts := {}
## клетка -> точки Vector3 деталей, спрятанных по центрам: старые светофоры, машины-коробки, корпуса под новыми зданиями
static var _lights := {}
static var _shop_signs: Array[Vector3] = []
static var _shop_ground: Array[PackedVector2Array] = []
static var _shop_box := Rect2()
static var _work: Array = [] ## [Rect2, PackedVector2Array]: земля под зданиями профессий


static func open() -> void:
	_boxes = {}
	_keep = {}
	_posts = {}
	_lights = {}
	for file: String in [LIGHTS, OLD_CARS]:
		var lights: Variant = _json(file)
		if not lights is Array:
			continue
		for q: Array in lights:
			_hide_part(Vector3(q[0], q[1], q[2]))
	_open_shop()
	_open_work()
	_open_schools()
	var blocks: Variant = JSON.parse_string(FileAccess.get_file_as_string(BLOCKS)) if FileAccess.file_exists(BLOCKS) else null
	if blocks is Dictionary:
		for q: Array in blocks.get("posts", []):
			var p := Vector2(q[0], q[1])
			var from := Vector2i(((p - Vector2.ONE * ON_ROAD) / CELL).floor())
			var to := Vector2i(((p + Vector2.ONE * ON_ROAD) / CELL).floor())
			for x in range(from.x, to.x + 1):
				for y in range(from.y, to.y + 1):
					_posts.get_or_add(Vector2i(x, y), []).append(p)
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE)) if FileAccess.file_exists(FILE) else null
	if data is Dictionary:
		_fill(_boxes, data.get("boxes", []))
		_fill(_keep, data.get("keep", []))


## новый супермаркет: старую коробку прячем тем же способом, что и старые светофоры
static func _open_shop() -> void:
	_shop_signs = []
	_shop_ground = []
	_shop_box = Rect2()
	if not (FileAccess.file_exists(SHOP) and FileAccess.file_exists(SHOP_DATA)):
		return
	var old: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SHOP))
	for q: Array in old.parts:
		var p := Vector3(q[0], q[1], q[2])
		var from := Vector2i(((Vector2(p.x, p.z) - Vector2.ONE * SAME) / CELL).floor())
		var to := Vector2i(((Vector2(p.x, p.z) + Vector2.ONE * SAME) / CELL).floor())
		for x in range(from.x, to.x + 1):
			for y in range(from.y, to.y + 1):
				_lights.get_or_add(Vector2i(x, y), []).append(p)
	for q: Array in old.signs:
		_shop_signs.append(Vector3(q[0], q[1], q[2]))
	var place: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SHOP_DATA)).place
	var turn := Basis(Vector3.UP, deg_to_rad(place.yaw))
	for row: Array in SHOP_GROUND:
		var line := PackedVector2Array()
		for i in range(0, row.size(), 2):
			var p := turn * Vector3(row[i], 0, row[i + 1]) + Vector3(place.x, 0, place.z)
			line.append(Vector2(p.x, p.z))
			_shop_box = _shop_box.expand(line[-1]) if _shop_box.has_area() or _shop_box.position != Vector2.ZERO else Rect2(line[-1], Vector2.ZERO)
		_shop_ground.append(line)


## здания профессий: старые детали и вывески прячем как у магазина, землю под зданием помним
static func _open_work() -> void:
	_work = []
	if not DirAccess.dir_exists_absolute(WORK):
		return
	for dir in DirAccess.get_directories_at(WORK):
		var old: Variant = _json(WORK + dir + "/hide.json")
		if old is Dictionary:
			for q: Array in old.get("parts", []):
				_hide_part(Vector3(q[0], q[1], q[2]))
			for q: Array in old.get("signs", []):
				_shop_signs.append(Vector3(q[0], q[1], q[2]))
		var place: Variant = _json(WORK + dir + "/place.json")
		if not place is Dictionary:
			continue
		for site: Dictionary in place.get("sites", [place]):
			var turn := Basis(Vector3.UP, deg_to_rad(float(site.get("yaw", 0.0))))
			for row: Array in place.get("ground", []):
				var line := PackedVector2Array()
				for i in range(0, row.size(), 2):
					var p := turn * Vector3(row[i], 0, row[i + 1]) + Vector3(site.x, 0, site.z)
					line.append(Vector2(p.x, p.z))
				if line.size() < 3:
					continue
				var box := Rect2(line[0], Vector2.ZERO)
				for p in line:
					box = box.expand(p)
				_work.append([box, line])


## единые школы (tools/port/schools.py): детали старых корпусов и всё, что стояло на их месте; под школой нет травы и деревьев
static func _open_schools() -> void:
	var old: Variant = _json(SCHOOLS)
	if not old is Dictionary:
		return
	for q: Array in old.get("parts", []):
		_hide_part(Vector3(q[0], q[1], q[2]))
	for q: Array in old.get("signs", []):
		_shop_signs.append(Vector3(q[0], q[1], q[2]))
	for school: Dictionary in SchoolStd.all():
		for line: PackedVector2Array in SchoolStd.ground(school):
			var box := Rect2(line[0], Vector2.ZERO)
			for p in line:
				box = box.expand(p)
			_work.append([box, line])


static func _json(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null


static func _hide_part(p: Vector3) -> void:
	var flat := Vector2(p.x, p.z)
	var from := Vector2i(((flat - Vector2.ONE * SAME) / CELL).floor())
	var to := Vector2i(((flat + Vector2.ONE * SAME) / CELL).floor())
	for x in range(from.x, to.x + 1):
		for y in range(from.y, to.y + 1):
			_lights.get_or_add(Vector2i(x, y), []).append(p)


## точка на земле здания профессии: тут нет травы, деревьев, фонарей и мелочи
static func in_work(x: float, z: float) -> bool:
	var p := Vector2(x, z)
	for w: Array in _work:
		if (w[0] as Rect2).has_point(p) and Geometry2D.is_point_in_polygon(p, w[1]):
			return true
	return false


## точка на земле под новым супермаркетом
static func in_shop(x: float, z: float) -> bool:
	var p := Vector2(x, z)
	if not _shop_box.has_point(p):
		return false
	for line in _shop_ground:
		if Geometry2D.is_point_in_polygon(p, line):
			return true
	return false


## вывеска старой коробки супермаркета
static func shop_sign(p: Vector3) -> bool:
	for q in _shop_signs:
		if p.distance_squared_to(q) < SIGN_SAME * SIGN_SAME:
			return true
	return false


static func _fill(grid: Dictionary, rows: Array) -> void:
	for b: Array in rows:
		var r := Rect2(b[0], b[1], b[2] - b[0], b[3] - b[1]).abs()
		var from := Vector2i((r.position / CELL).floor())
		var to := Vector2i((r.end / CELL).floor())
		for x in range(from.x, to.x + 1):
			for y in range(from.y, to.y + 1):
				grid.get_or_add(Vector2i(x, y), []).append(r)


static func _in(grid: Dictionary, p: Vector2) -> bool:
	for r: Rect2 in grid.get(Vector2i((p / CELL).floor()), []):
		if r.has_point(p):
			return true
	return false


static func point(x: float, z: float) -> bool:
	var p := Vector2(x, z)
	return _in(_boxes, p) and not _in(_keep, p)


## точка на месте столба или дерева, стоящего на полосе
static func on_road(x: float, z: float) -> bool:
	var p := Vector2(x, z)
	for q: Vector2 in _posts.get(Vector2i((p / CELL).floor()), []):
		if p.distance_squared_to(q) < ON_ROAD * ON_ROAD:
			return true
	return false


static func touches_posts(area: Rect2) -> bool:
	return _any(_posts, area)


static func touches_lights(area: Rect2) -> bool:
	return _any(_lights, area)


## деталь с центром p это деталь старого светофора
static func light_part(p: Vector3) -> bool:
	for q: Vector3 in _lights.get(Vector2i((Vector2(p.x, p.z) / CELL).floor()), []):
		if p.distance_squared_to(q) < SAME * SAME:
			return true
	return false


static func touches(area: Rect2) -> bool:
	return _any(_boxes, area)


static func _any(grid: Dictionary, area: Rect2) -> bool:
	var from := Vector2i((area.position / CELL).floor())
	var to := Vector2i((area.end / CELL).floor())
	for x in range(from.x, to.x + 1):
		for y in range(from.y, to.y + 1):
			if grid.has(Vector2i(x, y)):
				return true
	return false


## вся площадь спрятана
static func covers(area: Rect2) -> bool:
	var nx := maxi(1, ceili(area.size.x / STEP))
	var nz := maxi(1, ceili(area.size.y / STEP))
	for i in nx + 1:
		for j in nz + 1:
			# края чуть внутрь: has_point не берёт правую и нижнюю границу
			var p := area.position + area.size * (Vector2(float(i) / nx, float(j) / nz) * 0.98 + Vector2(0.01, 0.01))
			if not point(p.x, p.y):
				return false
	return true


## строки куска карты (по 16 чисел) без спрятанных. solid: размеры лежат в 12..14, иначе внутри базиса.
## whole: деталь общего куска прячется, только если спрятана вся её площадь: она может быть длиной в полкарты
## boxes: false у кусков районов: у них прячем только столбы с полос и старые светофоры
static func cut(rows: PackedFloat32Array, corner: Vector3, solid: bool, whole: bool, boxes := true) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for o in range(0, rows.size(), 16):
		var size := Vector3(rows[o + 12], rows[o + 13], rows[o + 14]) if solid else Vector3.ONE
		var wide := Vector3(absf(rows[o]), absf(rows[o + 1]), absf(rows[o + 2])).dot(size)
		var high := Vector3(absf(rows[o + 4]), absf(rows[o + 5]), absf(rows[o + 6])).dot(size)
		var deep := Vector3(absf(rows[o + 8]), absf(rows[o + 9]), absf(rows[o + 10])).dot(size)
		var x := rows[o + 3] + corner.x
		var z := rows[o + 11] + corner.z
		var gone := false
		if boxes and not (high < SLAB_THIN and minf(wide, deep) > SLAB_WIDE and rows[o + 7] < SLAB_TOP):
			gone = covers(Rect2(x - wide / 2, z - deep / 2, wide, deep)) if whole else point(x, z)
		if not gone and wide <= POST_WIDE and deep <= POST_WIDE and (high > 0.9 or rows[o + 7] - high / 2 > 0.5):
			gone = on_road(x, z)
		if not gone and solid and size.distance_squared_to(CAR_SOLID) < SAME * SAME:
			gone = light_part(Vector3(x, rows[o + 7] - CAR_LIFT, z))
		if not gone and not light_part(Vector3(x, rows[o + 7], z)):
			out.append_array(rows.slice(o, o + 16))
	return out

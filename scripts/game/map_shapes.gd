class_name MapShapes
extends RefCounted
## Дома, газоны, тротуары и вода для мини-карты (minimap.gd) и большой карты (bigmap.gd): assets/data/map_shapes.json.
## Файл читается один раз в другом потоке, игра не ждёт. Пока ready() ложь, карты рисуют землю и дороги без домов.
## Метры: x восток, y листа = z мира, юг.

const FILE := "res://assets/data/map_shapes.json"
const COLORS := {lawn = UiColors.LAWN, walk = UiColors.WALK, water = UiColors.WATER, bld = UiColors.BUILDING}
const EDGE := 0.8 ## м: мягкая кромка сетки, чтобы на повёрнутой карте не было лесенки

static var _cells := {} ## слой -> {клетка: [многоугольник, …]}
static var _packs := {} ## слой -> {клетка: {rect, arrays}}: готовые сетки для minimap.gd
static var _made := [] ## сюда пишет другой поток: [_cells, _packs]
static var _task := -1
static var _asked := false


static func ready() -> bool:
	if not _asked:
		_asked = true
		if FileAccess.file_exists(FILE):
			_task = WorkerThreadPool.add_task(_read)
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		finish()
	return not _cells.is_empty()


## дождаться потока: при выходе из игры он не должен остаться один
static func finish() -> void:
	if _task < 0:
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	if _made.size() == 2:
		_cells = _made[0]
		_packs = _made[1]
	_made = []


## многоугольники клеток, которые задевает круг. Длинный тротуар выходит за свою клетку: считается, докуда он дошёл
static func around(layer: String, at: Vector2, radius: float) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	if ready():
		for cell: Vector2i in near(_packs.get(layer, {}), at, radius):
			out.append_array(_cells[layer][cell])
	return out


## весь слой: {Vector2i клетка: Array[PackedVector2Array]}. Только читать. Не готово или нет слоя: пусто
static func cells(layer: String) -> Dictionary:
	return _cells.get(layer, {}) if ready() else {}


## сетки слоя: {Vector2i клетка: {rect: Rect2 м, arrays: для ArrayMesh, треугольники}}
static func packs(layer: String) -> Dictionary:
	return _packs.get(layer, {}) if ready() else {}


## клетки из packs, до которых достаёт круг
static func near(list: Dictionary, at: Vector2, radius: float) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for cell: Vector2i in list:
		var r: Rect2 = list[cell].rect
		if at.distance_squared_to(at.clamp(r.position, r.end)) <= radius * radius:
			out.append(cell)
	return out


# ---------- другой поток ----------

static func _read() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	if not data is Dictionary or not data.get("layers") is Dictionary:
		return
	var all := {}
	var ready_packs := {}
	for layer: String in data.layers:
		var polys := {}
		var meshes := {}
		var color: Color = COLORS.get(layer, UiColors.LAND)
		for key: String in data.layers[layer]:
			var list: Array[PackedVector2Array] = []
			var pack := Pack.new()
			for flat: Array in data.layers[layer][key]:
				var poly := PackedVector2Array()
				for i in range(0, flat.size() - 1, 2):
					poly.append(Vector2(flat[i], flat[i + 1]))
				list.append(poly)
				pack.polygon(poly, color)
			var xy := key.split("_")
			var cell := Vector2i(int(xy[0]), int(xy[1]))
			polys[cell] = list
			if not pack.index.is_empty():
				meshes[cell] = pack.done()
		all[layer] = polys
		ready_packs[layer] = meshes
	_made = [all, ready_packs]


## собирает треугольники одной клетки
class Pack:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var index := PackedInt32Array()

	func add(p: Vector2, color: Color) -> int:
		points.append(p)
		colors.append(color)
		return points.size() - 1

	## четырёхугольник по номерам точек
	func quad(a: int, b: int, c: int, d: int) -> void:
		index.append_array(PackedInt32Array([a, b, c, a, c, d]))

	func polygon(poly: PackedVector2Array, color: Color) -> void:
		var tri := Geometry2D.triangulate_polygon(poly)
		if not tri.is_empty():
			_fill(poly, tri, color)
			return
		for part: PackedVector2Array in Geometry2D.offset_polygon(poly, 0.05): # контур касается сам себя: режем на простые
			tri = Geometry2D.triangulate_polygon(part)
			if not tri.is_empty():
				_fill(part, tri, color)

	func _fill(poly: PackedVector2Array, tri: PackedInt32Array, color: Color) -> void:
		var from := points.size()
		var area := 0.0
		for i in poly.size():
			add(poly[i], color)
			area += poly[i].cross(poly[(i + 1) % poly.size()])
		for i in tri:
			index.append(from + i)
		var clear := Color(color, 0.0)
		for i in poly.size():
			var k := (i + 1) % poly.size()
			var d := poly[i].direction_to(poly[k])
			var out := Vector2(d.y, -d.x) * (EDGE if area > 0.0 else -EDGE)
			quad(from + i, from + k, add(poly[k] + out, clear), add(poly[i] + out, clear))

	func done() -> Dictionary:
		var rect := Rect2(points[0], Vector2.ZERO)
		for p in points:
			rect = rect.expand(p)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = index
		return {rect = rect, arrays = arrays}

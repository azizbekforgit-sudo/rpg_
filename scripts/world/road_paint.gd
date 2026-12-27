extends Node3D
## Зебры и стоп-линии по assets/data/signals.json (план 11, пункт 42). Система "road_paint".
## Одна сетка на клетку 128 м, строится по одной за кадр рядом с игроком.

const DATA := "res://assets/data/signals.json"
const CELL := 128.0
const SHOW := {pc = 120.0, phone = 70.0}
const HALF_CELL := 91.0 ## м: от середины клетки до угла
const LIFT := 0.015 ## м над асфальтом
const STRIPE := 0.4
const GAP := 0.6
const LONG := 4.0 ## м: глубина зебры
const LINE := 0.4 ## м: стоп-линия
const COLOUR := Color("e8e6df")
const THIN := 0.05 ## м: белая деталь карты тоньше этого уже разметка
const G := preload("res://scripts/cars/road_graph.gd")

var game: Game
var _cells := {} ## Vector2i -> [{at: Vector2, forward: Vector2, width, long}]; long: длина вдоль движения
var _built := {} ## Vector2i -> MeshInstance3D или null (рисовать нечего)
var _paint: StandardMaterial3D
var _wait := 0.0


func start() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA)) if FileAccess.file_exists(DATA) else null
	if not data is Dictionary:
		return
	for z: Array in data.get("zebras", []):
		var yaw := float(z[2])
		_add(Vector2(z[0], z[1]), Vector2(-sin(yaw), -cos(yaw)), float(z[3]), LONG, true)
	for j: Dictionary in data.get("junctions", []):
		for w: Dictionary in j.ways:
			_stop_line(int(w.link), int(w.dir), float(w.stop))
	_paint = StandardMaterial3D.new()
	_paint.vertex_color_use_as_albedo = true
	_paint.roughness = 0.95
	_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	var far: float = SHOW[game.quality]
	_paint.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	_paint.distance_fade_min_distance = far
	_paint.distance_fade_max_distance = far - 15.0


func _add(at: Vector2, forward: Vector2, width: float, long: float, zebra: bool) -> void:
	_cells.get_or_add(Vector2i((at / CELL).floor()), []).append({at = at, forward = forward, width = width, long = long, zebra = zebra})


## сплошная поперёк своей половины дороги, на 0,3 м ближе к узлу, чем бампер
func _stop_line(link: int, dir: int, stop: float) -> void:
	if link <= 0 or link >= G.links.size():
		return
	var l: Dictionary = G.links[link]
	var to: Vector3 = G.nodes[l.b if dir > 0 else l.a].pos
	var from: Vector3 = G.nodes[l.a if dir > 0 else l.b].pos
	var forward := Vector2(to.x - from.x, to.z - from.z).normalized()
	var right := Vector2(-forward.y, forward.x)
	var lanes: float = G.lane_count(link, dir) * l.w * U.STUD
	var inner: float = l.median / 2.0 * U.STUD if l.fwd > 0 and l.back > 0 else -lanes / 2.0
	var at := Vector2(to.x, to.z) * U.STUD - forward * (stop - 0.3) + right * (inner + lanes / 2.0)
	_add(at, forward, lanes, LINE, false)


func _process(dt: float) -> void:
	_wait -= dt
	if _wait > 0.0 or not game.is_ready or game.focus() == null:
		return
	_wait = 0.1
	var here := Vector2(game.focus().global_position.x, game.focus().global_position.z)
	var reach: float = SHOW[game.quality] + HALF_CELL
	for key: Vector2i in _built.keys():
		if here.distance_to((Vector2(key) + Vector2.ONE * 0.5) * CELL) > reach + 40.0:
			if _built[key]:
				_built[key].queue_free()
			_built.erase(key)
	var best: Variant = null
	var near := reach
	var from := Vector2i(((here - Vector2.ONE * reach) / CELL).floor())
	var to := Vector2i(((here + Vector2.ONE * reach) / CELL).floor())
	for x in range(from.x, to.x + 1):
		for y in range(from.y, to.y + 1):
			var key := Vector2i(x, y)
			var d := here.distance_to((Vector2(key) + Vector2.ONE * 0.5) * CELL)
			if d < near and _cells.has(key) and not _built.has(key):
				near = d
				best = key
	if best != null:
		_built[best] = _build(_cells[best])


func _build(items: Array) -> MeshInstance3D:
	var points := PackedVector3Array()
	var colours := PackedColorArray()
	var y: float = G.y * U.STUD + LIFT
	for item: Dictionary in items:
		if _painted(item, y):
			continue
		var forward: Vector2 = item.forward
		var right := Vector2(-forward.y, forward.x)
		var width: float = item.width
		var count := 1
		var wide := width
		if item.zebra:
			count = maxi(1, floori((width + GAP) / (STRIPE + GAP)))
			wide = STRIPE
		var first := -(count - 1) * (STRIPE + GAP) / 2.0
		for i in count:
			var middle: Vector2 = item.at + right * (first + i * (STRIPE + GAP))
			var a: Vector2 = right * wide / 2.0
			var b: Vector2 = forward * item.long / 2.0
			# чуть стёртая: у каждой полосы своя яркость
			var colour := COLOUR.darkened(fposmod(middle.x * 0.37 + middle.y * 0.73, 1.0) * 0.14)
			for c: Vector2 in [middle - a - b, middle + a - b, middle + a + b, middle - a - b, middle + a + b, middle - a + b]:
				points.append(Vector3(c.x, y, c.y))
				colours.append(colour)
	if points.is_empty():
		return null
	var normals := PackedVector3Array()
	normals.resize(points.size())
	normals.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _paint)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


## на карте в этом месте уже есть белая плоская деталь
func _painted(item: Dictionary, y: float) -> bool:
	var city: City = game.sys("city")
	if city == null:
		return false
	var forward: Vector2 = item.forward
	var right := Vector2(-forward.y, forward.x)
	var half := Vector2(item.width / 2.0, item.long / 2.0 + 0.3)
	var inside := func(p: Vector3) -> bool:
		var d: Vector2 = Vector2(p.x, p.z) - item.at
		return absf(d.dot(right)) <= half.x and absf(d.dot(forward)) <= half.y and absf(p.y - y) < 0.2
	# точка «земли» глубоко внизу: иначе city не отдаёт тонкие плитки
	var at := Vector3(item.at.x, -10.0, item.at.y)
	for d: Dictionary in city.take(at, maxf(half.x, half.y) + 1.0, inside, true):
		var b: Basis = d.basis
		var c: Color = (d.color as Color).linear_to_srgb()
		if absf(b.x.y) + absf(b.y.y) + absf(b.z.y) < THIN and minf(c.r, minf(c.g, c.b)) > 0.65:
			return true
	return false

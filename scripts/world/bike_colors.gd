class_name BikeColors
extends RefCounted
## Цвета двухколёсных (PLAN.md, пункт 50). Один номер всегда даёт один цвет, номера подряд разные.
## of(kind, id) для рамы и доски, decorate(bike, id) рисует узор на скейте.

## самокаты и скейты: яркие
const BRIGHT := [Color(0.9, 0.12, 0.1), Color(0.1, 0.45, 0.95), Color(0.98, 0.8, 0.05), Color(0.1, 0.75, 0.3),
	Color(0.95, 0.45, 0.05), Color(0.6, 0.15, 0.85), Color(0.95, 0.2, 0.6), Color(0.05, 0.8, 0.8),
	Color(0.55, 0.9, 0.1), Color(0.2, 0.15, 0.7), Color(0.98, 0.55, 0.5), Color(0.92, 0.92, 0.92)]
## велосипеды: спокойные
const CALM := [Color(0.15, 0.3, 0.5), Color(0.45, 0.1, 0.12), Color(0.12, 0.32, 0.22), Color(0.06, 0.06, 0.07),
	Color(0.55, 0.56, 0.58), Color(0.42, 0.33, 0.2), Color(0.32, 0.45, 0.55), Color(0.75, 0.72, 0.62)]
## скутеры
const MOPED := [Color(0.7, 0.08, 0.08), Color(0.9, 0.9, 0.88), Color(0.08, 0.2, 0.55), Color(0.05, 0.05, 0.06),
	Color(0.2, 0.55, 0.5), Color(0.85, 0.6, 0.1)]
const PATTERNS := 4

static var _boxes := {} ## размер -> BoxMesh
static var _inks := {} ## светлый ли -> материал узора


static func palette(kind: String) -> Array:
	match kind:
		"bike": return CALM
		"moped": return MOPED
	return BRIGHT


static func of(kind: String, id: int) -> Color:
	var list := palette(kind)
	return list[posmod(id, list.size())]


## узор поверх шкурки скейта: полосы, поперечины, шашки, ромб. Другим видам ничего
static func decorate(bike: Bike, id: int) -> void:
	if bike.kind != "skate":
		return
	var model: Node = bike.find_child("Model", true, false)
	if model == null:
		return
	var parts: Array = [] # [размер x, размер z, место x, место z, поворот]
	match posmod(id, PATTERNS):
		0: parts = [[0.025, 0.5, -0.045, 0.0, 0.0], [0.025, 0.5, 0.045, 0.0, 0.0]]
		1: parts = [[0.19, 0.04, 0.0, -0.16, 0.0], [0.19, 0.04, 0.0, 0.0, 0.0], [0.19, 0.04, 0.0, 0.16, 0.0]]
		2: parts = [[0.07, 0.07, -0.04, -0.14, 0.0], [0.07, 0.07, 0.04, -0.07, 0.0], [0.07, 0.07, -0.04, 0.0, 0.0],
			[0.07, 0.07, 0.04, 0.07, 0.0], [0.07, 0.07, -0.04, 0.14, 0.0]]
		_: parts = [[0.11, 0.11, 0.0, 0.0, PI / 4]]
	var pale := of("skate", id).get_luminance() > 0.6 # на светлой доске узор тёмный
	for p: Array in parts:
		var mi := MeshInstance3D.new()
		mi.mesh = _box(Vector2(p[0], p[1]))
		mi.material_override = _ink(pale)
		mi.position = Vector3(p[2], 0.119, p[3])
		mi.rotation.y = p[4]
		model.add_child(mi)


static func _box(size: Vector2) -> BoxMesh:
	if not _boxes.has(size):
		var m := BoxMesh.new()
		m.size = Vector3(size.x, 0.002, size.y)
		_boxes[size] = m
	return _boxes[size]


static func _ink(dark: bool) -> StandardMaterial3D:
	if not _inks.has(dark):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.1, 0.1, 0.45) if dark else Color(0.95, 0.95, 0.9)
		_inks[dark] = m
	return _inks[dark]

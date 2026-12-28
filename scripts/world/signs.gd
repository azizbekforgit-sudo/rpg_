class_name Signs
extends Streamed
## Вывески карты из assets/map/extra.json (задача 10). Видны ближе 120 м (телефон 60 м). Буквы на крышах стоят поштучно, так и надо.

const FILE := "res://assets/map/extra.json"
const DISTRICTS := "res://assets/districts/extra.json"
const SHOW := 120.0
const SHOW_PHONE := 60.0 ## м: дальше буквы на телефоне не прочитать, а каждая вывеска это объект отрисовки
const SHOPS := "res://assets/map/details.json" ## вывески магазинов на первых этажах (tools/port/details.py)
const SHOP_LIGHT := 0.6 ## подсветка щита магазина
const BOARD := 250.0 ## щит с фоном виден дальше букв, иначе вдали он белый
const BOARD_PHONE := 120.0

static var _show := SHOW ## дальности для этого устройства, ставит _ready
static var _board := BOARD


func _ready() -> void:
	cell = 64.0
	var phone := Game.quality == "phone"
	_show = SHOW_PHONE if phone else SHOW
	_board = BOARD_PHONE if phone else BOARD
	detail = _show + 20.0 # клетка 64 м: буква у её края ближе середины на 45 м
	reach = _board
	var extra: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	for key: String in extra:
		for s: Dictionary in extra[key].signs:
			_put_sign(s, true)
	if FileAccess.file_exists(SHOPS):
		for s: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(SHOPS)).signs:
			_put_sign(s, true)
	if FileAccess.file_exists(DISTRICTS):
		var more: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DISTRICTS))
		for key: String in more:
			for s: Dictionary in more[key].get("signs", []):
				_put_sign(s, false)


## вывеска в свою клетку; simple: вывеска карты, в новых районах она прячется вместе с домом
func _put_sign(s: Dictionary, simple: bool) -> void:
	if simple and Hide.point(s.pos[0], s.pos[2]) or Hide.shop_sign(Vector3(s.pos[0], s.pos[1], s.pos[2])):
		return
	var at := Vector2i((Vector2(s.pos[0], s.pos[2]) / cell).floor())
	if not _cells.has(at):
		_cells[at] = []
	_cells[at].append(s)


## дальние клетки только щиты: буквы там всё равно не видны, а в новых районах их тысячи
func build(key: Vector2i, detailed: bool) -> Array:
	var made: Array = []
	for s: Dictionary in _cells[key]:
		if s.get("off", false):
			continue
		if detailed:
			var out := label(s)
			add_child(out)
			made.append(out)
		if s.has("bg"):
			var back := board(s)
			add_child(back)
			made.append(back)
	return [made, []]


## щит сбит или вернулся: его надписи ближе r метров по земле
func set_hidden(at: Vector3, r: float, on: bool) -> void:
	for key: Vector2i in _cells:
		var changed := false
		for s: Dictionary in _cells[key]:
			if Vector2(s.pos[0] - at.x, s.pos[2] - at.z).length() <= r:
				s["off"] = on
				changed = true
		if changed and _built.has(key):
			_make(key, _built[key].detail)


## цветной фон под буквами
static func board(s: Dictionary) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(s.w, s.h)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(s.bg[0], s.bg[1], s.bg[2])
	if s.get("lit", false):
		material.emission_enabled = true
		material.emission = material.albedo_color
		material.emission_energy_multiplier = SHOP_LIGHT
	quad.material = material
	out.mesh = quad
	var text := label(s)
	out.transform = text.transform
	text.free()
	out.position -= Vector3(s.normal[0], s.normal[1], s.normal[2]).normalized() * 0.015
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.visibility_range_end = _board
	return out


## вывеска карты: {text, pos, normal, up, w, h, color}, метры
static func label(s: Dictionary) -> Label3D:
	var out := Label3D.new()
	out.text = s.text
	var lines: PackedStringArray = str(s.text).split("\n")
	var longest := 1
	for line in lines:
		longest = maxi(longest, line.length())
	out.font_size = 64
	out.outline_size = 0
	out.pixel_size = minf(float(s.w) * 0.92 / (longest * 38.0), float(s.h) * 0.9 / (lines.size() * 76.0))
	out.modulate = Color(s.color[0], s.color[1], s.color[2])
	out.double_sided = false
	out.visibility_range_end = _show
	var normal := Vector3(s.normal[0], s.normal[1], s.normal[2]).normalized()
	var up := Vector3(s.up[0], s.up[1], s.up[2]).normalized()
	out.basis = Basis(up.cross(normal), up, normal) # Label3D смотрит в свой +Z
	out.position = Vector3(s.pos[0], s.pos[1], s.pos[2]) + normal * 0.03
	return out

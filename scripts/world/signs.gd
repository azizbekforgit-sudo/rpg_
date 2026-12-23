class_name Signs
extends Streamed
## Вывески карты из assets/map/extra.json (задача 10). Видны ближе 120 м. Буквы на крышах стоят поштучно, так и надо.

const FILE := "res://assets/map/extra.json"
const SHOW := 120.0


func _ready() -> void:
	cell = 64.0
	detail = SHOW
	reach = SHOW
	var extra: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	for key: String in extra:
		for s: Dictionary in extra[key].signs:
			var at := Vector2i((Vector2(s.pos[0], s.pos[2]) / cell).floor())
			if not _cells.has(at):
				_cells[at] = []
			_cells[at].append(s)


func build(key: Vector2i, _detailed: bool) -> Array:
	var made: Array = []
	for s: Dictionary in _cells[key]:
		var out := label(s)
		add_child(out)
		made.append(out)
	return [made, []]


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
	out.visibility_range_end = SHOW
	var normal := Vector3(s.normal[0], s.normal[1], s.normal[2]).normalized()
	var up := Vector3(s.up[0], s.up[1], s.up[2]).normalized()
	out.basis = Basis(up.cross(normal), up, normal) # Label3D смотрит в свой +Z
	out.position = Vector3(s.pos[0], s.pos[1], s.pos[2]) + normal * 0.03
	return out

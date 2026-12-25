class_name Hide
## Где простые дома, дороги и деревья карты спрятаны: assets/districts/hide.json (пишет districts.py).
## {"boxes": [[x0,z0,x1,z1]], "keep": [[x0,z0,x1,z1]]}, метры. Читает City._ready, дальше только чтение (его читают потоки).

const FILE := "res://assets/districts/hide.json"
const SLAB_THIN := 0.6 ## м: тоньше этого и шире SLAB_WIDE с обеих сторон это земля, под ней дыра
const SLAB_WIDE := 30.0

static var boxes: Array[Rect2] = []
static var keep: Array[Rect2] = []


static func open() -> void:
	boxes = []
	keep = []
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE)) if FileAccess.file_exists(FILE) else null
	if data is Dictionary:
		for b: Array in data.get("boxes", []):
			boxes.append(Rect2(b[0], b[1], b[2] - b[0], b[3] - b[1]).abs())
		for b: Array in data.get("keep", []):
			keep.append(Rect2(b[0], b[1], b[2] - b[0], b[3] - b[1]).abs())


static func point(x: float, z: float) -> bool:
	var p := Vector2(x, z)
	for b in boxes:
		if b.has_point(p):
			for k in keep:
				if k.has_point(p):
					return false
			return true
	return false


static func touches(area: Rect2) -> bool:
	return boxes.any(func(b: Rect2) -> bool: return b.intersects(area))


## строки куска карты (по 16 чисел) без спрятанных. solid: размеры лежат в 12..14, иначе внутри базиса.
## whole: деталь общего куска прячется, только если целиком в box: она может быть длиной в полкарты
static func cut(rows: PackedFloat32Array, corner: Vector3, solid: bool, whole: bool) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for o in range(0, rows.size(), 16):
		var size := Vector3(rows[o + 12], rows[o + 13], rows[o + 14]) if solid else Vector3.ONE
		var wide := Vector3(absf(rows[o]), absf(rows[o + 1]), absf(rows[o + 2])).dot(size)
		var high := Vector3(absf(rows[o + 4]), absf(rows[o + 5]), absf(rows[o + 6])).dot(size)
		var deep := Vector3(absf(rows[o + 8]), absf(rows[o + 9]), absf(rows[o + 10])).dot(size)
		var x := rows[o + 3] + corner.x
		var z := rows[o + 11] + corner.z
		var gone := false
		if not (high < SLAB_THIN and minf(wide, deep) > SLAB_WIDE):
			if whole:
				var area := Rect2(x - wide / 2, z - deep / 2, wide, deep)
				gone = boxes.any(func(b: Rect2) -> bool: return b.encloses(area)) and not keep.any(func(k: Rect2) -> bool: return k.intersects(area))
			else:
				gone = point(x, z)
		if not gone:
			out.append_array(rows.slice(o, o + 16))
	return out

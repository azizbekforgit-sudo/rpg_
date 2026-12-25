class_name Poi
## Точки интереса (shared/Npc/Poi.luau), данные assets/data/npc_poi.json. Позиции в метрах.
## Точка: {id, kind, pos, yaw, capacity, zone, hours: [с, до] или null, name}

const CELL := 64.0 ## м: find смотрит только клетки в радиусе, а не все точки города

static var points: Array = []
static var _grid := {} ## вид -> {Vector2i: точки}
static var _by_id := {}
static var _taken := {} ## id -> {npc_id: true}


static func ensure() -> void:
	if points.is_empty():
		var rows: Array = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/npc_poi.json"))
		var path := "res://assets/data/district_life.json" # новые районы: tools/district_life.py
		if FileAccess.file_exists(path):
			var life: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
			var buried: Array = life.get("skip_poi", [])
			rows = rows.filter(func(r: Dictionary) -> bool: return r.id not in buried) + life.get("poi", [])
		load_rows(rows)


static func load_rows(rows: Array) -> void:
	points = []
	_by_id = {}
	_taken = {}
	_grid = {}
	for r: Dictionary in rows:
		var p := {id = r.id, kind = r.kind, pos = U.p(r.x, r.y, r.z), yaw = float(r.yaw), capacity = int(r.capacity),
			zone = r.zone, hours = r.get("hours"), name = r.get("name")}
		points.append(p)
		_by_id[p.id] = p
		var cells: Dictionary = _grid.get_or_add(p.kind, {})
		cells.get_or_add(_cell(p.pos), []).append(p)


static func _cell(at: Vector3) -> Vector2i:
	return Vector2i((Vector2(at.x, at.z) / CELL).floor())


static func get_point(id: String) -> Dictionary:
	ensure()
	return _by_id.get(id, {})


static func _used(id: String) -> int:
	return _taken.get(id, {}).size()


## свободные точки вида kind не дальше r, ближние первыми
static func find(kind: String, pos: Vector3, r: float) -> Array:
	ensure()
	var cells: Dictionary = _grid.get(kind, {})
	var from := _cell(pos - Vector3(r, 0, r))
	var to := _cell(pos + Vector3(r, 0, r))
	var keys: Array = []
	if (to.x - from.x + 1) * (to.y - from.y + 1) > cells.size(): # радиус больше города: проще все клетки вида
		keys = cells.keys()
	else:
		for x in range(from.x, to.x + 1):
			for y in range(from.y, to.y + 1):
				keys.append(Vector2i(x, y))
	var out: Array = []
	for key: Vector2i in keys:
		for p: Dictionary in cells.get(key, []):
			if p.pos.distance_to(pos) <= r and _used(p.id) < p.capacity:
				out.append(p)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.pos.distance_squared_to(pos) < b.pos.distance_squared_to(pos))
	return out


## false, если мест нет
static func reserve(id: String, npc_id: int) -> bool:
	var p := get_point(id)
	if p.is_empty():
		return false
	var t: Dictionary = _taken.get_or_add(id, {})
	if t.has(npc_id):
		return true
	if t.size() >= p.capacity:
		return false
	t[npc_id] = true
	return true


static func release(id: String, npc_id: int) -> void:
	_taken.get(id, {}).erase(npc_id)


static func release_all(npc_id: int) -> void:
	for t: Dictionary in _taken.values():
		t.erase(npc_id)

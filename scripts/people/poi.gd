class_name Poi
## Точки интереса (shared/Npc/Poi.luau), данные assets/data/npc_poi.json. Позиции в метрах.
## Точка: {id, kind, pos, yaw, capacity, zone, hours: [с, до] или null, name}

const CELL := 64.0 ## м: find смотрит только клетки в радиусе, а не все точки города

const SEATS := {1: [0.0], 2: [-0.42, 0.42], 3: [-0.55, 0.55, 0.0]} ## м вбок от середины лавки
const FRONT := 0.75 ## м: встаёт перед сиденьем
const BEHIND := {2: 1.34, 3: 1.0} ## м: в новых районах точка стоит перед лавкой (2 места) или тапчаном (3)

static var points: Array = []
static var _grid := {} ## вид -> {Vector2i: точки}
static var _by_id := {}
static var _taken := {} ## id -> {npc_id: номер места}


static func ensure() -> void:
	if points.is_empty():
		var rows: Array = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/npc_poi.json"))
		var path := "res://assets/data/district_life.json" # новые районы: tools/district_life.py
		if FileAccess.file_exists(path):
			var life: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
			var buried: Array = life.get("skip_poi", [])
			rows = rows.filter(func(r: Dictionary) -> bool: return r.id not in buried) + life.get("poi", []).map(_district)
		load_rows(rows)


## строка новых районов: поворот там в градусах, точка стоит перед предметом, а не на нём
static func _district(r: Dictionary) -> Dictionary:
	var out := r.duplicate()
	out.yaw = deg_to_rad(float(r.yaw))
	if r.kind == "bench":
		out.behind = BEHIND.get(int(r.capacity), 1.0)
	elif r.kind != "stall": # лицом к урне или снаряду
		out.yaw += PI
	return out


static func load_rows(rows: Array) -> void:
	points = []
	_by_id = {}
	_taken = {}
	_grid = {}
	for r: Dictionary in rows:
		var p := {id = r.id, kind = r.kind, pos = U.p(r.x, r.y, r.z), yaw = float(r.yaw), capacity = int(r.capacity),
			zone = r.zone, hours = r.get("hours"), name = r.get("name"), behind = float(r.get("behind", 0.0))}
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
	var slot := 0
	while slot in t.values():
		slot += 1
	t[npc_id] = slot
	return true


## место этого человека на лавке: {poi, seat, front, yaw}; {} если не занимал
static func place(id: String, npc_id: int) -> Dictionary:
	var p := get_point(id)
	if p.is_empty() or not _taken.get(id, {}).has(npc_id):
		return {}
	var slots: Array = SEATS.get(p.capacity, SEATS[3])
	var slot: int = _taken[id][npc_id]
	var aside: float = slots[slot] if slot < slots.size() else 0.55 * (slot - 1)
	var fwd := Vector3(-sin(p.yaw), 0, -cos(p.yaw))
	var seat: Vector3 = p.pos - fwd * p.behind + Vector3(cos(p.yaw), 0, -sin(p.yaw)) * aside
	return {poi = id, seat = seat, front = seat + fwd * FRONT, yaw = p.yaw}


static func release(id: String, npc_id: int) -> void:
	_taken.get(id, {}).erase(npc_id)


static func release_all(npc_id: int) -> void:
	for t: Dictionary in _taken.values():
		t.erase(npc_id)

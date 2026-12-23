extends RefCounted
## Места главы. Старое: server/Story/Places. Место: {pos (studs), yaw}; -Z места смотрит вперёд по движению.

const RUN := 30.0 ## половина прямого куска 60 studs

var game: Game
var _own := {} ## запомненное за эту главу


static func offset(place: Dictionary, x: float, z: float, turn := 0.0) -> Dictionary:
	return {pos = place.pos + Basis(Vector3.UP, place.yaw) * Vector3(x, 0, z), yaw = place.yaw + turn}


## ближайшая к pos точка своей половины на связи не короче 60 studs, не во дворе; {} если нет
static func pick(graph: Variant, pos: Vector3, y: float) -> Dictionary:
	var out := {}
	var best := INF
	for l: Variant in graph.links:
		if l == null or l.len < 2.0 * RUN or (l.flags & (8 + 16)) != 0:
			continue
		var a: Vector3 = graph.nodes[l.a].pos
		var b: Vector3 = graph.nodes[l.b].pos
		if absf(a.x - pos.x) > 600.0 or absf(a.z - pos.z) > 600.0:
			continue
		for dir: int in [1, -1]:
			var count: int = l.fwd if dir > 0 else l.back
			if count == 0:
				continue
			var s := a if dir > 0 else b
			var e := b if dir > 0 else a
			var u := Vector2(e.x - s.x, e.z - s.z) / float(l.len)
			var off: float = l.median / 2.0 + count * l.w / 2.0 if l.fwd > 0 and l.back > 0 else 0.0
			var o := Vector2(s.x - u.y * off, s.z + u.x * off)
			var t := clampf((Vector2(pos.x, pos.z) - o).dot(u), RUN, l.len - RUN)
			var p := o + u * t
			var d := p.distance_squared_to(Vector2(pos.x, pos.z))
			if d < best:
				best = d
				out = {pos = Vector3(p.x, y, p.y), yaw = atan2(-u.x, -u.y)}
	return out


func get_place(name_: String) -> Dictionary:
	if _own.has(name_):
		return _own[name_]
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/story_places.json"))
	var p: Variant = data.get(name_) if data is Dictionary else null
	if not p is Dictionary:
		return {}
	return {pos = Vector3(p.x, p.y, p.z), yaw = p.yaw}


func set_place(name_: String, place: Dictionary) -> void:
	_own[name_] = place


## такой же ноль в ближайшей точке дороги к pos (studs); yaw на случай, если графа дорог нет
func along(graph: Variant, pos: Vector3, yaw: float) -> Dictionary:
	var found: Dictionary = pick(graph, pos, get_place("start").pos.y) if graph else {}
	return found if not found.is_empty() else {pos = pos, yaw = yaw}

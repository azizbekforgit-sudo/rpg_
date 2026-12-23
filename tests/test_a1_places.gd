extends RefCounted
## A1-2: точки жителей и пешие дорожки у новых зданий не внутри стен и никуда не оборваны.

const S := 1.0 / 3.571
# здание: центр x, z (studs), поворот, стены x от, до, z от, до (м по осям здания)
const WALLS := [
	[1969.4, 3509.0, -68.9, -43.0, 43.0, -31.0, 22.0],
	[1369.8, 3753.3, 111.2, -34.0, 34.0, -38.0, 30.0],
	[322.7, 1213.3, 111.7, -77.0, 77.0, -24.0, 24.0],
]
const POINTS := ["door19", "door20", "photo4", "photo5", "photo6", "music1", "door15", "sport1", "sport2", "sport3", "sport4", "door24", "door25", "post2"]


static func _inside(at: Vector2) -> bool:
	for i in WALLS.size():
		var w: Array = WALLS[i]
		var d := at - Vector2(w[0], w[1]) * S
		var a := deg_to_rad(w[2])
		var x := d.x * cos(a) - d.y * sin(a)
		var z := d.x * sin(a) + d.y * cos(a)
		if x > w[3] and x < w[4] and z > w[5] and z < w[6] and not (i == 2 and absf(x - 29.0) < 3.0): # проход под барабаном
			return true
	return false


func test_points(t: Object) -> void:
	Poi.points = []
	FootGraph.load_data(JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/foot_graph.json")))
	for id: String in POINTS:
		var p := Poi.get_point(id)
		t.ok(not p.is_empty(), id + ": нет точки")
		if p.is_empty():
			continue
		var at := Vector2(p.pos.x, p.pos.z)
		t.ok(not _inside(at), id + ": внутри стены")
		var n := FootGraph.nearest(p.pos)
		t.ok(n > 0 and Vector2(FootGraph.pos[n].x, FootGraph.pos[n].z).distance_to(at) < 6.0, id + ": дорожка дальше 6 м")
		# от точки по дорожкам можно уйти в город (а не только по своему кусочку)
		var seen := {n: true}
		var todo := [n]
		while not todo.is_empty() and seen.size() < 500:
			for nb: int in FootGraph.neighbors(todo.pop_back()):
				if not seen.has(nb):
					seen[nb] = true
					todo.append(nb)
		t.ok(seen.size() >= 500, id + ": тупик, узлов всего %d" % seen.size())


func test_links(t: Object) -> void:
	FootGraph.load_data(JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/foot_graph.json")))
	var bad: Array[String] = []
	for a in range(1, FootGraph.pos.size()):
		for b: int in FootGraph.neighbors(a):
			if b < a:
				continue
			var from := Vector2(FootGraph.pos[a].x, FootGraph.pos[a].z)
			var to := Vector2(FootGraph.pos[b].x, FootGraph.pos[b].z)
			var steps := ceili(from.distance_to(to) / 0.5)
			for i in steps + 1:
				if _inside(from.lerp(to, float(i) / maxi(steps, 1))):
					bad.append("%d-%d" % [a, b])
					break
	t.ok(bad.is_empty(), "связи сквозь стены: " + str(bad.slice(0, 20)))

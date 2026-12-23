extends RefCounted
## A1-2: точки жителей и пешие дорожки у новых зданий не внутри стен и никуда не оборваны.

const S := 1.0 / 3.571
const T := preload("res://scripts/cars/traffic_core.gd")
const G := preload("res://scripts/cars/road_graph.gd")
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


## A1-3: в prop_index не осталось записей под зданиями (пятна без проходов)
func test_no_ghost_props(t: Object) -> void:
	var bad: Array[String] = []
	for row: Array in JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/prop_index.json")):
		if _inside(Vector2(row[2], row[3]) * S):
			bad.append("%s %d" % [row[1], int(row[0])])
	t.ok(bad.is_empty(), "предметы внутри зданий: " + str(bad.slice(0, 20)))


## A1-4: на проезде перед спортом (связи 5112, 5404, 5405) нет ступеней, клумб и букв в 2.1 м от оси.
## Наклонные плиты (пандусы у лестниц) не считаются: у дороги их край лежит на земле.
func test_drive_is_clear(t: Object) -> void:
	var bad: Array[String] = []
	for kind: String in ["SportPalace", "SportSquare"]:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/rooms/%s.json" % kind))
		for g: Dictionary in data.GROUPS:
			for d: Array in g.parts:
				if float(d[4]) - float(d[1]) / 2 > 2.0 / S or (float(d[4]) + float(d[1]) / 2) * S < 0.25:
					continue # выше машины или плоская плита
				if d.size() > 8 and float(d[8]) != 0.0:
					continue # пандус
				var turn := Basis.IDENTITY
				if d.size() > 8:
					turn = Basis.from_euler(Vector3(deg_to_rad(d[8]), deg_to_rad(d[9]), deg_to_rad(d[10])), EULER_ORDER_XYZ)
				for id: int in [5112, 5404, 5405]:
					var link: Dictionary = G.links[id]
					for k in 41:
						var at: Vector3 = (G.nodes[link.a].pos as Vector3).lerp(G.nodes[link.b].pos, k / 40.0) * S
						var w := Vector2(at.x, at.z) - Vector2(1369.8, 3753.3) * S
						var a := deg_to_rad(111.2)
						var here := Vector3(w.x * cos(a) - w.y * sin(a), 0, w.x * sin(a) + w.y * cos(a))
						var rel := turn.inverse() * (here - Vector3(d[3], 0, d[5]) * S)
						if absf(rel.x) < absf(float(d[0])) * S / 2 + 2.1 and absf(rel.z) < absf(float(d[2])) * S / 2 + 2.1 \
								and absf(rel.x) - float(d[0]) * S / 2 < 2.1 and absf(rel.z) - float(d[2]) * S / 2 < 2.1:
							bad.append("%s %s связь %d" % [kind, str(d.slice(0, 6)), id])
							break
	t.ok(bad.is_empty(), "на проезде: " + str(bad.slice(0, 6)))


## A1-4: 3 минуты трафика вокруг спорта, никто не застрял
func test_drive_traffic(t: Object) -> void:
	var core := T.new()
	core.rnd.seed = 11
	var here := Vector3(1369.8, 0, 3753.3)
	var near: Array = range(1, G.links.size()).filter(func(i: int) -> bool:
		return (G.nodes[G.links[i].a].pos as Vector3).distance_to(here) < 450.0 and G.links[i].len > 30)
	for id: int in [5112, 5404, 5405]:
		core.add(id, 1, 1.0)
	var stuck := {}
	var on_drive := {}
	for n in 1800:
		core.step(0.1, n * 0.1)
		for _i in 20:
			if core.cars.size() >= 25:
				break
			var id: int = near[core.rnd.randi() % near.size()]
			core.add(id, 1 if G.lane_count(id, 1) > 0 else -1, core.rnd.randf() * G.links[id].len)
		for c in core.cars.values():
			if Vector2(c.pos.x - here.x, c.pos.z - here.z).length() < 260.0 and c.stopped > 40.0:
				stuck[c.id] = c.reason
			if c.lane.link in [5112, 5404, 5405]:
				on_drive[c.id] = true
	print("  проезд у спорта: по нему прошло машин ", on_drive.size(), ", застряло ", stuck.size(), ", ушло из заторов ", core.gone)
	t.ok(stuck.is_empty(), "застрявшие: " + str(stuck))
	t.ok(on_drive.size() > 0, "по проезду никто не ездил")

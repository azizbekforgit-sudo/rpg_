extends RefCounted
## road_graph.gd против старого RoadGraph (tools/team/luau.mjs) и маршрут по настоящему графу.

const G := preload("res://scripts/cars/road_graph.gd")
const L := preload("res://scripts/game/drive_logic.gd")
const Places := preload("res://scripts/game/places.gd")


# после районов (tools/port/district_roads.py) часть связей убрана, номера сдвинулись. Места, расстояния и полосы прежние
func test_reference(t: Object) -> void:
	t.ok(G.nodes.size() == 8579 and G.links.size() == 8583, "узлы и связи")
	for row: Array in [[714.4, 1329.7, 3563, 0.852, 7.466, 702.20, 1251.09], [1029.5, 2135.3, 4039, 0.476, 2.516, 1031.35, 2106.85],
			[0, 0, 2938, 0.255, 168.068, -55.58, -165.32], [-500, 300, 3123, 0.104, 79.544, -493.63, 377.96]]:
		var near: Dictionary = G.nearest_link(Vector3(row[0], 0, row[1]))
		t.ok(near.link == row[2], "связь %d" % row[2])
		t.near(near.t, row[3], 0.002, "t")
		t.near(near.dist, row[4], 0.06, "расстояние")
		var p: Vector3 = G.lane_point(near.link, 1, 0.3)[0]
		t.near(p.x, row[5], 0.06, "полоса x")
		t.near(p.z, row[6], 0.06, "полоса z")
		t.ok(G.exits(G.links[near.link].b, near.link).size() == 1, "выходы")


func test_route_and_places(t: Object) -> void:
	var places: RefCounted = Places.new()
	var from: Vector3 = places.get_place("start").pos
	var to: Vector3 = places.get_place("drop").pos
	var look := Basis(Vector3.UP, places.get_place("start").yaw) * Vector3.FORWARD
	var way: Array = L.route(G, from, look, to)
	t.ok(way.size() > 2 and way.back() == to, "маршрут к drop: %d точек" % way.size())
	var t0 := Time.get_ticks_usec()
	for name_: String in ["library", "taxi", "yard_1", "yard_2", "yard_3", "start"]:
		var far: Array = L.route(G, to, -look, places.get_place(name_).pos)
		t.ok(far.size() > 1 or name_ == "start", "маршрут до %s: %d" % [name_, far.size()])
	t.ok(Time.get_ticks_usec() - t0 < 400000, "6 маршрутов за %d мс" % ((Time.get_ticks_usec() - t0) / 1000))
	var length := 0.0
	var at := from
	for p: Vector3 in way:
		length += at.distance_to(p)
		at = p
	t.ok(length < from.distance_to(to) * 1.6, "не кругом: %.0f из %.0f" % [length, from.distance_to(to)])
	var zero: Dictionary = places.along(G, from, 0.0)
	# как старый pick: ось своей проезжей части, не ближе 30 studs от конца связи
	t.ok(zero.pos.distance_to(from) < 25.0, "along у start: %.1f" % zero.pos.distance_to(from))
	# та же улица, в любую сторону: along без взгляда сам выбирает направление
	t.near(absf(sin(zero.yaw - places.get_place("start").yaw)), 0, 0.03, "угол start")

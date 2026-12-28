extends RefCounted
## Дороги полицейских задач: кольцо погони 2–3 км по широким дорогам без разворотов, беглец не съезжает и не стоит дольше 6 с,
## пост радара у самой дороги, колонна доезжает.

const Rail := preload("res://scripts/work/police/rail.gd")
const G := preload("res://scripts/cars/road_graph.gd")
const Work_ := preload("res://scripts/work/work.gd")
const Pursuit := preload("res://scripts/work/police/pursuit.gd")
const DT := 0.1
const OFF := 2.0 ## м: на столько линия может срезать край в повороте


func _variants(id: String) -> Array:
	for row: Dictionary in Work_.read_jobs().police.tasks:
		if row.id == id:
			return row.variants
	return []


## м от края дороги наружу; меньше нуля: на дороге
static func _outside(p: Vector3) -> float:
	var near: Dictionary = G.nearest_link(p / U.STUD)
	var l: Dictionary = G.links[near.link]
	return near.dist * U.STUD - ((l.fwd + l.back) * l.w + l.median) * 0.5 * U.STUD


func _worst(path: PackedVector3Array) -> float:
	var worst := -INF
	for p: Vector3 in path:
		worst = maxf(worst, _outside(p))
	return worst


func test_loops(t: Object) -> void:
	for v: Dictionary in _variants("pursuit"):
		var links: Array = Rail.road(v.loop, true)
		t.ok(not links.is_empty(), "погоня %s: дорога есть" % v.id)
		var yards := links.filter(func(l: Array) -> bool: return G.links[l[0]].speed == 0).size()
		t.ok(yards == 0, "погоня %s: дворов %d" % [v.id, yards])
		var path := Rail.through(v.loop, true, Pursuit.LAPS)
		var sums := Rail.Convoy.lengths(path)
		var lap := sums[-1] / Pursuit.LAPS
		t.ok(lap > 2000.0 and lap < 3400.0, "погоня %s: круг %d м" % [v.id, lap])
		t.ok(_worst(path) < OFF, "погоня %s: линия вне дороги на %.1f м" % [v.id, _worst(path)])
		var sharp := 0
		for s in range(10, int(sums[-1]) - 10, 5):
			if (Rail.Convoy.point(path, sums, s - 8.0)[1] as Vector3).dot(Rail.Convoy.point(path, sums, s + 8.0)[1]) < -0.5:
				sharp += 1
		t.ok(sharp == 0, "погоня %s: разворотов %d" % [v.id, sharp])
		# 4 минуты со всеми рывками: конца линии не достигнет и нигде не встанет
		var limits := Rail.pace(path, sums, 40.0 * Pursuit.BURST, 40.0 * Pursuit.TURN)
		var at := 6.0
		var speed := 0.0
		var stand := 0.0
		var worst := 0.0
		for i in int(Pursuit.TIME / DT):
			var want := minf(40.0 * Pursuit.TOP, limits[clampi(sums.bsearch(at), 0, limits.size() - 1)])
			speed = move_toward(speed, want, DT * (Rail.GAIN if want > speed else Rail.BRAKE))
			at += speed * DT
			stand = stand + DT if speed < 1.0 else 0.0
			worst = maxf(worst, stand)
		t.ok(worst < 6.0, "погоня %s: стоит %.1f с" % [v.id, worst])
		t.ok(at < sums[-1] - 50.0, "погоня %s: линия кончилась на %d из %d м" % [v.id, at, sums[-1]])
		print("      погоня ", v.id, ": круг ", int(lap), " м, за 4 минуты ", int(at), " м")


func test_radar_posts(t: Object) -> void:
	for v: Dictionary in _variants("radar"):
		var path := Rail.through([v.from, v.to])
		t.ok(path.size() > 3, "радар %s: дорога есть" % v.id)
		if path.size() < 4:
			continue
		var sums := Rail.Convoy.lengths(path)
		var post := Vector3(v.at[0], 0, v.at[1])
		var best := INF
		var at := 0.0
		var right := 0.0
		for s in int(sums[-1]):
			var p := Rail.Convoy.point(path, sums, s)
			var d := Vector2(p[0].x - post.x, p[0].z - post.z)
			if d.length() < best:
				best = d.length()
				at = s
				right = (post - p[0]).dot((p[1] as Vector3).cross(Vector3.UP))
		t.ok(best > 2.0 and best < 8.0 and right > 0.0, "радар %s: до полосы %.1f м, справа %.1f" % [v.id, best, right])
		t.ok(_outside(post) > 0.8, "радар %s: пост на дороге" % v.id)
		t.ok(at > 160.0 and sums[-1] - at > 130.0, "радар %s: до поста %d м, после %d м" % [v.id, at, sums[-1] - at])
		t.ok(_worst(path) < OFF, "радар %s: линия вне дороги на %.1f м" % [v.id, _worst(path)])


func test_escort_roads(t: Object) -> void:
	for v: Dictionary in _variants("escort"):
		var path := Rail.through(v.road)
		var long: float = Rail.Convoy.lengths(path)[-1] if path.size() > 1 else 0.0
		t.ok(long > 500.0 and long < 2600.0, "колонна %s: дорога %d м" % [v.id, long])
		t.ok(path.size() < 2 or _worst(path) < OFF, "колонна %s: линия вне дороги на %.1f м" % [v.id, _worst(path)])
		print("      колонна ", v.id, ": ", int(long), " м")

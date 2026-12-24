extends RefCounted
## Impact, Dents и журнал ударов против чисел из старого Luau.
const R := preload("res://scripts/cars/crash_rules.gd")


func _b(x: float, z: float, lx: float, lz: float, vx: float, vz: float, m: float) -> Dictionary:
	return R.body(Vector3(x, 0, z), Vector3(lx, 0, lz), 3, 8, Vector3(vx, 0, vz), m)


func _side(t: Object, s: Dictionary, ref: Array, what: String) -> void:
	t.near(s.vel.x, ref[0], 0.001, what + " vx")
	t.near(s.vel.z, ref[1], 0.001, what + " vz")
	t.near(s.spin, ref[2], 0.001, what + " spin")
	t.near(s.dv, ref[3], 0.001, what + " dv")
	t.ok(s.zone == ref[4], what + " зона " + s.zone)


func test_resolve(t: Object) -> void:
	var r: Array = R.resolve(_b(0, 0, 0, -1, 0, -60, 1), _b(0, -15.8, 0, -1, 0, 0, 1))
	_side(t, r[0], [0, -27.6, 0, 32.4, "F"], "лоб a")
	_side(t, r[1], [0, -32.4, 0, 32.4, "B"], "лоб b")
	r = R.resolve(_b(0, 0, 0, -1, 0, -60, 1), _b(2, -11, 1, 0, 0, 0, 3.5))
	_side(t, r[0], [0, -9.6, 0, 50.4, "F"], "в грузовик a")
	_side(t, r[1], [0, -14.4, -1.1836, 14.4, "R"], "в грузовик b")
	r = R.resolve(_b(0, 0, 0, -1, 10, -40, 1.1), _b(5.8, -4, 0, -1, -5, -20, 0.6))
	_side(t, r[0], [4.2824, -38.9412, 0.1238, 5.8149, "R"], "бортом a")
	_side(t, r[1], [5.4824, -21.9412, 0.2269, 10.6606, "L"], "бортом b")
	_side(t, R.wall(_b(0, 0, 0, -1, 8, -50, 1), Vector3(2, 0, -8), Vector3(0, 0, -1)), [0, 2.5, -1.6429, 53.106, "FR"], "стена")
	t.ok(R.side(_b(0, 0, 0, -1, 0, 0, 1), Vector3(0, 0, 20)) == "F" and R.side(_b(0, 0, 0, -1, 0, 0, 1), Vector3(15, 0, 1)) == "L", "сторона помехи")


func test_dents(t: Object) -> void:
	t.near(R.depth(20), 0.4922, 0.0001, "глубина 20")
	t.near(R.depth(60), 1.3897, 0.0001, "глубина 60")
	t.near(R.depth(200), 2.12, 0.0001, "глубина 200")
	var r := R.Rng.new(77)
	t.near(r.next(), 0.0018, 0.0001, "rng 1")
	t.near(r.next(), 0.6325, 0.0001, "rng 2")
	var one := func(d: float) -> Dictionary: return R.door([{zone = "L", depth = d, seed = 1}], "L", "F")
	t.ok(one.call(0.3).is_empty() and one.call(2.1).state == "off" and one.call(1.7).state == "hang", "состояния двери")
	t.near(one.call(0.9).angle, 7.6667, 0.001, "угол двери")
	t.near(R.lid([{zone = "F", depth = 1.2, seed = 1}], "F"), 15.2857, 0.001, "капот")
	t.near(R.lid([{zone = "BL", depth = 1.0, seed = 1}], "B"), 10.4286, 0.001, "багажник")
	var f: Dictionary = R.frame([{zone = "FR", depth = 1.5, seed = 1}, {zone = "L", depth = 0.5, seed = 1}])
	t.near(f.skew, 1.0, 0.001, "перекос")
	t.near(f.camber.FR, 0.1484, 0.0001, "развал")
	t.near(f.pull, 0.0393, 0.0001, "увод")
	t.near(R.press(1.5, 1, 1), 0.5999, 0.0001, "вмятина")
	var c: Vector2 = R.corner([{zone = "FR", depth = 1.5, seed = 1}, {zone = "FL", depth = 0.4, seed = 1}], "F")
	t.ok(absf(c.x - 1.1) < 0.001 and absf(c.y - 0.15) < 0.001, "капот ведёт вбок")
	var p: Array = R.patches({zone = "FR", depth = 1.4, seed = 5}, 3, 8, 2)
	t.near(p.size(), 7, 0, "число сколов")
	t.near(p[0].pos.x, 2.3987, 0.001, "скол x")
	t.near(p[0].shade, 0.6362, 0.001, "скол тень")
	t.near(p[1].pos.z, -7.3074, 0.001, "скол 2")


func test_journal(t: Object) -> void:
	var list := []
	t.ok(not R.apply(list, "F", 9, 1) and R.apply(list, "F", 60, 1), "порог 9")
	t.near(list.size(), 3, 0, "зона и две соседние")
	R.apply(list, "F", 60, 4)
	t.near(R.depth_of(list, "F"), minf(2.2, R.depth(60) * 1.35), 0.001, "повтор складывается")
	t.ok(R.front(list) > 2.0, "пар после двух лобовых")


## задача 62: въехал в стоящую, урон получают обе
func test_hit_parked(t: Object) -> void:
	for mass: float in [1.1, 3.5]:
		var r: Array = R.resolve(_b(0, 0, 0, -1, 0, -53, 1.1), _b(0, -15.8, 0, -1, 0, 0, mass))
		t.ok(R.depth(r[0].dv) > 0.0 and R.depth(r[1].dv) > 0.0, "мнутся обе, масса второй %.1f" % mass)


## план 5: вмятина ровно в точке касания, дальняя зона целая
func test_point(t: Object) -> void:
	var list := []
	t.ok(R.apply_at(list, Vector3(3, 0, -1), 3, 8, 40, 1) and list.size() == 1, "один удар, одна вмятина")
	t.ok(list[0].zone == "R" and (list[0].at as Vector3).distance_to(Vector3(3, 0, -1)) < 0.01, "точка сохранена")
	t.near(R.depth_of(list, "BR"), 0.0, 0.001, "задний угол целый")
	R.apply_at(list, Vector3(2.9, 0, -1.5), 3, 8, 40, 2)
	t.near(list.size(), 1, 0, "рядом углубляет")
	R.apply_at(list, Vector3(-3, 0, 7), 3, 8, 40, 3)
	t.ok(list.size() == 2 and list[1].zone == "BL", "другой угол отдельно")
	var a: Array = R.on_skin(Vector3(2.4, 0, -8.2), 3, 8)
	t.ok(a[0].z == -8 and a[1].z < 0 and a[1].x > 0, "у угла мнёт по диагонали")


## план 5: лёгкий удар управление не меняет, тяжёлый заметно
func test_levels(t: Object) -> void:
	var at := func(dv: float) -> Array:
		var list := []
		R.apply_at(list, Vector3(3, 0, -8), 3, 8, dv, 1)
		return list
	t.ok(R.level([]) == 0 and R.level(at.call(20)) == 1 and R.level(at.call(55)) == 2 and R.level(at.call(90)) == 3, "уровни")
	t.near(R.pull(at.call(20), 1, 3, 8), 0.0, 0.0001, "лёгкий не уводит")
	t.ok(R.pull(at.call(90), 3, 3, 8) > R.pull(at.call(55), 2, 3, 8), "тяжёлый уводит сильнее")
	t.near(CarPhysics.calm_share(0.001, 0.8, 0.45), 1.0, 0.001, "сцепление вернулось плавно")

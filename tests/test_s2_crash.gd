extends RefCounted
## Impact против чисел из старого Luau.
const R := preload("res://scripts/cars/crash_rules.gd")
const Crash := preload("res://scripts/cars/crash.gd")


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


## въехал в стоящую: удар получают обе
func test_hit_parked(t: Object) -> void:
	for mass: float in [1.1, 3.5]:
		var r: Array = R.resolve(_b(0, 0, 0, -1, 0, -53, 1.1), _b(0, -15.8, 0, -1, 0, 0, mass))
		t.ok(r[0].dv > 9.0 and r[1].dv > 9.0, "удар у обеих, масса второй %.1f" % mass)


## план 25: герой за рулём переживает несколько сильных ударов
func test_driver(t: Object) -> void:
	for row: Array in [[40, 0], [97, 19], [100, 20], [300, 35]]:
		t.near(Crash.driver_harm(row[0]), row[1], 0.5, "водителю при %d км/ч" % row[0])


func test_calm(t: Object) -> void:
	t.near(CarPhysics.calm_share(0.001, 0.8, 0.45), 1.0, 0.001, "сцепление вернулось плавно")

extends RefCounted
## Физика машин против эталона из старого Luau (.agents/team1/tmp/s2_ref.luau), числа в studs.
## Занос купе: сцепление сзади теперь 0,72, а не 0,6 (tests/test_s2_feel.gd)

const DT := 1.0 / 60.0


func test_wheel_accel(t: Object) -> void:
	# вид, перед, газ, ручник, park, drift, boost, forward, long, lat, hold, calm, вдоль, поперёк
	var cases := [
		["gentra", true, 1, false, false, false, 0, 0, 0, 0, 1, 1, 52.0, 0.0],
		["gentra", false, 1, false, false, false, 0, 60, 60, 3, 1, 1, 0.0, -45.0],
		["sedan", true, -1, false, false, false, 0, 80, 80, 0, 1, 1, -48.4, 0.0],
		["coupe", false, 1, false, false, true, 0, 70, 70, 25, 0.9, 1, 33.18325, -20.261449],
		["supercar", true, 1, false, false, false, 55, 150, 150, 1, 1.2, 1, 81.585366, -15.0],
		["truck", false, 0, true, false, false, 0, 40, 40, 8, 1, 1, -26.055501, -39.164684],
		["monster", true, 0, false, false, false, 0, 30, 30, -4, 0.6, 0.5, -5.0, 15.6],
		["taxi", false, -1, false, false, false, 0, -10, -10, 0, 1, 1, 0.0, 0.0],
		["pickup", false, 0, false, true, false, 0, 0.5, 0.5, 0.4, 1, 1, -24.0, -19.2],
		["tiny_car", true, 0.5, false, false, false, 0, 20, 18, 6, 1, 0.3, 6.331765, -14.608661],
	]
	for c: Array in cases:
		var a := CarPhysics.wheel_accel(CarPhysics.config(c[0]), c[1],
			{throttle = float(c[2]), handbrake = c[3], park = c[4], drift = c[5], boost = float(c[6])},
			c[7], c[8], c[9], DT, c[10], c[11])
		t.near(a[0], c[12], 0.0001, str(c[0], " вдоль"))
		t.near(a[1], c[13], 0.0001, str(c[0], " поперёк"))


func test_springs(t: Object) -> void:
	for c: Array in [["gentra", 1.0, 1.0, 0.0, 100.0], ["gentra", 1.6, 1.0, -5.0, 211.0], ["monster", 2.0, 1.5, 8.0, 153.5],
			["truck", 1.9, 0.5, -20.0, 447.0], ["coupe", 0.2, 0.9, 30.0, 0.0]]:
		t.near(CarPhysics.spring_force(CarPhysics.config(c[0]), 100, 20, c[1], c[2], c[3]), c[4], 0.0001, c[0])
	for c: Array in [[0.0, 0.0], [0.5, 50.0], [1.6, 160.0], [1.9, 207.045455], [2.2, 302.5]]:
		t.near(CarPhysics.spring(100, c[0], 2.2), c[1], 0.0001, "пружина %s" % c[0])


func test_steer(t: Object) -> void:
	for c: Array in [["gentra", 1.0, 0.0, 9.6, 0.593412], ["gentra", 1.0, 60.0, 9.6, 0.155794],
			["sedan", -0.5, 130.0, 9.6, -0.015645], ["truck", 1.0, 30.0, 22.0, 0.427606], ["tiny_car", 1.0, 80.0, 7.0, 0.058122]]:
		t.near(CarPhysics.steer_target(CarPhysics.config(c[0]), c[1], c[2], c[3]), c[4], 0.00001, c[0])


func test_steer_rate(t: Object) -> void:
	var c := CarPhysics.config("sedan")
	t.ok(CarPhysics.steer_rate(c, 0.0) > CarPhysics.steer_rate(c, 60.0) and CarPhysics.steer_rate(c, 60.0) > CarPhysics.steer_rate(c, 120.0), "на малой скорости руль быстрее")


func test_reach(t: Object) -> void:
	t.near(CarPhysics.reach([2.3, -1.0, -1.0], 1.2, 2.2, 1.0)[0], 1.1, 0.001, "центральный луч")
	t.near(CarPhysics.reach([-1.0, -1.0, -1.0], 1.2, 2.2, 1.0)[1], -1, 0, "в воздухе")
	t.near(CarPhysics.reach([3.4, 0.2, -1.0], 1.2, 2.2, 1.0)[1], 0, 0, "стена не дорога")

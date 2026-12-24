extends RefCounted
## Шаги посадки и путь к двери как в EnterMachine.


func _walk(jack: bool, climb: bool) -> Array:
	var E: GDScript = load("res://scripts/cars/enter.gd")
	var s: Dictionary = E.machine_start(0.0, jack, climb)[0]
	s = E.machine_step(s, "arrived", 0.5)[0]
	var names := [s.name]
	var now := 0.5
	while not E.finished(s) and now < 20.0:
		now += 0.05
		var next: Dictionary = E.machine_step(s, "tick", now)[0]
		if next.name != s.name:
			names.append(next.name)
		s = next
	return names


func test_steps(t: Object) -> void:
	t.ok(_walk(false, false) == ["align", "reach", "half", "drive", "done"], "обычная посадка")
	t.ok(_walk(true, true) == ["align", "reach", "jack", "climb", "half", "drive", "done"], "угон в высокую")


func test_cancel(t: Object) -> void:
	var E: GDScript = load("res://scripts/cars/enter.gd")
	var s: Dictionary = E.machine_start(0.0, false, false)[0]
	var late: Array = E.machine_step(s, "tick", 2.0)
	t.ok(late[0].name == "drive" and late[1] == ["seat", "close_door"], "2 с не дошёл: сразу за руль")
	late = E.machine_step(E.machine_start(0.0, true, false)[0], "rush", 0.0)
	t.ok(late[1] == ["jack", "seat", "close_door"], "занято: сначала высадить")
	t.near(E.hull_distance(Transform3D(), Vector3(1, 1, 2), Vector3(4, 0, 6)), 5.0, 0.001, "до угла кузова")
	s = E.machine_step(E.machine_step(s, "arrived", 0.1)[0], "tick", 0.3)[0]
	var out: Array = E.machine_step(s, "input", 0.4)
	t.ok(s.name == "reach" and out[1] == ["close_door", "cleanup"], "пошёл сам: дверь закрыть")
	t.ok(not E.can_start(12.0, false) and E.can_start(12.0, true), "скорость: 10 и 15")
	t.near(E.bail_damage(80.0), 30.0, 0.001, "урон прыжка")


func test_path(t: Object) -> void:
	var E: GDScript = load("res://scripts/cars/enter.gd")
	t.near(E.path(Vector2(-8, 0), Vector2(-5, 0), 3, 8).size(), 1, 0, "своя сторона: прямо")
	var other: Array = E.path(Vector2(8, 1), Vector2(-5, 0), 3, 8)
	t.near(other.size(), 3, 0, "чужая сторона: в обход конца")
	t.ok(other[0] == Vector2(4.5, 9.5) and other[1] == Vector2(-4.5, 9.5), "точки обхода")

extends RefCounted
## План 25: места машин в погоне (pursuit.gd).

const Pursuit := preload("res://scripts/game/pursuit.gd")


func test_roles(t: Object) -> void:
	var at := {a = Vector2(0, -9), b = Vector2(3, 1), c = Vector2(0, 12), d = Vector2(0, -25)}
	var three := Pursuit.roles({a = at.a, b = at.b, c = at.c}, 3)
	t.ok(three == {a = "tail", b = "side", c = "front"}, "три звезды: коробочка, %s" % [three])
	var four := Pursuit.roles(at, 4)
	t.ok(four.c == "front" and four.b == "side" and four.a == "ram" and four.d == "tail", "четыре: таранит ближняя сзади, %s" % [four])
	var two := Pursuit.roles({a = at.a, d = at.d}, 2)
	t.ok(two == {a = "cut", d = "tail"}, "две звезды: одна подрезает, %s" % [two])
	t.ok(Pursuit.roles({}, 5).is_empty(), "машин нет")

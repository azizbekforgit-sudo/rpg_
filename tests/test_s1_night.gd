extends RefCounted
## Ночь (задача 12): темнота по часам и солнце.

const Night := preload("res://scripts/world/night.gd")


func test_dark(t: Object) -> void:
	t.near(Night.dark(12.0), 0, 0, "днём светло")
	t.near(Night.dark(21.5), 1, 0, "в 21:30 ночь")
	t.near(Night.dark(3.0), 1, 0, "глубокая ночь")
	t.near(Night.dark(18.5), 0.5, 0.01, "середина сумерек")


func test_sun(t: Object) -> void:
	var a := Night.sun_angle(16.6)
	t.near(a.x, -27.0, 1.0, "наклон как в карте")
	t.near(a.y, -56.8, 0.1, "после полудня солнце на западе")

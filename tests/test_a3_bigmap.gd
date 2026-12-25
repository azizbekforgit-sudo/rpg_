extends RefCounted
## Большая карта: масштаб при открытии и список меток.

const BigMap := preload("res://scripts/game/bigmap.gd")


func test_fit(t: Object) -> void:
	var size := Vector2(1280, 720)
	t.near(BigMap.fit(10.0, size, 1.0), BigMap.NEAR, 0.001, "цель рядом: обычный вид")
	t.ok(BigMap.fit(2000.0, size, 1.0) * 2000.0 <= 720.0, "цель далеко: оба на экране")
	t.near(BigMap.fit(99999.0, size, 1.0), BigMap.FAR, 0.001, "дальше общего вида не отъезжает")


func test_names(t: Object) -> void:
	for key: String in BigMap.NAMES:
		t.ok(BigMap.NAMES[key].size() == 2, "два языка: " + key)

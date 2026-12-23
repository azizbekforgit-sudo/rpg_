extends RefCounted
## Кнопки телефона не налезают друг на друга и не выходят за экран; все действия есть.

const T := preload("res://scripts/game/touch.gd")


func test_layout(t: Object) -> void:
	for size: Vector2 in [Vector2(889, 400), Vector2(711, 400)]:
		for mode: String in ["car", "foot"]:
			var names: Array = T.ITEMS.keys().filter(func(n: String) -> bool: return T.ITEMS[n][7] == mode)
			for i in names.size():
				var a: Rect2 = T.rect(names[i], size)
				t.ok(Rect2(Vector2.ZERO, size).encloses(a), "%s на экране %s" % [names[i], size])
				var middle := Rect2(size.x * 0.35, 0, size.x * 0.3, size.y)
				t.ok(not middle.intersects(a), "%s в середине экрана %s" % [names[i], size])
				for k in range(i + 1, names.size()):
					var b: Rect2 = T.rect(names[k], size)
					var apart: float = a.get_center().distance_to(b.get_center()) - (a.size.x + b.size.x) / 2.0
					t.ok(apart > -4.0, "%s и %s налезают на %.0f dp" % [names[i], names[k], -apart])
	for name_: String in T.ITEMS:
		t.ok(InputMap.has_action(T.ITEMS[name_][5]), "действие " + T.ITEMS[name_][5])
	t.near(T.dp_scale(Vector2(1600, 720)), 1.8, 0.001, "масштаб")


## скрытые кнопки не должны отпускать клавиши игрока
func test_release_keeps_keys(t: Object) -> void:
	var touch: Object = load("res://scripts/game/touch.gd").new()
	Input.action_press("move_forward")
	touch.release_all()
	Input.flush_buffered_events()
	t.ok(Input.is_action_pressed("move_forward"), "без пальцев на экране газ остаётся нажатым")
	Input.action_release("move_forward")
	touch.free()

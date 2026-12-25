extends RefCounted
## Кнопки телефона не налезают друг на друга и не выходят за экран; все действия есть.

const T := preload("res://scripts/game/touch.gd")


func test_layout(t: Object) -> void:
	for size: Vector2 in [Vector2(889, 400), Vector2(711, 400)]:
		for mode: String in ["car", "foot"]:
			var names: Array = T.ITEMS.keys().filter(func(n: String) -> bool: return T.ITEMS[n][7] in [mode, "any"])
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


## карта не лежит на джойстике и кнопках, какое бы качество ни выбрали после запуска
func test_map_clear_of_stick(t: Object) -> void:
	var hud := preload("res://scripts/game/hud.gd")
	for quality: String in ["phone", "pc"]:
		var phone: bool = hud.phone_layout(quality, true)
		for size: Vector2 in [Vector2(889, 400), Vector2(711, 400)]:
			var map: Rect2 = hud.map_rect(size, phone)
			var gap: float = map.get_center().distance_to(T.stick_base(size)) - map.size.x / 2.0 - T.STICK
			t.ok(gap > 0.0, "карта на джойстике: %s %s, %.0f dp" % [quality, size, gap])
			for name_: String in T.ITEMS:
				var b: Rect2 = T.rect(name_, size)
				var apart: float = map.get_center().distance_to(b.get_center()) - (map.size.x + b.size.x) / 2.0
				t.ok(apart > -4.0, "карта на кнопке %s: %s, %.0f dp" % [name_, size, apart])


## скрытые кнопки не должны отпускать клавиши игрока
func test_release_keeps_keys(t: Object) -> void:
	var touch: Object = load("res://scripts/game/touch.gd").new()
	Input.action_press("move_forward")
	touch.release_all()
	Input.flush_buffered_events()
	t.ok(Input.is_action_pressed("move_forward"), "без пальцев на экране газ остаётся нажатым")
	Input.action_release("move_forward")
	touch.free()


## палец на газе, пауза, палец снят: после паузы газ не залип
func test_pause_releases(t: Object) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var game := Game.new()
	var touch: Node = T.new()
	touch.game = game
	tree.root.add_child(touch)
	var action: String = T.ITEMS.gas[5]
	touch._fingers[0] = "gas"
	touch._send(action, 1.0)
	Input.flush_buffered_events()
	t.ok(Input.is_action_pressed(action), "газ нажат")
	tree.paused = true
	await tree.process_frame
	await tree.process_frame
	Input.flush_buffered_events()
	t.ok(not Input.is_action_pressed(action), "на паузе газ отпущен")
	tree.paused = false
	Input.action_release(action)
	touch.free()
	game.free()

extends RefCounted
## Чистые расчёты экрана (старые StoryLayout и Hud.clip) и буквы шрифта.

const Hud := preload("res://scripts/game/hud.gd")


func test_layout(t: Object) -> void:
	t.ok(Hud.money_text(100000) == "100 000", "деньги " + Hud.money_text(100000))
	t.ok(Hud.money_text(1500000) == "1 500 000", "миллионы")
	t.ok(Hud.money_text(500) == "500", "мало денег")
	t.near(Hud.say_time("да"), 2.0, 0.001, "короткая реплика")
	t.near(Hud.say_time("а".repeat(48)), 3.0, 0.001, "средняя")
	t.near(Hud.say_time("а".repeat(200)), 5.0, 0.001, "длинная")


func test_clip(t: Object) -> void:
	var p: PackedVector2Array = Hud.clip(Vector2(-20, 0), Vector2(20, 0), 10.0)
	t.ok(p.size() == 2 and p[0].is_equal_approx(Vector2(-10, 0)) and p[1].is_equal_approx(Vector2(10, 0)), "обрезка по кругу")
	t.ok(Hud.clip(Vector2(-20, 30), Vector2(20, 30), 10.0).is_empty(), "мимо круга")


func test_letters(t: Object) -> void:
	var f := ThemeDB.fallback_font
	for ch: String in ["ў", "қ", "ғ", "ҳ", "Ж"]:
		t.ok(f.has_char(ch.unicode_at(0)), "нет буквы " + ch)


## стрелка поворота не закрывает цель: ПК от 5:4 до 21:9, телефоны
func test_goal_and_guide(t: Object) -> void:
	for phone: bool in [false, true]:
		for v: Vector2 in ([Vector2(640, 360), Vector2(740, 360), Vector2(800, 360), Vector2(915, 412)] if phone else [Vector2(1152, 648), Vector2(1152, 720), Vector2(1152, 922), Vector2(1512, 648)]):
			var goal := Rect2(Hud.GOAL_LEFT, 16, Hud.goal_width(v, phone) + 28.0, v.y)
			t.ok(not goal.intersects(Hud.guide_rect(v, phone)), "стрелка на цели: экран %s, цель до %d" % [v, goal.end.x])
			t.ok(Hud.goal_width(v, phone) >= 150.0, "цель слишком узкая: %s" % v)


func test_speed_scale(t: Object) -> void:
	for kind: String in Car.KINDS:
		var fastest: float = CarPhysics.config(kind).maxSpeed * U.STUD * 3.6
		var top: float = Hud.speed_top(fastest)
		t.ok(top >= fastest and top - fastest < 20.0, "%s: едет %d, шкала до %d" % [kind, fastest, top])
	t.near(Hud.speed_top(206.6), 220.0, 0.1, "суперкар: стрелка не упирается")

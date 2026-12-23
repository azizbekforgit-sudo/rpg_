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

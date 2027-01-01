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


func test_letters(t: Object) -> void:
	var f := ThemeDB.fallback_font
	for ch: String in ["ў", "қ", "ғ", "ҳ", "Ж"]:
		t.ok(f.has_char(ch.unicode_at(0)), "нет буквы " + ch)


## от цели остаётся действие, счёт и место не теряются
func test_short_goal(t: Object) -> void:
	for row: Array in [["Подъедь к профессору и остановись", "Подъедь к профессору"], ["Сядь в жёлтое такси: подойди и нажми E", "Сядь в жёлтое такси"],
			["Отвези пассажира: ЦУМ", "Отвези пассажира: ЦУМ"], ["Купи мясо и рис", "Купи мясо и рис"], ["Тяни до точки и остановись. Не гони: трос порвётся", "Тяни до точки"],
			["Положи кирпичи: 3 из 10", "Положи кирпичи: 3 из 10"], ["Туши дом из пушки: осталось 5", "Туши дом из пушки: осталось 5"], ["Уходи от полиции! Дворы отмечены на карте", "Уходи от полиции"], ["Держись! Тарань чёрные машины", "Держись! Тарань чёрные машины"], ["", ""]]:
		t.ok(Hud.short_goal(row[0]) == row[1], "%s -> %s" % [row[0], Hud.short_goal(row[0])])


## цветом дела горит место или человек
func test_key_word(t: Object) -> void:
	for row: Array in [["Подъедь к профессору", "профессору"], ["Отвези профессора на встречу", "встречу"], ["Сядь в жёлтое такси", "жёлтое такси"],
			["Отвези пассажира: ЦУМ", "ЦУМ"], ["Отвези страницу Кариму-бобо", "Кариму-бобо"], ["Подбери страницу «Хамсы»", "«Хамсы»"],
			["Разбей их или оторвись на 70 м", ""], ["Приди первым", ""]]:
		var key: Vector2i = Hud.key_word(row[0], ["Профессор Азиз", "Карим-бобо"])
		t.ok(row[0].substr(key.x, key.y) == row[1], "%s -> %s" % [row[0], row[0].substr(key.x, key.y)])


## строка цели на телефоне, поворот и мини-карта не лежат друг на друге
func test_places(t: Object) -> void:
	for v: Vector2 in [Vector2(711, 400), Vector2(889, 400)]:
		var goal := Rect2(Hud.SIDE, 14, v.x - Hud.SIDE * 2.0, 24)
		for r: Rect2 in [Hud.map_rect(v, true), Hud.guide_rect(v, true)]:
			t.ok(not goal.intersects(r), "цель на %s, экран %s" % [r, v])
		t.ok(not Hud.map_rect(v, true).intersects(Hud.guide_rect(v, true)), "поворот на карте %s" % v)
	var wide := Vector2(1280, 720)
	t.ok(not Hud.map_rect(wide, false).intersects(Hud.guide_rect(wide, false)), "поворот на карте ПК")

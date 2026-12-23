extends RefCounted
## Деньги и сохранения. Эталонные числа сняты из старого EconomyConfig (tools/team/luau.mjs).

const Eco := preload("res://scripts/game/economy.gd")
const Save := preload("res://scripts/game/save.gd")


func test_penalty_like_old(t: Object) -> void:
	# наличные: больница, арест 1 / 3 / 9 звёзд
	var table := {0: [0, 0, 0, 0], 90000: [0, 0, 0, 0], 105000: [5000, 5000, 5000, 5000],
		123456: [12000, 23456, 23456, 23456], 1000000: [100000, 50000, 150000, 250000], 5000000: [200000, 50000, 150000, 250000]}
	for cash: int in table:
		var e: Array = table[cash]
		t.near(Eco.penalty(cash, Eco.DEATH), e[0], 0, "больница %d" % cash)
		t.near(Eco.penalty(cash, Eco.BUSTED, 1), e[1], 0, "арест 1 %d" % cash)
		t.near(Eco.penalty(cash, Eco.BUSTED, 3), e[2], 0, "арест 3 %d" % cash)
		t.near(Eco.penalty(cash, Eco.BUSTED, 9), e[3], 0, "арест 9 %d" % cash)
	t.ok(Eco.format_sum(15300000, true) == "15,3 млн" and Eco.format_sum(1000000, true) == "1 млн" and Eco.format_sum(999999, true) == "999 999", "формат")
	t.near(Eco.round_sum(150500), 151000, 0, "округление")


func test_add_spend_chapter(t: Object) -> void:
	var p: Dictionary = Save.default_profile()
	t.ok(Eco.add_to(p, 5000, "x") and p.cash == 105000, "начислить")
	for bad: Variant in [0, -1, 1.5, 10000001, NAN, INF, "5"]:
		t.ok(not Eco.add_to(p, bad, "x"), "нельзя начислить %s" % str(bad))
	t.ok(not Eco.spend_from(p, 200000, "y"), "не по карману")
	t.ok(Eco.spend_from(p, 5000, "y") and p.cash == 100000 and p.stats.y == -5000, "списать")
	t.near(Eco.chapter_to(p, "chapter_one", 500000), 500000, 0, "первая награда")
	t.near(Eco.chapter_to(p, "chapter_one", 500000), 150000, 0, "повтор 30 %")
	t.near(p.cash, 750000, 0, "итог")


func test_bank_and_shop(t: Object) -> void:
	var p: Dictionary = Save.default_profile()
	t.ok(Eco.bank_move(p, "put", 100000) == [100000, ""] and p.cash == 0 and p.bank == 100000, "положить")
	t.ok(Eco.bank_move(p, "put", "all")[1] == "Не хватает денег", "пусто")
	t.ok(Eco.bank_move(p, "take", 5)[1] == "Нет такой суммы", "чужая сумма")
	t.ok(Eco.bank_move(p, "steal", "all")[1] == "Нет такой операции", "чужая операция")
	t.ok(Eco.bank_move(p, "take", "all") == [100000, ""] and p.cash == 100000, "снять всё")
	t.ok(Eco.is_shop("stall", null) and Eco.is_shop("door", "ЦУМ") and not Eco.is_shop("door", "Школа"), "какие точки магазины")
	t.ok(Eco.shop_check("plov", true, 100000, 50, 100, false) == "", "можно")
	t.ok(Eco.shop_check("plov", true, 100000, 100, 100, false) == "Вы не голодны", "сыт")
	t.ok(Eco.shop_check("plov", false, 100000, 50, 100, false) == "Магазин далеко", "далеко")
	t.ok(Eco.shop_check("plov", true, 100, 50, 100, false) == "Не хватает денег", "бедный")
	t.ok(Eco.shop_check("plov", true, 100000, 50, 100, true) == "Сейчас нельзя", "драка")


func test_save_load(t: Object) -> void:
	var file := "user://test_s4_save.json"
	var p: Dictionary = Save.default_profile()
	p.cash = 321000
	p.bank = 7000
	p.settings = {volume = 0.5}
	p.missions = {chapter_one = {done = true}}
	t.ok(Save.write_file(file, p), "записал")
	var r: Dictionary = Save.read_file(file)
	t.ok(r.existed and r.data.cash == 321000 and r.data.bank == 7000, "деньги сошлись")
	t.ok(r.data.settings.volume == 0.5 and r.data.missions.chapter_one.done, "настройки и глава")
	var f := FileAccess.open(file, FileAccess.WRITE)
	f.store_string("{битый")
	f.close()
	r = Save.read_file(file)
	t.ok(r.broken and r.data.cash == 100000, "битый файл не роняет")
	f = FileAccess.open(file, FileAccess.WRITE)
	f.store_string('{"v": 99, "cash": 5}')
	f.close()
	t.ok(Save.read_file(file).temp, "новее нашей версии: не переписывать")
	t.ok(Save.sanitize({cash = -5, bank = "x"}).cash == 0 and Save.sanitize({cash = -5, bank = "x"}).bank == 0, "плохие числа")
	DirAccess.remove_absolute(file)

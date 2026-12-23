extends RefCounted
## Заведения (задача 14): правила и подсказки.


func test_rules(t: Object) -> void:
	var baskets := {}
	var spent := [0]
	var spend := func(_who: Variant, n: int) -> bool:
		spent[0] += n
		return true
	t.near(float(RoomLogic.pay(baskets, "me", spend)[0] == "empty"), 1, 0, "пустая корзина")
	RoomLogic.take(baskets, "me")
	RoomLogic.take(baskets, "me")
	t.near(RoomLogic.pay(baskets, "me", spend)[1], 40000, 0, "два товара")
	t.near(spent[0], 40000, 0, "списано")
	var seen := {}
	RoomLogic.wash_step(seen, "Foam")
	RoomLogic.wash_step(seen, "Rinse")
	t.near(float(RoomLogic.wash_step(seen, "Dry")), 1, 0, "мойка после трёх станций")


func test_prompts(t: Object) -> void:
	for kind: String in ["Cafe", "FoodShop", "Laundry", "CarWash", "CarShowroom", "Mansion", "NewYearSquare"]:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/rooms/%s.json" % kind))
		var list := RoomUse.prompts({data = data})
		t.near(float(list.size() > 0), 1, 0, kind + ": подсказки " + str(list.size()))
		for p: Dictionary in list:
			if p.kind == "tool":
				t.near(float(RoomLogic.GOODS.has(p.arg)), 1, 0, "товар " + p.arg)


func test_wash_stations(t: Object) -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/rooms/CarWash.json"))
	var kept: Array = data.GROUPS.filter(func(g: Dictionary) -> bool: return RoomBuild.keeps_empty(g.set, false))
	t.near(kept.size(), 4, 0, "участков мойки: пена, щётки, ополаскивание, сушка")
	t.near(float(data.GROUPS.any(func(g: Dictionary) -> bool: return RoomBuild.keeps_empty(g.set, true))), 0, 0, "в коробке их не повторяем")

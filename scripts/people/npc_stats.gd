class_name NpcStats
## Перенос shared/Npc/NpcStats.luau: 15 характеров. Последнее в строке: доли на удар или угон, % [дерётся, ругается, бежит] (план 26)

static var LIST := {
	street = _s(45, 30, 30, 1.0, 1.0, ["kick"], [55, 25, 20]),
	suit = _s(35, 60, 60, 0.8, 1.2, ["gunPanic"], [55, 25, 20]),
	sensible = _s(65, 30, 70, 0.6, 1.1, ["gunPanic"], [30, 30, 40]),
	shy = _s(80, 10, 40, 0.4, 1.8, ["gunPanic", "punchOnly"], [5, 25, 70]),
	old = _s(75, 10, 60, 0.4, 2.5, ["noDive", "punchOnly"], [5, 25, 70]),
	tough = _s(30, 70, 50, 1.1, 0.9, ["kick"], [80, 15, 5]),
	shopper = _s(35, 70, 50, 1.0, 1.5, ["bags", "gunPanic"], [55, 25, 20]),
	taxi = _s(20, 80, 30, 0.8, 1.3, [], [80, 15, 5]),
	tourist = _s(95, 20, 70, 0.7, 1.8, ["gunPanic"], [5, 25, 70]),
	sport = _s(40, 45, 60, 1.0, 1.0, ["kick", "fast"], [55, 25, 20]),
	cop = _s(10, 30, 100, 1.0, 1.0, ["duty"], [80, 15, 5]),
	medic = _s(70, 30, 60, 0.8, 1.4, ["duty", "gunPanic"], [5, 25, 70]),
	fireman = _s(10, 20, 60, 1.2, 0.8, ["duty"], [80, 15, 5]),
	guard = _s(20, 55, 80, 1.1, 0.9, ["duty"], [80, 15, 5]),
	criminal = _s(30, 55, 10, 1.2, 1.2, ["kick"], [80, 15, 5]),
}


static func _s(fear: float, temper: float, law: float, punch: float, weakness: float, list: Array, share: Array) -> Dictionary:
	var f := {}
	for name: String in list:
		f[name] = true
	return {fear = fear, temper = temper, law = law, punch = punch, weakness = weakness, flags = f, share = share}


## постоянная поправка жителя ±8: [fear_off, temp_off]
static func offsets(id: int) -> Array:
	return [(id * 7919 + 13) % 17 - 8, (id * 104729 + 5) % 17 - 8]


## доли этого жителя с личной поправкой: [дерётся, бежит]
static func _shares(n: Variant) -> Array:
	var share: Array = LIST[n.stat].share
	return [maxf(0.0, share[0] + n.temp_off), maxf(0.0, share[2] + n.fear_off)]


## что он делает, когда его ударили или вытащили из машины: "fight" | "argue" | "flee". Один ответ на всю жизнь
static func nature(n: Variant) -> String:
	var k := _shares(n)
	var roll: float = (n.id * 415 + 277) % 997 / 9.97
	return "fight" if roll < k[0] else ("flee" if roll >= 100.0 - k[1] else "argue")


## ругался, а его ударили снова
static func second(n: Variant) -> String:
	var k := _shares(n)
	return "fight" if (n.id * 613 + 91) % 997 / 997.0 * (k[0] + k[1]) < k[0] else "flee"

class_name NpcStats
## Перенос shared/Npc/NpcStats.luau: 15 характеров.

static var LIST := {
	street = _s(45, 30, 30, 1.0, 1.0, ["kick"]),
	suit = _s(35, 60, 60, 0.8, 1.2, ["gunPanic"]),
	sensible = _s(65, 30, 70, 0.6, 1.1, ["gunPanic"]),
	shy = _s(80, 10, 40, 0.4, 1.8, ["gunPanic", "punchOnly"]),
	old = _s(75, 10, 60, 0.4, 2.5, ["noDive", "punchOnly"]),
	tough = _s(30, 70, 50, 1.1, 0.9, ["kick"]),
	shopper = _s(35, 70, 50, 1.0, 1.5, ["bags", "gunPanic"]),
	taxi = _s(20, 80, 30, 0.8, 1.3, []),
	tourist = _s(95, 20, 70, 0.7, 1.8, ["gunPanic"]),
	sport = _s(40, 45, 60, 1.0, 1.0, ["kick", "fast"]),
	cop = _s(10, 30, 100, 1.0, 1.0, ["duty"]),
	medic = _s(70, 30, 60, 0.8, 1.4, ["duty", "gunPanic"]),
	fireman = _s(10, 20, 60, 1.2, 0.8, ["duty"]),
	guard = _s(20, 55, 80, 1.1, 0.9, ["duty"]),
	criminal = _s(30, 55, 10, 1.2, 1.2, ["kick"]),
}


static func _s(fear: float, temper: float, law: float, punch: float, weakness: float, list: Array) -> Dictionary:
	var f := {}
	for name: String in list:
		f[name] = true
	return {fear = fear, temper = temper, law = law, punch = punch, weakness = weakness, flags = f}


## постоянная поправка жителя ±8: [fear_off, temp_off]
static func offsets(id: int) -> Array:
	return [(id * 7919 + 13) % 17 - 8, (id * 104729 + 5) % 17 - 8]

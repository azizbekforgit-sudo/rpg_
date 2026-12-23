extends RefCounted
## Правила людей главы: наряд, модель, сила удара. Старое: shared/Story/CrewLogic.

const DAMAGE := 0.5 ## урон всех врагов главы
const PUNCH_SOYA := 4.0 / 3.0
const EASIER := 0.1 ## с каждой попыткой слабее на 10 %
const EASIER_TIMES := 3


## "black" | "red" | "" по строке wear из cast («как scarf_1» берёт чужой наряд)
static func wear(cast: Dictionary, who: String) -> String:
	var entry: Dictionary = cast.get(who, {})
	for i in 4:
		var text: String = entry.get("wear", "")
		if text.begins_with("как "):
			entry = cast.get(text.trim_prefix("как ").strip_edges(), {})
			continue
		if text.contains("красный"):
			return "red"
		return "black" if text.contains("чёрный") else ""
	return ""


static func model_id(people: Dictionary, look: String) -> int:
	for id: String in people:
		if people[id].key == look:
			return int(id)
	return 0


static func punch(who: String, try_n: int) -> float:
	return DAMAGE * (PUNCH_SOYA if who == "soya" else 1.0) * (1.0 - EASIER * clampi(try_n - 1, 0, EASIER_TIMES))

extends RefCounted
## Новые реплики (план 11, пункт 25). Тексты: assets/data/npc_talk.json {повод: {голос: [[uz, ru], ...]}}.

const FILE := "res://assets/data/npc_talk.json"
const SOUND := "res://assets/sounds/npc2/%s_%s_%d.ogg"
const KEEP := 5 ## столько последних фраз голоса не повторяются
const Sounds := preload("res://scripts/game/sounds.gd")

## фразы small_talk по голосам: чем отвечают и чем кончают разговор; остальными начинают
const REPLY := {m1 = [4, 8, 9], m2 = [6, 8], m3 = [4, 9], m4 = [8], m5 = [9], f1 = [5, 8], f2 = [4], f3 = [9]}
const LAST := {f3 = 8}

static var _data := {}
static var _last := {} ## голос -> ["повод_n", ...]
static var _marks: RegEx


static func lines(reason: String, voice: String) -> Array:
	if _data.is_empty():
		var got: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE)) if FileAccess.file_exists(FILE) else null
		_data = got if got is Dictionary else {}
	return _data.get(reason, {}).get(voice, [])


## голос человека тот же, что у sounds.gd
static func voice_of(model: int, stat: String, role: String) -> String:
	if role == "child": # детские голоса это m3 и f1 повыше
		return "f1" if Sounds.sex(model) == "f" else "m3"
	return Sounds.voice(model, stat, role)


## подпись без пометок голоса в скобках
static func clean(text: String) -> String:
	if _marks == null:
		_marks = RegEx.create_from_string("\\[[^\\]]*\\]\\s*")
	return _marks.sub(text, "", true).strip_edges()


## номер фразы беседы: part "open", "reply" или "last"
static func small(voice: String, part: String) -> int:
	var last: int = LAST.get(voice, 10)
	var replies: Array = REPLY.get(voice, [])
	match part:
		"last":
			return last
		"reply":
			return replies.pick_random() if not replies.is_empty() else 0
	var recent: Array = _last.get(voice, [])
	var fit := range(1, 11).filter(func(i: int) -> bool: return i != last and i != 10 and i not in replies and "small_talk_%d" % i not in recent)
	return fit.pick_random() if not fit.is_empty() else 1


## {uz, ru, file, n, reason, voice, sec}; {} если фраз нет. n > 0: именно эта фраза (погода по времени суток)
static func pick(reason: String, voice: String, n := 0) -> Dictionary:
	var list := lines(reason, voice)
	if list.is_empty():
		return {}
	var recent: Array = _last.get_or_add(voice, [])
	if n <= 0 or n > list.size():
		var free := range(1, list.size() + 1).filter(func(i: int) -> bool: return "%s_%d" % [reason, i] not in recent)
		if free.is_empty(): # все недавние: та, что звучала давнее всех
			var order := range(1, list.size() + 1)
			order.sort_custom(func(a: int, b: int) -> bool: return recent.find("%s_%d" % [reason, a]) < recent.find("%s_%d" % [reason, b]))
			n = order[0]
		else:
			n = free.pick_random()
	var key := "%s_%d" % [reason, n]
	recent.erase(key)
	recent.append(key)
	while recent.size() > KEEP:
		recent.pop_front()
	var uz := clean(list[n - 1][0])
	return {uz = uz, ru = list[n - 1][1], file = SOUND % [voice, reason, n], n = n, reason = reason, voice = voice,
		sec = clampf(1.0 + uz.length() / 14.0, 1.5, 4.2)}

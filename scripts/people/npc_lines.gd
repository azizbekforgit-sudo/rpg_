class_name NpcLines
## Перенос shared/Npc/NpcLines.luau. Фразы в assets/data/npc_lines.json.

static var _data := {}


static func _lines(reason: String, role: String) -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/npc_lines.json"))
	var own: Dictionary = _data.byRole.get(role, {})
	return own[reason] if own.has(reason) else _data.common.get(reason, {})


## у роли для этого повода свои слова
static func own(reason: String, role: String) -> bool:
	_lines(reason, role)
	return _data.byRole.get(role, {}).has(reason)


static func has(reason: String, role := "") -> bool:
	return not _lines(reason, role).is_empty()


## n: любой номер с 1, берётся по кругу; "" если повода нет
static func line(reason: String, role: String, n: int, russian: bool) -> String:
	var s := _lines(reason, role)
	if s.is_empty():
		return ""
	var list: Array = s.ru if russian else s.uz
	return list[posmod(n - 1, list.size())]

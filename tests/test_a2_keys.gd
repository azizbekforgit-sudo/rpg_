extends RefCounted
## Таблица кнопок: в одном режиме клавиша делает одно дело, у каждой есть название.


## все клавиши и кнопки действия, одной строкой каждая
func _codes(action: String) -> Array:
	var out := []
	for e: InputEvent in InputMap.action_get_events(action):
		if e is InputEventKey:
			out.append("key %d" % e.physical_keycode)
		elif e is InputEventMouseButton:
			out.append("mouse %d" % e.button_index)
		elif e is InputEventJoypadButton:
			out.append("joy %d" % e.button_index)
	return out


func test_no_conflicts(t: Object) -> void:
	for modes: Array in [["foot", "fight"], ["car"], ["menu"]]:
		var used := {}
		for m: String in modes:
			for row: Array in Keys.TABLE[m]:
				for action: String in row[0]:
					t.ok(InputMap.has_action(action), "есть действие " + action)
					t.ok(Keys.label(action) != "", "есть название " + action)
					for code: String in _codes(action):
						t.ok(not used.has(code), "%s: %s уже занята %s" % [action, code, used.get(code, "")])
						used[code] = action


func test_tags(t: Object) -> void:
	t.ok(Keys.labels(Keys.TAGS.turn[0], Keys.TAGS.turn[1]) == "A и D", "руль")
	t.ok(Keys.label("handbrake") == "Пробел" and Keys.label("attack") == "ЛКМ", "пробел и мышь")

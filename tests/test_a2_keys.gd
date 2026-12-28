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


## подсказка всегда говорит, что нажать; кнопка берётся из таблицы, а не пишется в тексте
func test_prompt_key(t: Object) -> void:
	t.ok(Keys.ask({text = "Сесть: Стул"}) == Keys.label("interact") + " — Сесть: Стул", "в здании тоже с кнопкой")
	t.ok(Keys.ask({text = "Сначала потуши огонь рядом", wait = true}) == "Сначала потуши огонь рядом", "нажимать нечего")
	t.ok(Keys.ask({}) == "", "нечего делать, нет и подсказки")
	var re := RegEx.create_from_string("\"[^\"#]*\\b[ET] — ")
	for path: String in _scripts("res://scripts"):
		if path.ends_with("hud.gd"): # там только картинка для снимков
			continue
		var n := 0
		for line in FileAccess.get_file_as_string(path).split("\n"):
			n += 1
			t.ok(re.search(line) == null, "%s:%d клавиша написана прямо в тексте" % [path, n])
	var words := preload("res://scripts/game/words.gd")
	var was: bool = words.uz
	words.uz = true
	for text: String in ["Начать сюжет", "начать сюжет заново", "помочь (%s)", "помочь ещё раз (%s)", "вывести из дома", "взять кота", "Выведи людей: {take} рядом с человеком"]:
		t.ok(words.t(text) != text, "нет перевода: " + text)
	words.uz = was
	t.ok(words.keys("{take}", false) == "E" and words.keys("{take}", true) == "ЗАБРАТЬ", "на телефоне так подписана сама кнопка")


func _scripts(dir: String) -> Array:
	var out := []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_scripts(dir + "/" + d))
	return out


## пробел: меню, подсказка за рулём и кнопка телефона говорят одно и переведены
func test_stop_words(t: Object) -> void:
	var touch := preload("res://scripts/game/touch.gd")
	t.ok(touch.ITEMS.hand[6] == Keys.TAGS.hand[2] and Keys.TAGS.hand[2] == "СТОП", "кнопка телефона зовётся так же, как в задании")
	var words := preload("res://scripts/game/words.gd")
	var was: bool = words.uz
	words.uz = true
	for text: String in ["стоп, с поворотом занос", "стоп", "СТОП", "занос", "ЗАНОС", "сильный тормоз"]:
		t.ok(words.t(text) != text, "нет перевода: " + text)
	words.uz = was

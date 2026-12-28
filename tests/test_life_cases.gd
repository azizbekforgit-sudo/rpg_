extends RefCounted
## Все случаи живого города (assets/data/life/cases/*.json): файл читается, ветки есть, слова на двух языках, участники описаны.

const Cases := preload("res://scripts/life/cases.gd")
const Run := preload("res://scripts/life/case_run.gd")
const Words := preload("res://scripts/game/words.gd")
const MOODS := ["kind", "funny", "noisy", "money", "mystery"]
const TYPES := ["road_big", "road_small", "crossing", "yard", "bazaar", "park", "square", "shop_front"]
const TEXTS := ["line", "text", "title", "hint"] ## поля шага, где лежит имя строки


func _books() -> Dictionary: ## файл -> что в нём (null: не JSON)
	var out := {}
	if DirAccess.dir_exists_absolute(Cases.DIR):
		for f in DirAccess.get_files_at(Cases.DIR):
			if f.ends_with(".json"):
				out[f] = JSON.parse_string(FileAccess.get_file_as_string(Cases.DIR.path_join(f)))
	return out


func _steps(book: Dictionary) -> Array:
	var out: Array = book.get("steps", []).duplicate()
	for list: Array in book.get("branches", {}).values():
		out.append_array(list)
	return out


## куда можно уйти: goto ответов, ok и fail кирпичика, to у шага goto
func _ways(book: Dictionary) -> Array:
	var out := []
	for s: Dictionary in _steps(book):
		for key in ["ok", "fail"]:
			if s.get(key) is String:
				out.append(s[key])
		if s.get("do") == "goto":
			out.append(str(s.get("to", "end")))
		for o: Variant in s.get("options", []) if s.get("options") is Array else []:
			if o is Dictionary and o.has("goto"):
				out.append(str(o.goto))
	return out


## имена строк во всём, что идёт на экран
func _lines(at: Variant) -> Array:
	var out := []
	if at is Array:
		for x: Variant in at:
			out.append_array(_lines(x))
	elif at is Dictionary:
		for key: Variant in at:
			if key in TEXTS and at[key] is String:
				out.append(at[key])
			else:
				out.append_array(_lines(at[key]))
	return out


func test_read(t: Object) -> void:
	var books := _books()
	t.ok(books.size() >= 18, "случаев %d, нужно 18" % books.size())
	var seen := {}
	for f: String in books:
		var b: Variant = books[f]
		t.ok(b is Dictionary, f + ": не читается")
		if not b is Dictionary:
			continue
		var id := str(b.get("id", ""))
		t.ok(id != "" and not seen.has(id), "%s: id «%s» пустой или уже есть" % [f, id])
		seen[id] = true
		t.ok(b.get("steps") is Array and not b.steps.is_empty(), f + ": нет шагов")
		t.ok(b.get("mood") in MOODS, "%s: настроение %s" % [f, b.get("mood")])
		t.ok(b.get("where") is Dictionary and b.where.get("type") in TYPES, "%s: место %s" % [f, b.get("where")])
		t.ok(Cases.crew_of(b) <= Cases.MOST_CAST, "%s: участников %d, случай никогда не покажется" % [f, Cases.crew_of(b)])


func test_bricks(t: Object) -> void:
	var does: Array = Run.DOES.duplicate()
	for path: String in Cases.BRICKS:
		t.ok(ResourceLoader.exists(path), "нет файла " + path)
		if ResourceLoader.exists(path):
			does.append_array((load(path) as GDScript).get_script_constant_map().get("DOES", []))
	var books := _books()
	for f: String in books:
		if books[f] is Dictionary:
			var alien := Run.verbs(books[f]).filter(func(v: String) -> bool: return v not in does)
			t.ok(alien.is_empty(), "%s: никто не умеет %s" % [f, alien])


func test_ways(t: Object) -> void:
	var books := _books()
	t.ok(not books.is_empty(), "случаев нет")
	for f: String in books:
		if not books[f] is Dictionary:
			continue
		for way: String in _ways(books[f]):
			t.ok(way == "end" or books[f].get("branches", {}).has(way), "%s: нет ветки «%s»" % [f, way])


func test_words(t: Object) -> void:
	var books := _books()
	t.ok(not books.is_empty(), "случаев нет")
	for f: String in books:
		var b: Variant = books[f]
		if not b is Dictionary:
			continue
		var lines: Dictionary = b.get("lines", {})
		for name_: String in _lines([b.get("steps", []), b.get("branches", {}), b.get("later", [])]):
			t.ok(lines.has(name_) or Words.t(name_) != name_, "%s: нет строки «%s»" % [f, name_])
		for name_: String in lines:
			var l: Variant = lines[name_]
			t.ok(l is Dictionary and str(l.get("uz", "")).strip_edges() != "" and str(l.get("ru", "")).strip_edges() != "", "%s: «%s» не на двух языках" % [f, name_])


## говорит, идёт и стоит только тот, кто описан в случае
func test_cast(t: Object) -> void:
	var books := _books()
	t.ok(not books.is_empty(), "случаев нет")
	for f: String in books:
		var b: Variant = books[f]
		if not b is Dictionary:
			continue
		for s: Dictionary in _steps(b):
			var who := str(s.get("who", ""))
			match str(s.get("do", "")):
				"put_person", "walk_to", "gesture": t.ok(b.get("cast", {}).has(who), "%s: %s, а «%s» нет в cast" % [f, s.do, who])
				"say": t.ok(who == "player" or b.get("cast", {}).has(who), "%s: говорит «%s», его нет в cast" % [f, who])
				"put_car": t.ok(b.get("cars", {}).has(who), "%s: машины «%s» нет в cars" % [f, who])

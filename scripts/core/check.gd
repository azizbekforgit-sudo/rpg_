extends Node
## Проверка данных при запуске (план 7, п. 5). Система "check".
## Нет ролика, места, модели, реплики или голоса: строка в лог и в docs/MISSING.md. Ничего не подменяет и игру не останавливает.
## Файла не нашлось уже в игре: game.sys("check").missing("ролик", "race: нет film.mp4").

const Logic := preload("res://scripts/game/crew_logic.gd")
const Story := preload("res://scripts/game/story.gd")
const StoryCars := preload("res://scripts/game/story_cars.gd")
const Objects := preload("res://scripts/world/objects.gd")
const OUT := "res://docs/MISSING.md" ## пишется только при запуске из редактора или из папки проекта
const DATA := "res://assets/data/"
const FILES := ["car_parts", "film_street", "fleet", "foot_graph", "new_places", "npc_lines", "npc_poi", "object_info",
	"objects", "places", "prop_index", "road_graph", "road_signals", "story_places"]
const PLACE_KEYS := ["place", "home"] ## в этапе и в его launch
const WHO_KEYS := ["who", "waits", "passenger"]
const LATER := ["signals", "ride_talk", "riders", "signal_posts", "road_paint", "bike_parking", "radio", "phone", "clients", "street_fare"] ## планы 11 и 12: пока файла нет, это не пропажа

var game: Game
var found := {} ## "вид: что" -> true


func start() -> void:
	_data()
	var places: Variant = _json(DATA + "story_places.json")
	for file: String in Story.CONTENT:
		var chapter: Variant = _json(file)
		if not chapter is Dictionary:
			missing("данные", file.trim_prefix(DATA))
			continue
		_chapter(chapter, places if places is Dictionary else {})
	_world()
	_systems()
	_write()


## одна и та же пропажа пишется один раз
func missing(kind: String, what: String) -> void:
	var line := "%s: %s" % [kind, what]
	if found.has(line):
		return
	found[line] = true
	push_warning("[check] нет: " + line)
	if game and game.is_ready: # нашлось уже во время игры
		_write()


static func _json(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null


func _data() -> void:
	for n: String in FILES:
		if not FileAccess.file_exists(DATA + n + ".json"):
			missing("данные", n + ".json")
	if not FileAccess.file_exists("res://assets/people/people.json"):
		missing("данные", "people.json")
	for k: String in Car.KINDS:
		if not ResourceLoader.exists("res://assets/cars/%s.%s" % [k, "fbx" if k == "gentra" else "glb"]):
			missing("модель", "машина " + k)


# ---------- главы ----------

func _chapter(c: Dictionary, places: Dictionary) -> void:
	var ids := {done = true}
	var own := {page = true} # эти места глава запоминает сама
	for s: Dictionary in c.stages:
		ids[s.id] = true
		if s.has("remember_place"):
			own[s.remember_place] = true
	for s: Dictionary in c.stages:
		var at := "%s, этап %s" % [c.id, s.id]
		if not ResourceLoader.exists("res://scripts/game/stages/%s.gd" % s.type):
			missing("этап", "%s: нет кода для «%s»" % [at, s.type])
		if s.has("next") and not ids.has(s.next):
			missing("этап", "%s: следующего «%s» нет" % [at, s.next])
		if s.type != "pickup": # там место описано словами: где упало, там и лежит
			for from: Dictionary in [s, s.get("launch", {})]:
				for key: String in PLACE_KEYS:
					var name_ := str(from.get(key, ""))
					if name_ != "" and not places.has(name_) and not own.has(name_):
						missing("место", "%s: «%s»" % [at, name_])
		if s.type == "video" and not ResourceLoader.exists("res://assets/story/%s.ogv" % s.video):
			missing("ролик", "%s: assets/story/%s.ogv" % [at, s.video])
		if s.has("film") and not ResourceLoader.exists("res://assets/story/%s_%s.ogv" % [c.id, s.film]): # пока вместо него сценка
			missing("ролик", "%s: inbox/story/%s/film_%s.mp4" % [at, c.id, s.film])
		_walk(s, c, at, s.type == "video")
	for p: Array in c.get("props", []):
		if not places.has(p[1]):
			missing("место", "%s, предмет %s: «%s»" % [c.id, p[0], p[1]])
	for n: String in c.get("cars", {}):
		if not StoryCars.KINDS.has(c.cars[n].model):
			missing("модель", "%s: машина %s, «%s»" % [c.id, n, c.cars[n].model])


## все реплики и люди этапа, на любой глубине. film: голос уже внутри ролика
func _walk(part: Variant, c: Dictionary, at: String, film: bool) -> void:
	if part is Array:
		for one: Variant in part:
			_walk(one, c, at, film)
	if not part is Dictionary:
		return
	for key: String in part:
		var v: Variant = part[key]
		if key in WHO_KEYS and v is String:
			_person(v, c, at)
		elif key == "actors":
			for who: String in v:
				_person(who, c, at)
		elif key.begins_with("lines") and v is Array:
			for id: Variant in v:
				if id is String:
					_line(id, c, at, film)
				else:
					_walk(id, c, at, film)
		else:
			_walk(v, c, at, film)


func _line(id: String, c: Dictionary, at: String, film: bool) -> void:
	if not c.lines.has(id):
		missing("реплика", "%s: «%s»" % [at, id])
	elif not film and not ResourceLoader.exists("res://assets/story/voice/%s_%s.mp3" % [c.id, id]):
		missing("голос", "%s: %s_%s.mp3" % [at, c.id, id])


func _person(who: String, c: Dictionary, at: String) -> void:
	if not c.cast.has(who):
		missing("человек", "%s: «%s» нет в списке героев" % [at, who])
		return
	PersonMesh.data(1) # читает people.json
	var look := str(c.cast[who].get("look", ""))
	if look != "player" and Logic.model_id(PersonMesh.people, look) == 0:
		missing("модель", "%s: человек «%s»" % [at, look])


# ---------- город и системы ----------

func _world() -> void:
	var list: Variant = _json(DATA + "places.json")
	var fresh: Variant = _json(DATA + "new_places.json")
	var ids := {"": true}
	for p: Dictionary in (list if list is Array else (list.places if list is Dictionary else [])):
		ids[p.id] = true
		if not FileAccess.file_exists("res://assets/data/rooms/%s.json" % p.kind):
			missing("здание", "assets/data/rooms/%s.json" % p.kind)
	for n: String in (fresh if fresh is Dictionary else {}):
		ids[n] = true
	var rows: Variant = _json(DATA + "objects.json")
	for r: Dictionary in (rows if rows is Array else []):
		if not ids.has(r.at):
			missing("место", "предмет %s: «%s»" % [r.n, r.at])
		if not ResourceLoader.exists(Objects.DIR % r.n):
			missing("модель", Objects.DIR % r.n)


func _systems() -> void:
	if game == null:
		return
	for n: String in game._state:
		if game._state[n] != "ok" and not (n in LATER and game._state[n] == "нет файла"):
			missing("система", "%s: %s" % [n, game._state[n]])


# ---------- docs/MISSING.md ----------

func text() -> String:
	var lines := found.keys()
	lines.sort()
	var out := "# Чего не хватает игре\n\nПишет сама игра при запуске (`scripts/core/check.gd`), руками не править.\n\n"
	return out + ("Всё на месте.\n" if lines.is_empty() else "- " + "\n- ".join(lines) + "\n")


func _write() -> void:
	if not OS.has_feature("editor"): # в готовой игре папка только для чтения
		return
	var now := text()
	if FileAccess.file_exists(OUT) and FileAccess.get_file_as_string(OUT) == now:
		return
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	if f:
		f.store_string(now)

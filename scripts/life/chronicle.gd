extends RefCounted
## Летопись города: что случилось, где, когда, с кем, хорошо или плохо. Лежит в сохранении под ключом life.
## Время это секунды игры за все заходы вместе, а не часы на компьютере.

const KEY := "life"
const MOST := 200 ## столько последних записей храним
const DISTRICT := 400.0 ## м: сторона района (клетка карты)

var clock := 0.0
var rows: Array = [] ## {what: случай, fact, where: район, at: с, who: {key, model, name}, good}
var due: Array = [] ## последствия, которые ждут своего часа (after.gd)
var shown := {} ## случай -> когда показывали
var here := {} ## "случай|район" -> когда
var save: Node


func _init(save_: Node = null) -> void:
	save = save_
	if save:
		read(save.take(KEY, {}))


## район места: "2:-1"
static func district(pos: Vector3) -> String:
	return "%d:%d" % [floori(pos.x / DISTRICT), floori(pos.z / DISTRICT)]


func add(what: String, fact: String, where: String, who: Dictionary, good: bool) -> void:
	rows.append({what = what, fact = fact, where = where, at = clock, who = who, good = good})
	while rows.size() > MOST:
		rows.pop_front()
	store()


## сколько раз подряд игрок проехал мимо в этом районе; помог: снова 0
func passed_row(where: String) -> int:
	var n := 0
	for i in range(rows.size() - 1, -1, -1):
		var r: Dictionary = rows[i]
		if r.where != where:
			continue
		if r.fact != "passed_by":
			if r.good:
				break
			continue
		n += 1
	return n


func has(what: String, fact: String) -> bool:
	return rows.any(func(r: Dictionary) -> bool: return r.what == what and r.fact == fact)


func store() -> void:
	if save:
		save.store(KEY, {clock = clock, rows = rows, due = due, shown = shown, here = here})


## из сохранения: битые записи пропускаем
func read(raw: Variant) -> void:
	clock = 0.0
	rows = []
	due = []
	shown = {}
	here = {}
	if not raw is Dictionary:
		return
	var at: Variant = raw.get("clock")
	clock = maxf(0.0, float(at)) if at is float or at is int else 0.0
	if raw.get("rows") is Array:
		for r: Variant in raw.rows:
			if r is Dictionary and r.get("what") is String and r.get("fact") is String and r.get("where") is String and (r.get("at") is float or r.get("at") is int):
				rows.append({what = r.what, fact = r.fact, where = r.where, at = float(r.at), who = r.who if r.get("who") is Dictionary else {}, good = r.get("good") == true})
	rows = rows.slice(-MOST)
	if raw.get("due") is Array:
		due = raw.due.filter(func(d: Variant) -> bool: return d is Dictionary and d.get("do") is String and (d.get("at") is float or d.get("at") is int))
	shown = _times(raw.get("shown"))
	here = _times(raw.get("here"))


static func _times(raw: Variant) -> Dictionary:
	var out := {}
	if raw is Dictionary:
		for k: Variant in raw:
			if k is String and (raw[k] is float or raw[k] is int):
				out[k] = float(raw[k])
	return out

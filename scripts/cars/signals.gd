extends Node
## Служба светофоров (план 11, пункт 11). Данные assets/data/signals.json, всё в метрах.
## Моделей здесь нет: только цвета, стоп-линии и сбитые столбы. Часы те же, что у потока.

signal changed(junction: int) ## сменился цвет или столб сбит/вернулся

const TICK := 0.1

var game: Game
var junctions := {} ## id -> {id, x, z, kind, nodes, shift, ways}
var zebras: Array = [] ## [x, z, yaw, ширина дороги, номер перекрёстка или 0]
var _ways := {} ## связь * 2 + (dir > 0) -> {junction, phase, stop}
var _broken := {} ## тот же ключ -> true
var _stages := {} ## id -> номер отрезка цикла
var _clock := 0.0 ## запасные часы: когда потока нет
var _since := 0.0


func _init() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/signals.json"))
	if not data is Dictionary:
		return
	zebras = data.get("zebras", [])
	for j: Dictionary in data.get("junctions", []):
		j.id = int(j.id)
		junctions[j.id] = j
		for w: Dictionary in j.ways:
			w.link = int(w.link)
			w.dir = int(w.dir)
			_ways[_key(w.link, w.dir)] = {junction = j.id, phase = String(w.phase), stop = float(w.stop)}


static func _key(link: int, dir: int) -> int:
	return link * 2 + (1 if dir > 0 else 0)


func _now() -> float:
	var traffic: Node = game.sys("traffic") if game else null
	return traffic._clock if traffic else _clock


## строка таблицы сейчас и сколько ей осталось: [номер, с]. У каждого перекрёстка своя таблица plan:
## [с, свет A, свет B, людям через A, людям через B, слова]
func _row(j: Dictionary) -> Array:
	var x := fposmod(_now() + float(j.shift), float(j.cycle))
	for i in j.plan.size():
		if x < float(j.plan[i][0]):
			return [i, float(j.plan[i][0]) - x]
		x -= float(j.plan[i][0])
	return [0, float(j.plan[0][0])]


## точный цвет лампы: "green" | "blink" | "yellow" | "red" | "redyellow" | "off" (нет такого перекрёстка)
func lamp(junction: int, phase: String) -> String:
	var j: Variant = junctions.get(junction)
	if j == null:
		return "off"
	return j.plan[_row(j)[0]][2 if phase == "B" else 1]


## для машин: blink это ещё зелёный, redyellow это ещё красный
func light(junction: int, phase: String) -> String:
	var c := lamp(junction, phase)
	return "green" if c == "blink" else ("red" if c == "redyellow" else c)


## с до смены: сколько ещё ехать (зелёный) или стоять (красный, жёлтый). Это число на табло
func count(junction: int, phase: String) -> int:
	var j: Variant = junctions.get(junction)
	if j == null:
		return 0
	var col := 2 if phase == "B" else 1
	return ceili(_left(j, func(r: Array) -> bool: return r[col] == "green" or r[col] == "blink"))


## "" если на этом подъезде светофора нет, "off" если столб сбит
func way_light(link: int, dir: int) -> String:
	var k := _key(link, dir)
	var w: Variant = _ways.get(k)
	if w == null:
		return ""
	return "off" if _broken.has(k) else light(w.junction, w.phase)


## м от узла до стоп-линии, 0 если нет. Линия нарисована и у сбитого столба
func way_stop(link: int, dir: int) -> float:
	var w: Variant = _ways.get(_key(link, dir))
	return 0.0 if w == null else w.stop


## как way_light, но точный цвет лампы
func way_lamp(link: int, dir: int) -> String:
	var k := _key(link, dir)
	var w: Variant = _ways.get(k)
	if w == null:
		return ""
	return "off" if _broken.has(k) else lamp(w.junction, w.phase)


## число на табло этого подъезда; 0 нет светофора или столб сбит
func way_count(link: int, dir: int) -> int:
	var k := _key(link, dir)
	var w: Variant = _ways.get(k)
	return 0 if w == null or _broken.has(k) else count(w.junction, w.phase)


## с до конца зелёного на этом подъезде; 0 если сейчас не зелёный или светофора нет
func way_left(link: int, dir: int) -> float:
	if way_light(link, dir) != "green":
		return 0.0
	var w: Dictionary = _ways[_key(link, dir)]
	return float(count(w.junction, w.phase))


## с, сколько ещё можно идти через дорогу этой фазы; 0 нельзя
func walk_left(junction: int, phase: String) -> float:
	var j: Variant = junctions.get(junction)
	if j == null:
		return 0.0
	var col := 4 if phase == "B" else 3
	return _left(j, func(r: Array) -> bool: return r[col]) if j.plan[_row(j)[0]][col] else 0.0


## число на пешеходном табло: идти или ждать
func walk_count(junction: int, phase: String) -> int:
	var j: Variant = junctions.get(junction)
	if j == null:
		return 0
	var col := 4 if phase == "B" else 3
	return ceili(_left(j, func(r: Array) -> bool: return r[col]))


## с, сколько всего длится пешеходный свет через дорогу этой фазы
func walk_full(junction: int, phase: String) -> float:
	var j: Variant = junctions.get(junction)
	if j == null:
		return 0.0
	var col := 4 if phase == "B" else 3
	var sum := 0.0
	for r: Array in j.plan:
		if r[col]:
			sum += float(r[0])
	return sum


## с до первой строки, где ответ is_on другой, чем сейчас
func _left(j: Dictionary, is_on: Callable) -> float:
	var now := _row(j)
	var on: bool = is_on.call(j.plan[now[0]])
	var left: float = now[1]
	for n in range(1, j.plan.size()):
		var r: Array = j.plan[(int(now[0]) + n) % j.plan.size()]
		if is_on.call(r) != on:
			break
		left += float(r[0])
	return left


## перекрёстки в радиусе, м: словари из signals.json (id, x, z, kind, ways)
func near(pos: Vector3, r: float) -> Array:
	return junctions.values().filter(func(j: Dictionary) -> bool: return Vector2(j.x - pos.x, j.z - pos.z).length() <= r)


func break_way(junction: int, link: int, dir: int) -> void:
	var k := _key(link, dir)
	if _ways.has(k) and not _broken.has(k):
		_broken[k] = true
		changed.emit(junction)


func fix_way(junction: int, link: int, dir: int) -> void:
	if _broken.erase(_key(link, dir)):
		changed.emit(junction)


func _process(dt: float) -> void:
	_clock += dt
	_since += dt
	if _since < TICK:
		return
	_since = 0.0
	for id: int in junctions:
		var j: Dictionary = junctions[id]
		var now: int = _row(j)[0]
		var was: int = _stages.get(id, now)
		_stages[id] = now
		if was != now:
			changed.emit(id)

extends Node
## Служба светофоров (план 11, пункт 11). Данные assets/data/signals.json, всё в метрах.
## Моделей здесь нет: только цвета, стоп-линии и сбитые столбы. Часы те же, что у потока.

signal changed(junction: int) ## сменился цвет или столб сбит/вернулся

## [сколько секунд, фаза A, фаза B, пешеходам можно]; старые таблицы, когда в signals.json нет ключа cycle
const CROSS := [[18.0, "green", "red", false], [3.0, "yellow", "red", false], [1.0, "red", "red", false],
	[16.0, "red", "green", false], [3.0, "red", "yellow", false], [1.0, "red", "red", false], [8.0, "red", "red", true]]
const WALK := [[30.0, "green", "green", false], [3.0, "yellow", "yellow", false], [12.0, "red", "red", true], [5.0, "red", "red", false]]
const TICK := 0.1

static var _cross: Array = CROSS
static var _walk: Array = WALK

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
	_cross = CROSS
	_walk = WALK
	if not data is Dictionary:
		return
	var cycle: Variant = data.get("cycle")
	if cycle is Dictionary:
		_cross = _rows(cycle.get("cross"), CROSS)
		_walk = _rows(cycle.get("walk"), WALK)
	zebras = data.get("zebras", [])
	for j: Dictionary in data.get("junctions", []):
		j.id = int(j.id)
		junctions[j.id] = j
		for w: Dictionary in j.ways:
			w.link = int(w.link)
			w.dir = int(w.dir)
			_ways[_key(w.link, w.dir)] = {junction = j.id, phase = String(w.phase), stop = float(w.stop)}


## строки цикла из данных; битые или пустые: старая таблица
static func _rows(rows: Variant, old: Array) -> Array:
	if not rows is Array or rows.is_empty():
		return old
	for r: Variant in rows:
		if not r is Array or r.size() < 4 or float(r[0]) <= 0.0:
			return old
	return rows


static func _table(kind: String) -> Array:
	return _walk if kind == "walk" else _cross


static func _period(table: Array) -> float:
	var sum := 0.0
	for r: Array in table:
		sum += r[0]
	return sum


static func _key(link: int, dir: int) -> int:
	return link * 2 + (1 if dir > 0 else 0)


## номер отрезка цикла и сколько секунд ему осталось
static func stage(kind: String, t: float) -> Array:
	var table := _table(kind)
	var x := fposmod(t, _period(table))
	for i in table.size():
		if x < table[i][0]:
			return [i, table[i][0] - x]
		x -= table[i][0]
	return [table.size() - 1, 0.0]


static func colour(kind: String, phase: String, t: float) -> String:
	var table := _table(kind)
	return table[stage(kind, t)[0]][2 if phase == "B" else 1]


static func walk_time(kind: String, t: float) -> float:
	var table := _table(kind)
	var now := stage(kind, t)
	return now[1] if table[now[0]][3] else 0.0


func _now() -> float:
	var traffic: Node = game.sys("traffic") if game else null
	return traffic._clock if traffic else _clock


## "green" | "yellow" | "red" | "off" (нет такого перекрёстка)
func light(junction: int, phase: String) -> String:
	var j: Variant = junctions.get(junction)
	if j == null:
		return "off"
	return colour(j.kind, phase, _now() + j.shift)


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


## с, сколько ещё можно идти пешеходу; 0 нельзя
func walk_left(junction: int) -> float:
	var j: Variant = junctions.get(junction)
	return 0.0 if j == null else walk_time(j.kind, _now() + j.shift)


## с до конца зелёного на этом подъезде; 0 если сейчас не зелёный или светофора нет
func way_left(link: int, dir: int) -> float:
	if way_light(link, dir) != "green":
		return 0.0
	var w: Dictionary = _ways[_key(link, dir)]
	var j: Dictionary = junctions[w.junction]
	var table := _table(j.kind)
	var col := 2 if w.phase == "B" else 1
	var now := stage(j.kind, _now() + j.shift)
	var left: float = now[1]
	for n in range(1, table.size()):
		var row: Array = table[(int(now[0]) + n) % table.size()]
		if row[col] != "green":
			break
		left += row[0]
	return left


## с, сколько всего длится пешеходный свет; 0 если такого перекрёстка нет
func walk_full(junction: int) -> float:
	var j: Variant = junctions.get(junction)
	if j == null:
		return 0.0
	var sum := 0.0
	for r: Array in _table(j.kind):
		if r[3]:
			sum += r[0]
	return sum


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
	var t := _now()
	for id: int in junctions:
		var j: Dictionary = junctions[id]
		var now: int = stage(j.kind, t + j.shift)[0]
		var was: int = _stages.get(id, now)
		_stages[id] = now
		if was != now:
			changed.emit(id)

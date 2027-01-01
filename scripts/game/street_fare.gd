extends Node
## Пассажир прямо с улицы (план 12, пункт 19): стоит у дороги впереди и ловит такси рукой.
## Ставит и ведёт его passengers.gd (call_at, cancel). Карточку и саму поездку ведёт taxi.gd: waiting(), take().

const G := preload("res://scripts/cars/road_graph.gd")
const Clients := preload("res://scripts/game/clients.gd")
const Words := preload("res://scripts/game/words.gd")
const S := U.STUD
# ===== что можно крутить =====
const FIRST_IN := 90.0 ## с езды до первого
const NEXT_IN := [240.0, 420.0] ## с до следующего
const RETRY := 5.0 ## с: не нашлось места
const AHEAD := [70.0, 130.0] ## м по дороге впереди
const NOT_CLOSER := 60.0 ## м по прямой: ближе не появляется на глазах
const END_GAP := 15.0 ## м от перекрёстка
const LIGHT_GAP := 25.0 ## м от светофора
const MARK_GAP := 30.0 ## м от кружка миссии
const MOVING := 2.0 ## м/с: медленнее это не езда
const HELLO := 40.0 ## м: окликает голосом
const PASSED := 60.0 ## м позади: не взяли
const GONE := 220.0 ## м: свернул в другую сторону
const PATIENCE := 60.0 ## с стоит с поднятой рукой
const NEAR := 20.0 ## м: пока машина рядом, не уходит
const EVERY_FACE := 3 ## каждый такой это кто-то из пассажиров ride_talks.json
const SIGN_UP := 2.4 ## м: значок над головой
const YELLOW := Color(1.0, 0.77, 0.18)
# ==============================

var game: Game
var _faces: Array = [] ## [{id, models}]
var _id := 0 ## житель, который ловит
var _who := "" ## id пассажира из ride_talks.json, "" прохожий
var _wait := FIRST_IN
var _time := 0.0
var _hello := false
var _count := 0 ## сколько уже ловило
var _sign: Label3D


func start() -> void:
	var got: Variant = JSON.parse_string(FileAccess.get_file_as_string(Clients.FILE)) if FileAccess.file_exists(Clients.FILE) else null
	if got is Dictionary and got.get("passengers") is Array:
		_faces = got.passengers
	var crew := game.sys("passengers")
	if crew:
		crew.lost.connect(_on_lost)
	_sign = Label3D.new()
	_sign.modulate = YELLOW
	_sign.outline_modulate = Color.BLACK
	_sign.font_size = 72
	_sign.outline_size = 24
	_sign.pixel_size = 0.008
	_sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_sign.visible = false
	add_child(_sign)


# ---------- что зовёт taxi.gd ----------

## {id, spot: где стоит, stop: где встать машине, model, who}; {} никого
func waiting() -> Dictionary:
	var crew := game.sys("passengers") if game else null
	var people := game.sys("people") if game else null
	if _id == 0 or crew == null or people == null:
		return {}
	var n: Variant = people.get_npc(_id)
	var spot: Vector3 = crew.spot(_id)
	if n == null or spot == Vector3.INF:
		return {}
	return {id = _id, spot = spot, stop = crew.stop_at(_id), model = n.model, who = _who}


## отдать его такси: дальше им управляет taxi.gd. {}: уже ушёл
func take() -> Dictionary:
	var got := waiting()
	if not got.is_empty():
		_forget()
	return got


func map_marks() -> Array:
	var got := waiting()
	return [] if got.is_empty() else [{icon = "fare", pos = got.spot, color = YELLOW, name = Words.t("Пассажир")}]


# ---------- ход ----------

func _physics_process(dt: float) -> void:
	if game == null or not game.is_ready or game.sys("passengers") == null or _sign == null:
		return
	if _id != 0:
		_stand(dt)
		return
	var taxi := game.sys("taxi")
	if taxi and (taxi.state != "line" or not taxi.offer.is_empty()) or not Clients.free_driving(game):
		return
	var car: Object = game.sys("story").driven()
	if car.linear_velocity.length() < MOVING:
		return
	_wait -= dt
	if _wait <= 0.0:
		_wait = randf_range(NEXT_IN[0], NEXT_IN[1]) if _spawn(car) else RETRY


func _stand(dt: float) -> void:
	var got := waiting()
	if got.is_empty():
		_forget()
		return
	if _busy():
		_leave()
		return
	var people := game.sys("people")
	var n: Variant = people.get_npc(_id)
	_sign.text = Words.t("ТАКСИ")
	_sign.visible = true
	_sign.global_position = n.pos + Vector3.UP * SIGN_UP
	var focus: Node3D = game.focus()
	var to: Vector3 = got.spot - focus.global_position
	var far := Vector2(to.x, to.z).length()
	if far < HELLO and not _hello:
		_hello = true
		people.speak(_id, "hello_taxi")
	var behind := to.dot(-focus.global_basis.z) < 0.0
	_time += dt
	if far > GONE or behind and far > PASSED or _time > PATIENCE and far > NEAR:
		_leave()


## миссия, розыск, курьер или такси занято другим заказом
func _busy() -> bool:
	var story := game.sys("story")
	var wanted := game.sys("wanted")
	var jobs := game.sys("jobs")
	var taxi := game.sys("taxi")
	return story != null and story.busy() or wanted != null and wanted.stars > 0 or jobs != null and not jobs.job.is_empty() or taxi != null and taxi.state != "line"


func _spawn(car: Object) -> bool:
	var at := ahead(car.global_position, -car.global_basis.z, randf_range(AHEAD[0], AHEAD[1]))
	if at == Vector3.INF or Vector2(at.x - car.global_position.x, at.z - car.global_position.z).length() < NOT_CLOSER:
		return false
	var signals := game.sys("signals")
	if signals and not signals.near(at, LIGHT_GAP).is_empty():
		return false
	var story := game.sys("story")
	if story and story.map_marks().any(func(m: Dictionary) -> bool: return Vector2(m.pos.x - at.x, m.pos.z - at.z).length() < MARK_GAP):
		return false
	var who := ""
	var model := 0
	if _count % EVERY_FACE == EVERY_FACE - 1 and not _faces.is_empty():
		var face: Dictionary = _faces.pick_random()
		who = str(face.id)
		var clients := game.sys("clients")
		model = clients.look(who) if clients else 0
		if model == 0:
			model = int(face.models.pick_random())
	_id = game.sys("passengers").call_at(at, "simple", model)
	if _id == 0:
		return false
	_who = who
	_count += 1
	_time = 0.0
	_hello = false
	return true


## точка в metres по дороге впереди, чуть правее оси (край дороги найдёт passengers.roadside). INF: нет такой
static func ahead(from: Vector3, forward: Vector3, metres: float) -> Vector3:
	var found: Dictionary = G.nearest_link(from / S)
	if found.is_empty():
		return Vector3.INF
	var link: int = found.link
	var l: Dictionary = G.links[link]
	var dir := 1 if forward.dot(G.nodes[l.b].pos - G.nodes[l.a].pos) >= 0.0 else -1
	var done: float = (found.t if dir > 0 else 1.0 - found.t) * l.len ## studs уже позади на этой связи
	var left := metres / S + done ## studs от начала этой связи
	for hop in 20:
		if left <= l.len:
			break
		var node: int = l.b if dir > 0 else l.a
		var u: Vector3 = (G.nodes[l.b].pos - G.nodes[l.a].pos) / l.len * dir
		var best := {}
		var straight := 0.5 # круче 60° это уже поворот: куда свернёт игрок, не угадать
		for e: Dictionary in G.open_exits(node, link):
			var o: Dictionary = G.links[e.link]
			var d: float = u.dot((G.nodes[o.b].pos - G.nodes[o.a].pos) / o.len * int(e.dir))
			if d > straight:
				straight = d
				best = e
		if best.is_empty():
			return Vector3.INF
		left -= l.len
		link = best.link
		dir = best.dir
		l = G.links[link]
	if left > l.len - END_GAP / S or left < END_GAP / S or l.flags & (8 + 16):
		return Vector3.INF
	var start_: Vector3 = G.nodes[l.a if dir > 0 else l.b].pos
	var way: Vector3 = (G.nodes[l.b].pos - G.nodes[l.a].pos) / l.len * dir
	return (start_ + way * left + Vector3(-way.z, 0, way.x)) * S


# ---------- конец ----------

## опускает руку и идёт по своим делам
func _leave() -> void:
	var crew := game.sys("passengers")
	var id := _id
	_forget()
	crew.cancel(id)


func _forget() -> void:
	_id = 0
	_who = ""
	_sign.visible = false


func _on_lost(id: int) -> void:
	if id == _id and _id != 0:
		_forget()

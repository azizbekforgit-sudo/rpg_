extends Node3D
## Тапчаны и скамейки города: подойти, E, сесть. У тапчана со стариками: чай и нарды. Данные: assets/data/life/things.json.
## Где стоят, знает objects.gd (objects.json и district_life.json). Сажает на чужое место тоже этот файл: sit_at() зовут кирпичики случаев.

const Mini := preload("res://scripts/life/mini.gd")
const Hands := preload("res://scripts/life/hands.gd")
const Words := preload("res://scripts/game/words.gd")
const FILE := "res://assets/data/life/things.json"
# ===== что можно крутить =====
const TICK := 0.5
const ELDERS_FROM := 32.0 ## м: ближе не появляются на глазах
const ELDERS_TO := 75.0
const ELDERS_GONE := 95.0
const HELLO := 6.0 ## м: зовут за стол
const STEP_OUT := 0.75 ## м: встаёт перед сиденьем
const TAKEN := 0.55 ## м: ближе к месту кто-то сидит
const FLOOR_NEAR := 1.6 ## м: выше или ниже не достать
const SIP_TIME := 3.0
# ==============================

var game: Game
var hands: Hands
var _data := {}
var _panel: Mini
var _places := {} ## имя -> [номер строки objects.rows]
var _seat: Node3D ## место, на котором сидит герой
var _out := Vector3.ZERO
var _with_elders := false
var _group := {} ## {row, ids, nodes, said}
var _blocked: Array = [] ## [{at, r}] здесь идёт случай
var _wait := 0.0
var _sip := 0.0
var _tea_at := -INF
var _clock := 0.0
var _game_: Mini.Dice


func _ready() -> void:
	var got: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE)) if FileAccess.file_exists(FILE) else null
	_data = got if got is Dictionary else {}
	hands = Hands.new()
	hands.game = game
	add_child(hands)
	_panel = Mini.new()
	_panel.game = game
	add_child(_panel)


func text(key: String) -> String:
	return str(_data.get("lines", {}).get(key, {}).get("uz" if Words.uz else "ru", key))


func _rows() -> Array:
	var objects := game.sys("objects") if game else null
	return objects.rows if objects else []


func _named(model: String) -> Array:
	var rows := _rows()
	if not _places.has(model) and not rows.is_empty():
		_places[model] = range(rows.size()).filter(func(i: int) -> bool: return rows[i].n == model)
	return _places.get(model, [])


## где стоят предметы model не дальше r м: [{at, yaw}], ближние первыми
func spots(model: String, pos: Vector3, r: float) -> Array:
	var rows := _rows()
	var out: Array = []
	for i: int in _named(model):
		var x: Transform3D = rows[i].xform
		if not rows[i].down and x.origin.distance_to(pos) <= r:
			out.append({at = x.origin, yaw = x.basis.get_euler().y})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.at.distance_squared_to(pos) < b.at.distance_squared_to(pos))
	return out


# ---------- сидеть ----------

func sitting() -> bool:
	return is_instance_valid(_seat)


## top: верх сиденья в мире, yaw: куда лицом (рад), out: где встанет
func sit_at(top: Vector3, yaw: float, out: Vector3) -> bool:
	var player := game.sys("player")
	if player == null or player.seated() or player.hp <= 0:
		return false
	hands.drop()
	_seat = Node3D.new()
	add_child(_seat)
	_seat.global_transform = Transform3D(Basis(Vector3.UP, yaw), top)
	_out = out
	player.show_pose("sit")
	player.sit(self, _seat)
	return true


func stand() -> void:
	if not sitting():
		return
	var player := game.sys("player")
	_drop_seat()
	if player and player.get("_car") == self:
		player.stand(_out)


func _drop_seat() -> void:
	if is_instance_valid(_seat):
		_seat.queue_free()
	_seat = null
	_with_elders = false
	_game_ = null
	_sip = 0.0
	hands.drop()
	_panel.close()


## свободные места рядом: {dist, at, top, yaw, out, row}
func _near_seat(pos: Vector3) -> Dictionary:
	var rows := _rows()
	var people := game.sys("people")
	var cam := get_viewport().get_camera_3d()
	var look := -cam.global_basis.z if cam else Vector3.ZERO
	var best := {}
	var near := INF
	for model: String in ["skameyka", "tapchan"]:
		var info: Dictionary = _data.get(model, {})
		if info.is_empty():
			continue
		for i: int in _named(model):
			var x: Transform3D = rows[i].xform
			if rows[i].down or rows[i].node == null or absf(x.origin.y - pos.y) > FLOOR_NEAR or x.origin.distance_to(pos) > info.reach + 1.5:
				continue
			for s: Dictionary in info.seats:
				var top := x * Vector3(s.p[0], s.p[1], s.p[2])
				var ground := Vector3(top.x, x.origin.y, top.z)
				var d := Vector2(top.x - pos.x, top.z - pos.z).length()
				if d > info.reach or d + Keys.aside(pos, top, look) >= near:
					continue
				if people and people.near(ground, TAKEN).any(func(n: Variant) -> bool: return n.seat < 0):
					continue
				near = d + Keys.aside(pos, top, look)
				var front := Vector3(0, 0.05, -(0.9 + STEP_OUT if model == "tapchan" else STEP_OUT))
				best = {dist = d, at = top, top = top, yaw = x.basis.get_euler().y + deg_to_rad(float(s.yaw)), out = x * (Vector3(s.p[0], 0, 0) + front), row = i}
	return best


## подсказка E: зовёт enter.gd
func ask(pos: Vector3) -> Dictionary:
	if _data.is_empty():
		return {}
	if sitting():
		if _game_:
			return {dist = -1.0, text = _game_.key, call = _game_.press} if _game_.key != "" else {}
		return {dist = -1.0, text = text("stand"), call = stand}
	var player := game.sys("player")
	var story := game.sys("story")
	if player == null or player.seated() or is_instance_valid(hands.held) or story and story.busy():
		return {}
	var got := _near_seat(pos)
	if got.is_empty() or _busy_place(got.at):
		return {}
	return {dist = got.dist, at = got.at, text = text("sit"), call = _sit.bind(got)}


func _sit(got: Dictionary) -> void:
	if sit_at(got.top, got.yaw, got.out):
		_with_elders = not _group.is_empty() and _group.row == got.row
		if _with_elders:
			_menu()


# ---------- старики, чай, нарды ----------

func _menu() -> void:
	_panel.open(text("table"), "", [text("tea"), text("nard")])


func _busy_place(at: Vector3) -> bool:
	return _blocked.any(func(b: Dictionary) -> bool: return b.at.distance_to(at) < b.r)


## случай занял место: свои старики уходят, пока не снимут block
func block(at: Vector3, r := 14.0) -> void:
	unblock(at)
	_blocked.append({at = at, r = r})
	if not _group.is_empty() and _group.at.distance_to(at) < r + 4.0:
		_clear_group()


func unblock(at: Vector3) -> void:
	_blocked = _blocked.filter(func(b: Dictionary) -> bool: return b.at.distance_to(at) > 0.1)


## сидят ли старики у этого тапчана: у каждого места свой постоянный ответ
static func lucky(row: int, share: float) -> bool:
	return fposmod(row * 0.618034, 1.0) < share


func _look_for_elders() -> void:
	var people := game.sys("people")
	var focus: Node3D = game.focus()
	var rule: Dictionary = _data.get("tapchan", {}).get("elders", {})
	if people == null or focus == null or rule.is_empty():
		return
	var here := focus.global_position
	if not _group.is_empty():
		if _group.at.distance_to(here) > ELDERS_GONE:
			_clear_group()
		return
	var hour: float = people.hour()
	if hour < rule.hours[0] or hour >= rule.hours[1]:
		return
	var rows := _rows()
	var best := -1
	var near := ELDERS_TO
	for i: int in _named("tapchan"):
		var d: float = rows[i].xform.origin.distance_to(here)
		if d > ELDERS_FROM and d < near and not rows[i].down and lucky(i, rule.share) and not _busy_place(rows[i].xform.origin):
			best = i
			near = d
	if best >= 0:
		_put_group(best, rule, people)


func _put_group(row: int, rule: Dictionary, people: Node) -> void:
	PersonMesh.data(1)
	var x: Transform3D = _rows()[row].xform
	var looks: Array = rule.looks.duplicate()
	looks.shuffle()
	var ids: Array = []
	for place: Dictionary in rule.places:
		var model := 0
		var key: String = looks.pop_back()
		for id: String in PersonMesh.people:
			if PersonMesh.people[id].key == key:
				model = int(id)
		var at := x * Vector3(place.p[0], place.p[1], place.p[2])
		var id: int = people.spawn(model, at, {keep = true, safe = true, yaw = x.basis.get_euler().y + deg_to_rad(float(place.yaw))})
		if id == 0:
			continue
		var brain := game.sys("brain")
		if brain:
			brain.hold(id)
		people.play(id, "sit")
		ids.append(id)
	var nodes: Array = []
	for thing: Dictionary in rule.table:
		var node: Node3D = load("res://scripts/life/bricks_people.gd").make_prop(thing.n)
		if node:
			add_child(node)
			node.global_transform = x * Transform3D(Basis(), Vector3(thing.p[0], thing.p[1], thing.p[2]))
			nodes.append(node)
	_group = {row = row, at = x.origin, ids = ids, nodes = nodes, said = false}


func _clear_group() -> void:
	if _group.is_empty():
		return
	if _with_elders:
		stand()
	var brain := game.sys("brain")
	var people := game.sys("people")
	for id: int in _group.ids:
		if brain:
			brain.release(id)
		if people:
			people.despawn(id)
	for node: Node3D in _group.nodes:
		node.queue_free()
	_group = {}


func _welcome() -> void:
	var player := game.sys("player")
	if _group.is_empty() or _group.said or _group.ids.is_empty() or player == null or player.global_position.distance_to(_group.at) > HELLO:
		return
	var enter := game.sys("enter")
	if enter and (enter.car_of_player() or enter.heli_of_player()):
		return
	_group.said = true
	var line: Dictionary = _data.welcome.pick_random()
	var people := game.sys("people")
	if people.get_npc(_group.ids[0]) != null: # подпись над головой, как у прохожих
		people.spoke.emit(_group.ids[0], {uz = line.uz, ru = line.ru, file = "", n = 0, reason = "life", voice = "", sec = 3.0})


func _tea() -> void:
	var rule: Dictionary = _data.tea
	var hud := game.sys("hud")
	if _clock - _tea_at < rule.again_min * 60.0:
		if hud:
			hud.toast(text("tea_full"))
		_menu()
		return
	_tea_at = _clock
	_sip = SIP_TIME
	_panel.close()
	hands.bite(load("res://scripts/life/bricks_people.gd").make_prop("piyola"))


func _play_nard() -> void:
	_game_ = Mini.Dice.new()
	_game_.panel = _panel
	_panel.open(text("nard"))


func _physics_process(dt: float) -> void:
	if game == null or not game.is_ready:
		return
	_clock += dt
	_wait -= dt
	if _wait <= 0.0:
		_wait = TICK
		_look_for_elders()
		_welcome()
	if not sitting():
		return
	var player := game.sys("player")
	if player.get("_car") != self or player.hp <= 0: # подняли без нас: сюжет, больница, посадка в машину
		if player.get("_car") == self:
			player.stand(_out)
		_drop_seat()
		return
	if not _with_elders:
		return
	var hud := game.sys("hud")
	if _sip > 0.0:
		_sip -= dt
		if _sip <= 0.0:
			hands.drop()
			player.heal(float(_data.tea.heal))
			if hud:
				hud.toast(text("tea_done"))
			_menu()
	elif _game_:
		var got := _game_.tick(dt)
		if got != "":
			_game_ = null
			_panel.close()
			if hud:
				hud.toast(text("won" if got == "ok" else "lost"), 3.0)
			_menu()
	else:
		match _panel.take():
			0:
				_tea()
			1:
				_play_nard()

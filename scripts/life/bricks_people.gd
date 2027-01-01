extends RefCounted
## Кирпичики случаев для людей и вещей. Зовёт case_run.gd: setup(run), start(step), tick(dt), stop(), ask(pos).
## tick: "" идёт, "ok" или "fail" (у шага "ok" и "fail" это имя ветки). Герой ушёл далеко: "fail".
##
## carry  {what: вещь, to: "spot"|имя, offset, take: строка, put: строка, reach?, attach?: положить тому, к кому несли}
## mini   {game: tempo|dice|cups|prices|pick|collect, title: строка, ...}
##    tempo   {hits, misses, zone, speed, pose: поза героя, climb: на сколько м лезет, press: строка кнопки}
##    dice    нарды, три броска;  cups {swaps}
##    prices  {price, tries, who, yes: реплика, no: реплика}: сам берёт деньги, цена в run.data.paid
##    pick    {options: [строки], right: номер с нуля, tries}
##    collect {what: [вещи случая], into: вещь, куда складывают, take: строка} или {model, count, radius, at, offset}
## sit    {at, offset: [вправо, вперёд, высота сиденья], yaw, text}: ждёт E и сажает; встать: stand_up или сам E
## eat    {model, sec, heal}; attach {what: вещь, who: житель, offset}; detach {what}
## photo  {who: [имена], text}: снимок в альбом телефона; tune {who, sec: 0 до конца случая}: играет дутар
## fire_truck {at, sec}: пожарная едет сюда с сиреной, шаг кончается, когда встала

const Mini := preload("res://scripts/life/mini.gd")
const Props := preload("res://scripts/game/mission_props.gd")
const Album := preload("res://scripts/life/album.gd")
const Tune := preload("res://scripts/life/tune.gd")
const DOES := ["carry", "mini", "sit", "stand_up", "eat", "attach", "detach", "photo", "tune", "fire_truck"]
const GLB := "res://assets/props/new/%s.glb"
# ===== что можно крутить =====
const REACH := 2.2 ## м: взять, отдать, сесть
const PICK := 1.6 ## м: поднять с земли
const AWAY := 22.0 ## м: ушёл от мини-игры
const CARRY_AWAY := 70.0 ## м: ушёл с вещью
const AWAY_FOR := 3.0 ## с
const SHOT_FROM := [1.5, 9.0] ## м: откуда фотографируют
const TRUCK_WAIT := 50.0 ## с: пожарная не доехала
# ==============================

var run: Object
var _step := {}
var _do := ""
var _panel: Mini
var _play: Mini.Play
var _items: Array = [] ## что лежит на земле: collect
var _taken := false
var _word := "" ## итог, который поставила кнопка
var _far := 0.0
var _left := 0.0
var _truck := -1
var _music: Node3D
var _climb: Node3D ## место героя, пока он лезет
var _climb_from := Vector3.ZERO
var _count := 0 ## сколько всего собрать
var _marked := false
var _told := false
var _posed := false


func setup(run_: Object) -> void:
	run = run_
	var things := _things()
	if things:
		things.block(run.spot)


func _things() -> Node:
	return run.game.sys("things")


func _player() -> Node3D:
	return run.game.sys("player")


func _hands() -> Object:
	var things := _things()
	return things.hands if things else null


## своя подпись шага или обычная
func _label(field: String, ru: String, uz: String) -> String:
	return run.text(str(_step[field])) if _step.has(field) else Mini.t(ru, uz)


func start(step: Dictionary) -> void:
	_step = step
	_do = str(step.do)
	_word = ""
	_taken = false
	_far = 0.0
	_left = 0.0
	match _do:
		"mini":
			_start_mini()
		"stand_up":
			if _things():
				_things().stand()
		"eat":
			_left = float(step.get("sec", 3.0))
			if _hands():
				_hands().bite(make_prop(str(step.get("model", "non"))))
		"attach":
			_attach(run.prop(str(step.get("what", ""))), str(step.get("who", "")), step.get("offset", [0, 0.45, 0.9]))
		"detach":
			if _hands() and run.prop(str(step.get("what", ""))):
				_hands().unfollow(run.prop(str(step.what)))
		"tune":
			_start_tune()
		"fire_truck":
			var traffic: Node = run.game.sys("traffic")
			_truck = traffic.dispatch("fire", run.point(str(step.get("at", "spot")), step.get("offset", []))) if traffic else -1
			_left = float(step.get("sec", TRUCK_WAIT))


func tick(dt: float) -> String:
	var word := _tick(dt)
	if word != "":
		_clear()
	return word


func _tick(dt: float) -> String:
	_lead()
	match _do:
		"carry":
			return _tick_carry(dt)
		"mini":
			return _tick_mini(dt)
		"sit":
			return "ok" if _things() == null or _things().sitting() else ("fail" if _gone(dt, AWAY) else "")
		"eat":
			_left -= dt
			if _left > 0.0:
				return ""
			if _hands():
				_hands().drop()
			_player().heal(float(_step.get("heal", 20.0)))
		"photo":
			return _word if _word != "" else ("fail" if _gone(dt, AWAY) else "")
		"fire_truck":
			_left -= dt
			var traffic: Node = run.game.sys("traffic")
			var car: Dictionary = traffic.get_car(_truck) if traffic and _truck >= 0 else {}
			return "" if _left > 0.0 and not car.is_empty() and not car.arrived else "ok"
	return "ok"


func stop() -> void:
	_end_mini()
	_clear()
	if _hands() and _taken and is_instance_valid(_hands().held):
		_hands().drop()
	if is_instance_valid(_music):
		_music.queue_free()
	_music = null
	if _truck >= 0 and run.game.sys("traffic"):
		run.game.sys("traffic").dismiss(_truck)
	_truck = -1
	if _things():
		_things().unblock(run.spot)


## герой далеко уже AWAY_FOR секунд
func _gone(dt: float, metres: float) -> bool:
	_far = _far + dt if run.near_player(run.spot) > metres else 0.0
	return _far > AWAY_FOR


func _on_foot() -> bool:
	var enter: Node = run.game.sys("enter")
	return (enter == null or enter.car_of_player() == null) and _player().hp > 0


# ---------- подсказка E ----------

func ask(pos: Vector3) -> Dictionary:
	match _do:
		"carry":
			return _ask_carry(pos)
		"mini":
			if not _items.is_empty():
				return _ask_items(pos)
			if _play and _play.key != "":
				return {dist = -2.0, text = _play.key, call = _play.press}
		"sit":
			var at := _seat_at()
			if _things() and not _things().sitting() and _flat_to(at, pos) < REACH:
				return {dist = -2.0, text = _label("text", "Сесть", "O'tirish"), call = _sit}
		"photo":
			return _ask_photo(pos)
	return {}


static func _flat_to(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# ---------- нести ----------

func _goal() -> Vector3:
	return run.point(str(_step.get("to", "spot")), _step.get("offset", []))


func _ask_carry(pos: Vector3) -> Dictionary:
	var node: Node3D = run.prop(str(_step.get("what", "")))
	if _taken:
		var d := _flat_to(_goal(), pos)
		return {dist = -2.0, text = _label("put", "Отдать", "Berish"), call = _put} if d < float(_step.get("reach", REACH)) else {}
	if node and _on_foot() and _flat_to(node.global_position, pos) < REACH:
		return {dist = -2.0, text = _label("take", "Взять", "Olish"), call = _take}
	return {}


func _take() -> void:
	var node: Node3D = run.prop(str(_step.what))
	if node == null or _hands() == null:
		return
	_hands().unfollow(node)
	_hands().carry(node)
	_taken = true
	_sound("cloth")


func _lay(at: Vector3, yaw: float) -> void:
	var node: Node3D = _hands().give()
	_taken = false
	if node == null:
		return
	run.life.add_child(node)
	node.global_position = at
	node.global_rotation = Vector3(0, yaw, 0)
	node.reset_physics_interpolation()


func _put() -> void:
	_lay(_goal(), run.yaw)
	var to := str(_step.get("to", "spot"))
	if _step.has("attach"):
		_attach(run.prop(str(_step.what)), to, _step.attach)
	_sound("cloth")
	_word = "ok"


func _attach(node: Node3D, who: String, offset: Array) -> void:
	var id: int = run.person(who)
	if node and id != 0 and _hands():
		_hands().follow(node, id, Vector3(offset[0], offset[1], offset[2] if offset.size() > 2 else 0.9))


func _tick_carry(dt: float) -> String:
	if _word != "":
		_mark(null)
		return _word
	var node: Node3D = run.prop(str(_step.get("what", "")))
	if node == null or _hands() == null:
		_mark(null)
		return "fail"
	if _taken and not _on_foot(): # сел в машину или упал: вещь остаётся здесь
		_lay(Vector3(_player().global_position.x, run.spot.y, _player().global_position.z), 0.0)
	_mark(_goal() if _taken else node.global_position)
	if _gone(dt, CARRY_AWAY):
		_mark(null)
		if _taken:
			_lay(_player().global_position, 0.0)
		return "fail"
	return ""


## столб света и стрелка на то, куда идти; null: убрать
func _mark(at: Variant) -> void:
	var hud: Node = run.game.sys("hud")
	if hud and (at != null or _marked):
		hud.marker(at, "case")
	_marked = at != null


func _say_goal(text: String) -> void:
	var hud: Node = run.game.sys("hud")
	if hud and (text != "" or _told):
		hud.goal(text, "case")
	_told = text != ""


## что делать сейчас: цель и место для шагов, где идти надо самому
func _lead() -> void:
	match _do:
		"carry":
			_say_goal(Mini.t("Отнеси к отмеченному месту", "Belgilangan joyga olib boring") if _taken else Mini.t("Возьми вещь: столб света над ней", "Narsani oling: ustida yorug'lik"))
		"sit":
			if _things() and not _things().sitting():
				_say_goal(_label("text", "Сесть", "O'tirish"))
				_mark(_seat_at())
		"photo":
			_say_goal(Mini.t("Встань так, чтобы все были в кадре", "Hamma kadrga tushadigan joyda turing"))
			_mark(run.point(_names()[0]))
		"mini":
			if not _items.is_empty():
				_say_goal("%s: %d / %d" % [_label("take", "Поднять", "Ko'tarish"), _count - _items.size(), _count])
				_mark(_closest_item())
		"fire_truck":
			_say_goal(Mini.t("Подожди пожарных", "O't o'chiruvchilarni kuting"))


func _closest_item() -> Vector3:
	var best: Vector3 = _items[0].global_position
	for node: Node3D in _items:
		if run.near_player(node.global_position) < run.near_player(best):
			best = node.global_position
	return best


## шаг кончился: цель гаснет
func _clear() -> void:
	_mark(null)
	_say_goal("")


func _sound(name_: String) -> void:
	var sounds: Node = run.game.sys("sounds")
	if sounds and _player():
		sounds.play(name_, _player().global_position + Vector3.UP, 0.8)


# ---------- маленькие игры ----------

func _start_mini() -> void:
	_panel = Mini.new()
	_panel.game = run.game
	run.life.add_child(_panel)
	var title: String = run.text(str(_step.title)) if _step.has("title") else " "
	_panel.open(title)
	match str(_step.get("game", "tempo")):
		"tempo":
			var p := Mini.Tempo.new()
			p.hits = int(_step.get("hits", 4))
			p.misses = int(_step.get("misses", 3))
			p.zone = float(_step.get("zone", 0.26))
			p.speed = float(_step.get("speed", 0.75))
			p.key = _label("press", "Сейчас!", "Hozir!")
			p.beat.connect(_beat)
			_play = p
			_pose_player()
		"dice":
			_play = Mini.Dice.new()
		"cups":
			var c := Mini.Cups.new()
			c.swaps = int(_step.get("swaps", 6))
			_play = c
		"prices":
			var m := Mini.Prices.new()
			var economy: Node = run.game.sys("economy")
			m.ask_price = Mini.Prices.step1000(run.price(int(_step.get("price", 30000))))
			m.tries = int(_step.get("tries", 2))
			m.money = func(n: int) -> String: return "%s %s" % [economy.format_sum(n) if economy else str(n), Mini.t("сум", "so'm")]
			m.answer.connect(func(yes: bool) -> void:
				var line := str(_step.get("yes" if yes else "no", ""))
				if line != "":
					run.say(str(_step.get("who", "")), line))
			_play = m
		"pick":
			var k := Mini.Pick.new()
			k.names = _step.get("options", []).map(func(x: String) -> String: return run.text(x))
			k.right = int(_step.get("right", 0))
			k.tries = int(_step.get("tries", 2))
			_play = k
		"collect":
			_scatter()
	if _play:
		_play.panel = _panel


func _pose_player() -> void:
	var player := _player()
	if player.seated():
		return
	if _step.has("climb"): # лезет: место героя поднимается с каждым попаданием
		_climb = Node3D.new()
		run.life.add_child(_climb)
		_climb_from = player.global_position
		var to: Vector3 = _goal() - _climb_from
		var turn: float = atan2(-to.x, -to.z) if Vector2(to.x, to.z).length() > 0.2 else player.yaw
		_climb.global_transform = Transform3D(Basis(Vector3.UP, turn), _climb_from + Vector3.UP * 0.47)
		player.show_pose("car_climb")
		player.sit(_climb, _climb)
	elif _step.has("pose"):
		player.show_pose(str(_step.pose))
		_posed = true


func _beat(good: bool) -> void:
	_sound("ui_goal" if good else "ui_click")
	if is_instance_valid(_climb):
		_climb.position.y += float(_step.climb) / float(_step.get("hits", 4)) * (1.0 if good else -0.3)
		_climb.position.y = maxf(_climb.position.y, _climb_from.y + 0.47)


func _tick_mini(dt: float) -> String:
	var word := ""
	if not _items.is_empty() or str(_step.get("game")) == "collect":
		_panel.note = "%d / %d" % [_count - _items.size(), _count]
		word = "ok" if _items.is_empty() else ""
	elif _play:
		word = _play.tick(dt)
	if word == "" and (_gone(dt, AWAY) or _player().hp <= 0 or _play != null and not _on_foot()):
		word = "fail"
	if word == "ok" and _play is Mini.Prices:
		var economy: Node = run.game.sys("economy")
		run.data.paid = _play.price
		if economy == null or not economy.spend(_play.price, "life"):
			var hud: Node = run.game.sys("hud")
			if hud:
				hud.toast(Mini.t("Не хватает денег", "Pul yetmaydi"))
			word = "fail"
	if word != "":
		_end_mini()
	return word


func _end_mini() -> void:
	if is_instance_valid(_panel):
		_panel.queue_free()
	_panel = null
	_play = null
	for node: Node3D in _items:
		if is_instance_valid(node) and not _step.has("what"): # вещи случая уберёт двигатель
			node.queue_free()
	_items = []
	var player := _player()
	if is_instance_valid(_climb):
		if player and player.get("_car") == _climb:
			player.stand(_climb_from + Vector3.UP * 0.05)
		_climb.queue_free()
	_climb = null
	if _posed and player and not player.seated():
		player.stop_pose()
	_posed = false


func _scatter() -> void:
	if _step.has("what"): # уже лежат на земле
		for who: String in _step.what:
			if run.prop(who):
				_items.append(run.prop(who))
		_count = _items.size()
		return
	_count = int(_step.get("count", 8))
	var middle: Vector3 = run.point(str(_step.get("at", "spot")), _step.get("offset", []))
	var count := int(_step.get("count", 8))
	for i in count:
		var node := make_prop(str(_step.get("model", "non")))
		if node == null:
			continue
		run.life.add_child(node)
		# спираль подсолнуха: не слипаются и не стоят рядами
		var r := float(_step.get("radius", 3.0)) * sqrt((i + 0.5) / count)
		var at := middle + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * r
		var y: float = run.ground(at)
		node.global_position = Vector3(at.x, middle.y if is_nan(y) else y, at.z)
		node.rotation.y = i * 1.7
		_items.append(node)


func _ask_items(pos: Vector3) -> Dictionary:
	if not _on_foot():
		return {}
	var best: Node3D = null
	for node: Node3D in _items:
		if _flat_to(node.global_position, pos) < PICK and (best == null or _flat_to(node.global_position, pos) < _flat_to(best.global_position, pos)):
			best = node
	if best == null:
		return {}
	return {dist = -2.0, text = _label("take", "Поднять", "Ko'tarish"), call = func() -> void:
		_items.erase(best)
		_pick_up(best)
		_sound("cloth")}


## вещь поднимают в руки и кладут в корзину: на глазах ничего не пропадает
func _pick_up(node: Node3D) -> void:
	var n := _count - _items.size() - 1
	var into: Node3D = run.prop(str(_step.get("into", "")))
	var move := node.create_tween()
	move.tween_property(node, "global_position", _player().global_position + Vector3.UP, 0.25)
	if into == null:
		move.tween_callback(node.queue_free)
		return
	move.tween_property(node, "global_position", into.global_position + Vector3(0, 0.25 + 0.05 * n, 0), 0.35)


# ---------- сесть ----------

func _seat_at() -> Vector3:
	return run.point(str(_step.get("at", "spot")), _step.get("offset", [0, -0.42, 0.5]))


func _sit() -> void:
	var yaw: float = run.yaw + deg_to_rad(float(_step.get("yaw", 0.0)))
	var out: Array = _step.get("out", [0, 1.7])
	_things().sit_at(_seat_at(), yaw, run.point(str(_step.get("at", "spot")), out) + Vector3.UP * 0.05)


# ---------- музыка ----------

func _start_tune() -> void:
	if is_instance_valid(_music):
		_music.queue_free()
	_music = Tune.new()
	run.life.add_child(_music)
	_music.global_position = run.point(str(_step.get("who", "spot"))) + Vector3.UP


# ---------- снимок ----------

func _names() -> Array:
	var who: Variant = _step.get("who", [])
	return who if who is Array else [who]


## все ли в кадре
func _framed() -> bool:
	var cam: Camera3D = run.life.get_viewport().get_camera_3d()
	return cam != null and _names().all(func(n: String) -> bool: return cam.is_position_in_frustum(run.point(n) + Vector3.UP * 1.3))


func _ask_photo(pos: Vector3) -> Dictionary:
	if _word != "" or _names().is_empty():
		return {}
	var d := _flat_to(run.point(_names()[0]), pos)
	if d > AWAY or not _on_foot():
		return {}
	if d > SHOT_FROM[1]:
		return {dist = -2.0, wait = true, text = Mini.t("Подойди ближе", "Yaqinroq keling"), call = func() -> void: pass}
	if d < SHOT_FROM[0]:
		return {dist = -2.0, wait = true, text = Mini.t("Отойди чуть дальше", "Biroz orqaroq turing"), call = func() -> void: pass}
	if not _framed():
		return {dist = -2.0, wait = true, text = Mini.t("Поверни камеру: все должны попасть в кадр", "Kamerani buring: hamma kadrga tushsin"), call = func() -> void: pass}
	return {dist = -2.0, text = _label("text", "Снять", "Suratga olish"), call = _shoot}


func _shoot() -> void:
	if _word != "":
		return
	_word = "ok"
	_sound("ui_click")
	Album.shoot(run.game)
	var player := _player() # телефон у глаз, пока щёлкает
	if player.has_method("show_pose") and not player.seated():
		player.show_pose("phone")
		run.game.get_tree().create_timer(1.2, false).timeout.connect(func() -> void:
			if is_instance_valid(player) and not player.seated() and player.get("_show") == "phone":
				player.stop_pose())


# ---------- вещи ----------

## модель из assets/props/new или своя из коробок; null: такой нет. Столкновений нет
static func make_prop(model: String) -> Node3D:
	var path := GLB % model
	if ResourceLoader.exists(path):
		return (load(path) as PackedScene).instantiate()
	if model in ["cat", "dog", "puppy", "bouquet", "kazan"]:
		return Props.build(model)
	if model in ["tutun", "olov"]: # дым казана и тандыра, огонь под казаном
		var smoke := CarExtras.puffs(Color(0.82, 0.82, 0.84, 0.35), 14, 3.0, 0.2, 0.7, false) if model == "tutun" \
			else CarExtras.puffs(Color(1.0, 0.55, 0.12), 8, 0.6, 0.1, 0.8, true)
		var holder := Node3D.new()
		holder.add_child(smoke)
		return holder
	var root := Node3D.new()
	var d := Props.Draw.new()
	var wood := Color8(150, 104, 62)
	var steel := Color8(176, 182, 190)
	match model:
		"sack": # мешок риса, больше мальчика
			d.box(Vector3(0, 0.3, 0), Vector3(0.62, 0.6, 0.42), Color8(236, 226, 200))
			d.box(Vector3(0, 0.63, 0), Vector3(0.3, 0.1, 0.24), Color8(220, 206, 172))
			d.box(Vector3(0, 0.32, -0.215), Vector3(0.36, 0.26, 0.01), Color8(60, 140, 80))
		"non": # лепёшка
			for i in 4:
				d.box(Vector3(0, 0.03, 0), Vector3(0.3, 0.06, 0.13), Color8(226, 164, 84), Basis(Vector3.UP, i * PI / 4))
			d.box(Vector3(0, 0.045, 0), Vector3(0.12, 0.05, 0.12), Color8(244, 206, 140))
		"somsa":
			d.box(Vector3(0, 0.05, 0), Vector3(0.15, 0.1, 0.15), Color8(214, 142, 62), Basis(Vector3.UP, PI / 4))
			d.box(Vector3(0, 0.1, 0), Vector3(0.09, 0.03, 0.09), Color8(240, 190, 110), Basis(Vector3.UP, PI / 4))
		"piyola":
			d.box(Vector3(0, 0.03, 0), Vector3(0.1, 0.07, 0.1), Color8(40, 84, 168))
			d.box(Vector3(0, 0.035, 0), Vector3(0.07, 0.066, 0.13), Color8(244, 244, 248))
			d.box(Vector3(0, 0.069, 0), Vector3(0.07, 0.004, 0.07), Color8(150, 170, 70))
		"nard": # доска нардов с шашками
			for s: float in [-1.0, 1.0]:
				d.box(Vector3(s * 0.12, 0.02, 0), Vector3(0.23, 0.04, 0.4), wood.darkened(0.3))
				d.box(Vector3(s * 0.12, 0.042, 0), Vector3(0.2, 0.006, 0.36), Color8(222, 186, 130))
			for i in 8:
				d.box(Vector3(-0.2 + (i % 4) * 0.055 + (0.18 if i % 4 > 1 else 0.0), 0.052, -0.14 if i < 4 else 0.14), Vector3(0.04, 0.016, 0.04), Color8(240, 236, 224) if i % 2 else Color8(60, 34, 26))
		"osh": # коса плова
			d.box(Vector3(0, 0.03, 0), Vector3(0.14, 0.06, 0.14), Color8(40, 84, 168))
			d.box(Vector3(0, 0.035, 0), Vector3(0.1, 0.066, 0.18), Color8(244, 244, 248))
			d.box(Vector3(0, 0.072, 0), Vector3(0.12, 0.03, 0.12), Color8(226, 170, 76))
			d.box(Vector3(0.01, 0.092, 0), Vector3(0.05, 0.02, 0.04), Color8(120, 70, 44))
		"firewood":
			for i in 5:
				d.box(Vector3((i % 3 - 1) * 0.13 + (0.065 if i > 2 else 0.0), 0.06 + (0.12 if i > 2 else 0.0), 0), Vector3(0.11, 0.11, 0.55), wood.lightened(0.1 * (i % 3)))
			d.box(Vector3(0, 0.1, 0), Vector3(0.42, 0.26, 0.04), Color8(90, 70, 50))
		"wrench":
			d.box(Vector3(0, 0.02, 0), Vector3(0.05, 0.03, 0.24), steel)
			for s: float in [-1.0, 1.0]:
				d.box(Vector3(s * 0.035, 0.02, -0.15), Vector3(0.03, 0.03, 0.07), steel)
		"tray": # тандырные самсы на подносе
			d.box(Vector3(0, 0.02, 0), Vector3(0.6, 0.04, 0.4), steel)
			for i in 6:
				d.box(Vector3((i % 3 - 1) * 0.18, 0.08, 0.09 if i > 2 else -0.09), Vector3(0.13, 0.09, 0.13), Color8(214, 142, 62), Basis(Vector3.UP, PI / 4))
		"oyoqlar": # ноги мастера, сам он под машиной
			for x: float in [-0.13, 0.13]:
				d.box(Vector3(x, 0.11, 0), Vector3(0.2, 0.2, 0.9), Color8(44, 62, 104))
				d.box(Vector3(x, 0.17, -0.5), Vector3(0.2, 0.32, 0.13), Color8(40, 36, 34))
		"daraxt": # дерево с толстой веткой: на ней кот
			d.box(Vector3(0, 1.5, 0), Vector3(0.42, 3.0, 0.42), Color8(112, 80, 54))
			d.box(Vector3(0.0, 2.55, -0.65), Vector3(0.2, 0.2, 1.2), Color8(112, 80, 54))
			d.box(Vector3(0, 3.9, 0.25), Vector3(2.8, 1.5, 2.3), Color8(84, 150, 66))
			d.box(Vector3(0.3, 4.9, 0.2), Vector3(1.8, 1.0, 1.7), Color8(104, 172, 78))
			d.box(Vector3(-0.9, 3.4, 0.5), Vector3(1.2, 0.9, 1.4), Color8(70, 132, 58))
		_:
			root.free()
			return null
	root.add_child(Props._mesh(d))
	return root

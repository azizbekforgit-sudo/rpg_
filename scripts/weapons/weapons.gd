extends Node3D
## Оружие игрока (inbox/guns_info/WEAPONS.md): 10 видов, патроны в сохранении ("guns"), магазин в gun_shop.gd.
## Узел создаёт combat.gd: он идёт после игрока, поэтому поза рук ложится поверх ходьбы.
## 1–9 и колесо выбрать, та же цифра убрать, ЛКМ огонь, ПКМ прицел, G перезарядка. На прохожих действует как кулак; детям и людям сюжета урона нет.

const Words := preload("res://scripts/game/words.gd")
const LIST := ["burgut", "boron", "qoplon", "lochin", "chaqmoq", "sher", "yulduz", "ajdar", "mushak", "momaqaldiroq"]
const GIFTS := ["burgut", "boron"] ## по сюжету дают в главе 2, её ещё нет: свои сразу
const GunShop := preload("res://scripts/weapons/gun_shop.gd")
const SHOP := Vector3(1063.8, 0.9, 1645.5) ## studs: дверь торгового центра (npc_poi.json), модели gun_shop в inbox нет
const SHOP_REACH := 4.0 ## м
const VEST := {price = 120000, extra = 50.0} ## inbox/story/economy: +50 здоровья до первого падения
const SCOPE_R := 0.42 ## круг оптики, доля высоты экрана
const DIR := "res://assets/weapons/"
const UPPER := ["Waist", "Neck", "LeftShoulder", "LeftElbow", "LeftWrist", "RightShoulder", "RightElbow", "RightWrist"]
const KICK_TIME := 0.22
const RAISED := 1.5 ## с после выстрела руки ещё подняты
const Touch := preload("res://scripts/game/touch.gd")
const LIKE_FIST := 32.0 ## урон прохожему за выстрел не больше сильного удара кулаком
const AT_CAR := 0.4 ## доля урона, что достаётся машине
const PERSON_R := 0.35
const HEAD_FROM := 1.35 ## м от ступней: выше голова
const PARTS_MAX := 60
const SCARE_EVERY := 0.5 ## с: как часто прицел пугает

var game: Game
var combat: Node
var armed := false
var aiming := false
var data := {}
var mag := 0
var spare := 0
var cur := "burgut"
var owned := {} ## id -> [в магазине, в запасе]

var shop: CanvasLayer
var _list: PanelContainer ## выбор оружия на телефоне
var _defs := {} ## id -> json
var _shells: Array = [] ## летящие хлопушки и ракеты
var _mats := {}
var _meshes := {}
var _nodes := {} ## подвижные части: имя -> [узел, место, поворот]
var _spin := 0.0 ## рад/с, стволы ajdar
var _turns := 0 ## выстрелов для барабана
var _drum := 0.0
var _bright_at := -INF
var _eject_at := INF
var _player: CharacterBody3D
var _people: Node
var _camera: Node
var _poses := {}
var _hand: BoneAttachment3D
var _gun: Node3D
var _muzzle: Node3D
var _held := false
var _clock := 0.0
var _shot_at := -INF
var _scare_at := -INF
var _reload_at := -INF
var _reloading := false
var _hit_at := -INF
var _hit_head := false
var _weight := 0.0 ## поза рук поверх ходьбы
var _over := 0.0 ## камера за правым плечом
var _zoom := 0.0 ## прицел
var _friend := false ## под прицелом тот, в кого стрелять нельзя
var _warn_at := -INF ## когда последний раз напомнили, что в мирных не стреляем
var _ui: Control
var _parts: Array = [] ## [{node, vel, left}]
var _font: Font = ThemeDB.fallback_font


## камера двигает себя в _process с приоритетом 100: сдвиг за плечо кладём после неё
class AfterCamera extends Node:
	var owner_: Node
	func _ready() -> void:
		process_priority = 101
	func _process(dt: float) -> void:
		owner_.after_camera(dt)


func start() -> void:
	_player = game.sys("player")
	_people = game.sys("people")
	if _player == null:
		return
	_action("gun", KEY_1)
	_action("reload", KEY_G)
	for id: String in LIST:
		_defs[id] = JSON.parse_string(FileAccess.get_file_as_string(DIR + id + ".json"))
	_restore()
	var save := game.sys("save")
	_player.vest = float(save.take("vest", 0.0)) if save else 0.0
	_poses = JSON.parse_string(FileAccess.get_file_as_string(DIR + "gun_poses.json"))
	_hand = BoneAttachment3D.new()
	_hand.bone_name = "RightWrist"
	_player.person.add_child(_hand)
	_load(cur)
	_shop_sign()
	shop = GunShop.new()
	shop.weapons = self
	add_child(shop)
	var after := AfterCamera.new()
	after.owner_ = self
	add_child(after)
	var layer := CanvasLayer.new()
	layer.layer = 6
	add_child(layer)
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.draw.connect(_paint)
	layer.add_child(_ui)


static func _action(name_: String, key: Key) -> void:
	if InputMap.has_action(name_):
		return
	InputMap.add_action(name_)
	var e := InputEventKey.new()
	e.physical_keycode = key
	InputMap.action_add_event(name_, e)


# ---------- что своё ----------

func _restore() -> void:
	var save := game.sys("save")
	var old: Variant = save.take("guns", {}) if save else {}
	var had: Dictionary = old.get("own", {}) if old is Dictionary and old.get("own") is Dictionary else {}
	for id: String in LIST:
		var full := [int(_defs[id].magazine), int(_defs[id].spare_ammo_max)]
		var a: Variant = had.get(id)
		if a is Array and a.size() == 2:
			owned[id] = [clampi(int(a[0]), 0, full[0]), clampi(int(a[1]), 0, full[1])]
		elif id in GIFTS and not (old is Dictionary and old.has("own")): # своё изъяли при аресте: само не вернётся
			owned[id] = full
	var last := str(old.get("cur", "")) if old is Dictionary else ""
	cur = last if owned.has(last) else "burgut"
	data = _defs[cur]
	mag = owned[cur][0] if owned.has(cur) else 0
	spare = owned[cur][1] if owned.has(cur) else 0


## арест: всё оружие забирают. false: забирать нечего
func confiscate() -> bool:
	if owned.is_empty():
		return false
	draw_gun(false)
	owned.clear()
	mag = 0
	spare = 0
	_keep()
	return true


func _keep() -> void:
	if owned.has(cur):
		owned[cur] = [mag, spare]
	var save := game.sys("save")
	if save:
		save.store("guns", {own = owned.duplicate(true), cur = cur})


## свои по порядку таблицы
func mine() -> Array:
	return LIST.filter(func(id: String) -> bool: return owned.has(id))


func def(id: String) -> Dictionary:
	return _defs[id]


func has_vest() -> bool:
	return _player.vest >= VEST.extra


func wear_vest() -> void:
	_player.vest = VEST.extra
	var save := game.sys("save")
	if save:
		save.store("vest", _player.vest)


## купить или пополнить: полный магазин и запас
func fill(id: String) -> void:
	if owned.has(cur):
		owned[cur] = [mag, spare]
	owned[id] = [int(_defs[id].magazine), int(_defs[id].spare_ammo_max)]
	if id == cur:
		mag = owned[id][0]
		spare = owned[id][1]
		_reloading = false
	_keep()


## достать id; тот, что уже в руке, убрать
func select(id: String) -> void:
	if not owned.has(id):
		return
	if armed and id == cur:
		draw_gun(false)
		return
	if not _allowed():
		_refuse()
		return
	draw_gun(false)
	if id != cur:
		_keep()
		cur = id
		mag = owned[id][0]
		spare = owned[id][1]
		_load(id)
	draw_gun(true)


## модель в правой ладони: точка Grip в кисти, ствол туда же, куда пальцы
func _load(id: String) -> void:
	data = _defs[id]
	_nodes = {}
	_muzzle = null
	_spin = 0.0
	if _gun:
		_gun.queue_free()
		_gun = null
	var scene := load(DIR + id + ".glb") as PackedScene
	if scene == null:
		push_warning("[weapons] нет модели, нужен godot.py import: " + id)
		return
	_gun = scene.instantiate()
	_hand.add_child(_gun)
	var grip := _gun.find_child("Grip", true, false) as Node3D
	_muzzle = _gun.find_child("Muzzle", true, false) as Node3D
	for part: String in ["Slide", "Mag", "Bolt", "Pump", "Drum", "Hammer", "Barrels", "Rocket", "Eject"]:
		var node := _gun.find_child(part, true, false) as Node3D
		if node:
			_nodes[part] = [node, node.position, node.rotation]
	var k := 1.0 / (_player.person as Node3D).scale.x # кости в единицах модели, оружие в метрах
	var b := Basis(Vector3.RIGHT, -PI / 2).scaled(Vector3.ONE * k)
	var palm := Vector3(0, -0.175 - 0.04 * k, 0) # середина кисти и 4 см к пальцам
	_gun.transform = Transform3D(b, palm - b * (grip.position if grip else Vector3.ZERO))
	_gun.visible = false


# ---------- магазин ----------

func _shop_sign() -> void:
	var sign_ := Label3D.new()
	sign_.text = "QUROL DO'KONI" if Words.uz else "ОРУЖЕЙНЫЙ МАГАЗИН"
	sign_.font_size = 64
	sign_.outline_size = 16
	sign_.pixel_size = 0.005
	sign_.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign_.visibility_range_end = 60.0
	sign_.top_level = true
	add_child(sign_)
	sign_.global_position = SHOP * U.STUD + Vector3.UP * 2.8


## подсказка у двери: зовёт combat.ask
func ask(pos: Vector3) -> Dictionary:
	var at := SHOP * U.STUD
	var dist := Vector2(pos.x - at.x, pos.z - at.z).length()
	if shop == null or dist > SHOP_REACH or absf(pos.y - at.y) > 3.0:
		return {}
	return {dist = dist, at = at, text = "Qurol do'koni" if Words.uz else "Оружейный магазин", call = shop.open.bind(at)}


# ---------- чистые функции ----------

## поза клипа в миг t: {сустав: Vector3 градусы}
static func sample(clip: Dictionary, t: float) -> Dictionary:
	var out := {}
	var keys: Dictionary = clip.get("keys", {})
	for joint: String in keys:
		var list: Array = keys[joint]
		var a: Array = list[0]
		var b: Array = list[0]
		for k: Array in list:
			b = k
			if k[0] >= t:
				break
			a = k
		var w := 0.0 if b[0] <= a[0] else smoothstep(0.0, 1.0, (t - a[0]) / (b[0] - a[0]))
		out[joint] = Vector3(a[1], a[2], a[3]).lerp(Vector3(b[1], b[2], b[3]), w)
	return out


## [в магазине, в запасе] после перезарядки
static func refill(in_mag: int, in_spare: int, size: int) -> Array:
	var n := mini(size - in_mag, in_spare)
	return [in_mag + n, in_spare - n]


## где луч from + dir * t проходит через стоящего человека с ногами в feet: {t, head}; {}: мимо
static func ray_person(from: Vector3, dir: Vector3, feet: Vector3) -> Dictionary:
	var flat := Vector2(dir.x, dir.z)
	if flat.length() < 0.001:
		return {}
	var t := Vector2(feet.x - from.x, feet.z - from.z).dot(flat) / flat.length_squared()
	if t <= 0.0:
		return {}
	var at := from + dir * t
	var h := at.y - feet.y
	if h < 0.0 or h > 1.75 or Vector2(at.x - feet.x, at.z - feet.z).length() > PERSON_R:
		return {}
	return {t = t, head = h > HEAD_FROM}


# ---------- когда можно ----------

func _allowed() -> bool:
	if _player == null or _player.hp <= 0 or _player.seated() or not _player.active or _player.wading():
		return false
	if combat and not combat.is_processing_unhandled_input(): # кнопку удара забрал этап: на пожаре она льёт воду
		return false
	var state := game.sys("state")
	if state and state.mode() not in ["PLAY", "MENU"]: # ролик, разговор, арест, магазин
		return false
	var story := game.sys("story")
	# глава 1 идёт на кулаках
	if story and story.has_method("busy") and story.busy() and str(story.data.get("id", "")) == Game.FIRST:
		return false
	var rooms := game.sys("rooms")
	return rooms == null or rooms.at(_player.global_position) == ""


## в помещении: почему не достаётся
func _refuse() -> void:
	var rooms := game.sys("rooms")
	var hud := game.sys("hud")
	if hud and rooms and _player.hp > 0 and not _player.seated() and rooms.at(_player.global_position) != "":
		hud.toast(Words.t("Здесь с оружием нельзя"))


func draw_gun(on: bool) -> void:
	if on == armed or (on and (not _allowed() or _gun == null)):
		return
	if on and combat:
		combat._set_block(false)
		combat.aimed = {}
	armed = on
	if on:
		_player.drop_phone()
	aiming = false
	_held = false
	_reloading = false # убрал: патроны не добавляются
	_shot_at = -INF
	_eject_at = INF
	_spin = 0.0
	_gun.visible = on
	_player.set("gun_pace", float(data.get("walk_speed_multiplier", 1.0)) if on else 1.0)
	_keep()


func reload() -> void:
	if armed and not _reloading and mag < int(data.magazine) and spare > 0:
		_reloading = true
		_reload_at = _clock
		_sound("reload")


func _sound(what: String) -> void:
	var sounds := game.sys("sounds")
	if sounds:
		sounds.play("gun_%s_%s" % [cur, what], _player.global_position + Vector3.UP * 1.3, 1.0)


# ---------- ввод ----------

func _unhandled_input(event: InputEvent) -> void:
	if _player == null or (event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION):
		return
	var state := game.sys("state")
	if state and not state.playing():
		return
	if event.is_action_pressed("gun"):
		if event is InputEventAction:
			_toggle_list()
		elif not mine().is_empty():
			select(mine()[0])
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var n: int = event.physical_keycode - KEY_2 + 1
		if n >= 1 and n < 9 and n < mine().size():
			select(mine()[n])
			return
	if not armed:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var have := mine()
		var step := 1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1
		if have.size() > 1:
			select(have[posmod(have.find(cur) + step, have.size())])
		get_viewport().set_input_as_handled()
		return
	var phone := event is InputEventAction # кнопки телефона
	if event.is_action_pressed("attack"):
		_held = true
		_fire()
	elif event.is_action_released("attack"):
		_held = false
	elif event.is_action_pressed("block"):
		aiming = not aiming if phone else true
	elif event.is_action_released("block") and not phone:
		aiming = false
	elif event.is_action_pressed("reload") or (phone and event.is_action_pressed("dodge")):
		reload()


## телефон: кнопка «оружие» открывает список своих
func _toggle_list() -> void:
	if _list:
		_close_list()
		return
	if not _allowed():
		_refuse()
		return
	_list = PanelContainer.new()
	_list.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_list.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_list.grow_vertical = Control.GROW_DIRECTION_BOTH
	var box := GridContainer.new()
	box.columns = 2
	_list.add_child(box)
	for id: String in mine():
		_row(box, "%s  %d" % [_defs[id].name_uz if Words.uz else _defs[id].name_ru, owned[id][0] + owned[id][1] if id != cur else mag + spare], func() -> void:
			_close_list()
			if not (armed and id == cur):
				select(id))
	_row(box, "Yashirish" if Words.uz else "Убрать", func() -> void:
		_close_list()
		draw_gun(false))
	_ui.get_parent().add_child(_list)


func _row(box: Control, text: String, call_: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(230, 56)
	b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(call_)
	box.add_child(b)


func _close_list() -> void:
	if _list:
		_list.queue_free()
		_list = null


# ---------- выстрел ----------

## под прицелом: {point, npc, enemy, head, wall}
func _look(spread_deg: float) -> Dictionary:
	var cam := get_viewport().get_camera_3d()
	var mid := get_viewport().get_visible_rect().size / 2.0
	var from := cam.project_ray_origin(mid)
	var dir := cam.project_ray_normal(mid)
	if spread_deg > 0.0:
		var side := dir.cross(Vector3.UP).normalized()
		dir = dir.rotated(side.rotated(dir, randf() * TAU), deg_to_rad(spread_deg) * sqrt(randf()))
	var skip := maxf(0.0, (_player.global_position + Vector3.UP * 1.4 - from).dot(dir)) # то, что между камерой и героем, не цель
	var reach := skip + float(data.range_m)
	var out := {point = from + dir * reach, npc = null, enemy = false, head = false, wall = false}
	var best := reach
	var q := PhysicsRayQueryParameters3D.create(from + dir * skip, from + dir * reach, Layers.SOLID_MASK)
	q.exclude = [_player.get_rid()]
	var got := get_world_3d().direct_space_state.intersect_ray(q)
	if not got.is_empty():
		best = from.distance_to(got.position)
		out.point = got.position
		out.wall = true
		out.body = got.collider
	if _people:
		for n: Variant in _people.near(_player.global_position, float(data.range_m)):
			if n.seat >= 0 or n.state == "Down":
				continue
			var hit := ray_person(from, dir, n.pos)
			if hit.is_empty() or hit.t < skip or hit.t >= best:
				continue
			best = hit.t
			out = {point = from + dir * best, npc = n, enemy = _can_hurt(n), head = hit.head, wall = false}
	return out


## по кому пуля проходит: враг сюжета или любой взрослый прохожий
func _can_hurt(n: Variant) -> bool:
	return _enemy(n) or not (n.story or n.safe or n.role == "child")


## урон: прохожему не больше сильного удара кулаком
func _damage(id: int, amount: float) -> void:
	_people.hit(id, amount if _people.is_story(id) else minf(amount, LIKE_FIST), {kind = "player", id = 1})


## только враг сюжета, который дерётся с игроком
func _enemy(n: Variant) -> bool:
	return n.story and not n.safe and combat != null and combat._hostile(n)


func _fire() -> void:
	if not armed or _reloading or _clock - _shot_at < 1.0 / float(data.shots_per_second):
		return
	if data.has("spin_up_seconds") and _spin < 5.0 * TAU * 0.98:
		return # стволы ещё раскручиваются
	if mag <= 0:
		if spare > 0:
			reload()
		else:
			_shot_at = _clock
			_sound("empty")
		return
	var first := _look(0.0)
	if first.npc != null and not first.enemy:
		var hud := game.sys("hud")
		if hud and _clock - _warn_at >= 5.0:
			_warn_at = _clock
			hud.toast(Words.t("В мирных не стреляем"))
		return
	var spread: float = data.spread_aim_deg if aiming else data.spread_hip_deg
	if Vector2(_player.velocity.x, _player.velocity.z).length() > U.STUD * 18.0:
		spread *= 1.5
	_face_camera()
	_shot_at = _clock
	mag -= 1
	_turns += 1
	_keep()
	var start_ := _muzzle.global_position if _muzzle else _player.global_position + Vector3.UP * 1.3
	var bright: bool = not data.automatic or _clock - _bright_at >= 0.34 # не чаще трёх ярких вспышек в секунду
	if bright:
		_bright_at = _clock
	_flash(start_, bright)
	_sound("shot")
	if _nodes.has("Eject"):
		_eject_at = _clock + (0.35 if _nodes.has("Pump") else 0.0)
	if data.has("projectile_speed_m_s"):
		_launch(start_, _look(spread))
	else:
		_bullets(start_, spread)
	if _camera:
		_camera.shake(float(data.shake))
	if _people:
		_people.stimulus.emit("shot", _player.global_position, {source = {kind = "player", id = 1}})
	if mag <= 0:
		reload()


## луч на каждую дробину; урон по врагу складывается и наносится разом
func _bullets(start_: Vector3, spread: float) -> void:
	var hurt := {} ## id -> [урон, в голову]
	for i in int(data.pellets):
		var aim := _look(spread)
		if game.quality == "phone" and i == 0:
			aim = _help(aim)
		# второй луч от ствола: стена на пути забирает пулю
		var got := _wall(start_, start_.lerp(aim.point, 0.995))
		if not got.is_empty():
			aim = {point = got.position, npc = null, enemy = false, head = false, wall = true, body = got.collider}
		_tracer(start_, aim.point)
		if aim.npc != null and aim.enemy:
			var had: Array = hurt.get(aim.npc.id, [0.0, false])
			hurt[aim.npc.id] = [had[0] + data.damage * (data.head_multiplier if aim.head else 1.0), had[1] or aim.head]
			_burst(aim.point, [Color(0.95, 0.95, 0.93), Color(0.97, 0.78, 0.27)])
		elif aim.wall:
			if aim.get("body") is Car:
				(aim.body as Car).hurt(data.damage * AT_CAR)
			_burst(aim.point, [Color(0.6, 0.6, 0.62)])
	for id: int in hurt:
		_damage(id, hurt[id][0])
		_hit_at = _clock
		_hit_head = hurt[id][1]
	if not hurt.is_empty() and float(data.hit_stop_seconds) > 0.0:
		ClipPlayer.hit_stop()


func _wall(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, Layers.SOLID_MASK)
	q.exclude = [_player.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q)


# ---------- салют и ракета ----------

func _launch(from: Vector3, aim: Dictionary) -> void:
	var dir: Vector3 = (aim.point - from).normalized()
	var ball := _bit(_box(Vector3(0.09, 0.09, 0.22)), Color(1.0, 0.82, 0.25), from, Vector3.ZERO, INF, false)
	if absf(dir.y) < 0.99:
		ball.look_at(from + dir)
	_shells.append({node = ball, dir = dir, speed = float(data.projectile_speed_m_s), left = float(data.range_m), def = data})


func _fly(dt: float) -> void:
	for i in range(_shells.size() - 1, -1, -1):
		var s: Dictionary = _shells[i]
		var from: Vector3 = s.node.global_position
		var reach := minf(s.speed * dt, s.left)
		var to: Vector3 = from + s.dir * reach
		var got := _wall(from, to)
		var best: float = reach if got.is_empty() else from.distance_to(got.position)
		var struck := not got.is_empty()
		if _people:
			for n: Variant in _people.near(from, reach + 2.0):
				if n.state == "Down" or n.seat >= 0:
					continue
				var hit := ray_person(from, s.dir, n.pos)
				if not hit.is_empty() and hit.t <= best:
					best = hit.t
					struck = true
		s.left -= reach
		if struck or s.left <= 0.0:
			_blast(from + s.dir * maxf(0.0, best - 0.15), s.def)
			s.node.queue_free()
			_shells.remove_at(i)
		else:
			s.node.global_position = to


## хлопок: враги по расстоянию и не за стеной, игрок получает треть, машины и дома целы
func _blast(at: Vector3, def_: Dictionary) -> void:
	var radius: float = def_.blast_radius_m
	var big := str(def_.blast_sound) == "explosion"
	if _people:
		for n: Variant in _people.near(at, radius + 1.0):
			var chest: Vector3 = n.pos + Vector3.UP
			var d := at.distance_to(chest)
			if d < radius and _can_hurt(n) and n.seat < 0 and _wall(at, chest).is_empty():
				_damage(n.id, float(def_.damage) * (1.0 - d / radius))
				_hit_at = _clock
				_hit_head = false
		_people.stimulus.emit("shot", at, {source = {kind = "player", id = 1}})
	var me := _player.global_position + Vector3.UP
	var far := at.distance_to(me)
	if far < radius and not _player.seated() and _wall(at, me).is_empty():
		_player.hurt(float(def_.damage) * (1.0 - far / radius) / 3.0)
	var half := 0.5 if game.quality == "phone" else 1.0
	var colors := [Color(1.0, 0.82, 0.25), Color(1.0, 0.45, 0.75), Color(0.4, 0.75, 1.0), Color(0.97, 0.97, 0.97)]
	for i in int((24 if big else 16) * half):
		var dir := Vector3(randf_range(-1, 1), randf_range(-0.2, 1), randf_range(-1, 1)).normalized()
		_bit(_box(Vector3.ONE * 0.12), colors[i % 4], at, dir * radius * 2.0, 0.7)
	for i in int((6 if big else 3) * half):
		var smoke := _bit(_ball(0.4), Color(0.92, 0.92, 0.92, 0.75), at + Vector3(randf_range(-1, 1), randf_range(0, 1), randf_range(-1, 1)) * radius * 0.3, Vector3.ZERO, 0.8, false)
		smoke.scale = Vector3.ONE * 0.2
		var tw := smoke.create_tween()
		tw.tween_property(smoke, "scale", Vector3.ONE * 1.4, 0.4)
		tw.tween_property(smoke, "scale", Vector3.ONE * 0.05, 0.4)
	_bit(_ball(radius * 0.4), Color(1.0, 0.97, 0.85, 0.35), at, Vector3.ZERO, 0.05, false)
	if _camera:
		_camera.shake(float(def_.shake) * clampf(1.0 - far / 25.0, 0.0, 1.0))
	var sounds := game.sys("sounds")
	if sounds:
		sounds.play("gun_%s_%s" % [def_.id, def_.blast_sound], at, 1.0)


## на телефоне враг в 3° от середины считается целью
func _help(aim: Dictionary) -> Dictionary:
	if aim.enemy or _people == null:
		return aim
	var cam := get_viewport().get_camera_3d()
	var fwd := -cam.global_basis.z
	for n: Variant in _people.near(_player.global_position, float(data.range_m)):
		if n.seat >= 0 or n.state == "Down" or not _enemy(n):
			continue
		var chest: Vector3 = n.pos + Vector3.UP * 1.1
		if fwd.angle_to(chest - cam.global_position) <= deg_to_rad(3.0):
			return {point = chest, npc = n, enemy = true, head = false, wall = false}
	return aim


func _face_camera() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var f := -cam.global_basis.z
	_player.yaw = atan2(-f.x, -f.z)
	_player.rotation.y = _player.yaw


## житель под прицелом: руки вверх (npc_decide, событие aim); людей сюжета не трогаем
func _scare() -> void:
	_scare_at = _clock
	var n: Variant = _look(0.0).npc
	if n == null or n.story or n.role == "child" or _people == null: # детей не пугаем
		return
	_people.stimulus.emit("aim", _player.global_position, {source = {kind = "player", id = 1}, victim = {kind = "npc", id = n.id}})


# ---------- вспышка, след, пыль ----------

## мелочь на время; capped: входит в предел PARTS_MAX, старые убираются первыми
func _bit(mesh: Mesh, color: Color, at: Vector3, vel: Vector3, life: float, capped := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if not _mats.has(color):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = color
		if color.a < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mats[color] = m
	mi.material_override = _mats[color]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.top_level = true
	add_child(mi)
	mi.global_position = at
	if life < INF:
		_parts.append({node = mi, vel = vel, left = life, capped = capped})
		if capped:
			var old := _parts.filter(func(p: Dictionary) -> bool: return p.capped)
			if old.size() > (PARTS_MAX / 2 if game.quality == "phone" else PARTS_MAX):
				old[0].node.queue_free()
				_parts.erase(old[0])
	return mi


func _box(size: Vector3) -> BoxMesh:
	if not _meshes.has(size):
		var mesh := BoxMesh.new()
		mesh.size = size
		_meshes[size] = mesh
	return _meshes[size]


func _ball(r: float) -> SphereMesh:
	var key := Vector2(r, 0)
	if not _meshes.has(key):
		var mesh := SphereMesh.new()
		mesh.radius = r
		mesh.height = r * 2.0
		mesh.radial_segments = 5
		mesh.rings = 2
		_meshes[key] = mesh
	return _meshes[key]


func _flash(at: Vector3, bright: bool) -> void:
	_bit(_ball(0.07), Color(1.0, 0.85, 0.3) if bright else Color(1.0, 0.9, 0.6, 0.35), at, Vector3.ZERO, 0.04)


func _tracer(from: Vector3, to: Vector3) -> void:
	var length := from.distance_to(to)
	if length < 0.2:
		return
	var mi := _bit(_box(Vector3(0.012, 0.012, 1.0)), Color(1.0, 0.95, 0.75), from.lerp(to, 0.5), Vector3.ZERO, 0.06)
	var up := Vector3.RIGHT if absf((to - from).normalized().y) > 0.99 else Vector3.UP
	mi.look_at(to, up)
	mi.scale.z = length


func _burst(at: Vector3, colors: Array) -> void:
	for i in 5:
		var vel := Vector3(randf_range(-1.5, 1.5), randf_range(0.5, 2.5), randf_range(-1.5, 1.5))
		_bit(_box(Vector3.ONE * 0.06), colors[i % colors.size()], at, vel, 0.35)


# ---------- каждый кадр ----------

func _raised() -> bool:
	return armed and (aiming or _held or _clock - _shot_at < RAISED)


func _physics_process(dt: float) -> void:
	_clock += dt
	if _player == null or data.is_empty():
		return
	if armed and not _allowed():
		_refuse()
		draw_gun(false)
	if _reloading and _clock - _reload_at >= float(data.reload_seconds):
		_reloading = false
		var r := refill(mag, spare, int(data.magazine))
		mag = r[0]
		spare = r[1]
		_keep()
	if data.has("spin_up_seconds"):
		var full := 5.0 * TAU
		var on := armed and _held and not _reloading and mag > 0
		_spin = move_toward(_spin, full if on else 0.0, full * dt / (float(data.spin_up_seconds) if on else 0.8))
	if armed and _held and data.automatic:
		_fire()
	if armed and aiming and _clock - _scare_at >= SCARE_EVERY:
		_scare()
	if _clock >= _eject_at and _nodes.has("Eject"):
		_eject_at = INF
		var port: Node3D = _nodes.Eject[0]
		_bit(_box(Vector3(0.02, 0.02, 0.05)), Color(0.85, 0.65, 0.2), port.global_position, _player.global_basis.x * 1.5 + Vector3.UP * 1.5, 0.5)
	_fly(dt)
	_weight = move_toward(_weight, 1.0 if armed else 0.0, dt / 0.15)
	if _weight <= 0.0:
		return
	if _raised():
		_face_camera()
	_pose()
	_move_parts(dt)


func _pose() -> void:
	var sk: Skeleton3D = _player.person
	var kind := "gun_%s_" % data.pose
	var got: Dictionary
	if _reloading:
		got = sample(_poses[kind + "reload"], (_clock - _reload_at) / float(data.reload_seconds))
	else:
		got = sample(_poses[kind + ("aim" if _raised() else "low")], 0.0)
		var since := _clock - _shot_at
		if since < KICK_TIME:
			var kick := sample(_poses[kind + "kick"], since)
			for joint: String in kick:
				got[joint] = got.get(joint, Vector3.ZERO) + kick[joint]
	var cam := get_viewport().get_camera_3d()
	if cam and _raised():
		var pitch := clampf(rad_to_deg(asin(clampf(-cam.global_basis.z.y, -1.0, 1.0))), -35.0, 35.0)
		got["Waist"] = got.get("Waist", Vector3.ZERO) + Vector3(pitch, 0, 0)
	for joint: String in UPPER:
		var b := sk.find_bone(joint)
		if b < 0 or not got.has(joint):
			continue
		var v: Vector3 = got[joint]
		sk.set_bone_pose_rotation(b, sk.get_bone_pose_rotation(b).slerp(FightKin.euler(v.x, v.y, v.z), _weight))


## подвижные части из паспортов моделей
func _move_parts(dt: float) -> void:
	var t := _clock - _shot_at
	var r := clampf((_clock - _reload_at) / float(data.reload_seconds), 0.0, 1.0) if _reloading else 0.0
	_drum = move_toward(_drum, _turns * PI / 3.0, dt * PI * 2.0)
	for part: String in _nodes:
		var node: Node3D = _nodes[part][0]
		var at: Vector3 = _nodes[part][1]
		var rot: Vector3 = _nodes[part][2]
		match part:
			"Slide":
				node.position.z = at.z + 0.07 * (t / 0.04 if t < 0.04 else maxf(0.0, 1.0 - (t - 0.04) / 0.08))
			"Mag": # кристалл yulduz уходит вверх, остальные магазины вниз
				node.position.y = at.y + (0.25 if cur == "yulduz" else -0.25) * sin(PI * r)
			"Bolt":
				var k := sin(PI * t / 0.7) if t < 0.7 else 0.0
				node.position.z = at.z + 0.08 * k
				node.rotation.z = rot.z + deg_to_rad(50.0) * k
			"Pump":
				node.position.z = at.z + (0.13 * sin(PI * t / 0.35) if t < 0.35 else 0.0)
			"Drum":
				node.rotation.z = rot.z + _drum
			"Hammer":
				node.rotation.x = rot.x + deg_to_rad(35.0) * maxf(0.0, 1.0 - t / 0.15)
			"Barrels":
				node.rotate_object_local(Vector3.BACK, _spin * dt)
			"Rocket":
				node.visible = mag > 0


## камера за правым плечом, ближе и уже в прицеле, отдача вверх
func after_camera(dt: float) -> void:
	_camera = game.sys("camera")
	_over = move_toward(_over, 1.0 if armed else 0.0, dt / 0.25)
	_zoom = move_toward(_zoom, 1.0 if armed and aiming else 0.0, dt / 0.15)
	if _over <= 0.0 or _camera == null or _camera.mode != "foot":
		return
	var cam: Camera3D = _camera.camera
	var from := cam.global_position
	var to := from + cam.global_basis.x * 0.6 * _over - cam.global_basis.z * 1.8 * _zoom
	var q := PhysicsRayQueryParameters3D.create(from, to + (to - from).normalized() * 0.2, Layers.CAMERA_MASK)
	var got := get_world_3d().direct_space_state.intersect_ray(q)
	if not got.is_empty():
		to = from.lerp(to, clampf((from.distance_to(got.position) - 0.2) / maxf(from.distance_to(to), 0.01), 0.0, 1.0))
	cam.global_position = to
	var since := _clock - _shot_at
	if since < 0.24:
		var k := since / 0.04 if since < 0.04 else 1.0 - (since - 0.04) / 0.2
		cam.rotate_object_local(Vector3.RIGHT, deg_to_rad(float(data.kick_deg)) * k)
	if _zoom > 0.0:
		cam.fov = lerpf(cam.fov, float(data.fov_aim), _zoom)


func _process(dt: float) -> void:
	if _ui == null:
		return
	for i in range(_parts.size() - 1, -1, -1):
		var p: Dictionary = _parts[i]
		p.left -= dt
		if p.left <= 0.0:
			p.node.queue_free()
			_parts.remove_at(i)
		elif p.vel != Vector3.ZERO:
			p.vel.y -= 9.0 * dt
			p.node.global_position += p.vel * dt
	var state := game.sys("state")
	_ui.visible = armed and (state == null or state.playing())
	if _list and not _allowed():
		_close_list()
	if _gun:
		_gun.visible = armed and not _scoped()
	if _ui.visible:
		_friend = false
		var got := _look(0.0)
		_friend = got.npc != null and not got.enemy
		_ui.queue_redraw()


func _scoped() -> bool:
	return armed and aiming and data.scope and _zoom > 0.8


func _paint() -> void:
	var mid := _ui.size / 2.0
	if _scoped(): # круглая оптика: всё вне круга чёрное
		var radius := _ui.size.y * SCOPE_R
		var wide := _ui.size.length()
		_ui.draw_arc(mid, radius + wide / 2.0, 0.0, TAU, 128, Color.BLACK, wide)
		_ui.draw_line(mid - Vector2(radius, 0), mid + Vector2(radius, 0), Color(0, 0, 0, 0.8), 1.0)
		_ui.draw_line(mid - Vector2(0, radius), mid + Vector2(0, radius), Color(0, 0, 0, 0.8), 1.0)
	var color := Color(0.55, 0.55, 0.55, 0.8) if _friend else Color(1, 1, 1, 0.9)
	for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		_ui.draw_line(mid + d * 4.0, mid + d * 10.0, color, 2.0)
	if _friend: # перечёркнутый круг: стрелять нельзя
		var slash := Vector2(1, -1).normalized() * 14.0
		_ui.draw_arc(mid, 14.0, 0.0, TAU, 32, color, 2.0, true)
		_ui.draw_line(mid - slash, mid + slash, color, 2.0, true)
	if _clock - _hit_at < 0.2:
		var mark := Color(1.0, 0.82, 0.2) if _hit_head else Color.WHITE
		for d: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			_ui.draw_line(mid + d * 7.0, mid + d * 14.0, mark, 2.5)
	var text := "%s  %d / %d" % [data.name_uz if Words.uz else data.name_ru, mag, spare]
	if _reloading:
		text += "  …"
	# справа внизу: по середине стоят субтитры. На телефоне над кнопками
	var size_ := 22
	var at := Vector2(_ui.size.x - 24.0, _ui.size.y - 40.0)
	if game.quality == "phone":
		var dp := Touch.dp_scale(_ui.size)
		size_ = int(13.0 * dp)
		at.y -= 250.0 * dp
	at.x -= _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x
	_ui.draw_string_outline(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, 6, Color(0, 0, 0, 0.7))
	_ui.draw_string(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, Color.WHITE)

class_name ShopStaff
extends ShopWalker
## Работник: кассир, пекарь, мясник, охранник, «инфо», работник зала. Со своего места далеко не уходит и из магазина не бежит.

const RED := "shop_red"
const WHITE := "shop_white"
## models: номера из people.json; voice: каким голосом говорит; clip: чем занят на месте
const ROLES := {
	cashier = {models = {1: 98, 2: 127, 4: 103}, wear = RED, clip = "cashier_idle"},
	baker = {model = 85, wear = WHITE, voice = "m4", why = "b_bread", reach = 6.0, gap = 25.0},
	butcher = {model = 116, wear = WHITE, voice = "m2", why = "b_meat", reach = 4.0, gap = 25.0},
	stocker = {model = 42, wear = RED, voice = "m3"},
	guard = {model = 24, wear = "", voice = "m1"},
	info = {model = 78, wear = RED, voice = "f1", why = "k_hello", reach = 3.0, gap = 60.0, clip = "cashier_idle"},
}
const LANE_VOICE := {1: "f1", 2: "f2", 3: "m3", 4: "m3", 5: "f1"}
const BREAD := 7.2 ## с у тандыра: три круга клипа
const COUNTER := 9.0 ## с у прилавка
const CHOP := 4.8
const REST := 4.0
const EMPTY := 0.6 ## полка полна меньше этой доли: пора наполнить
const FILL := 0.9 ## с на две вещи
const RUNNER := 5.0 ## м/с: в магазине не бегают
const STOP_RUN := 2 ## номер фразы охранника «не бегайте»

var role := ""
var lane := 0 ## касса: у кассира своя, у подмены чужая
var data := {} ## строка staff из shop.json
var place := Vector3.ZERO
var look := Vector3.FORWARD
var _t := 0.0
var _busy := false ## пекарь у тандыра, мясник рубит
var _said := -INF
var _run := -1 ## какую полку наполняет
var _step := 0
var _box: MeshInstance3D


static func voice_of(role_: String, lane_: int) -> String:
	return LANE_VOICE.get(lane_, "f1") if lane_ > 0 else str(ROLES[role_].get("voice", ""))


func setup(owner_: Node, row: Dictionary) -> void:
	folk = owner_
	data = row
	role = row.role
	lane = int(row.get("lane", 0))
	_post()


## где стоять: своё место или касса
func _post() -> void:
	var shop: Node = folk.shop
	if lane > 0:
		var c: Dictionary = shop.data.lanes[lane - 1].cashier
		place = shop.at(c.at)
		look = folk.look_dir(c.look)
	elif data.has("at"):
		place = shop.at(data.at)
		look = folk.look_dir(data.look)
	else:
		place = shop.at(shop.data.nodes[data.route[0]])


func model() -> int:
	var r: Dictionary = ROLES[role]
	return r.models.get(lane, 98) if r.has("models") else r.model


func spawn() -> void:
	var opts := {keep = true, wear = ROLES[role].wear, yaw = folk.people.yaw_to(look), role = "guard" if role == "guard" else "seller"}
	opts.stat = "guard" if role == "guard" else "sensible"
	id = folk.people.spawn(model(), place, opts)
	if id and folk.brain:
		folk.brain.direct(id, true)


func remove() -> void:
	if is_instance_valid(_box):
		_box.queue_free()
	if id:
		folk.people.despawn(id)
	id = 0


## встать за другую кассу; 0: вернуться к своему делу
func call_to(lane_: int) -> void:
	lane = lane_
	_run = -1
	_post()
	_hide_box()
	still()
	go(folk.route(npc().base, place) if npc() else [])


# ---------- ход ----------

func tick(dt: float) -> void:
	var n: Variant = npc()
	if n == null:
		id = 0
		return
	n.needs.social = 0.0 # на работе между собой не болтают
	if n.hp <= 0 or n.state == "Down":
		_hide_box()
		n.keep = false # поднимут медики; на его место потом придёт другой
		id = 0
		return
	if n.state != "Walk":
		# работник не дерётся и с места не убегает
		if folk.brain and role != "guard" and (n.state in ["Flee", "Fight"] or n.state == "Stagger"):
			folk.brain.force(n, "Cower", {pos = n.pos})
		return
	_t += dt
	_greet(n)
	if lane > 0:
		if _at_post(dt):
			_cashier()
		return
	match role:
		"baker": _baker(dt)
		"butcher": _butcher(dt)
		"stocker": _stocker(n, dt)
		"guard": _guard(n, dt)
		_:
			if _at_post(dt):
				pose(str(ROLES[role].get("clip", "")))


## на месте и лицом куда надо
func _at_post(dt: float, where := Vector3.INF, face := Vector3.INF) -> bool:
	var to := where if where.is_finite() else place
	if not points.is_empty():
		if not arrived(dt):
			return false
	if not at(to, 0.35):
		go([to] if at(to, 3.0) else folk.route(npc().base, to))
		return false
	turn(face if face.is_finite() else look)
	return true


## касса сама играет "scan"; ничего не играет: ждёт, руки у ленты
func _cashier() -> void:
	var clips: Node = folk.clips()
	var sk := skeleton()
	if clips and sk and clips.playing(sk) == "":
		clips.play(sk, "cashier_idle")


func _baker(dt: float) -> void:
	if _busy:
		if not _at_post(dt, folk.shop.at(data.turn), folk.shop_dir(Vector3.FORWARD)):
			_t = 0.0
			return
		pose("bread_shovel")
		if _t > BREAD:
			_busy = false
			_t = 0.0
			still()
		return
	if not _at_post(dt):
		return
	if _t > 0.6 and _step == 0: # горячее на прилавок
		_step = 1
		if folk.fill_bread(3) > 0:
			act("put_belt")
			folk.talk.sound("put", place, 0.5)
	if _t > COUNTER:
		_busy = true
		_step = 0
		_t = 0.0


func _butcher(dt: float) -> void:
	if not _at_post(dt):
		return
	pose("chop" if _busy else "")
	if _t > (CHOP if _busy else REST):
		_busy = not _busy
		_t = 0.0


func _guard(n: Variant, dt: float) -> void:
	var law: Node = folk.shop.till.guard if folk.shop.till else null
	if law and law.chasing(n.pos):
		_chase(n)
		return
	if not _at_post(dt):
		return
	var hero: Vector3 = folk.hero_pos()
	if not folk.shop.inside(hero):
		folk.people.look_at_point(id, null)
		return
	folk.people.look_at_point(id, hero)
	if folk.hero_speed() > RUNNER and folk.clock - _said > 30.0 and flat(hero, n.pos) < 14.0:
		_said = folk.clock
		folk.talk.say(id, "g_guard", "m1", STOP_RUN)


## бежит за вором; из зала сначала к дверям
func _chase(n: Variant) -> void:
	var hero: Vector3 = folk.hero_pos()
	if flat(hero, n.pos) < 1.2:
		points = []
		folk.people.stop(id)
		turn(hero - n.pos)
		return
	if not points.is_empty() and flat(points[-1], hero) < 1.5:
		return
	var way: Array = [hero]
	if folk.shop.inside(n.pos) and not folk.shop.inside(hero):
		var door: Array = folk.shop.data.entrance.at
		way.push_front(folk.shop.at([door[0], 0, door[1]]))
	go(way, folk.people.RUN)


## ходит с коробкой, у пустой полки ставит её и выкладывает
func _stocker(n: Variant, dt: float) -> void:
	if _run >= 0:
		if not arrived(dt):
			pose("hold_two")
			return
		if not at(folk.stand(_run), 0.4):
			_run = -1
			return
		turn(folk.item_place(_run) - n.pos)
		if _t < FILL:
			return
		_t = 0.0
		if folk.missing(_run) <= 0:
			folk.free_stand(id)
			_run = -1
			still()
			return
		act("take_" + str(folk.shop.data.runs[_run].tier), folk.item_place(_run))
		for i in mini(2, folk.missing(_run)):
			folk.shop.put_back(_run)
		folk.talk.sound("put", folk.item_place(_run), 0.35)
		return
	if not arrived(dt):
		pose("hold_two")
		return
	if _t < 2.0:
		return
	_t = 0.0
	var need: int = folk.neediest(EMPTY, id)
	if need >= 0:
		_run = need
		folk.take_stand(id, need)
		go(folk.route(n.base, folk.lane_point(need)) + [folk.stand(need)])
	else:
		_step = (_step + 1) % (data.route as Array).size()
		go(folk.route(n.base, folk.shop.at(folk.shop.data.nodes[data.route[_step]])))


func _greet(n: Variant) -> void:
	var r: Dictionary = ROLES[role]
	if not r.has("why") or lane > 0:
		return
	var hero: Vector3 = folk.hero_pos()
	var close := flat(hero, n.pos) < float(r.reach)
	folk.people.look_at_point(id, hero if close and not _busy else null)
	if close and folk.clock - _said > float(r.gap):
		_said = folk.clock
		folk.talk.say(id, r.why, r.voice)


# ---------- коробка ----------

func _hide_box() -> void:
	if is_instance_valid(_box):
		_box.visible = false


## каждый кадр: в руках на ходу, на полу у полки
func frame() -> void:
	if role != "stocker" or id == 0:
		return
	var seen: Variant = folk.people.view.shown(id) if folk.people.view else null
	if seen == null or lane > 0 or npc() == null or npc().state != "Walk":
		_hide_box()
		return
	if not is_instance_valid(_box):
		var m := BoxMesh.new()
		m.size = Vector3(0.42, 0.28, 0.32)
		var paint := StandardMaterial3D.new()
		paint.albedo_color = Color(0.62, 0.45, 0.28)
		paint.roughness = 0.9
		m.material = paint
		_box = MeshInstance3D.new()
		_box.mesh = m
		_box.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		folk.add_child(_box)
	var t: Transform3D = seen.root.global_transform
	var filling := _run >= 0 and points.is_empty()
	_box.visible = true
	_box.global_transform = Transform3D(t.basis.orthonormalized(), t * (Vector3(0.5, 0.14, 0.1) if filling else Vector3(0, 0.95, -0.45)))

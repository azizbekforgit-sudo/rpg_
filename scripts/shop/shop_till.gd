class_name ShopTill
extends Node3D
## Кассы: очередь, лента, кассир, лоток, пакет. Для героя и жителей порядок один.
## Человек проходит ступени: queue (ждёт) -> unload (выкладывает) -> scan (стоит у оплаты) -> pay -> pack -> out.
## Вести человека к spot(who) должен тот, кто его ведёт (ShopFolk или сам игрок). Руки и вещи двигает касса.
## Все места внутри файла в осях магазина (shop.json), в мир их переводит _xf.

signal step(who: Dictionary, what: String) ## "unload", "scan", "pay", "pack", "done", "poor"

# ===== что можно крутить =====
const OPEN := [1, 2, 4] ## открыты всегда
const LONG := 3 ## в очереди больше: зовём ещё одного кассира
const CLOSE_AFTER := 40.0 ## с: лишняя касса пустая, закрываем
const BELT := 0.42 ## м/с
const GAP := 0.03 ## м между вещами на ленте
const DROP_Z := 8.95 ## сюда кладут вещь, если лента свободна
const PUT := {len = 0.9, grab = 0.25, drop = 0.72} ## как в anim.json
const SCAN := 0.85 ## с на вещь
const WEIGH := 0.6 ## с на весах, прибавка для весового
const PACK := {len = 0.7, drop = 0.52}
const PACK_MOST := 6 ## столько раз тянется к пакету, вещи берёт пачками
const FAST_FROM := 5 ## вещей: с шестой всё быстрее
const FAST_MOST := 2.0
const NEAR := 0.55 ## м: житель дошёл до места
const NEAR_HERO := 1.7 ## м: игрок стоит вольно
const LATE := 12.0 ## с: житель не дошёл, продолжаем без него
const AWAY := 6.0 ## м: игрок ушёл от кассы
const AWAY_TIME := 2.0
const POOR_WAIT := 1.8 ## с: думает, что убрать
const CARD := {len = 1.6, beep = 0.9}
const TRAY := {x = 0.26, near = 10.98, far = 11.72, gap = 0.012} ## куда ложатся пробитые вещи
const BAG_Z := 11.95
const TURN := -PI / 2.0 ## вещь лицом к покупателю
# ==============================

var shop: Node
var game: Game
var pay: Node ## ShopPay: окно оплаты игрока, чек, экран кассы
var bag: Node ## ShopBag: пакет игрока
var guard: Node ## ShopGuard: не заплатил
var lanes := {} ## номер -> {id, d, open, line, belt, scan, node, shift, idle, extra, empty, greet}
var _xf := Transform3D.IDENTITY
var _floor := 0.45
var _space: Node3D ## родитель вещей: оси магазина
var _exit := {} ## кто расплатился -> номер кассы: spot() ещё отвечает
var _bags := {} ## номер жителя -> пакет в руке


func _ready() -> void:
	if shop == null:
		shop = get_parent()
	if game == null:
		game = shop.get("game")
	setup(shop.data)
	_space = Node3D.new()
	_space.top_level = true
	_space.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_space)
	_space.global_transform = _xf
	pay = _child("res://scripts/shop/shop_pay.gd")
	bag = _child("res://scripts/shop/shop_bag.gd")
	guard = _child("res://scripts/shop/shop_guard.gd")
	if shop.has_signal("hall_built"):
		shop.hall_built.connect(_build)
	if shop.has_signal("hall_gone"):
		shop.hall_gone.connect(_clear)
	if shop.has_method("built") and shop.built():
		_build()
	var people: Node = game.sys("people") if game else null
	if people:
		people.despawned.connect(_on_despawned)


func _child(path: String) -> Node:
	if not ResourceLoader.exists(path):
		return null
	var node: Node = load(path).new()
	node.set("shop", shop)
	node.set("game", game)
	node.set("till", self)
	add_child(node)
	return node


## таблица касс из shop.json
func setup(data: Dictionary) -> void:
	var place: Dictionary = data.place
	_xf = Transform3D(Basis(Vector3.UP, deg_to_rad(place.yaw)), Vector3(place.x, 0, place.z))
	_floor = data.floor
	lanes = {}
	for d: Dictionary in data.lanes:
		lanes[int(d.id)] = {id = int(d.id), d = d, open = int(d.id) in OPEN, line = [], belt = [], scan = {}, node = null, shift = 0.0, idle = 0.0, extra = false, empty = 0.0, called = false}


## ленты: кассы и всё остальное ставит зал
func _build() -> void:
	for lane: Dictionary in lanes.values():
		if is_instance_valid(lane.node) or not shop.has_method("part"):
			continue
		var node := MeshInstance3D.new()
		node.mesh = shop.part("belt")
		_space.add_child(node)
		node.position = Vector3(lane.d.at[0], _floor, lane.d.at[1])
		lane.node = node


func _clear() -> void:
	for lane: Dictionary in lanes.values():
		for rec: Dictionary in lane.line.duplicate():
			leave(rec.who)
		_free_all(lane.belt.map(func(e: Dictionary) -> Variant: return e.node))
		lane.belt = []
		if is_instance_valid(lane.node):
			lane.node.queue_free()
		lane.node = null
	_exit = {}


# ---------- договор ----------

static func key_of(who: Dictionary) -> String:
	return "hero" if who.get("kind") == "player" else "n%d" % int(who.get("id", 0))


## самая короткая очередь из открытых; 0: все закрыты
func best_lane() -> int:
	var best := 0
	var least := 1000
	for lane: Dictionary in lanes.values():
		if _works(lane) and lane.line.size() < least:
			least = lane.line.size()
			best = lane.id
	return best


## встать в очередь; номер в очереди, -1 не вышло. who.lane: в эту кассу
func join(who: Dictionary) -> int:
	var old := bill(who)
	if not old.is_empty():
		return lanes[old.lane].line.find(old)
	var lane: Dictionary = lanes.get(int(who.get("lane", best_lane())), {})
	if lane.is_empty() or not lane.open:
		return -1
	var rec := {who = who, key = key_of(who), lane = lane.id, stage = "queue", items = [], nodes = [], tops = [], total = 0, count = _size(who),
		hand = {}, t = 0.0, wait = 0.0, away = 0.0, last = "", bag = null, turns = 0, packed = 0, paying = false, first = true}
	lane.line.append(rec)
	_exit.erase(rec.key)
	return lane.line.size() - 1


## где ему сейчас стоять (мир)
func spot(who: Dictionary) -> Vector3:
	var rec := bill(who)
	if rec.is_empty():
		var id: int = _exit.get(key_of(who), 0)
		return _world(lanes[id].d.leave) if id else _world(lanes.values()[0].d.leave)
	return _world(_place(rec))


## ушёл сам, испугался, передумал. Неоплаченное возвращается: игроку в тележку, у жителя на полки
func leave(who: Dictionary) -> void:
	var rec := bill(who)
	if rec.is_empty():
		return
	var lane: Dictionary = lanes[rec.lane]
	var clips := _clips()
	var sk := _body(who)
	if not rec.hand.is_empty():
		if clips and sk and clips.has_method("let_go"):
			clips.let_go(sk)
		if rec.hand.get("taken", false):
			_give_back(rec, rec.hand, _hand_at(rec))
	if rec.stage in ["pack", "out"]: # уже заплачено
		if rec.key == "hero" and bag:
			bag.take(rec.items)
	else:
		for e: Dictionary in lane.belt:
			if e.key == rec.key and e.id != "":
				_give_back(rec, e, _node_at(e.node))
		if not lane.scan.is_empty() and lane.scan.e.key == rec.key:
			_give_back(rec, lane.scan.e, _node_at(lane.scan.e.node))
		for i in rec.items.size():
			_give_back(rec, rec.items[i], _node_at(rec.nodes[i]))
	for e: Dictionary in lane.belt:
		if e.key == rec.key:
			_free_all([e.node])
	lane.belt = lane.belt.filter(func(e: Dictionary) -> bool: return e.key != rec.key)
	if not lane.scan.is_empty() and lane.scan.e.key == rec.key:
		_free_all([lane.scan.e.node])
		lane.scan = {}
	_free_all(rec.nodes + [rec.bag, rec.hand.get("node")])
	lane.line.erase(rec)
	if pay and rec.key == "hero":
		pay.end(rec)


## запись покупателя или {}
func bill(who: Dictionary) -> Dictionary:
	var key := key_of(who)
	for lane: Dictionary in lanes.values():
		for rec: Dictionary in lane.line:
			if rec.key == key:
				return rec
	return {}


## сколько вещей игрока лежит на кассе неоплаченными
func hero_owes() -> int:
	var n: int = pay.unpaid() if pay else 0
	var rec := hero_bill()
	if not rec.is_empty() and rec.stage not in ["pack", "out"]:
		var lane: Dictionary = lanes[rec.lane]
		n += rec.items.size() + lane.belt.filter(func(e: Dictionary) -> bool: return e.key == rec.key and e.id != "").size()
		n += int(rec.hand.get("taken", false)) + int(not lane.scan.is_empty() and lane.scan.e.key == rec.key and not lane.scan.beeped)
	return n


## запись игрока у обычной кассы или {}
func hero_bill() -> Dictionary:
	return bill({kind = "player"})


# ---------- кто и где ----------

func _works(lane: Dictionary) -> bool:
	if not lane.open:
		return false
	var folk: Variant = shop.get("folk") if shop else null
	return folk == null or not folk.has_method("cashier") or folk.cashier(lane.id) != 0


func _cashier(lane: Dictionary) -> int:
	var folk: Variant = shop.get("folk") if shop else null
	return folk.cashier(lane.id) if folk and folk.has_method("cashier") else 0


func _clips() -> Node:
	return shop.get("clips") if shop else null


## скелет покупателя; null: его не видно
func _body(who: Dictionary) -> Skeleton3D:
	if game == null:
		return null
	if who.get("kind") == "player":
		var player := game.sys("player")
		return player.person if player else null
	return _npc_body(int(who.get("id", 0)))


func _npc_body(id: int) -> Skeleton3D:
	var people: Node = game.sys("people") if game else null
	var shown: Variant = people.view.shown(id) if people and people.view and id else null
	return shown.skeleton if shown else null


## где он стоит, в осях магазина; null: такого больше нет
func _pos(who: Dictionary) -> Variant:
	var at: Variant = who.get("pos") # для проверок без людей
	if at == null and game:
		if who.get("kind") == "player":
			var player := game.sys("player")
			at = player.global_position if player and player.hp > 0 else null
		else:
			var people := game.sys("people")
			var npc: Variant = people.get_npc(int(who.get("id", 0))) if people else null
			at = npc.pos if npc != null and npc.hp > 0 else null
	return null if at == null else _xf.affine_inverse() * (at as Vector3)


func _world(p: Array) -> Vector3:
	return _xf * Vector3(p[0], _floor, p[1])


static func _flat(p: Vector3, q: Array) -> float:
	return Vector2(p.x - q[0], p.z - q[1]).length()


func _size(who: Dictionary) -> int:
	var cart: Variant = who.get("cart")
	return cart.items.size() if cart != null and is_instance_valid(cart) else 0


## место по ступени: [x, z]
func _place(rec: Dictionary) -> Array:
	var d: Dictionary = lanes[rec.lane].d
	match rec.stage:
		"queue":
			var ahead := 0
			for other: Dictionary in lanes[rec.lane].line:
				if other.key == rec.key:
					break
				if other.stage == "queue":
					ahead += 1
			var last: Array = d.queue[-1]
			return d.queue[ahead] if ahead < d.queue.size() else [last[0] + 0.65 * (ahead - d.queue.size() + 1), last[1]]
		"unload":
			return d.unload
		"scan", "pay":
			return d.pay
		"pack":
			return d.pack
	return d.leave


func _there(rec: Dictionary) -> bool:
	var p: Variant = _pos(rec.who)
	return p != null and _flat(p, _place(rec)) <= (NEAR_HERO if rec.key == "hero" else NEAR)


func _speed(rec: Dictionary) -> float:
	return clampf(1.0 + (rec.count - FAST_FROM) * 0.12, 1.0, FAST_MOST)


## одна штука весового = 1 кг: то же число, что в списке тележки
func price(id: String) -> int:
	return int(shop.data.goods.get(id, {}).get("price", 0))


func _say(lane: Dictionary, why: String) -> void:
	var talk: Variant = shop.get("talk") if shop else null
	var id := _cashier(lane)
	if talk and id:
		var folk: Node = shop.folk
		talk.say(id, why, folk.voice(lane.id) if folk.has_method("voice") else "")


func sound(name_: String, at: Vector3, volume := 1.0) -> void:
	var talk: Variant = shop.get("talk") if shop else null
	if talk:
		talk.sound(name_, _xf * at, volume)


# ---------- вещи ----------

func _make(id: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = shop.mesh(id) if id != "" else shop.part("divider")
	_space.add_child(node)
	return node


## половина вещи вдоль ленты и поперёк, когда она лицом к покупателю
func _half(id: String) -> Vector2:
	if id == "":
		return Vector2(0.2, 0.018)
	var s: Array = shop.data.goods[id].size
	return Vector2(s[2], s[0]) / 2.0


static func _free_all(list: Array) -> void:
	for node: Variant in list:
		if is_instance_valid(node):
			node.queue_free()


func _node_at(node: Variant) -> Transform3D:
	return node.global_transform if is_instance_valid(node) and node.is_inside_tree() else _xf


func _hand_at(rec: Dictionary) -> Transform3D:
	return _node_at(rec.hand.get("node"))


## неоплаченная вещь: обратно в тележку, если игрок рядом с ней, иначе на полку
func _give_back(rec: Dictionary, e: Dictionary, from: Transform3D) -> void:
	var cart: Variant = rec.who.get("cart")
	if rec.key == "hero" and is_instance_valid(cart) and cart.is_inside_tree() and cart.global_position.distance_to(from.origin) < AWAY:
		cart.add(e.id, e.run, from)
	elif shop.has_method("put_back"):
		shop.put_back(e.run)


## z, куда ляжет следующая вещь; -1: места нет
static func slot(belt: Array, start: float, half: float, divider: bool) -> float:
	var z := DROP_Z
	if not belt.is_empty():
		var last: Dictionary = belt[-1]
		z = minf(z, last.z - last.half - GAP - half - (0.036 + GAP if divider else 0.0))
	return z if z - half >= start else -1.0


## место в лотке для вещи size поверх уже лежащих: [Vector3(x от середины, y от дна, z), её след]
static func pile(tops: Array, half: Vector2, tall: float) -> Vector3:
	var x: float = -TRAY.x
	var far: float = TRAY.far
	var deep := 0.0
	if not tops.is_empty():
		var last: Dictionary = tops[-1]
		x = last.next_x
		far = last.row
		deep = last.deep
	if x + half.x * 2.0 > TRAY.x + 0.001: # новый ряд
		x = -TRAY.x
		far -= deep + TRAY.gap
		deep = 0.0
	if far - half.y * 2.0 < TRAY.near: # новый слой
		x = -TRAY.x
		far = TRAY.far
		deep = 0.0
	var at := Vector3(x + half.x, 0.0, far - half.y)
	for t: Dictionary in tops: # ложится на самое высокое под собой
		if absf(t.at.x - at.x) < t.half.x + half.x and absf(t.at.z - at.z) < t.half.y + half.y:
			at.y = maxf(at.y, t.at.y + t.tall)
	tops.append({at = at, half = half, tall = tall, next_x = x + half.x * 2.0 + TRAY.gap, row = far, deep = maxf(deep, half.y * 2.0)})
	return at


# ---------- шаг ----------

func _physics_process(dt: float) -> void:
	if game == null or not game.is_ready:
		return
	tick(dt)


func tick(dt: float) -> void:
	for lane: Dictionary in lanes.values():
		for rec: Dictionary in lane.line.duplicate():
			if not _alive(rec, dt):
				leave(rec.who)
		_queue(lane)
		for rec: Dictionary in lane.line.duplicate():
			_serve(lane, rec, dt)
		_move(lane, dt)
		_cash(lane, dt)
	_more_lanes(dt)
	_check_bags()


## житель исчез, игрок ушёл далеко или задерживает очередь
func _alive(rec: Dictionary, dt: float) -> bool:
	var p: Variant = _pos(rec.who)
	if p == null:
		return false
	if rec.key != "hero":
		return true
	var d: Dictionary = lanes[rec.lane].d
	rec.away = rec.away + dt if _flat(p, d.pay) > AWAY else 0.0
	return rec.away < AWAY_TIME


func _go(rec: Dictionary, stage: String) -> void:
	rec.stage = stage
	rec.t = 0.0
	rec.wait = 0.0
	if stage in ["unload", "scan", "pay", "pack"]:
		step.emit(rec.who, stage)


func _has(lane: Dictionary, stages: Array) -> bool:
	return lane.line.any(func(r: Dictionary) -> bool: return r.stage in stages)


## кто следующий подходит к ленте и к оплате
func _queue(lane: Dictionary) -> void:
	for rec: Dictionary in lane.line:
		if rec.stage == "queue":
			if not _has(lane, ["unload"]) and _works(lane):
				rec.count = _size(rec.who)
				_go(rec, "unload")
			break
	for rec: Dictionary in lane.line:
		if rec.stage == "unload" and rec.hand.is_empty() and _size(rec.who) == 0 and not _has(lane, ["scan", "pay"]):
			_go(rec, "scan")


func _serve(lane: Dictionary, rec: Dictionary, dt: float) -> void:
	rec.t += dt
	var here := _there(rec)
	rec.wait = 0.0 if here else rec.wait + dt
	var ready: bool = here or (rec.key != "hero" and rec.wait > LATE) # житель застрял по дороге: не держим очередь
	match rec.stage:
		"unload":
			_unload(lane, rec, ready, dt)
		"scan":
			if lane.scan.is_empty() and not lane.belt.any(func(e: Dictionary) -> bool: return e.key == rec.key):
				if rec.items.is_empty(): # всё убрал или нечего было платить
					_done(lane, rec)
					return
				_go(rec, "pay")
				_say(lane, "k_total")
		"pay":
			if rec.key == "hero":
				if pay and not rec.paying:
					rec.paying = true
					pay.begin(rec, self, _world(lane.d.pay))
				elif pay == null and game and game.sys("economy") and game.sys("economy").spend(rec.total, "shop"):
					paid(rec)
			elif ready:
				_npc_pays(lane, rec, dt)
		"pack":
			_pack(lane, rec, ready or rec.key == "hero", dt)


## из тележки на ленту, по одной
func _unload(lane: Dictionary, rec: Dictionary, ready: bool, dt: float) -> void:
	var clips := _clips()
	var sk := _body(rec.who)
	if rec.first and ready:
		rec.first = false
		_say(lane, "k_hello")
	if rec.hand.is_empty():
		var cart: Variant = rec.who.get("cart")
		if not ready or _size(rec.who) == 0:
			return
		var next: Dictionary = cart.items[-1]
		var divider: bool = not lane.belt.is_empty() and lane.belt[-1].key != rec.key
		if slot(lane.belt, lane.d.belt[0][2], _half(next.id).y, divider) < 0.0:
			return # лента полна: ждёт
		rec.hand = {id = next.id, run = next.run, t = 0.0, node = null, taken = false}
		if clips and sk and _still(rec):
			_face(rec, lane)
			clips.play(sk, "put_belt", _speed(rec))
		return
	var h: Dictionary = rec.hand
	h.t += dt * _speed(rec)
	if not h.taken and h.t >= PUT.grab:
		var cart: Variant = rec.who.get("cart")
		var got: Dictionary = cart.pop() if cart != null and is_instance_valid(cart) and _size(rec.who) > 0 else {}
		if got.is_empty(): # тележку увели
			rec.hand = {}
			return
		h.id = got.id
		h.run = got.run
		h.taken = true
		h.node = _make(h.id)
		h.node.position = Vector3(lane.d.unload[0], _floor + 0.8, lane.d.unload[1] - 0.3)
		h.from = h.node.position
		if clips and sk and clips.has_method("hold"):
			clips.hold(sk, h.node)
	if not h.taken:
		return
	var at := _drop_at(lane, rec, h.id)
	if h.t < PUT.drop:
		if is_instance_valid(h.node) and not (clips and sk and clips.has_method("held") and clips.held(sk) == h.node): # руки не видно: вещь летит сама
			var k: float = (h.t - PUT.grab) / (PUT.drop - PUT.grab)
			h.node.position = (h.from as Vector3).lerp(at, k) + Vector3.UP * sin(k * PI) * 0.15
		return
	if at.z < 0.0: # пока нёс, лента встала
		return
	if clips and sk and clips.has_method("let_go"):
		clips.let_go(sk)
	if not is_instance_valid(h.node):
		h.node = _make(h.id)
	if not lane.belt.is_empty() and lane.belt[-1].key != rec.key:
		_lay(lane, rec.key, "", -1, _make(""), at.z + _half(h.id).y + GAP + 0.018)
	_lay(lane, rec.key, h.id, h.run, h.node, at.z)
	sound("put", at, 0.7)
	rec.hand = {}


func _drop_at(lane: Dictionary, rec: Dictionary, id: String) -> Vector3:
	var divider: bool = not lane.belt.is_empty() and lane.belt[-1].key != rec.key
	return Vector3(lane.d.at[0], lane.d.belt[0][1], slot(lane.belt, lane.d.belt[0][2], _half(id).y, divider))


## ставит на ленту; из руки вещь доезжает до места плавно (off)
func _lay(lane: Dictionary, key: String, id: String, run: int, node: Node3D, z: float) -> void:
	var at := Vector3(lane.d.at[0], lane.d.belt[0][1], z)
	var off := (node.position - at).limit_length(0.5) if id != "" else Vector3.ZERO
	node.transform = Transform3D(Basis(Vector3.UP, TURN if id != "" else 0.0), at + off)
	lane.belt.append({key = key, id = id, run = run, node = node, z = z, half = _half(id).y, off = off})


func _still(rec: Dictionary) -> bool:
	if rec.key != "hero":
		return true
	var player := game.sys("player")
	return player != null and Vector2(player.velocity.x, player.velocity.z).length() < 0.4 and not player.seated()


## герой лицом к ленте
func _face(rec: Dictionary, lane: Dictionary) -> void:
	if rec.key == "hero" and game:
		var player := game.sys("player")
		var hero: Variant = shop.get("hero")
		if hero and hero.has_method("pushing") and hero.pushing() != null: # тележкой правит сам
			return
		var to: Vector3 = _world([lane.d.at[0], lane.d.unload[1]]) - player.global_position
		player.yaw = lerp_angle(player.yaw, atan2(-to.x, -to.z), 0.7)


## вся лента едет, пока передняя вещь не у сканера
func _move(lane: Dictionary, dt: float) -> void:
	if lane.belt.is_empty():
		return
	var front: Dictionary = lane.belt[0]
	var way: float = minf(BELT * dt, lane.d.belt[1][2] - front.half - front.z)
	for e: Dictionary in lane.belt:
		e.z += maxf(way, 0.0)
		e.off = (e.off as Vector3).move_toward(Vector3.ZERO, dt * 3.0)
		if is_instance_valid(e.node):
			e.node.position = Vector3(lane.d.at[0], lane.d.belt[0][1], e.z) + e.off
	if way > 0.0001:
		lane.shift = fposmod(lane.shift + way, 0.14)
		if is_instance_valid(lane.node):
			lane.node.position.z = lane.d.at[1] + lane.shift - 0.1
	elif front.id == "": # планка доехала, кассир её убирает
		_free_all([front.node])
		lane.belt.pop_front()


## кассир: берёт, проводит над стеклом, писк, в лоток
func _cash(lane: Dictionary, dt: float) -> void:
	var clips := _clips()
	var sk := _npc_body(_cashier(lane))
	if lane.scan.is_empty():
		var rec := _next_to_scan(lane)
		if rec.is_empty():
			lane.idle += dt
			if lane.idle > 0.25 and lane.idle < 100.0:
				lane.idle = 100.0
				if clips and sk:
					clips.play(sk, "cashier_idle")
			return
		var e: Dictionary = lane.belt.pop_front()
		var heavy: bool = shop.data.goods[e.id].get("weight", false)
		var time := SCAN / _speed(rec) + (WEIGH if heavy else 0.0)
		if rec.bag == null:
			rec.bag = MeshInstance3D.new()
			rec.bag.mesh = shop.part("bag")
			_space.add_child(rec.bag)
			rec.bag.transform = Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(lane.d.at[0], lane.d.tray[0][1], BAG_Z))
			_say(lane, "k_bag")
		if heavy and (e.id.begins_with("olma") or lane.id == 2):
			_say(lane, "k_weigh") # у первой кассы фраза про яблоки
		var to := pile(rec.tops, _half(e.id), shop.data.goods[e.id].size[1])
		lane.scan = {e = e, rec = rec, t = 0.0, time = time, heavy = heavy, beeped = false,
			from = e.node.position, to = Vector3(lane.d.at[0] + to.x, lane.d.tray[0][1] + to.y, to.z)}
		lane.idle = 0.0
		if clips and sk:
			clips.play(sk, "scan", SCAN / time)
		return
	var s: Dictionary = lane.scan
	s.t += dt
	var k: float = s.t / s.time
	var glass := Vector3(lane.d.scan[0], lane.d.scan[1], lane.d.scan[2])
	if is_instance_valid(s.e.node):
		s.e.node.position = way_of(s.from, glass, s.to, k, s.heavy)
	if not s.beeped and k >= (0.62 if s.heavy else 0.47):
		s.beeped = true
		s.rec.items.append({id = s.e.id, run = s.e.run})
		s.rec.nodes.append(s.e.node)
		s.rec.total += price(s.e.id)
		s.rec.last = s.e.id
		sound("beep", glass)
		if pay and s.rec.key == "hero":
			pay.show_bill(s.rec, screen_of(lane.id))
	if k >= 1.0:
		lane.scan = {}


## путь вещи: лента -> стекло (весовое лежит дольше) -> лоток, сверху вниз
static func way_of(from: Vector3, glass: Vector3, to: Vector3, k: float, heavy: bool) -> Vector3:
	var a := 0.12
	var b := 0.26 if heavy else 0.42
	var c := 0.70 if heavy else 0.52
	if k <= a:
		return from
	if k < b:
		var u := smoothstep(a, b, k)
		return from.lerp(glass, u) + Vector3.UP * sin(u * PI) * 0.08
	if k <= c:
		return glass
	var u := smoothstep(c, 1.0, k)
	var high := maxf(glass.y, to.y) + 0.12
	var side := smoothstep(0.0, 0.5, u) # сначала вбок, потом вдоль лотка: не задевает лежащие
	var y := lerpf(glass.y, high, smoothstep(0.0, 0.35, u)) if u < 0.6 else lerpf(high, to.y, smoothstep(0.6, 1.0, u))
	return Vector3(lerpf(glass.x, to.x, side), y, lerpf(glass.z, to.z, u))


## чью вещь брать: первый, кто не расплатился; лоток от прежнего покупателя уже пуст
func _next_to_scan(lane: Dictionary) -> Dictionary:
	if lane.belt.is_empty() or not _works(lane) or _has(lane, ["pay", "pack"]):
		return {}
	var front: Dictionary = lane.belt[0]
	if front.id == "" or front.z + front.half < lane.d.belt[1][2] - 0.01:
		return {}
	for rec: Dictionary in lane.line:
		if rec.key == front.key:
			return rec
	return {}


# ---------- оплата и пакет ----------

func _npc_pays(lane: Dictionary, rec: Dictionary, dt: float) -> void:
	rec.turns += dt
	var clips := _clips()
	var sk := _body(rec.who)
	if int(rec.who.get("money", rec.total)) < rec.total:
		if rec.get("poor_at", -1.0) < 0.0:
			rec.poor_at = rec.turns
			_say(lane, "k_poor")
			sound("pay_bad", _at(lane.d.pay))
			step.emit(rec.who, "poor")
		elif rec.turns - rec.poor_at >= POOR_WAIT:
			rec.poor_at = rec.turns - POOR_WAIT + 0.7 # следующую убирает быстрее
			drop_last(rec)
		return
	if not rec.paying:
		rec.paying = true
		rec.pay_at = rec.turns
		if clips and sk:
			clips.play(sk, "pay_card")
	elif rec.turns - rec.pay_at >= CARD.beep and not rec.has("beeped"):
		rec.beeped = true
		sound("pay_ok", _at(lane.d.pay))
	elif rec.turns - rec.pay_at >= CARD.len:
		paid(rec)


func _at(p: Array) -> Vector3:
	return Vector3(p[0], _floor + 1.0, p[1])


## деньги взяты: зовёт касса у жителя и ShopPay у игрока
func paid(rec: Dictionary) -> void:
	var lane: Dictionary = lanes[rec.lane]
	sound("receipt", _at(lane.d.pay), 0.7)
	_say(lane, "k_bye")
	_go(rec, "pack")


## убрать последнюю вещь из счёта: на полку. false: убирать нечего, человек свободен
func drop_last(rec: Dictionary) -> bool:
	var it: Variant = rec.items.pop_back()
	if it != null:
		_free_all([rec.nodes.pop_back()])
		rec.tops.pop_back()
		rec.total -= price(it.id)
		rec.last = rec.items[-1].id if not rec.items.is_empty() else ""
		if shop.has_method("put_back"):
			shop.put_back(it.run)
	if rec.items.is_empty():
		if rec.key != "hero":
			step.emit(rec.who, "done")
		_exit[rec.key] = rec.lane
		leave(rec.who)
		return false
	return true


## игрок передумал платить
func quit(rec: Dictionary) -> void:
	leave(rec.who)


## вещи из лотка в пакет, пачками
func _pack(lane: Dictionary, rec: Dictionary, ready: bool, dt: float) -> void:
	if rec.packed >= rec.nodes.size():
		if rec.key != "hero":
			_done(lane, rec)
		return # игрок берёт пакет сам: ask()
	if not ready:
		return
	var clips := _clips()
	var sk := _body(rec.who)
	var speed := _speed(rec)
	var hand: Dictionary = rec.hand
	if hand.is_empty():
		rec.hand = {t = 0.0, put = false}
		if clips and sk and _still(rec) and _there(rec):
			_face(rec, lane)
			clips.play(sk, "pack_bag", speed)
		return
	hand.t += dt * speed
	if not hand.put and hand.t >= PACK.drop:
		hand.put = true
		var portion := ceili(rec.nodes.size() / float(PACK_MOST))
		for i in range(rec.packed, mini(rec.packed + portion, rec.nodes.size())):
			_free_all([rec.nodes[i]])
		rec.packed = mini(rec.packed + portion, rec.nodes.size())
		sound("bag_%d" % randi_range(1, 2), Vector3(lane.d.at[0], _floor + 0.9, BAG_Z), 0.7)
	if hand.t >= PACK.len:
		rec.hand = {}


## готово: пакет в руку, место свободно
func _done(lane: Dictionary, rec: Dictionary) -> void:
	_go(rec, "out")
	_exit[rec.key] = rec.lane
	_free_all(rec.nodes + [rec.bag])
	lane.line.erase(rec)
	if rec.key != "hero" and not rec.items.is_empty():
		var sk := _body(rec.who)
		if sk:
			var id := int(rec.who.id)
			_take_bag(id)
			_bags[id] = hang(sk, shop.part("bag"))
			if _clips():
				_clips().play(sk, "carry_bag")
	step.emit(rec.who, "done")


## пакет на кости руки; убрать: queue_free
static func hang(sk: Skeleton3D, mesh: Mesh, bone := "RightWrist") -> BoneAttachment3D:
	var hand := BoneAttachment3D.new()
	hand.bone_name = bone
	sk.add_child(hand)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	var k := 1.0 / sk.scale.x # кости в единицах фигуры, пакет в метрах
	node.transform = Transform3D(Basis.from_scale(Vector3.ONE * k) * Basis(Vector3.UP, PI / 2.0), Vector3(0, -0.25 - 0.46 * k, 0))
	hand.add_child(node)
	return hand


## житель исчез: его вид пойдёт другому, пакет снимаем
func _on_despawned(id: int) -> void:
	_take_bag(id)
	_exit.erase("n%d" % id)


## вид жителя вдали уходит в общий запас: пакет не должен достаться другому
func _check_bags() -> void:
	for id: int in _bags.keys():
		var sk := _npc_body(id)
		var hand: Variant = _bags[id]
		if is_instance_valid(hand) and hand.get_parent() != sk:
			hand.queue_free()
			hand = null
		if not is_instance_valid(hand) and sk:
			_bags[id] = hang(sk, shop.part("bag"))
		elif not is_instance_valid(hand):
			_bags[id] = null


func _take_bag(id: int) -> void:
	if _bags.has(id):
		_free_all([_bags[id]])
		_bags.erase(id)


# ---------- ещё одна касса ----------

func _more_lanes(dt: float) -> void:
	for lane: Dictionary in lanes.values():
		if lane.extra:
			if not lane.called and _works(lane):
				lane.called = true
				_say(lane, "k_next")
				_split(lane)
			lane.empty = lane.empty + dt if lane.line.is_empty() and lane.called else 0.0
			if lane.empty > CLOSE_AFTER:
				lane.open = false
				lane.extra = false
				if shop.get("folk") and shop.folk.has_method("close_lane"):
					shop.folk.close_lane(lane.id)
	if lanes.values().any(func(l: Dictionary) -> bool: return l.extra and not l.called): # кассир уже идёт
		return
	for lane: Dictionary in lanes.values():
		if _waiting(lane).size() > LONG:
			for spare: Dictionary in lanes.values():
				if not spare.open:
					_open_more(spare)
					return


func _waiting(lane: Dictionary) -> Array:
	return lane.line.filter(func(r: Dictionary) -> bool: return r.stage == "queue")


func _open_more(lane: Dictionary) -> void:
	var folk: Variant = shop.get("folk") if shop else null
	if folk:
		if not folk.has_method("open_lane"):
			return
		folk.open_lane(lane.id)
	lane.open = true
	lane.extra = true
	lane.called = false
	lane.empty = 0.0


## хвост самой длинной очереди переходит сюда; игрока без спроса не переводим
func _split(to: Dictionary) -> void:
	var from := to
	for lane: Dictionary in lanes.values():
		if _waiting(lane).size() > _waiting(from).size():
			from = lane
	var tail := _waiting(from).slice(2).filter(func(r: Dictionary) -> bool: return r.key != "hero")
	for rec: Dictionary in tail:
		from.line.erase(rec)
		rec.lane = to.id
		to.line.append(rec)


# ---------- игрок ----------

## экран кассы лицом к покупателю: [место в мире, размер м]
func screen_of(id: int) -> Array:
	var d: Dictionary = lanes[id].d
	return [_xf * Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3(d.at[0] + 0.388, _floor + 1.36, d.at[1] + 0.84)), Vector2(0.28, 0.21)]


func _hero_who() -> Dictionary:
	var hero: Variant = shop.get("hero") if shop else null
	return {kind = "player", id = -1, cart = hero.get("cart") if hero else null}


## подсказка E у кассы
func ask(pos: Vector3) -> Dictionary:
	var best := _ask_lane(pos)
	for one: Node in [pay, bag, guard]:
		if one and one.has_method("ask"):
			var got: Dictionary = one.ask(pos)
			if not got.is_empty() and (best.is_empty() or got.dist < best.dist):
				best = got
	return best


func _ask_lane(pos: Vector3) -> Dictionary:
	var p := _xf.affine_inverse() * pos
	if absf(p.y - _floor) > 1.5:
		return {}
	var rec := hero_bill()
	if not rec.is_empty():
		var at := _world(_place(rec))
		if rec.stage == "pack" and rec.packed >= rec.nodes.size() and _flat(p, _place(rec)) < NEAR_HERO:
			return {dist = 0.2, at = at, text = ShopWords.t("bag_take"), call = take_bag}
		if rec.stage == "queue" and _flat(p, _place(rec)) < NEAR_HERO:
			return {dist = 0.8, at = at, text = ShopWords.t("queue_leave"), call = leave.bind(rec.who)}
		return {}
	var who := _hero_who()
	if _size(who) == 0:
		return {}
	for lane: Dictionary in lanes.values():
		var far := minf(_flat(p, lane.d.unload), _flat(p, lane.d.queue[0]))
		if far > 1.1:
			continue
		var out := {dist = 0.3 + far * 0.3, at = _world(lane.d.unload)}
		if _works(lane):
			who.lane = lane.id
			var n: int = _waiting(lane).size() + int(_has(lane, ["unload"]))
			out.text = ShopWords.t("lay") if n == 0 else ShopWords.t("queue", [n])
			out.call = join.bind(who)
		else:
			out.text = ShopWords.t("lane_shut", [best_lane()]) if best_lane() else ShopWords.t("lane_none")
			out.wait = true
			out.call = func() -> void: pass
		return out
	return {}


func take_bag() -> void:
	var rec := hero_bill()
	if not rec.is_empty() and rec.stage == "pack":
		if bag:
			bag.take(rec.items)
		_done(lanes[rec.lane], rec)
		if pay:
			pay.end(rec)

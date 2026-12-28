class_name ShopFolk
extends Node3D
## Люди магазина: работники (shop_staff.gd) и покупатели (shop_buyer.gd). Ребёнок Shop, поле shop.folk.
## Для кассы: cashier(номер) -> id, voice(номер), open_lane(номер), close_lane(номер), guard() -> id охранника.
## Для улицы: welcome(id) прохожий вошёл за покупками (npc_states.gd, дело "market").

const SWAY := 0.25 ## м: сильнее вбок в проходе не отходят, там полка
# ===== что можно крутить =====
const DAY := [8, 12] ## покупателей днём
const EVENING := 14 ## с 17 до 20
const LATE := 4 ## после 20
const PHONE := 6 ## телефон и слабый ПК: не больше
const EVERY := [4.0, 10.0] ## с между новыми
const LAST_CALL := 0.5 ## ч: с 00:30 новых нет
const TICK := 0.1
const FROM_FAR := [28.0, 75.0] ## м от входа: отсюда идут новые
const FAMILY := 0.3 ## доля мам и пап с ребёнком
const STAND_GAP := 0.75 ## м: ближе двое у полки не стоят
const LITTER_TIME := 45.0 ## с: брошенную тележку убирают
const NEW_WORKER := 120.0 ## с: вместо упавшего придёт другой
const REACH_LANE := 2.5 ## м: полка дальше от прохода, туда не ходят
# ==============================
const SHOPPERS := ["student", "pensioner", "buyer"] ## роли прохожих, которые ходят в магазин

var shop: Node
var game: Game
var people: Node
var brain: Node
var talk: Node
var clock := 0.0
var staff: Array = [] ## ShopStaff
var buyers: Array = [] ## ShopBuyer
var _kids: Array = [] ## [{id, parent, trail}]
var _stands := {} ## id жителя -> участок полки
var _by_goods := {} ## товар -> участки
var _lanes := {} ## участок -> точка прохода, мир
var _litter: Array = [] ## [{cart, at}]
var _invited := {} ## id -> когда позвали
var _left := 0.0
var _next_at := 0.0
var _want := 0
var _want_hour := -1
var _fill := 0 ## сколько ещё поставить в зал сразу: его только что построили
var _on := false


func _init() -> void:
	process_priority = 101 # после поз ShopClips: тележка едет за руками
	process_physics_priority = 50 # после шага people.gd


## зовёт Shop, когда все дети на месте
func start() -> void:
	people = game.sys("people") if game else null
	brain = game.sys("brain") if game else null
	talk = shop.get("talk")
	if talk == null:
		talk = ShopTalk.new()
		talk.shop = shop
		talk.game = game
		add_child(talk)
	read_shop()
	if till() and till().has_signal("step"):
		till().step.connect(_on_step)
	shop.hall_built.connect(_built)
	shop.hall_gone.connect(clear)
	if shop.built():
		_built()


## участки по товарам и точки прохода
func read_shop() -> void:
	_by_goods = {}
	_lanes = {}
	for i in shop.data.runs.size():
		var r: Dictionary = shop.data.runs[i]
		var got := nearest_way(shop.data, Vector2(r.stand[0], r.stand[1]))
		if got[1] > REACH_LANE:
			continue
		_lanes[i] = shop.at([got[0].x, got[0].y])
		_by_goods.get_or_add(r.p, []).append(i)


## [ближайшая точка на путях, м до неё] в осях магазина
static func nearest_way(data: Dictionary, p: Vector2) -> Array:
	var best := Vector2.ZERO
	var far := INF
	for l: Array in data.links:
		var a: Array = data.nodes[l[0]]
		var b: Array = data.nodes[l[1]]
		var q := Geometry2D.get_closest_point_to_segment(p, Vector2(a[0], a[1]), Vector2(b[0], b[1]))
		if p.distance_to(q) < far:
			far = p.distance_to(q)
			best = q
	return [best, far]


# ---------- магазин ----------

func till() -> Node:
	return shop.get("till")


func clips() -> Node:
	return shop.get("clips")


func open() -> bool:
	return shop.is_open() if shop.has_method("is_open") else true


func street() -> Vector3:
	var p: Array = shop.data.nodes.street
	return shop.at([p[0], 0.0, p[1]])


func cart_place(kind: String) -> Vector3:
	return shop.at(shop.data.cart_take if kind == "cart" else shop.data.baskets.take)


func return_place() -> Vector3:
	return shop.at(shop.data.cart_return)


func route(from: Vector3, to: Vector3) -> Array:
	return shop.path(from, to)


func shop_dir(d: Vector3) -> Vector3:
	return shop.at([d.x, d.y, d.z]) - shop.at([0.0, 0.0, 0.0])


## look из shop.json: 0 это к проспекту (+z)
func look_dir(deg: float) -> Vector3:
	return shop_dir(Vector3(sin(deg_to_rad(deg)), 0, cos(deg_to_rad(deg))))


func pace(n: Variant, with_cart: bool) -> float:
	var v: float = brain.walk_speed(n) if brain else 1.4
	return v * (0.85 if with_cart else 1.0)


func hero_pos() -> Vector3:
	var focus: Node3D = game.focus() if game else null
	return focus.global_position if focus else Vector3.INF


func hero_speed() -> float:
	var player: Node = game.sys("player") if game else null
	if player == null or game.focus() != player:
		return 0.0
	return Vector2(player.velocity.x, player.velocity.z).length()


## его видно игроку
func seen(pos: Vector3) -> bool:
	for v: Dictionary in people._viewers():
		if v.pos.distance_to(pos) < 60.0 and people.sees(v, pos):
			return true
	return false


## люди магазина и герой ближе reach; у героя id = -1
func around(n: Variant, reach: float) -> Array:
	var out := []
	for w: Variant in buyers + staff:
		var o: Variant = w.npc()
		if o != null and o != n and ShopWalker.flat(o.pos, n.pos) < reach:
			out.append(o)
	var hero := hero_pos()
	if hero.is_finite() and ShopWalker.flat(hero, n.pos) < reach and absf(hero.y - n.pos.y) < 1.5:
		out.append({id = -1, pos = hero, yaw = 0.0, moved = hero_speed()})
	return out


# ---------- полки ----------

func stand(run: int) -> Vector3:
	return shop.at(shop.data.runs[run].stand)


func lane_point(run: int) -> Vector3:
	return _lanes.get(run, stand(run))


## куда тянуть руку
func item_place(run: int) -> Vector3:
	if shop.has_method("next"):
		return shop.next(run).origin
	return shop.at(shop.data.runs[run].at)


func missing(run: int) -> int:
	return shop.full(run) - shop.left(run) if shop.has_method("full") else 0


func take_stand(id: int, run: int) -> void:
	_stands[id] = run


func free_stand(id: int) -> void:
	_stands.erase(id)


func stand_free(run: int, me: int) -> bool:
	var spot := stand(run)
	for id: int in _stands:
		if id != me and ShopWalker.flat(stand(_stands[id]), spot) < STAND_GAP:
			return false
	var hero := hero_pos()
	return not hero.is_finite() or ShopWalker.flat(hero, spot) > STAND_GAP


## {at: номер в списке, run}, ближняя полка из всего списка; {none: номер}: этого нет нигде; {}: все места заняты
func find_run(list: Array, from: Vector3, me: int) -> Dictionary:
	var best := {}
	var far := INF
	for i in list.size():
		var stocked: Array = _by_goods.get(list[i].id, []).filter(func(r: int) -> bool: return shop.left(r) > 0)
		if stocked.is_empty():
			return {none = i}
		for r: int in stocked:
			var d := ShopWalker.flat(from, stand(r)) + randf() * 4.0
			if d < far and stand_free(r, me):
				far = d
				best = {at = i, run = r}
	return best


## похожий товар из того же отдела, который есть; "" нет
func similar(id: String) -> String:
	var dept: String = shop.data.goods.get(id, {}).get("dept", "")
	var out := []
	for g: String in _by_goods:
		if g != id and shop.data.goods[g].dept == dept and _by_goods[g].any(func(r: int) -> bool: return shop.left(r) > 0):
			out.append(g)
	return out.pick_random() if not out.is_empty() else ""


## самый пустой участок, где осталось меньше доли share; -1: все полные
func neediest(share: float, me: int) -> int:
	var best := -1
	var least := share
	for r: int in _lanes:
		var full: int = shop.full(r) if shop.has_method("full") else 0
		if full <= 0:
			continue
		var k: float = float(shop.left(r)) / full
		if k < least and stand_free(r, me):
			least = k
			best = r
	return best


## горячий хлеб на прилавок: сколько штук положил
func fill_bread(most: int) -> int:
	var put := 0
	for g: String in ["non", "patir", "somsa", "buxanka"]:
		for r: int in _by_goods.get(g, []):
			while put < most and missing(r) > 0:
				shop.put_back(r)
				put += 1
	return put


# ---------- тележки ----------

func cost(cart: Node) -> int:
	return cart.total()


func lend(kind: String) -> Node3D:
	var hero: Node = shop.get("hero")
	if hero == null or not hero.has_method("lend"):
		return null
	var cart: Node3D = hero.lend(kind)
	if cart and cart.get_parent() == null:
		add_child(cart)
	return cart


func give_back(cart: Node3D) -> void:
	if not is_instance_valid(cart):
		return
	var hero: Node = shop.get("hero")
	if hero and hero.has_method("restore"):
		hero.restore(cart)
	else:
		cart.queue_free()


## всё из тележки снова на полки
func empty(cart: Node) -> void:
	while is_instance_valid(cart) and not cart.items.is_empty():
		var got: Dictionary = cart.pop()
		if got.is_empty():
			return
		shop.put_back(got.run)


## бросили: постоит, потом её уберут
func litter(cart: Node3D) -> void:
	_litter.append({cart = cart, at = clock})


func _sweep() -> void:
	for l: Dictionary in _litter.duplicate():
		if not is_instance_valid(l.cart):
			_litter.erase(l)
		elif clock - l.at > LITTER_TIME and (not seen(l.cart.global_position) or clock - l.at > LITTER_TIME * 4.0):
			empty(l.cart)
			give_back(l.cart)
			_litter.erase(l)


## взятая вещь в правой руке; null: человека не видно
func in_hand(w: ShopWalker, got: Dictionary) -> Node3D:
	var c := clips()
	var sk := w.skeleton()
	if c == null or sk == null or not c.has_method("hold"):
		return null
	var node := MeshInstance3D.new()
	node.mesh = shop.mesh(got.id)
	add_child(node)
	node.global_transform = got.from
	c.hold(sk, node)
	return node


# ---------- касса ----------

## id кассира, который сидит за кассой и не занят испугом; 0 нет
func cashier(lane: int) -> int:
	for w: ShopStaff in staff:
		var n: Variant = w.npc()
		if w.lane == lane and n != null and n.state in ["Walk", "Talk"] and ShopWalker.flat(n.pos, w.place) < 0.8:
			return w.id
	return 0


func voice(lane: int) -> String:
	return ShopStaff.voice_of("cashier", lane)


## за лишнюю кассу садится работник зала, потом девушка с «инфо»
func open_lane(lane: int) -> void:
	if staff.any(func(w: ShopStaff) -> bool: return w.lane == lane):
		return
	for role: String in ["stocker", "info"]:
		for w: ShopStaff in staff:
			if w.role == role and w.lane == 0 and w.npc() != null:
				w.call_to(lane)
				free_stand(w.id)
				return


func close_lane(lane: int) -> void:
	for w: ShopStaff in staff:
		if w.lane == lane and w.role != "cashier":
			w.call_to(0)


func guard() -> int:
	for w: ShopStaff in staff:
		if w.role == "guard":
			return w.id
	return 0


func _on_step(who: Dictionary, what: String) -> void:
	if who.get("kind") != "npc":
		return
	for b: ShopBuyer in buyers:
		if b.id == who.id:
			b.heard(what)


# ---------- кто сейчас в зале ----------

func _built() -> void:
	if _on or people == null:
		return
	_on = true
	staff = []
	for row: Dictionary in shop.data.staff:
		var w := ShopStaff.new()
		w.setup(self, row)
		staff.append(w)
	_fill = crowd() # людей в зале видно сразу, остальные придут с улицы


func clear() -> void:
	_on = false
	_fill = 0
	for w: ShopStaff in staff:
		w.remove()
	staff = []
	for b: ShopBuyer in buyers:
		b.drop_all()
		if b.npc() != null:
			people.despawn(b.id)
	buyers = []
	for k: Dictionary in _kids:
		people.despawn(k.id)
	_kids = []
	for l: Dictionary in _litter:
		if is_instance_valid(l.cart):
			empty(l.cart)
			give_back(l.cart)
	_litter = []
	_stands = {}
	_invited = {}


static func crowd_at(hour: float, day: int, weak: bool) -> int:
	var out := day
	if hour < 8.0 and hour >= LAST_CALL:
		out = 0
	elif hour >= 20.0 or hour < 8.0:
		out = LATE
	elif hour >= 17.0:
		out = EVENING
	return mini(out, PHONE) if weak else out


## сколько покупателей должно быть сейчас
func crowd() -> int:
	var h: float = people.hour()
	if int(h) != _want_hour:
		_want_hour = int(h)
		_want = randi_range(DAY[0], DAY[1])
	return crowd_at(h, _want, Game.quality == "phone" or Quality.value("people") <= 12.0) if open() else 0


func _staff_step(dt: float) -> void:
	var night := not open()
	var spawned := false
	for w: ShopStaff in staff:
		var here := w.role == "guard" or not night
		if w.id == 0:
			# не на глазах у игрока, кроме самого первого раза
			if here and not spawned and clock >= w.get_meta("next", 0.0) and (not w.has_meta("next") or not seen(w.place)):
				w.spawn()
				spawned = true
			continue
		if not here and buyers.is_empty() and w.npc() != null and not seen(w.npc().pos):
			w.remove()
			w.set_meta("next", clock)
			continue
		w.tick(dt)
		if w.id == 0:
			w.set_meta("next", clock + NEW_WORKER)


func _buyers_step(dt: float) -> void:
	for b: ShopBuyer in buyers.duplicate():
		if not b.tick(dt):
			free_stand(b.id)
			buyers.erase(b)
	if _fill > 0:
		_fill -= 1
		_put_inside()
		return
	if clock < _next_at:
		return
	_next_at = clock + randf_range(EVERY[0], EVERY[1])
	for id: int in _invited.keys():
		var n: Variant = people.get_npc(id)
		if n == null or clock - _invited[id] > 120.0 or n.objective == null:
			_invited.erase(id)
	if buyers.size() + _invited.size() < crowd():
		_invite()


## только что построенный зал: человек уже с тележкой между полок
func _put_inside() -> void:
	var run: int = _lanes.keys().pick_random()
	var kind: String = ShopBuyer.KINDS.keys().pick_random()
	var id := _spawn(kind, lane_point(run))
	if id == 0:
		return
	var b := _start(id, kind)
	b.halt()
	b.cart = lend(ShopBuyer.KINDS[kind].cart)
	b.pushing = b.cart != null
	b._begin("next" if b.cart else "out")


## модель под вид покупателя, не близнец тех, кто уже в зале
func _model(kind: String) -> int:
	PersonMesh.data(1)
	var used := buyers.map(func(b: ShopBuyer) -> int: return b.npc().model if b.npc() else 0)
	var out := []
	for key: String in PersonMesh.people:
		var role: String = PersonMesh.people[key].role
		if role in SHOPPERS and ShopBuyer.kind_of(int(key), role) == kind and int(key) not in used:
			out.append(int(key))
	return out.pick_random() if not out.is_empty() else 0


func _spawn(kind: String, pos: Vector3) -> int:
	var model := _model(kind)
	return people.spawn(model, pos, {keep = true}) if model else 0


## с этого мига его ведёт магазин
func _start(id: int, kind: String) -> ShopBuyer:
	var n: Variant = people.get_npc(id)
	n.keep = true
	n.needs.social = 0.0
	if brain:
		brain.direct(id, true)
	var b := ShopBuyer.new()
	b.setup(self, id, kind)
	buyers.append(b)
	return b


## прохожий дошёл до крыльца; false: не вошёл
func welcome(id: int) -> bool:
	_invited.erase(id)
	var n: Variant = people.get_npc(id) if people else null
	if not _on or n == null or not open() or buyers.size() >= crowd() + 2 or buyers.any(func(b: ShopBuyer) -> bool: return b.id == id):
		return false
	var kind := ShopBuyer.kind_of(n.model, n.role)
	_start(id, kind)
	return true


## дело прохожего: дойти до крыльца и войти (npc_states.gd)
func errand() -> Dictionary:
	return {kind = "market", target = street(), steps = [{op = "goto", pos = street()}, {op = "market"}]}


## позвать прохожего поблизости; никого нет: новый появляется за углом и идёт сюда сам
func _invite() -> void:
	var door := street()
	for n: Variant in people.near(door, FROM_FAR[1]):
		if n.keep or n.story or n.seat >= 0 or n.state != "Walk" or n.objective != null or n.role not in SHOPPERS or (brain and (brain.is_directed(n) or brain.is_held(n))):
			continue
		n.objective = errand()
		_invited[n.id] = clock
		return
	for i in 12:
		var a := randf() * TAU
		var r := randf_range(FROM_FAR[0], FROM_FAR[1])
		var node := FootGraph.nearest(door + Vector3(cos(a) * r, 0, sin(a) * r))
		if not node or seen(FootGraph.pos[node]) or shop.inside(FootGraph.pos[node]) or FootGraph.pos[node].distance_to(door) < FROM_FAR[0] * 0.7:
			continue
		var kind: String = ShopBuyer.KINDS.keys().pick_random()
		var model := _model(kind)
		var id: int = people.spawn(model, FootGraph.pos[node]) if model else 0
		if id:
			people.get_npc(id).objective = errand()
			_invited[id] = clock
			if kind in ["mom", "dad"] and randf() < FAMILY: # ребёнок появляется там же, за углом
				_add_kid(people.get_npc(id))
		return


## вышел на улицу: снова обычный прохожий
func release(id: int, _scared := false) -> void:
	free_stand(id)
	var n: Variant = people.get_npc(id)
	if n == null:
		return
	if brain:
		brain.direct(id, false)
	n.keep = false
	n.born = people.now()
	n.side = 0.0
	n.node = FootGraph.nearest(n.pos)


# ---------- дети ----------

func _add_kid(parent: Variant) -> void:
	var models: Array = people.service_models("student")
	if models.is_empty():
		return
	var id: int = people.spawn(models.pick_random(), parent.pos, {keep = true, role = "child", scale = 0.66, yaw = parent.yaw})
	if id == 0:
		return
	if brain:
		brain.direct(id, true)
	_kids.append({id = id, parent = parent.id, trail = [parent.pos]})


## ребёнок идёт по следам родителя, на улице тоже
func _kids_step() -> void:
	for k: Dictionary in _kids.duplicate():
		var n: Variant = people.get_npc(k.id)
		var p: Variant = people.get_npc(k.parent)
		if n == null or n.hp <= 0:
			_kids.erase(k)
			if n != null:
				n.keep = false
			continue
		if p == null: # родителя убрали за спиной: и ребёнка тоже
			if not seen(n.pos):
				people.despawn(k.id)
				_kids.erase(k)
			continue
		n.needs.social = 0.0
		if ShopWalker.flat(k.trail[-1], p.pos) > 0.5:
			k.trail.append(p.pos)
		if n.state != "Walk":
			continue
		while k.trail.size() > 2 and ShopWalker.flat(k.trail[0], n.pos) < 0.35:
			k.trail.pop_front()
		if ShopWalker.flat(n.pos, p.pos) < 1.1:
			people.stop(k.id)
		elif not people.moving(k.id):
			people.move_to(k.id, [k.trail[0]], 1.5 if ShopWalker.flat(n.pos, p.pos) < 3.0 else 2.4)


# ---------- кадр ----------

func _physics_process(dt: float) -> void:
	if not _on or game == null or not game.is_ready:
		return
	clock += dt
	_left -= dt
	if _left <= 0.0:
		var passed := TICK - _left
		_left = TICK
		_staff_step(passed)
		_buyers_step(passed)
		_kids_step()
		_sweep()
	hold_lines()


## в зале нет переходов, а вбок можно лишь чуть: дальше полка
func hold_lines() -> void:
	for w: Variant in buyers + staff:
		_hold(w.npc())
	for k: Dictionary in _kids:
		_hold(people.get_npc(k.id))


func _hold(n: Variant) -> void:
	if n == null or n.state != "Walk":
		return
	n.from = 0 # иначе people.gd ищет светофор между узлами тротуара за стеной
	if n.side > SWAY:
		n.side = SWAY
		n.pos = n.base + Vector3(cos(n.yaw), 0, -sin(n.yaw)) * SWAY


func _process(_dt: float) -> void:
	if not _on:
		return
	for w: ShopStaff in staff:
		w.frame()
	for b: ShopBuyer in buyers:
		if not is_instance_valid(b.cart):
			continue
		var seen_: Variant = people.view.shown(b.id) if people.view else null
		if seen_ == null:
			continue
		if b.beside() and b.cart.kind == "cart": # у кассы тележка впереди вдоль прохода
			var way := shop_dir(Vector3.BACK)
			var t := Transform3D(Basis(Vector3.UP, people.yaw_to(way)), seen_.root.global_position + way)
			b.cart.global_transform = b.cart.global_transform.interpolate_with(t, 0.15)
		elif b.pushing and b.cart.has_method("follow"):
			b.cart.follow(seen_.skeleton)

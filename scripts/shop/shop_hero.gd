class_name ShopHero
extends Node3D
## Герой в магазине: тележка, корзинка, взять с полки и вернуть, список на экране. Ребёнок Shop.
## Ряд тележек и стопка корзинок тоже тут: lend("cart") снимает последнюю (и для жителей), restore() возвращает.

const Economy := preload("res://scripts/game/economy.gd")
# ===== что можно крутить =====
const WALK := 2.4 ## м/с с тележкой (сам добавит около 0,7)
const RUN := 4.6
const TURN := 3.5 ## рад/с: тележка поворачивает не быстрее
const TURN_SOFT := 9.0
const BACK := 2.1 ## рад: тянут назад, а не разворачивают
const TAKE_SPEED := 1.5 ## 1,1 + 0,7 с клипов за 1,2 с
const REACH := 0.5 ## м: на столько подходит к вещи
const EDGE := 0.8 ## с: столько толкает в край крыльца, потом отпускает
const EXCUSE := 4.0 ## с между «извините»
# =============================

var shop: Node
var game: Node
## тележка, корзинка или вещи в руках у героя; отпустил, но стоит ближе 3 м: тоже она. null: ничего
var cart: ShopCart:
	get:
		return mine if is_instance_valid(mine) else _beside()
var mine: ShopCart ## только то, что держит сейчас
var _parked: Array = [] ## оставленные героем
var _free := {cart = 0, basket = 0}
var _spots := {cart = [], basket = []} ## места в ряду, последнее берут первым
var _rows := {} ## вид -> MultiMeshInstance3D
var _solid: StaticBody3D
var _was := Vector3.ZERO ## где герой стоял в прошлый шаг
var _inside := Vector3.INF ## где с корзинкой в последний раз был в зале
var _yaw := 0.0
var _ease := 1.0
var _from := Transform3D.IDENTITY
var _edge := 0.0
var _excused := -INF
var _clock := 0.0
var _act := {} ## {run, id, step: "take" | "drop", node, since, still}
var _next := -1 ## нажали E во время движения
var _aim := -1
var _aim_at := -1 ## кадр, для которого посчитан _aim
var _ui: CanvasLayer
var _panel: PanelContainer
var _text: Label
var _button: Button


func _init() -> void:
	process_physics_priority = 90 # после игрока, до движений рук


func _ready() -> void:
	top_level = true
	if game == null and shop:
		game = shop.game
	_make_ui()
	shop.hall_built.connect(_build)
	shop.hall_gone.connect(_clear)
	if shop.built():
		_build()
	var clips := _clips()
	if clips:
		clips.event.connect(_on_event)
		clips.ended.connect(_on_ended)


func _clips() -> ShopClips:
	return shop.clips if shop else null


func _player() -> Node:
	return game.sys("player") if game else null


## тележка, которую он сейчас толкает
func pushing() -> ShopCart:
	return mine if is_instance_valid(mine) and mine.kind == "cart" else null


# ===== ряд тележек и корзинки =====

func _build() -> void:
	_clear()
	_spots.cart = shop.data.carts.map(func(c: Dictionary) -> Transform3D: return Transform3D(Basis(Vector3.UP, shop.yaw(c.yaw)), shop.at(c.at)))
	var row: Array = shop.data.carts.map(func(c: Dictionary) -> float: return c.at[2])
	var order := range(row.size())
	order.sort_custom(func(a: int, b: int) -> bool: return row[a] < row[b] if row[a] != row[b] else a < b)
	_spots.cart = order.map(func(i: int) -> Transform3D: return _spots.cart[i])
	_spots.basket = []
	for i in int(shop.data.baskets.stack):
		_spots.basket.append(Transform3D(Basis(Vector3.UP, shop.yaw(0.0)), shop.at(shop.data.baskets.at) + Vector3.UP * 0.07 * i))
	for kind: String in _spots:
		_free[kind] = _spots[kind].size()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = shop.part(kind)
		mm.instance_count = _spots[kind].size()
		for i in mm.instance_count:
			mm.set_instance_transform(i, _spots[kind][i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		add_child(node)
		_rows[kind] = node
	_solid = StaticBody3D.new()
	_solid.collision_layer = Layers.PROPS
	_solid.collision_mask = 0
	add_child(_solid)
	for at: Transform3D in _spots.basket: # ряд тележек твёрдым делает Shop
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.44, 0.4, 0.32)
		shape.shape = box
		shape.transform = at * Transform3D(Basis.IDENTITY, Vector3.UP * 0.2)
		_solid.add_child(shape)
	_show_rows()


func _clear() -> void:
	for kind: String in _rows:
		_rows[kind].queue_free()
	_rows = {}
	if is_instance_valid(_solid):
		_solid.queue_free()
	_solid = null
	_free = {cart = 0, basket = 0}
	for c: Variant in _parked:
		if is_instance_valid(c):
			c.queue_free()
	_parked = []


func _show_rows() -> void:
	for kind: String in _rows:
		_rows[kind].multimesh.visible_instance_count = _free[kind]
	if is_instance_valid(_solid):
		for i in _solid.get_child_count():
			(_solid.get_child(i) as CollisionShape3D).set_deferred("disabled", i >= _free.basket)


## снять из ряда последнюю. Возвращает её без родителя, место в ряду в metadata "row". null: пусто
func lend(kind: String) -> ShopCart:
	if _free.get(kind, 0) <= 0:
		return null
	_free[kind] -= 1
	_show_rows()
	var c := ShopCart.new()
	c.kind = kind
	c.shop = shop
	c.set_meta("row", _spots[kind][_free[kind]])
	return c


## поставить обратно в ряд; неоплаченное возвращается на полки
func restore(c: ShopCart) -> void:
	if not is_instance_valid(c):
		return
	c.give_back()
	_parked.erase(c)
	if c == mine:
		mine = null
	if _spots.has(c.kind) and _rows.has(c.kind):
		_free[c.kind] = mini(_free[c.kind] + 1, _spots[c.kind].size())
		_show_rows()
	c.queue_free()


func _beside() -> ShopCart:
	var p := _player()
	if p == null:
		return null
	var best: ShopCart = null
	var near := 3.0
	for c: Variant in _parked:
		if is_instance_valid(c) and c.global_position.distance_to(p.global_position) < near:
			near = c.global_position.distance_to(p.global_position)
			best = c
	return best


# ===== подсказка E =====

func ask(pos: Vector3) -> Dictionary:
	var p := _player()
	if p == null or not shop.built() or _busy():
		return {}
	var out: Array = []
	var armed := _armed()
	var run := _run_ahead()
	if run >= 0:
		var g := _goods(run)
		var at := _unit(run).origin
		var a := {dist = 0.4, at = at, text = ShopWords.t("take", [ShopWords.goods(g)]), call = take.bind(run)}
		if armed:
			a = _wait(a, "gun_away")
		elif is_instance_valid(mine) and mine.room() <= (0 if _act.is_empty() else 1):
			a = _wait(a, "hands_full" if mine.kind == "hands" else "cart_full")
		out.append(a)
	if mine == null or not is_instance_valid(mine) or mine.kind == "hands":
		for row: Array in [["cart", shop.data.cart_take, 1.9], ["basket", shop.data.baskets.take, 1.4]]:
			var at: Vector3 = shop.at(row[1])
			var d := _flat(at, pos)
			if d <= row[2] and _free[row[0]] > 0:
				var a := {dist = d, at = at, text = ShopWords.t(row[0] + "_take"), call = grab_new.bind(row[0])}
				out.append(_wait(a, "gun_away") if armed else a)
		for c: Variant in _parked:
			if not is_instance_valid(c):
				continue
			var at: Vector3 = c.global_transform * (Vector3(0, 0, 0.6) if c.kind == "cart" else Vector3.ZERO)
			var d := _flat(at, pos)
			if d <= 1.2 and absf(at.y - pos.y) < 1.0:
				var a := {dist = d, at = at, text = ShopWords.t(c.kind + "_grab"), call = grab.bind(c)}
				out.append(_wait(a, "gun_away") if armed else a)
	elif _act.is_empty():
		var home: Array = [shop.data.cart_take, shop.data.cart_return] if mine.kind == "cart" else [shop.data.baskets.take]
		var back: bool = mine.items.is_empty() and home.any(func(h: Array) -> bool: return _flat(shop.at(h), pos) < 2.0)
		if back:
			out.append({dist = 1.0, text = ShopWords.t(mine.kind + "_back"), call = restore_mine})
		else: # всё остальное рядом важнее, поэтому расстояние большое
			out.append({dist = 8.0, text = ShopWords.t(mine.kind + "_leave"), call = leave})
	var best := {}
	for a: Dictionary in out:
		if best.is_empty() or a.dist < best.dist:
			best = a
	return best


func _wait(a: Dictionary, why: String) -> Dictionary:
	return {dist = a.dist, at = a.at, text = ShopWords.t(why), wait = true, call = func() -> void: pass}


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## участок полки перед героем, на котором что-то есть
func _run_ahead() -> int:
	var frame := Engine.get_physics_frames()
	if _aim_at != frame:
		_aim_at = frame
		var p := _player()
		var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
		# та же полка, над которой Shop показывает цену
		_aim = shop.aimed if cam else shop.aim(p.global_position, -Basis(Vector3.UP, p.yaw).z)
	return _aim if _aim >= 0 and shop.left(_aim) > 0 else -1


func _goods(run: int) -> Dictionary:
	return shop.data.goods.get(shop.data.runs[run].p, {})


## место штуки, которую отдаст take
func _unit(run: int) -> Transform3D:
	if shop.has_method("next"):
		return shop.next(run)
	var r: Dictionary = shop.data.runs[run]
	var turn := Basis(Vector3.UP, shop.yaw(r.yaw))
	return Transform3D(turn, shop.at(r.at) + turn * Vector3(floorf((r.n - 1) / 2.0) * r.step, (r.hi - 1) * r.up, 0))


# ===== взять и отпустить тележку =====

func grab_new(kind: String) -> void:
	if _busy() or _armed():
		return
	var c := lend(kind)
	if c == null:
		return
	c.by_physics = true
	add_child(c)
	c.global_transform = c.get_meta("row")
	c.reset_physics_interpolation()
	grab(c)
	c.sound("cart_take" if kind == "cart" else "take_1")


func grab(c: ShopCart) -> void:
	var p := _player()
	if p == null or not is_instance_valid(c) or _busy() or _armed() or not _act.is_empty():
		return
	var carried := mine if is_instance_valid(mine) else null
	if carried and carried.kind != "hands":
		return
	_parked.erase(c)
	mine = c
	p.drop_phone()
	if carried: # что было в руках, едет внутрь
		while not carried.items.is_empty():
			var item := carried.pop()
			c.add(item.id, item.run, item.from)
		carried.queue_free()
	_was = p.global_position
	if c.kind == "cart":
		p.add_collision_exception_with(c.body)
		_from = c.global_transform
		_ease = 0.0
		_yaw = _free_yaw(p.global_position, c.global_rotation.y)
		_clips().grip(p.person, c)
	else:
		c.follow(p.person)
	_hands()


## куда повернуть тележку, чтобы она встала перед героем и ничего не задела
func _free_yaw(man: Vector3, first: float) -> float:
	var p := _player()
	for start: float in [first, p.yaw]:
		for i in 8:
			var yaw := start + ceilf(i / 2.0) * (1 if i % 2 else -1) * PI / 4.0
			if absf(angle_difference(start, yaw)) < 0.1 and start == first and _flat(ShopCart.ahead(man, yaw), _from.origin) > 0.9:
				continue # стоит не со стороны ручки: сначала пробуем, куда смотрит сам
			if _fits(man, yaw):
				return yaw
	return p.yaw


func leave() -> void:
	var c := mine
	var p := _player()
	if not is_instance_valid(c):
		mine = null
		return
	if c.kind == "hands":
		_empty_hands()
		return
	mine = null
	_edge = 0.0
	c.release()
	_parked.append(c)
	if p:
		var clips := _clips()
		clips.grip(p.person, null)
		if clips.playing(p.person) in ["push_cart", "carry_basket"]:
			clips.stop(p.person)
		if c.body: # тело снова твёрдое, когда герой отошёл: вплотную оно бы его вытолкнуло
			var id := c.body.get_instance_id() # по номеру: тележку могут убрать раньше
			get_tree().create_timer(0.4).timeout.connect(func() -> void:
				var body := instance_from_id(id) as PhysicsBody3D
				var again: bool = is_instance_valid(mine) and mine.body == body
				if body and not again and _player():
					_player().remove_collision_exception_with(body))


func restore_mine() -> void:
	var c := mine
	leave()
	if is_instance_valid(c):
		c.sound("cart_take" if c.kind == "cart" else "put")
		restore(c)


## вещи из рук обратно на полки
func _empty_hands() -> void:
	if is_instance_valid(mine) and mine.kind == "hands":
		mine.give_back()
		mine.queue_free()
		mine = null
		var p := _player()
		if p and _clips().playing(p.person).begins_with("hold_"):
			_clips().stop(p.person)


func _armed() -> bool:
	var combat: Node = game.sys("combat")
	return combat != null and combat.get("weapons") != null and combat.weapons.armed


## упал, дерётся, сел, лезет в машину: руки заняты
func _busy() -> bool:
	var p := _player()
	var combat: Node = game.sys("combat")
	var enter: Node = game.sys("enter")
	return p.hp <= 0 or p.seated() or p._show != "" or (combat != null and combat.busy()) or (enter != null and enter.busy())


# ===== взять с полки =====

func take(run: int) -> void:
	var p := _player()
	if p == null or _busy() or _armed():
		return
	if not _act.is_empty():
		_next = run
		return
	if not is_instance_valid(mine):
		mine = ShopCart.new()
		mine.kind = "hands"
		mine.shop = shop
		mine.by_physics = true
		add_child(mine)
		mine.follow(p.person)
	if mine.room() <= 0:
		return
	var r: Dictionary = shop.data.runs[run]
	_act = {run = run, id = r.p, step = "take", node = null, since = _clock, still = false, home = p.global_position}
	p.drop_phone()
	var clips := _clips()
	clips.play(p.person, "take_" + str(r.tier), TAKE_SPEED)
	clips.reach(p.person, _middle(run))


## середина вещи: туда идёт ладонь
func _middle(run: int) -> Vector3:
	var at := _unit(run)
	var size: Array = _goods(run).get("size", [0.1, 0.1, 0.1])
	return at * Vector3(0, float(size[1]) / 2.0, 0)


func _on_event(sk: Skeleton3D, clip: String, what: String) -> void:
	var p := _player()
	if p == null or sk != p.person or _act.is_empty():
		return
	if what == "grab" and clip.begins_with("take_") and _act.step == "take" and _act.node == null:
		var got: Dictionary = shop.take(_act.run)
		if got.is_empty(): # житель успел раньше
			_cancel()
			return
		var node := MeshInstance3D.new()
		node.mesh = shop.mesh(got.id)
		add_child(node)
		node.global_transform = got.from
		node.reset_physics_interpolation()
		_act.id = got.id
		_act.node = node
		_clips().hold(sk, node)
		mine.sound("take_%d" % randi_range(1, 3))
	elif what == "drop" and _act.step == "drop":
		_put_in()


func _on_ended(sk: Skeleton3D, clip: String) -> void:
	var p := _player()
	if p == null or sk != p.person or _act.is_empty():
		return
	if _act.step == "take" and clip.begins_with("take_"):
		if _busy() or not is_instance_valid(_act.node) or not is_instance_valid(mine):
			_cancel()
		elif mine.kind == "hands":
			_put_in()
		else:
			_act.step = "drop"
			_clips().play(sk, "to_cart" if mine.kind == "cart" else "to_basket", TAKE_SPEED)
	elif _act.step == "drop": # сорвали раньше, чем вещь упала
		_cancel()


## вещь уже в тележке. Нажали E ещё раз: сразу следующая
func _put_in() -> void:
	var p := _player()
	_clips().let_go(p.person)
	var node: Node3D = _act.node
	var from: Transform3D = node.global_transform if is_instance_valid(node) else p.global_transform
	if is_instance_valid(node):
		node.queue_free()
	if is_instance_valid(mine):
		mine.add(_act.id, _act.run, from)
	else:
		shop.put_back(_act.run)
	_act = {}
	var more := _next
	_next = -1
	_hands()
	if more >= 0 and shop.left(more) > 0:
		take(more)


## прервали: вещь возвращается на полку
func _cancel() -> void:
	if _act.is_empty():
		return
	var p := _player()
	var clips := _clips()
	clips.let_go(p.person)
	if is_instance_valid(_act.node):
		_act.node.queue_free()
		shop.put_back(_act.run)
	_act = {}
	_next = -1
	if clips.playing(p.person) != "":
		clips.stop(p.person)
	if is_instance_valid(mine) and mine.kind == "hands" and mine.items.is_empty():
		_empty_hands()


## второе действие (F или кнопка на экране): вернуть такую же вещь, а если нечего: отпустить тележку
func second() -> void:
	if not is_instance_valid(mine) or not _act.is_empty() or _busy():
		return
	var i := _same()
	if i < 0:
		if mine.kind != "hands":
			leave()
		return
	var item := mine.take_out(i)
	mine.sound("put")
	shop.put_back(_aim_run(item))
	if mine.kind == "hands" and mine.items.is_empty():
		_empty_hands()
	_hands()


## такая же вещь, как на полке перед глазами: номер в тележке или -1
func _same() -> int:
	return mine.find(shop.data.runs[_aim].p) if is_instance_valid(mine) and _aim >= 0 else -1


## на участок перед глазами, а если он полный, то откуда взяли
func _aim_run(item: Dictionary) -> int:
	var r: Dictionary = shop.data.runs[_aim]
	return _aim if shop.left(_aim) < int(r.n) * int(r.hi) * int(r.deep) or item.run < 0 else item.run


## поза рук, когда ничего другого не играет
func _hands() -> void:
	var p := _player()
	var clips := _clips()
	if not is_instance_valid(mine) or not _act.is_empty():
		return
	var want: String = {cart = "push_cart", basket = "carry_basket", hands = "hold_two" if mine.items.size() > 1 else "hold_one"}[mine.kind]
	var now := clips.playing(p.person)
	if now == "" or (now.begins_with("hold_") and now != want):
		clips.play(p.person, want)


# ===== шаг физики =====

func _physics_process(dt: float) -> void:
	_clock += dt
	var p := _player()
	if p == null or shop == null or _clips() == null:
		return
	if is_instance_valid(mine) or not _act.is_empty():
		if _busy() or _armed():
			_cancel()
			leave()
	_keep_basket(p)
	if shop.built():
		_run_ahead() # и для «вернуть»
	else:
		_aim = -1
	if not _act.is_empty():
		_reach_step(p, dt)
	if is_instance_valid(mine):
		if mine.kind == "hands" and mine.items.is_empty() and _act.is_empty(): # всё забрала касса
			_empty_hands()
	if is_instance_valid(mine):
		_hands()
		if mine.kind == "cart":
			_push(p, dt)
		else:
			mine.follow(p.person)
		if (_same() >= 0 or mine.kind != "hands") and Keys.take("passenger"):
			second()
	_was = p.global_position
	_show_ui()


## корзинку на улицу не вынести: остаётся у выхода, пустая встаёт в стопку
func _keep_basket(p: Node) -> void:
	if not is_instance_valid(mine) or mine.kind != "basket":
		_inside = Vector3.INF
		return
	if shop.inside(p.global_position):
		_inside = p.global_position
	elif _inside != Vector3.INF and _act.is_empty():
		var c := mine
		if c.items.is_empty():
			restore_mine()
		else:
			leave()
			c.global_position = _inside
		var hud: Node = game.sys("hud")
		if hud:
			hud.toast(ShopWords.t("basket_stays"))


## герой стоит, доворачивается к вещи и подходит на длину руки. Пошёл сам: всё отменяется
func _reach_step(p: Node, dt: float) -> void:
	var walk := Input.get_vector("move_left", "move_right", "move_forward", "move_back").length() > 0.3
	if not walk:
		_act.still = true
	elif p.active and (_act.still or _clock - _act.since > 0.35): # на бегу нажал E и ещё держит ход: не отмена
		_cancel()
		return
	var goal: Vector3 = _middle(_act.run)
	var push := Vector3.ZERO
	if _act.step == "drop" and mine.kind == "cart":
		goal = mine.global_position
		push = ((_act.home as Vector3) - p.global_position) * 6.0 # обратно к ручке
		push = Vector3(push.x, 0, push.z).limit_length(1.5)
	elif _act.node == null:
		var to := Vector3(goal.x - p.global_position.x, 0, goal.z - p.global_position.z)
		push = to.normalized() * clampf((to.length() - REACH) * 8.0, -1.5, 1.5)
	p.velocity.x = push.x
	p.velocity.z = push.z
	var yaw := atan2(-(goal.x - p.global_position.x), -(goal.z - p.global_position.z))
	p.yaw = lerp_angle(p.yaw, yaw, 1.0 - exp(-16.0 * dt))
	p.rotation = Vector3(0, p.yaw, 0)


## тележка перед героем: сквозь полки не идёт, назад её тянут, людей отодвигает
func _push(p: Node, dt: float) -> void:
	var clips := _clips()
	if not _act.is_empty() or clips.playing(p.person) != "push_cart": # берёт с полки или платит: тележка стоит
		_ease = 0.0
		_from = mine.global_transform
		return
	var flat := Vector3(p.velocity.x, 0, p.velocity.z)
	var want := _yaw
	if flat.length() > 0.3:
		var to := atan2(-flat.x, -flat.z)
		want = to if absf(angle_difference(_yaw, to)) < BACK else to + PI
	var left := angle_difference(_yaw, want)
	var turned := wrapf(_yaw + clampf(left * (1.0 - exp(-TURN_SOFT * dt)), -TURN * dt, TURN * dt), -PI, PI)
	var now: Vector3 = p.global_position
	var edge := false
	if _was.distance_to(now) < 1.0 and _fits(_was, _yaw) and _allowed(_was, _yaw):
		var found := false
		for at: Vector3 in _ways(_was, now):
			if at != now and p.test_move(Transform3D(Basis.IDENTITY, _was), at - _was):
				continue
			for yaw: float in [turned, _yaw, _straight(dt)]:
				if not _allowed(at, yaw):
					edge = true
				elif _fits(at, yaw):
					now = at
					_yaw = yaw
					found = true
					break
			if found:
				break
		edge = edge and not found
		if not found:
			now = Vector3(_was.x, now.y, _was.z)
		if now != p.global_position:
			p.velocity.x = (now.x - _was.x) / dt
			p.velocity.z = (now.z - _was.z) / dt
			p.global_position = now
	else: # задели нас или унесли: из тесноты выпускаем в любую сторону
		_yaw = turned
	_edge = _edge + dt if edge and Input.get_vector("move_left", "move_right", "move_forward", "move_back").length() > 0.3 else 0.0
	var top := RUN if Input.is_action_pressed("sprint") else WALK
	var v := Vector2(p.velocity.x, p.velocity.z).limit_length(top)
	p.velocity.x = v.x
	p.velocity.z = v.y
	p.yaw = _yaw
	p.rotation = Vector3(0, _yaw, 0)
	mine.drive(now, _yaw, dt)
	if _ease < 1.0: # только что взялся: тележка подъезжает к рукам
		_ease = minf(1.0, _ease + dt / 0.3)
		mine.global_transform = _from.interpolate_with(mine.global_transform, smoothstep(0.0, 1.0, _ease))
	_shove(dt)
	if _edge > EDGE: # игрока не держим: дальше идёт без тележки
		var hud: Node = game.sys("hud")
		if hud:
			hud.toast(ShopWords.t("cart_edge"))
		leave()


## куда можно шагнуть с тележкой: прямо, вдоль стены (по осям магазина), чуть вбок, на месте
func _ways(was: Vector3, now: Vector3) -> Array:
	var step := Vector3(now.x - was.x, 0, now.z - was.z)
	if step.length() < 0.0005:
		return [now]
	var out: Array = [now]
	var lift := Vector3(0, now.y - was.y, 0)
	var axes := Basis(Vector3.UP, shop.yaw(0.0))
	var sides: Array = [axes.x * step.dot(axes.x), axes.z * step.dot(axes.z)]
	if sides[1].length() > sides[0].length():
		sides.reverse()
	for side: Vector3 in sides:
		out.append(was + lift + side)
	var across := Vector3(-step.z, 0, step.x)
	for k: float in [0.6, -0.6]: # узкий проход у кассы: сама находит середину
		out.append(was + lift + step * 0.5 + across * k)
	out.append(was + lift)
	return out


## чуть довернуть вдоль рядов: в узком проходе косая тележка не пройдёт
func _straight(dt: float) -> float:
	var axis: float = shop.yaw(0.0)
	var along := axis + roundf(angle_difference(axis, _yaw) / (PI / 2.0)) * PI / 2.0
	return wrapf(rotate_toward(_yaw, along, TURN * 0.5 * dt), -PI, PI)


## тележка встаёт перед героем и не задевает стены, полки и машины
func _fits(man: Vector3, yaw: float) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = ShopCart.BOX
	q.shape = box
	q.transform = Transform3D(Basis(Vector3.UP, yaw), ShopCart.ahead(man, yaw) + Vector3.UP * ShopCart.BOX_Y)
	q.collision_mask = Layers.SOLID_MASK
	var skip: Array[RID] = [(_player() as CollisionObject3D).get_rid()]
	if is_instance_valid(mine) and mine.body:
		skip.append(mine.body.get_rid())
	q.exclude = skip
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## тележке можно быть в зале и на крыльце
func _allowed(man: Vector3, yaw: float) -> bool:
	var at := ShopCart.ahead(man, yaw)
	return shop.inside(at) or on_porch(shop.data, _local(at))


func _local(at: Vector3) -> Vector3:
	return Basis(Vector3.UP, shop.yaw(0.0)).inverse() * (at - shop.at([0, 0, 0]))


## площадка крыльца: полоса 6,4 × 3,6 м от дверей к улице, до ската
static func on_porch(data: Dictionary, p: Vector3) -> bool:
	var e: Dictionary = data.entrance
	var q := Basis(Vector3.UP, deg_to_rad(e.yaw)).inverse() * Vector3(p.x - e.at[0], 0, p.z - e.at[1])
	return absf(q.x) < 3.2 and q.z > -1.2 and q.z < 2.5


func _shove(dt: float) -> void:
	var people: Node = game.sys("people")
	if people == null:
		return
	var inv := mine.global_transform.affine_inverse()
	for n: Variant in people.near(mine.global_position, 1.1):
		if n.seat >= 0 or n.state in ["Down", "Fall"]:
			continue
		var at: Vector3 = inv * n.pos
		var gap := Vector2(ShopCart.BOX.x / 2.0 + 0.27 - absf(at.x), ShopCart.BOX.z / 2.0 + 0.27 - absf(at.z))
		if gap.x <= 0.0 or gap.y <= 0.0:
			continue
		var side := signf(at.x) if absf(at.x) > 0.02 else 1.0
		people._shift(n, mine.global_basis.x * side * minf(gap.x, 2.0 * dt))
		if _clock - _excused > EXCUSE and shop.get("talk"):
			_excused = _clock
			shop.talk.say(n.id, "s_excuse")


# ===== экран =====

func _make_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 7
	add_child(_ui)
	_panel = PanelContainer.new()
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.055, 0.063, 0.078, 0.75)
	back.set_corner_radius_all(10)
	back.set_content_margin_all(9)
	_panel.add_theme_stylebox_override("panel", back)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_panel)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(box)
	_text = Label.new()
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_text)
	_button = Button.new()
	_button.focus_mode = Control.FOCUS_NONE
	_button.pressed.connect(second)
	box.add_child(_button)
	_panel.visible = false


## «В тележке: 7 · 96 400 сум» и три последние вещи
static func list_text(c: ShopCart, goods: Dictionary) -> String:
	var head := "%s: %d · %s" % [ShopWords.t("in_" + c.kind), c.items.size(), ShopWords.t("sum", [Economy.format_sum(c.total())])]
	var names := PackedStringArray([head])
	for i in range(c.items.size() - 1, maxi(-1, c.items.size() - 4), -1):
		names.append(ShopWords.goods(goods.get(c.items[i].id, {})))
	return "\n".join(names)


func _show_ui() -> void:
	var state: Node = game.sys("state")
	var on: bool = is_instance_valid(mine) and (mine.kind != "hands" or not mine.items.is_empty()) and (state == null or state.playing())
	_panel.visible = on
	if not on:
		return
	var text := list_text(mine, shop.data.goods)
	if _text.text != text:
		_text.text = text
		_panel.reset_size()
	var touch: Node = game.sys("touch")
	var phone: bool = game.quality == "phone" or (touch != null and touch.on)
	var what := ShopWords.t("put_back") if _same() >= 0 else (ShopWords.t(mine.kind + "_leave") if mine.kind != "hands" else "")
	_button.visible = what != ""
	_button.flat = not phone
	_button.text = what if phone else "%s — %s" % [Keys.label("passenger"), what]
	_button.mouse_filter = Control.MOUSE_FILTER_STOP if phone else Control.MOUSE_FILTER_IGNORE
	var screen := get_viewport().get_visible_rect().size
	var k: float = preload("res://scripts/game/touch.gd").dp_scale(screen) if phone else 1.0
	_ui.scale = Vector2(k, k)
	_text.add_theme_font_size_override("font_size", 11 if phone else 16)
	_button.add_theme_font_size_override("font_size", 12 if phone else 15)
	_button.custom_minimum_size.y = 34.0 if phone else 0.0
	var hud: Node = game.sys("hud")
	if phone: # справа от «паузы» и «телефона», выше джойстика
		_panel.position = Vector2(70, maxf(84.0, float(hud.get("_goal_bottom")) + 6.0 if hud else 0.0))
	else:
		_panel.position = Vector2(screen.x - _panel.size.x - 20.0, (float(hud.status_bottom) if hud else 80.0) + 10.0)

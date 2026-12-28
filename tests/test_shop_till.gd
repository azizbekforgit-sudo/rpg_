extends RefCounted
## Касса магазина без окна (K3): очередь, лента, счёт, пакет, лоток, охранник.

class Cart extends Node3D:
	var kind := "cart"
	var items: Array = []
	func add(id: String, run: int, _from: Transform3D) -> void:
		items.append({id = id, run = run})
	func pop() -> Dictionary:
		return items.pop_back() if not items.is_empty() else {}


class Store extends Node3D:
	signal hall_built
	signal hall_gone
	var game: Game = null
	var data := {}
	var folk: Node = null
	var back: Array = []
	func mesh(_id: String) -> Mesh:
		return null
	func part(_id: String) -> Mesh:
		return null
	func put_back(run: int) -> void:
		back.append(run)


func _make() -> Array:
	var store := Store.new()
	store.data = JSON.parse_string(FileAccess.get_file_as_string("res://assets/korzinka/shop.json"))
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child(store)
	var till := ShopTill.new()
	till.shop = store
	store.add_child(till)
	till.set_physics_process(false)
	await tree.process_frame # до первого кадра _ready не зовётся
	return [store, till]


func _who(store: Store, id: int, ids: Array, money := 100000000) -> Dictionary:
	var cart := Cart.new()
	store.add_child(cart)
	for i in ids.size():
		cart.items.append({id = ids[i], run = i})
	return {kind = "npc", id = id, cart = cart, money = money, pos = Vector3.ZERO}


## вещи на ленте не заходят друг в друга
func _apart(till: ShopTill) -> bool:
	for lane: Dictionary in till.lanes.values():
		for i in range(1, lane.belt.size()):
			if lane.belt[i - 1].z - lane.belt[i - 1].half < lane.belt[i].z + lane.belt[i].half - 0.0001:
				return false
	return true


func test_queue_of_five(t) -> void:
	var made: Array = await _make()
	var store: Store = made[0]
	var till: ShopTill = made[1]
	var goods: Array = store.data.goods.keys()
	var people: Array = []
	var seen := {}
	till.step.connect(func(who: Dictionary, what: String) -> void: seen.get_or_add(who.id, []).append(what))
	for i in 5:
		var who := _who(store, i + 1, range(3 + i * 4).map(func(k: int) -> String: return goods[(k * 7 + i) % goods.size()]))
		who.lane = 1
		people.append(who)
		t.ok(till.join(who) == i, "номер в очереди %d" % i)
	t.ok(till.join(people[0]) == 0, "второй раз в очередь не встаёт")
	var apart := true
	var time := 0.0
	while time < 400.0 and till.lanes.values().any(func(l: Dictionary) -> bool: return not l.line.is_empty()):
		for who: Dictionary in people:
			who.pos = till.spot(who)
		till.tick(0.05)
		apart = apart and _apart(till)
		time += 0.05
	t.ok(time < 400.0, "очередь из пяти прошла, %d с" % time)
	t.ok(apart, "вещи на ленте не пересекаются")
	t.ok(till.lanes[3].open or till.lanes[5].open, "длинная очередь: открылась ещё касса")
	for who: Dictionary in people:
		t.ok(seen.get(who.id, []) == ["unload", "scan", "pay", "pack", "done"], "порядок у %d: %s" % [who.id, seen.get(who.id)])
	t.ok(store.back.is_empty(), "ничего не вернули на полки")
	store.free()


func test_bill_and_poor(t) -> void:
	var made: Array = await _make()
	var store: Store = made[0]
	var till: ShopTill = made[1]
	var list := ["non", "sut", "olma", "kofe"]
	var sum := 0
	for id: String in list:
		sum += int(store.data.goods[id].price)
	var who := _who(store, 1, list, sum - 1)
	var said: Array = []
	var bill := [0]
	till.step.connect(func(w: Dictionary, what: String) -> void:
		said.append(what)
		if what == "pay":
			bill[0] = till.bill(w).total)
	till.join(who)
	for i in 2400:
		if "done" in said:
			break
		who.pos = till.spot(who)
		till.tick(0.05)
	t.ok(bill[0] == sum, "счёт %d вместо %d" % [bill[0], sum])
	t.ok("poor" in said and said[-1] == "done", "не хватило: убрал вещь и ушёл с остальным: %s" % [said])
	t.ok(store.back.size() == 1, "на полку вернулась одна вещь")
	# ушёл посередине: всё неоплаченное на полки
	var other := _who(store, 2, ["non", "non", "sut", "suv", "suv"])
	store.back = []
	till.join(other)
	for i in 70:
		other.pos = till.spot(other)
		till.tick(0.05)
	till.leave(other)
	t.ok(store.back.size() + other.cart.items.size() == 5, "ушёл: вещи не пропали, %d и %d" % [store.back.size(), other.cart.items.size()])
	# игрок: выложенное на ленту считается неоплаченным до самой оплаты
	var hero := _who(store, -1, ["non", "sut", "suv"])
	hero.kind = "player"
	till.join(hero)
	for i in 100:
		hero.pos = till.spot(hero)
		till.tick(0.05)
	t.ok(till.hero_owes() + hero.cart.items.size() == 3, "неоплаченное сосчитано: %d и %d" % [till.hero_owes(), hero.cart.items.size()])
	till.leave(hero)
	t.ok(till.hero_owes() == 0, "ушёл: на кассе ничего")
	t.ok(till.lanes.values().all(func(l: Dictionary) -> bool: return l.belt.is_empty() and l.line.is_empty() and l.scan.is_empty()), "касса свободна")
	store.free()


func test_tray(t) -> void:
	var goods: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/korzinka/shop.json")).goods
	var tops: Array = []
	var ids := goods.keys()
	for i in 40:
		var s: Array = goods[ids[(i * 11) % ids.size()]].size
		ShopTill.pile(tops, Vector2(s[2], s[0]) / 2.0, s[1])
	var ok := true
	for i in tops.size():
		var a: Dictionary = tops[i]
		ok = ok and a.at.z + a.half.y <= ShopTill.TRAY.far + 0.001 and absf(a.at.x) + a.half.x <= ShopTill.TRAY.x + 0.04
		for k in i:
			var b: Dictionary = tops[k]
			if absf(a.at.x - b.at.x) < a.half.x + b.half.x - 0.001 and absf(a.at.z - b.at.z) < a.half.y + b.half.y - 0.001:
				ok = ok and a.at.y >= b.at.y + b.tall - 0.001
	t.ok(ok, "сорок вещей в лотке не пересекаются")


func test_bag_and_guard(t) -> void:
	var goods: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/korzinka/shop.json")).goods
	var got := ShopBag.clean({hand = ["non", "нет такого", 5, "somsa"], car = "x"}, goods)
	t.ok(got.hand == ["non", "somsa"] and got.car == [], "битый пакет в сохранении чистится")
	var food := ShopBag.foods(["non", "poroshok", "somsa", "non"], goods)
	t.ok(food.size() == 2 and food[0][0] == "somsa" and food[1][1] == 2, "еда: сытная первой, порошок не еда")
	t.ok(ShopGuard.past(Vector3(-16, 0.45, 15.9)) and ShopGuard.past(Vector3(-7.3, 0.45, 13.0)), "за кассами")
	t.ok(not ShopGuard.past(Vector3(-7.34, 0.45, 11.6)) and not ShopGuard.past(Vector3(-13.6, 0.45, 4.9)), "у кассы и в зале ещё можно")


func test_card(t) -> void:
	var economy: Node = load("res://scripts/game/economy.gd").new()
	economy._own.bank = 5000
	t.ok(not economy.spend_card(5001, "shop") and economy.bank == 5000, "на карте не хватает")
	t.ok(economy.spend_card(5000, "shop") and economy.bank == 0 and economy.money == 100000, "карта берёт из банка, наличные целы")
	economy.free()


# ---------- с подставной игрой: оплата, самообслуживание, пакет, охранник ----------

class Man extends Node3D:
	var hp := 50.0
	var yaw := 0.0
	var velocity := Vector3.ZERO
	var person: Skeleton3D = null
	func seated() -> bool:
		return false
	func heal(n: float) -> void:
		hp = minf(FightModel.HP, hp + n)


class Board extends Node:
	var list: Array = []
	var call := Callable()
	var line := ""
	func choose(_owner: Object, _head: String, rows: Array, back: Callable) -> void:
		list = rows
		call = back
	func choose_off(_owner: Object) -> void:
		list = []
	func toast(_text: String, _sec := 2.0) -> void:
		pass
	func info(text: String) -> void:
		line = text


class Law extends Node:
	const POINTS := {"theft": 20}
	var stars := 0
	var said: Array = []
	var _rec := {points = 0, story = {}}
	func report(name_: String, _pos: Variant = null, _id := "") -> bool:
		said.append(name_)
		stars = 1
		_rec.points = 20
		return true
	func clear() -> void:
		stars = 0
		_rec.points = 0


class Boss extends Node:
	var cart: Node3D = null


class Full extends Store:
	var hero := Boss.new()
	func inside(pos: Vector3) -> bool:
		var p: Vector3 = transform_of().affine_inverse() * pos
		return p.z < 17.0 and p.z > -17.0
	func transform_of() -> Transform3D:
		return Transform3D(Basis(Vector3.UP, deg_to_rad(data.place.yaw)), Vector3(data.place.x, 0, data.place.z))


func _town() -> Dictionary:
	var tree := Engine.get_main_loop() as SceneTree
	var game := Game.new()
	game.testing = true
	game.is_ready = true
	var man := Man.new()
	man.person = Skeleton3D.new()
	man.person.add_bone("RightWrist")
	man.add_child(man.person)
	var store := Full.new()
	store.game = game
	store.data = JSON.parse_string(FileAccess.get_file_as_string("res://assets/korzinka/shop.json"))
	var out := {game = game, player = man, hud = Board.new(), wanted = Law.new(), economy = load("res://scripts/game/economy.gd").new(), store = store}
	for n: String in ["player", "hud", "wanted", "economy"]:
		game._systems[n] = out[n]
	tree.root.add_child(man)
	tree.root.add_child(store)
	store.add_child(store.hero)
	var till := ShopTill.new()
	till.shop = store
	till.game = game
	store.add_child(till)
	await tree.process_frame
	out.till = till
	for node: Node in [till, till.pay, till.bag, till.guard]: # время двигает сама проверка
		node.set_process(false)
		node.set_physics_process(false)
	return out


func _end_town(w: Dictionary) -> void:
	w.store.free()
	for n: String in ["player", "hud", "wanted", "economy", "game"]:
		w[n].free()


func _cart(w: Dictionary, ids: Array) -> Node3D:
	var cart := Cart.new()
	w.store.add_child(cart)
	for i in ids.size():
		cart.items.append({id = ids[i], run = i})
	w.store.hero.cart = cart
	return cart


func _run(w: Dictionary, sec: float, follow := true) -> void:
	for i in int(sec / 0.05):
		if follow and not w.till.hero_bill().is_empty():
			w.player.global_position = w.till.spot({kind = "player"})
		w.till.tick(0.05)
		w.till.pay._process(0.05)
		w.till.bag._process(0.05)
		w.till.guard._physics_process(0.05)


func test_hero_buys(t) -> void:
	var w: Dictionary = await _town()
	var goods: Dictionary = w.store.data.goods
	var cart := _cart(w, ["somsa", "non", "sut"])
	w.player.global_position = w.till._world(w.till.lanes[2].d.unload)
	var ask: Dictionary = w.till.ask(w.player.global_position)
	t.ok(not ask.is_empty() and not ask.get("wait", false), "у кассы есть подсказка")
	if ask.is_empty():
		_end_town(w)
		return
	cart.global_position = w.player.global_position
	ask.call.call()
	_run(w, 14.0)
	t.ok(w.hud.list.size() == 4, "окно оплаты: %s" % [w.hud.list])
	w.till.pay.pick(2) # убрать последнюю
	var rec: Dictionary = w.till.hero_bill()
	t.ok(rec.items.size() == 2 and w.store.back.size() == 1, "последняя вещь убрана")
	var sum: int = rec.total
	var ids: Array = rec.items.map(func(it: Dictionary) -> String: return it.id)
	t.ok(sum == ids.reduce(func(a: int, id: String) -> int: return a + int(goods[id].price), 0), "сумма сходится: %d" % sum)
	w.economy._own.bank = sum - 1
	w.till.pay.pick(0)
	_run(w, 0.2)
	t.ok(w.economy.bank == sum - 1 and w.till.hero_bill().stage == "pay", "на карте мало: не списано")
	var had: int = w.economy.money
	w.till.pay.pick(1)
	_run(w, 6.0)
	t.ok(w.economy.money == had - sum, "наличными списано ровно %d, а не %d" % [sum, had - w.economy.money])
	ask = w.till.ask(w.player.global_position)
	t.ok(ask.get("text") == ShopWords.t("bag_take"), "можно взять пакет")
	w.till.take_bag()
	t.ok(w.till.bag.items() == ids and w.till.hero_bill().is_empty(), "в пакете купленное: %s" % [w.till.bag.items()])
	# еда
	var hp: float = w.player.hp
	var food: Array = ShopBag.foods(ids, goods)
	t.ok(not food.is_empty() and w.till.bag.eat(food[0][0]) and w.player.hp > hp and w.till.bag.items().size() == 1, "съел: здоровье выросло, вещь ушла")
	_run(w, 2.0)
	w.till.bag.move("hand", "car")
	t.ok(w.till.bag.items().is_empty() and w.till.bag._data().car.size() == 1, "пакет в машине")
	w.till.bag.move("car", "hand")
	t.ok(w.till.bag.items().size() == 1, "и обратно")
	_end_town(w)


func test_self_checkout(t) -> void:
	var w: Dictionary = await _town()
	_cart(w, ["non", "sut", "suv", "kofe"])
	w.player.global_position = w.till._world(w.store.data.selfpay[0].stand)
	var ask: Dictionary = w.till.pay.ask(w.player.global_position)
	t.ok(not ask.is_empty(), "самообслуживание: есть подсказка")
	if not ask.is_empty():
		ask.call.call()
		_run(w, 6.0)
		t.ok(w.till.pay.unpaid() == 4 and w.hud.list.size() == 4, "четыре вещи пробиты, окно оплаты открыто: %d" % w.till.pay.unpaid())
		w.economy._own.bank = 10000000
		w.till.pay.pick(0)
		_run(w, 2.0)
		t.ok(w.till.bag.items().size() == 4 and w.till.pay.unpaid() == 0 and w.economy.bank < 10000000, "оплачено картой, пакет в руке")
	_end_town(w)


func test_theft(t) -> void:
	var w: Dictionary = await _town()
	var cart := _cart(w, ["non", "sut"])
	var go := func(x: float, z: float) -> void:
		w.player.global_position = w.till._world([x, z])
		cart.global_position = w.player.global_position
	go.call(-14.0, 14.0)
	_run(w, 3.0, false)
	t.ok(w.hud.line != "" and w.wanted.said.is_empty(), "за кассой: отсчёт идёт, полиции ещё нет")
	go.call(-7.0, 6.0)
	_run(w, 1.0, false)
	t.ok(w.hud.line == "" and w.wanted.said.is_empty(), "вернулся: отсчёт снят")
	go.call(-14.0, 14.0)
	_run(w, 1.0, false)
	go.call(-20.0, 20.0)
	_run(w, 1.0, false)
	t.ok(w.wanted.said == ["theft"], "вышел на улицу: одна кража, %s" % [w.wanted.said])
	go.call(-14.0, 14.0)
	_run(w, 8.0, false)
	t.ok(w.wanted.said.size() == 1 and w.wanted.stars == 1, "вернулся с тем же товаром: второй раз не сообщают")
	var ask: Dictionary = w.till.guard.ask(w.player.global_position)
	t.ok(not ask.is_empty(), "можно отдать товар")
	w.till.guard.give()
	_run(w, 0.5, false)
	t.ok(w.wanted.stars == 0 and w.store.back.size() == 2, "отдал: простили, товар на полках")
	_end_town(w)

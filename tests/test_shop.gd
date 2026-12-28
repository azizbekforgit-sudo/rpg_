extends RefCounted
## Магазин целиком (K4): товары, пути, покупка героя, житель со списком, очередь. Настоящие жители, мозг и касса, без окна.
## Время идёт шагами по 0,05 с, а не по часам: так тест короткий.

const DT := 0.05

var _since := 0
var _steps := 0


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _world() -> Game:
	_since = Time.get_ticks_msec()
	await _tree().process_frame
	Game.testing = true
	var game := Game.new()
	var root := Node3D.new()
	root.process_mode = Node.PROCESS_MODE_DISABLED # шаги делает _run
	_tree().root.add_child(root)
	game.set_meta("root", root)
	for n: String in ["people", "brain"]:
		var node: Node = load(Game.SYSTEMS[n]).new()
		node.game = game
		game._systems[n] = node
	var shop := Shop.new()
	shop.game = game
	game._systems.shop = shop
	for n: String in ["people", "brain", "shop"]:
		root.add_child(game._systems[n])
	game.is_ready = true
	game._systems.brain.setup(game._systems.people)
	shop.start()
	shop.hero._build()
	var folk: ShopFolk = shop.folk
	folk._on = true
	return game


func _close(game: Game) -> void:
	print("  шагов по 0,05 с: ", _steps, ", мс: ", Time.get_ticks_msec() - _since)
	_steps = 0
	game.get_meta("root").free()
	game.free()


func _staff(folk: ShopFolk) -> void:
	for row: Dictionary in folk.shop.data.staff:
		var w := ShopStaff.new()
		w.setup(folk, row)
		folk.staff.append(w)
		w.spawn()


func _step(game: Game) -> void:
	_steps += 1
	game._systems.people.step(DT, [])
	var folk: ShopFolk = game._systems.shop.folk
	folk._next_at = INF # новых с улицы не зовём
	folk._physics_process(DT)
	folk.till().tick(DT)


func test_goods(t: Object) -> void:
	var shop := Shop.new()
	var bad := []
	for r: Dictionary in shop.data.runs:
		if not shop.data.goods.has(r.p):
			bad.append(r.p)
	t.ok(bad.is_empty(), "участки без товара: %s" % [bad])
	for kind: String in ShopBuyer.KINDS:
		for g: String in ShopBuyer.KINDS[kind].must + ShopBuyer.KINDS[kind].list:
			t.ok(shop.data.goods.has(g), "%s хочет %s, такого нет" % [kind, g])
	for run in range(0, shop.data.runs.size(), 37):
		var full := shop.full(run)
		var got := 0
		while not shop.take(run).is_empty():
			got += 1
		t.ok(got == full and shop.left(run) == 0, "участок %d: взяли %d из %d" % [run, got, full])
		for i in full + 2: # лишнее не прибавляется
			shop.put_back(run)
		t.ok(shop.left(run) == full, "участок %d: вернули всё" % run)
	shop.stock.free()
	shop.free()


## по проходам от улицы до каждой полки, до каждой кассы и обратно, и ни разу сквозь мебель
func test_ways(t: Object) -> void:
	var shop := Shop.new()
	var folk := ShopFolk.new()
	folk.shop = shop
	folk.read_shop()
	t.ok(shop.data.runs.size() - folk._lanes.size() <= 3, "полок без прохода: %d" % (shop.data.runs.size() - folk._lanes.size()))
	var goals := {}
	for r: int in folk._lanes:
		goals["полка %d" % r] = [folk.lane_point(r), folk.stand(r)]
	for l: Dictionary in shop.data.lanes:
		goals["касса %d" % l.id] = [shop.at(l.unload), shop.at(l.unload)]
	var bad := []
	for what: String in goals:
		var lane: Vector3 = goals[what][0]
		if not _clear(shop, shop.path(folk.street(), lane)) or not _clear(shop, [lane, goals[what][1]]) or not _clear(shop, shop.path(lane, folk.street())):
			bad.append(what)
	t.ok(bad.is_empty(), "путь сквозь мебель (%d): %s" % [bad.size(), bad.slice(0, 8)])
	folk.free()
	shop.stock.free()
	shop.free()


func _clear(shop: Shop, way: Array) -> bool:
	var back := shop.xf.affine_inverse()
	for i in range(1, way.size()):
		var a: Vector3 = back * way[i - 1]
		var b: Vector3 = back * way[i]
		if a.distance_to(b) > 0.05 and not shop._clear(Vector2(a.x, a.z), Vector2(b.x, b.z)):
			return false
	return not way.is_empty()


class Purse extends Node:
	var cash := 1000000
	func spend(n: int, _why: String) -> bool:
		cash -= n
		return true


class Hero extends Node3D:
	var hp := 100.0
	var person: Skeleton3D = null
	var velocity := Vector3.ZERO
	var yaw := 0.0
	func seated() -> bool:
		return false


## герой у кассы: списано ровно столько, сколько в тележке
func test_hero_pays(t: Object) -> void:
	var game: Game = await _world()
	var shop: Shop = game._systems.shop
	var root: Node = game.get_meta("root")
	var hero := Hero.new()
	var purse := Purse.new()
	root.add_child(hero)
	root.add_child(purse)
	game._systems.player = hero
	game._systems.economy = purse
	_staff(shop.folk)
	var till: ShopTill = shop.till
	var window := till.pay
	till.pay = null # без окна: касса сама берёт деньги у economy
	var cart := ShopCart.new()
	shop.add_child(cart)
	for run: int in [0, 200, 500, 800]:
		var got := shop.take(run)
		cart.add(got.id, run, got.from)
	var total := cart.total()
	var who := {kind = "player", cart = cart}
	t.ok(till.join(who) >= 0, "встал в очередь")
	for i in 2400:
		hero.global_position = till.spot(who)
		_step(game)
		if till.bill(who).get("stage", "") == "pack":
			break
	t.ok(1000000 - purse.cash == total and total > 0, "списано %d, в тележке было %d" % [1000000 - purse.cash, total])
	till.pay = window
	_close(game)


## житель приходит с улицы, берёт по списку, платит и уходит на улицу
func test_buyer(t: Object) -> void:
	seed(11)
	var game: Game = await _world()
	var folk: ShopFolk = game._systems.shop.folk
	var shop: Shop = game._systems.shop
	_staff(folk)
	for kind: String in ShopBuyer.KINDS:
		var before := _count(shop)
		var id := folk._spawn(kind, folk.street())
		var b := folk._start(id, kind)
		b._poor = false
		var steps := {}
		var most := 0
		var time := 0.0
		while folk.buyers.has(b) and time < 900.0:
			_step(game)
			time += DT
			steps[b.job] = true
			steps[b.stage] = true
			if _steps % 40 == 0:
				most = maxi(most, before - _count(shop))
		t.ok(steps.has("done") and b.bought, "%s: дошёл до done за %d с: %s, стоит на %s" % [kind, time, steps.keys(), b.job])
		t.ok(not folk.buyers.has(b), "%s: вышел на улицу" % kind)
		t.ok(most > 0, "%s: полки убыли на %d" % [kind, most])
		t.ok(not folk.brain.is_directed(folk.people.get_npc(id)), "%s: снова прохожий" % kind)
		folk.people.despawn(id)
	_close(game)


func _count(shop: Shop) -> int:
	var out := 0
	for i in shop.data.runs.size():
		out += shop.left(i)
	return out


## пятеро в одну кассу: проходят все, никто ни в ком не стоит
func test_queue(t: Object) -> void:
	seed(5)
	var game: Game = await _world()
	var folk: ShopFolk = game._systems.shop.folk
	_staff(folk)
	var five := []
	for i in 5:
		var id := folk._spawn("student", folk.lane_point(folk._lanes.keys()[i * 60]))
		var b := folk._start(id, "student")
		b._poor = i == 2
		b.halt()
		b.cart = folk.lend("basket")
		b.pushing = true
		for run in 2:
			var got: Dictionary = folk.shop.take(run * 10 + i)
			b.cart.add(got.id, got.run, got.from)
		b.list = []
		b._begin("next")
		five.append(b)
	var time := 0.0
	while not folk.buyers.is_empty() and time < 600.0:
		_step(game)
		time += DT
	t.ok(folk.buyers.is_empty(), "за %d с ушли все, осталось: %s" % [time, folk.buyers.map(func(b: ShopBuyer) -> String: return b.job + "/" + b.stage)])
	t.ok(five.all(func(b: ShopBuyer) -> bool: return b.stage == "done"), "каждого обслужили")
	_close(game)


## выстрел: бросают тележки и выходят, вещи не пропадают
func test_scare(t: Object) -> void:
	seed(3)
	var game: Game = await _world()
	var folk: ShopFolk = game._systems.shop.folk
	var full := _count(folk.shop)
	var b := folk._start(folk._spawn("mom", folk.street()), "mom")
	for i in 1600:
		_step(game)
		if b.cart and b.cart.items.size() >= 2:
			break
	t.ok(b.cart != null and b.cart.items.size() >= 2, "успела набрать, шаг " + b.job)
	folk.brain.force(folk.people.get_npc(b.id), "Flee", {pos = folk.people.get_npc(b.id).pos})
	for i in 2400:
		_step(game)
		if folk.buyers.is_empty():
			break
	t.ok(folk.buyers.is_empty() and b.cart == null, "выбежала: %s" % b.job)
	t.ok(folk._litter.size() == 1, "тележка осталась в зале")
	for i in 5000: # никто не смотрит: её уберут, вещи вернутся
		_step(game)
		if folk._litter.is_empty():
			break
	t.ok(folk._litter.is_empty() and _count(folk.shop) == full, "вещей на полках %d из %d" % [_count(folk.shop), full])
	_close(game)


## то же с телами на экране: вещь в ладони, тележка у рук, коробка у работника, после ухода ничего лишнего
func test_bodies(t: Object) -> void:
	seed(7)
	var game: Game = await _world()
	var shop: Shop = game._systems.shop
	var folk: ShopFolk = shop.folk
	var hero := Hero.new()
	game.get_meta("root").add_child(hero)
	hero.global_position = shop.at([0.0, 4.0])
	var camera := Camera3D.new() # без камеры жителей не рисуют
	hero.add_child(camera)
	camera.position.y = 2.0
	camera.make_current()
	game._systems.player = hero
	shop.talk.game = game
	_staff(folk)
	var b := folk._start(folk._spawn("dad", folk.street()), "dad")
	b._poor = false
	var held := false
	var far := 0.0
	var box := false
	var bag := false
	var poses := {}
	var kids := 0
	for i in 8000:
		_step(game)
		folk.people.view._process(DT)
		shop.clips._process(DT)
		folk._process(DT)
		shop.talk._physics_process(DT)
		var sk := b.skeleton()
		if sk:
			poses[shop.clips.playing(sk)] = true
			held = held or shop.clips.held(sk) != null
			bag = bag or shop.till._bags.has(b.id)
			if is_instance_valid(b.cart) and b.pushing and b.job == "lane" and b.walk_t > 1.0:
				far = maxf(far, ShopWalker.flat(b.cart.global_position, folk.people.view.shown(b.id).root.global_position))
		for w: ShopStaff in folk.staff:
			box = box or w.role == "stocker" and is_instance_valid(w._box) and w._box.visible
		if folk.buyers.is_empty():
			break
	t.ok(folk.buyers.is_empty() and b.bought, "купил и ушёл: %s" % b.job)
	t.ok(held, "вещь была в руке")
	t.ok(bag, "пакет в руке")
	t.ok(box, "у работника коробка")
	t.ok(far > 0.9 and far < 1.3, "тележка у рук: до %.2f м" % far)
	for p: String in ["push_cart", "to_cart", "put_belt", "pay_card", "pack_bag", "carry_bag"]:
		t.ok(poses.has(p), "не было движения %s: %s" % [p, poses.keys()])
	for k in folk.get_children():
		if k is ShopCart and not k.is_queued_for_deletion() or k is MeshInstance3D and not k.is_queued_for_deletion() and not k.mesh is BoxMesh:
			kids += 1
	t.ok(kids == 0, "лишнего осталось: %d" % kids)
	_close(game)


func _at_hour(folk: ShopFolk, hour: float) -> void:
	var c := 0.0
	while absf(NpcZones.hour_at(c) - hour) > 0.1 and c < 100000.0:
		c += 1.0
	folk.people._clock = c


## ночью остаётся один охранник, утром все на местах
func test_night(t: Object) -> void:
	var game: Game = await _world()
	var folk: ShopFolk = game._systems.shop.folk
	Game.testing = false
	_at_hour(folk, 3.0)
	_staff(folk)
	t.ok(not folk.open() and folk.crowd() == 0, "ночью закрыто")
	for i in 100:
		_step(game)
	var here := folk.staff.filter(func(w: ShopStaff) -> bool: return w.id > 0).map(func(w: ShopStaff) -> String: return w.role)
	t.ok(here == ["guard"], "ночью внутри: %s" % [here])
	_at_hour(folk, 9.0)
	for i in 100:
		_step(game)
	t.ok(folk.open() and folk.staff.all(func(w: ShopStaff) -> bool: return w.id > 0), "утром все пришли")
	t.ok(folk.cashier(1) > 0 and folk.guard() > 0, "касса 1 и охранник")
	Game.testing = true
	_close(game)


func test_talk(t: Object) -> void:
	var no := {cart = false, items = 0, last = 0, total = 0, stage = "", poor = false, guard = false, taxi = false, bread = false}
	for c: Array in [[{cart = true}, 1], [{cart = true, taxi = true}, 14], [{bread = true}, 2], [{items = 1, last = 93990, total = 93990}, 7],
			[{items = 1, last = 2990, total = 2990}, 6], [{items = 9, last = 20000, total = 410000}, 8], [{stage = "unload"}, 9],
			[{stage = "card"}, 10], [{stage = "pack"}, 11], [{poor = true, stage = "pay"}, 12], [{guard = true}, 13], [{}, 0]]:
		var now := no.duplicate()
		now.merge(c[0], true)
		t.ok(ShopTalk.hero_line(now, no) == c[1], "%s: ждали фразу %d" % [c[0], c[1]])
		t.ok(ShopTalk.hero_line(now, now) == 0, "дважды не говорит: %s" % [c[0]])
	for f: String in ["f1_k_hello_1", "f1_k_total_2", "f1_k_poor_1", "player_h_hero_3", "player_h_hero_12"]:
		t.ok(ResourceLoader.exists("res://assets/sounds/npc2/%s.ogg" % f), "нет записи " + f)
	for why: String in ["k_hello", "k_bag", "k_total", "k_bye", "k_poor", "k_next"]:
		for v: String in ["f1", "f2", "m3"]:
			t.ok(ShopTalk.voice_for(why, v) != "", "%s: нет слов для %s" % [why, v])


func test_crowd(t: Object) -> void:
	for h: Array in [[3.0, 0], [12.0, 10], [18.0, 14], [22.0, 4], [0.7, 0], [0.2, 4]]:
		t.ok(ShopFolk.crowd_at(h[0], 10, false) == h[1], "в %.1f ч ждали %d, вышло %d" % [h[0], h[1], ShopFolk.crowd_at(h[0], 10, false)])
	t.ok(ShopFolk.crowd_at(18.0, 10, true) == 6, "телефон до шести")

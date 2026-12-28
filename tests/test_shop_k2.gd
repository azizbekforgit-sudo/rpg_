extends RefCounted
## Корзинка, задачи 4–6: движения, тележка, взять с полки. Настоящий магазин и физика, без окна.

const DT := 1.0 / 60.0


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _wait(n: int) -> void:
	for i in n:
		await _tree().physics_frame


func _world() -> Game:
	await _tree().process_frame
	# шаг физики тот же 1/60 с, но идут они вчетверо чаще: тест короче, числа те же
	Engine.physics_ticks_per_second = 240
	Engine.time_scale = 4.0
	Game.testing = true
	var game := Game.new()
	var root := Node3D.new()
	_tree().root.add_child(root)
	game.set_meta("root", root)
	for n: String in ["people", "player"]:
		var node: Node = load(Game.SYSTEMS[n]).new()
		node.game = game
		game._systems[n] = node
	game._systems.people.process_mode = Node.PROCESS_MODE_DISABLED
	var shop := Shop.new()
	shop.game = game
	shop.name = "Shop"
	game._systems.shop = shop
	root.add_child(game._systems.people)
	root.add_child(game._systems.player)
	game._focus = game._systems.player
	game.is_ready = true
	root.add_child(shop)
	# только мои дети: без жителей и кассы
	for n: String in ["clips", "hero"]:
		var kid: Node = load(Shop.KIDS[n]).new()
		kid.shop = shop
		if "game" in kid:
			kid.game = game
		shop.set(n, kid)
	shop.add_child(shop.clips)
	_stand(game, [-16.6, 9.4], 180.0)
	shop.add_child(shop.hero)
	for i in 900:
		if shop.built():
			break
		await _tree().process_frame
	return game


func _stand(game: Game, at: Array, deg: float) -> void:
	var shop: Shop = game._systems.shop
	game._systems.player.teleport(shop.at(at) + Vector3.UP * 0.02, shop.yaw(deg))
	game._systems.player._shape.disabled = false


func _close(game: Game) -> void:
	for a: String in ["move_forward", "move_back", "move_left", "move_right"]:
		Input.action_release(a)
	game.get_meta("root").free()
	game.free()
	Engine.physics_ticks_per_second = 60
	Engine.time_scale = 1.0
	Game.testing = false


func test_clips(t: Object) -> void:
	await _tree().process_frame
	var clips := ShopClips.new()
	t.ok(clips.clips.size() >= 17, "движения прочитаны: %d" % clips.clips.size())
	var c: Dictionary = clips.clips.take_mid
	t.ok(ShopClips.events_between(c, 0.4, 0.6) == ["grab"] and ShopClips.events_between(c, 0.5, 0.6).is_empty(), "grab один раз")
	t.ok(ShopClips.events_between(clips.clips.scan, 0.8, 1.0).has("grab"), "событие по кругу")
	var root := Node3D.new()
	_tree().root.add_child(root)
	root.add_child(clips)
	clips.process_mode = Node.PROCESS_MODE_DISABLED
	var sk := PersonMesh.build(133)
	root.add_child(sk)
	var log: Array = []
	clips.event.connect(func(_s: Skeleton3D, n: String, what: String) -> void: log.append(n + ":" + what))
	clips.ended.connect(func(_s: Skeleton3D, n: String) -> void: log.append(n + ":end"))
	# рука доходит до точки на каждой высоте
	for row: Array in [["take_high", Vector3(0.2, 1.35, -0.3)], ["take_mid", Vector3(0.14, 1.05, -0.5)], ["take_low", Vector3(0.14, 0.5, -0.5)]]:
		clips.play(sk, row[0])
		clips.reach(sk, row[1])
		for i in 30: # до 0,5 с: взять
			Pose.apply(sk, "Walk", 0.0, 0.0, 0.0)
			clips._process(DT)
		var hand := sk.global_transform * (sk.get_bone_global_pose(sk.find_bone("RightElbow")) * Vector3(0, -1.05, 0))
		t.near(hand.distance_to(row[1]), 0.0, 0.05, "%s: ладонь у вещи" % row[0])
		for i in 60:
			Pose.apply(sk, "Walk", 0.0, 0.0, 0.0)
			clips._process(DT)
	t.ok(log == ["take_high:grab", "take_high:end", "take_mid:grab", "take_mid:end", "take_low:grab", "take_low:end"], "события: %s" % [log])
	t.ok(clips._on.is_empty(), "после конца поза отпущена")
	t.near(sk.get_bone_pose_position(0).y, sk.get_bone_rest(0).origin.y, 0.001, "таз вернулся")
	clips.play(sk, "push_cart")
	for i in 20:
		Pose.apply(sk, "Walk", 5.0, 1.0, 0.0)
		clips._process(DT)
	var leg := sk.get_bone_pose_rotation(sk.find_bone("LeftHip"))
	Pose.apply(sk, "Walk", 5.0, 1.0, 0.0)
	t.ok(leg.is_equal_approx(sk.get_bone_pose_rotation(sk.find_bone("LeftHip"))), "с тележкой ноги идут сами")
	root.free()


func test_pack(t: Object) -> void:
	await _tree().process_frame
	var shop := Shop.new()
	_tree().root.add_child(shop)
	for kind: String in ["cart", "basket"]:
		var c := ShopCart.new()
		c.kind = kind
		shop.add_child(c)
		t.ok(c.shop == shop and c._look.mesh != null, kind + ": нашла магазин и сетку")
		var ids: Array = shop.data.goods.keys()
		var n := 40 if kind == "cart" else 8
		var sum := 0
		var from := Time.get_ticks_usec()
		for i in n:
			var id: String = ids[(i * 7) % ids.size()]
			sum += int(shop.data.goods[id].price)
			c.add(id, i, Transform3D.IDENTITY)
		print("  раскладка %s: %.2f мс на вещь" % [kind, (Time.get_ticks_usec() - from) / 1000.0 / n])
		t.ok(c.total() == sum and c.items.size() == n, kind + ": сумма")
		var boxes: Array = []
		var top := 0.0
		for s: Dictionary in c._slots:
			var b: AABB = (s.xf as Transform3D) * (s.node.mesh.get_aabb() as AABB)
			var shrunk := b.grow(-0.022)
			for o: AABB in boxes:
				t.ok(not (shrunk.size.x > 0 and shrunk.size.y > 0 and shrunk.size.z > 0 and shrunk.intersects(o)), kind + ": вещи не пересеклись")
			boxes.append(b)
			top = maxf(top, b.end.y)
		t.ok(top < (1.35 if kind == "cart" else 0.6), "%s: груда не выше %.2f" % [kind, top])
		var last: String = c.items[-1].id
		t.ok(c.pop().id == last and c.items.size() == n - 1, kind + ": достали последнюю")
		c.free()
	shop.free()


func test_hero(t: Object) -> void:
	var game := await _world()
	var shop: Shop = game._systems.shop
	var hero: ShopHero = shop.hero
	var p: Node = game._systems.player
	t.ok(shop.built(), "зал собран")
	await _wait(5)
	t.ok(hero._free.cart == 24 and hero._free.basket == 8, "ряды: %s" % hero._free)
	var a: Dictionary = hero.ask(p.global_position)
	t.ok(a.get("text", "") == ShopWords.t("cart_take"), "подсказка у тележек: %s" % a)
	a.call.call()
	await _wait(40)
	t.ok(hero.pushing() != null and hero._free.cart == 23, "взял тележку")
	t.near(hero.mine.global_position.distance_to(p.global_position), ShopCart.GAP, 0.05, "тележка у рук")
	t.ok(hero._fits(p.global_position, hero._yaw), "тележка ничего не задевает")
	var clips: ShopClips = shop.clips
	t.ok(clips.playing(p.person) == "push_cart", "поза push_cart")

	# ряд сладостей: идёт вдоль, полку не проходит
	_stand(game, [-3.2, 3.5], 0.0)
	hero._yaw = p.yaw
	hero._was = p.global_position
	await _wait(3)
	var before: Vector3 = p.global_position
	Input.action_press("move_forward") # камеры нет: вперёд это -Z мира, под углом к ряду
	await _wait(120)
	Input.action_release("move_forward")
	await _wait(20)
	t.ok(p.global_position.distance_to(before) > 2.0, "прошёл вдоль ряда %.2f м" % p.global_position.distance_to(before))
	t.ok(hero.pushing() != null and hero._fits(p.global_position, hero._yaw), "сквозь полку не прошла")

	# взять
	var run := -1
	for i in shop.data.runs.size():
		var r: Dictionary = shop.data.runs[i]
		if r.tier == "mid" and absf(r.stand[0] + 3.2) < 0.7 and absf(r.stand[1]) < 2.0:
			run = i
			break
	var spot: Array = shop.data.runs[run].stand
	_stand(game, spot, 0.0)
	hero._yaw = p.yaw
	hero._was = p.global_position
	await _wait(5)
	var had := shop.left(run)
	var goods_at := hero._middle(run)
	hero.take(run)
	await _wait(19)
	var palm: Vector3 = p.person.global_transform * (p.person.get_bone_global_pose(p.person.find_bone("RightElbow")) * Vector3(0, -1.05, 0))
	t.near(palm.distance_to(goods_at), 0.0, 0.15, "ладонь дошла до товара")
	await _wait(11)
	t.ok(shop.left(run) == had - 1 and clips.held(p.person) != null, "вещь в руке, на полке на одну меньше")
	hero.take(run) # ещё раз во время движения
	await _wait(150)
	t.ok(hero.mine.items.size() == 2 and shop.left(run) == had - 2, "две в тележке: %d, act %s" % [hero.mine.items.size(), hero._act])
	t.ok(hero.mine.total() == 2 * int(shop.data.goods[shop.data.runs[run].p].price), "сумма")
	t.ok(ShopHero.list_text(hero.mine, shop.data.goods).contains("2 · "), "список на экране")
	t.ok(clips.playing(p.person) == "push_cart", "снова держит тележку: " + clips.playing(p.person))
	# прервали
	hero.take(run)
	await _wait(28)
	Input.action_press("move_forward")
	await _wait(3)
	Input.action_release("move_forward")
	t.ok(shop.left(run) == had - 2 and hero.mine.items.size() == 2 and hero._act.is_empty(), "прервал: вещь вернулась")
	await _wait(10)
	# вернуть
	hero._aim = run
	hero.second()
	t.ok(shop.left(run) == had - 1 and hero.mine.items.size() == 1, "вернул одну")
	hero.leave()
	t.ok(hero.pushing() == null and hero.cart != null, "отпустил, стоит рядом")
	var parked := hero.cart
	await _wait(40)
	hero.grab(parked)
	await _wait(30)
	t.ok(hero.pushing() == parked, "взял снова")
	hero.leave()
	hero._parked.clear()
	parked.free()
	await _wait(5)
	# в руках
	for i in 3:
		hero.take(run)
		await _wait(80)
	t.ok(hero.mine != null and hero.mine.kind == "hands" and hero.mine.items.size() == 2, "в руках две, третья не влезла")
	t.ok(shop.left(run) == had - 3, "полка сошлась: %d из %d" % [shop.left(run), had])
	hero._empty_hands()
	await _wait(15)
	t.ok(shop.left(run) == had - 1 and hero.cart == null, "руки пустые")
	_close(game)


func test_porch(t: Object) -> void:
	var game := await _world()
	var shop: Shop = game._systems.shop
	var hero: ShopHero = shop.hero
	var p: Node = game._systems.player
	for n: String in ["door", "porch"]:
		t.ok(shop.inside(shop.at(shop.data.nodes[n])) or ShopHero.on_porch(shop.data, hero._local(shop.at(shop.data.nodes[n]))), n + ": с тележкой можно")
	t.ok(not ShopHero.on_porch(shop.data, hero._local(shop.at(shop.data.nodes.street))), "на улицу нельзя")
	# узкий проход каждой кассы: тележка помещается прямо
	for l: Dictionary in shop.data.lanes:
		for k: String in ["unload", "pay", "pack"]:
			t.ok(hero._fits(shop.at(l[k]), shop.yaw(180.0)), "касса %d %s: тележка влезает" % [l.id, k])
	p.global_position = shop.at([-14.2, 9.9])
	hero.grab_new("basket")
	await _wait(30)
	t.ok(hero.mine != null and hero.mine.kind == "basket" and hero._free.basket == 7, "корзинка на руке")
	t.near(hero.mine.global_position.y - p.global_position.y, 0.4, 0.25, "корзинка висит у ноги")
	var other := hero.lend("cart") # тележка жителя
	shop.add_child(other)
	t.near(other.global_position.distance_to((other.get_meta("row") as Transform3D).origin), 0.0, 0.01, "из ряда, а не из нуля")
	shop.clips.play(p.person, "push_cart")
	other.follow(p.person)
	t.near(other.global_position.distance_to(p.global_position), ShopCart.GAP, 0.05, "follow ставит тележку перед человеком")
	hero.restore(other)
	t.ok(hero._free.cart == 24, "тележка снова в ряду")
	shop.clips.stop(p.person)
	hero.restore_mine()
	await _wait(3)
	t.ok(hero._free.basket == 8 and hero.mine == null, "корзинка вернулась в стопку")
	_close(game)

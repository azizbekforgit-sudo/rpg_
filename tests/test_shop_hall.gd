extends RefCounted
## Магазин без окна (K1): штуки на полках, пути, полка под взглядом, сборка зала. Покупки и жители в test_shop.gd (K4)


func test_stock(t: Object) -> void:
	var shop := Shop.new()
	var began := Time.get_ticks_msec()
	var all := 0
	var empty := 0
	for i in shop.data.runs.size():
		all += shop.full(i)
		empty += int(shop.full(i) == 0)
	print("штук ", all, ", расчёт мс ", Time.get_ticks_msec() - began)
	t.ok(all > 22000 and empty == 0, "на каждом участке есть товар, всего как в примере: %d" % all)
	var bad := 0
	for i: int in [0, 7, 100, 500, 937]:
		var n := shop.left(i)
		var want := shop.next(i)
		var got := shop.take(i)
		if got.id != shop.data.runs[i].p or shop.left(i) != n - 1 or not (got.from as Transform3D).is_equal_approx(want):
			bad += 1
		shop.put_back(i)
		if shop.left(i) != n or not shop.next(i).is_equal_approx(want):
			bad += 1
		shop.put_back(i)
		if shop.left(i) != n:
			bad += 1
	t.ok(bad == 0, "взял и вернул: сходится")
	var spots := {}
	while shop.left(0) > 0:
		spots[shop.take(0).from.origin.snappedf(0.001)] = true
	t.ok(spots.size() == shop.full(0) and shop.take(0).is_empty() and shop.empty_runs() == [0], "каждая штука выдана один раз, пустой участок виден")
	shop.fill(0)
	t.ok(shop.left(0) == shop.full(0), "наполнили")
	shop.stock.free()
	shop.free()


func test_paths(t: Object) -> void:
	var shop := Shop.new()
	var street := shop.at([shop.data.nodes.street[0], 0.0, shop.data.nodes.street[1]])
	var goals: Array = []
	for r: Dictionary in shop.data.runs:
		goals.append([r.p, shop.at(r.stand)])
	for l: Dictionary in shop.data.lanes:
		for k: String in ["unload", "pay", "pack", "leave"]:
			goals.append(["касса " + k, shop.at(l[k])])
		for q: Array in l.queue:
			goals.append(["очередь", shop.at(q)])
	for s: Dictionary in shop.data.selfpay:
		goals.append(["самообслуживание", shop.at(s.stand)])
	goals.append(["тележки", shop.at(shop.data.cart_take)])
	goals.append(["корзинки", shop.at(shop.data.baskets.take)])
	var bad: Array = []
	var longest := 0.0
	var began := Time.get_ticks_usec()
	for g: Array in goals:
		for pair: Array in [[street, g[1]], [g[1], street]]:
			var way := shop.path(pair[0], pair[1])
			var last: Vector3 = pair[0]
			var long := 0.0
			for p: Vector3 in way:
				var a := shop.xf.affine_inverse() * last
				var b := shop.xf.affine_inverse() * p
				if not shop._clear(Vector2(a.x, a.z), Vector2(b.x, b.z)):
					var line := "%s: (%.1f %.1f)-(%.1f %.1f)" % [g[0], a.x, a.z, b.x, b.z]
					if not bad.has(line):
						bad.append(line)
				long += last.distance_to(p)
				last = p
			longest = maxf(longest, long)
			if last != pair[1]:
				bad.append(str(g[0]) + ": не дошёл")
	print("путей ", goals.size() * 2, ", мкс на путь ", (Time.get_ticks_usec() - began) / (goals.size() * 2), ", самый длинный ", longest)
	print("\n".join(bad.slice(0, 25)))
	t.ok(bad.is_empty(), "с улицы до каждой полки, кассы и обратно, не сквозь мебель (плохих %d)" % bad.size())
	var lane: Dictionary = shop.data.lanes[1]
	var back := shop.path(shop.at(shop.data.nodes.hall), shop.at(lane.queue[2]))
	t.ok(back.any(func(p: Vector3) -> bool: return p.distance_to(shop.at(shop.data.nodes.gate_b)) < 0.2), "в зал только через калитку, а не через кассу")
	shop.stock.free()
	shop.free()


func test_aim(t: Object) -> void:
	var shop := Shop.new()
	var right := 0
	var near := 0
	var miss := {}
	for i in shop.data.runs.size():
		var r: Dictionary = shop.data.runs[i]
		var pos := shop.at(r.stand)
		var to := shop.next(i).origin + Vector3.UP * 0.05 - (pos + Vector3.UP * Shop.EYE)
		# взгляд камеры: вниз она смотрит слабее, чем нужно (LOOK_DOWN)
		var flat := Vector3(to.x, 0, to.z)
		var down := atan2(-to.y, flat.length())
		down = down / Shop.LOOK_DOWN if down > 0.0 else down
		var got := shop.aim(pos, flat.normalized() * cos(down) + Vector3.DOWN * sin(down))
		if got == i:
			right += 1
		elif got >= 0 and shop.data.runs[got].p == r.p:
			near += 1
		else:
			miss["%s %s %.2f" % [r.zone, r.p, r.at[1]]] = shop.data.runs[got].p if got >= 0 else "-"
	print("взгляд: точно ", right, ", тот же товар рядом ", near, ", мимо ", miss.size(), " ", str(miss).left(900))
	t.ok(right + near >= shop.data.runs.size() * 0.97, "полка находится по взгляду")
	var stand := shop.at(shop.data.runs[100].stand)
	t.ok(shop.aim(shop.at([-12.4, 9.0]), Vector3.FORWARD) == -1 and shop.aim(stand, Vector3.UP) == -1, "нет полки: -1")
	shop.stock.free()
	shop.free()


func test_build(t: Object) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var shop := Shop.new()
	tree.root.add_child(shop)
	await tree.process_frame # до первого кадра _ready не зовут
	for id: String in shop.data.goods:
		if shop.mesh(id) == null or shop.low_mesh(id) == null:
			t.ok(false, "нет модели " + id)
	for id: String in ["cart", "basket", "bag", "door", "gate", "belt", "divider", "selfpay", "lane1", "lane5"]:
		if shop.part(id) == null:
			t.ok(false, "нет детали " + id)
	t.ok(shop.hall_meshes().size() == 16, "кусков зала 16")
	shop.stock.prepare()
	shop.stock._need()
	shop.hall._plan()
	var worst := 0
	while not shop.hall._todo.is_empty():
		var step: Callable = shop.hall._todo.pop_front()
		var began := Time.get_ticks_usec()
		step.call()
		worst = maxi(worst, Time.get_ticks_usec() - began)
	print("узлов в зале ", shop.hall.get_child_count(), ", групп ", shop.hall._goods.size(), ", самый долгий шаг мкс ", worst)
	t.ok(shop.hall._goods.size() == 131 and shop.hall._lamps.size() == 10, "все товары и лампы на месте")
	for i in 4:
		shop.hall._pick_goods(Vector3(-3.2, 2.0, 0.0))
	var full := shop.hall._goods.filter(func(g: Dictionary) -> bool: return g.full).size()
	print("подробных групп посреди зала ", full)
	t.ok(full > 5 and full < 131, "подробные только вблизи")
	for i in 200:
		shop.hall._pick_lamps(Vector3(-3.2, 2.0, 0.0), 0.05)
	t.ok(shop.hall._lamps.filter(func(l: OmniLight3D) -> bool: return l.visible).size() == 8, "горит 8 ламп")
	shop.take(3)
	t.ok(shop.tag_text(0).contains("\n"), "ценник из двух строк: " + shop.tag_text(0).replace("\n", " / "))
	shop.hall._clear()
	t.ok(shop.left(3) == shop.full(3), "после ухода полки полные")
	t.ok(shop.inside(shop.at([0.0, 0.0])) and shop.inside(shop.at(shop.data.nodes.hall)) and not shop.inside(shop.at(shop.data.nodes.porch)) and not shop.inside(shop.at([10.0, 17.0])), "внутри и снаружи")
	t.ok(Shop._is_wall([0, 4.8, 0, 17, 8.75, 0.3, 0]) and not Shop._is_wall([0, 1.38, 0, 0.9, 1.85, 11.9, 0]), "стена городу, полка предметам")
	shop.queue_free()


func test_ground(t: Object) -> void:
	Hide.open()
	var shop := Shop.new()
	for n: String in ["porch", "hall", "a1", "v0", "d1"]:
		var p := shop.at(shop.data.nodes[n])
		t.ok(Hide.in_shop(p.x, p.z), "под магазином: " + n)
	var street := shop.at([-26.0, 26.0])
	t.ok(not Hide.in_shop(street.x, street.z), "улица не под магазином")
	t.ok(Hide.light_part(Vector3(-82.276, 3.7, -454.531)) and Hide.shop_sign(Vector3(-84.8, 8.7, -444.3)), "старая коробка спрятана")
	shop.stock.free()
	shop.free()

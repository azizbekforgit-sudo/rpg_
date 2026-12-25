extends "res://tools/s4_walk2.gd"
## Каждая кнопка телефона настоящим InputEventScreenTouch: что после этого изменилось.
## Запуск: python tools/s4_walk.py s4_walk touch --phone

var rows: Array = []


func run(tree: SceneTree) -> void:
	main = tree
	game = tree.game
	story = tree.story
	bot = tree.bot
	root = tree.root
	if OS.get_cmdline_user_args().has("map"):
		await _map_check()
	elif OS.get_cmdline_user_args().has("main"):
		await _main_menu()
	else:
		await _foot()
		await _car_buttons()
		await _menus()
	for row: String in rows:
		_say(row)


func _row(button: String, ok: bool, note: String) -> void:
	rows.append("| %s | %s | %s |" % [button, "работает" if ok else "НЕ РАБОТАЕТ", note])


## палец в точке экрана (координаты картинки)
func _finger(at: Vector2, down: bool, index := 0) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = at * (Vector2(root.size) / root.get_visible_rect().size)
	e.pressed = down
	Input.parse_input_event(e)


func _at(name_: String) -> Vector2:
	var touch: CanvasLayer = game.sys("touch")
	return touch.rect(name_, touch._size()).get_center() * touch.scale.x


## подержать кнопку телефона; пока держим, каждый кадр смотрим probe, возвращаем наибольшее
func _press_touch(name_: String, seconds: float, probe: Callable) -> float:
	var touch: CanvasLayer = game.sys("touch")
	await _wait(0.4)
	if not touch._shown.has(name_):
		return -INF
	var best := -INF
	_finger(_at(name_), true)
	var t := 0.0
	while t < seconds:
		t += await bot._frame()
		best = maxf(best, float(probe.call()))
	_finger(_at(name_), false)
	for i in 6:
		await bot._frame()
		best = maxf(best, float(probe.call()))
	return best


func _foot() -> void:
	var player: Node3D = game.sys("player")
	var combat: Node = game.sys("combat")
	player.teleport(game.spawn_point())
	await _wait(2.0)
	var fx: Array = []
	var hear := func(e: Dictionary) -> void: fx.append(e.get("what"))
	combat.effect.connect(hear)
	var from: Vector3 = player.global_position
	var y := await _press_touch("jump", 0.4, func() -> float: return player.global_position.y - from.y)
	_row("ПРЫЖОК", y > 0.5, "подъём %.1f м" % y)
	await _press_touch("punch", 0.15, func() -> float: return 0.0)
	await _wait(0.8)
	_row("УДАР", fx.has("swing"), "события боя %s" % [fx])
	fx.clear()
	await _wait(2.0)
	await _press_touch("dodge", 0.15, func() -> float: return 0.0)
	await _wait(0.8)
	_row("УКЛОН", fx.has("dodge"), "события боя %s" % [fx])
	await _wait(3.0)
	# джойстик и бег: палец в нижней левой части экрана ведём вверх
	var stick := Vector2(root.get_visible_rect().size.x * 0.2, root.get_visible_rect().size.y * 0.65)
	var speeds: Array = []
	for running: bool in [false, true]:
		player.teleport(game.spawn_point())
		await _wait(1.0)
		_finger(stick, true, 1)
		var drag := InputEventScreenDrag.new()
		drag.index = 1
		drag.position = (stick + Vector2(0, -150)) * (Vector2(root.size) / root.get_visible_rect().size)
		Input.parse_input_event(drag)
		if running:
			_finger(_at("run"), true, 2)
		var top := 0.0
		var t := 0.0
		while t < 1.2:
			t += await bot._frame()
			top = maxf(top, Vector2(player.velocity.x, player.velocity.z).length())
		_finger(stick, false, 1)
		if running:
			_finger(_at("run"), false, 2)
		await _wait(0.8)
		speeds.append(top)
	_row("джойстик", speeds[0] > 1.0, "идёт %.1f м/с" % speeds[0])
	_row("БЕГ (вместе с джойстиком)", speeds[1] > speeds[0] * 1.2, "%.1f -> %.1f м/с" % [speeds[0], speeds[1]])
	# E у машины
	player.teleport(game.spawn_point())
	await _wait(1.0)
	var car: Object = _nearest_car("sedan")
	player.teleport(car.global_position - car.global_basis.x * 2.0 + Vector3.UP * 0.3)
	await _wait(1.0)
	await _press_touch("steal", 0.15, func() -> float: return 0.0)
	await _wait(4.0)
	_row("E / СЕСТЬ", _car() != null, "в машине %s" % (_car() != null))
	if _car():
		await _press_touch("exit", 0.15, func() -> float: return 0.0)
		await _wait(2.0)
	# ГОВОРИТЬ и БЛОК у жителя
	var people: Node = game.sys("people")
	player.teleport(game.spawn_point())
	await _wait(3.0)
	var npc: Variant = null
	for n: Variant in people.near(player.global_position, 80.0):
		var o: Variant = people.get_npc(n) if n is int else n
		if o.state == "Walk" and o.stat != "cop" and not o.story and o.ride == null:
			npc = o
			break
	if npc == null:
		_row("ГОВОРИТЬ", false, "жителя рядом нет, не проверено")
		_row("БЛОК", false, "жителя рядом нет, не проверено")
	else:
		player.teleport(npc.pos + Vector3(0, 0.3, 1.4), 0.0)
		var talking := await _press_touch("talk", 0.2, func() -> float: return 1.0 if npc.state == "Talk" else 0.0)
		_row("ГОВОРИТЬ", talking > 0.0, "состояние жителя %s" % npc.state if talking > -INF else "кнопки не было")
		await _wait(5.0)
		for i in 3:
			player.teleport(npc.pos + Vector3(0, 0.3, 1.3), 0.0)
			await _wait(0.2)
			await _press_touch("punch", 0.15, func() -> float: return 0.0)
		var guard := await _press_touch("block", 0.8, func() -> float: return 1.0 if combat._guard else 0.0)
		_row("БЛОК", guard > 0.0, "защита поднята" if guard > 0.0 else ("кнопки не было" if guard == -INF else "защита не поднялась"))
	combat.effect.disconnect(hear)
	var t0 := 0.0
	while combat.fighting() and t0 < 30.0:
		t0 += await bot._frame()
	player.hp = 100.0


func _car_buttons() -> void:
	var cars: Node = game.sys("cars")
	var road: Dictionary = story._part("places").offset(story._part("places").get_place("start"), 0, 60)
	var at: Vector3 = road.pos * U.STUD
	var dir := Vector3(-sin(road.yaw), 0, -cos(road.yaw))
	for kind: String in ["sedan", "supercar", "police", "monster", "beach"]:
		var car: Object = cars.spawn(kind, at + Vector3.UP, road.yaw)
		await _wait(0.5)
		await _park(car, at, dir)
		game.sys("enter").put(car)
		await _wait(1.0)
		var info: Dictionary = Car.INFO[car.kind]
		var label: String = info.get("name", kind)
		if kind == "sedan":
			var v := await _press_touch("gas", 1.5, func() -> float: return car.speed)
			_row("ГАЗ", v > 2.0, "разгон %.0f км/ч" % (v * 3.6))
			v = await _press_touch("brake", 2.5, func() -> float: return -car.speed)
			_row("ТОРМ (и назад)", v > 0.5, "задним %.0f км/ч" % (v * 3.6))
			await _park(car, at, dir)
			var s := await _press_touch("left", 0.5, func() -> float: return -car.steer)
			_row("◄", s > 0.5, "руль %.1f" % -s)
			s = await _press_touch("right", 0.5, func() -> float: return car.steer)
			_row("►", s > 0.5, "руль %.1f" % s)
			var h := await _press_touch("hand", 0.5, func() -> float: return 1.0 if car.handbrake else 0.0)
			_row("РУЧНИК", h > 0.0, "ручник взят")
			var camera: Node = game.sys("camera")
			var was: bool = camera.first_person
			await _press_touch("camera", 0.15, func() -> float: return 0.0)
			_row("КАМЕРА", camera.first_person != was, "первое лицо %s -> %s" % [was, camera.first_person])
			await _press_touch("camera", 0.15, func() -> float: return 0.0)
			var lit: bool = car.extras.lights
			await _press_touch("lights", 0.15, func() -> float: return 0.0)
			_row("ФАРЫ", car.extras.lights != lit, "%s -> %s" % [lit, car.extras.lights])
			await _park(car, at, dir)
			car.global_transform.basis = car.global_transform.basis.rotated(dir, PI)
			car.global_position.y += 1.0
			car.reset_physics_interpolation()
			await _wait(2.5)
			var up: float = car.global_basis.y.y
			await _press_touch("flip", 0.15, func() -> float: return 0.0)
			await _wait(2.0)
			_row("НА КОЛЁСА", up < 0.5 and car.global_basis.y.y > 0.8, "крыша вниз %.1f -> %.1f" % [up, car.global_basis.y.y])
		for extra: Array in [["nitro", "boost", "НИТРО"], ["drift", "drift", "ЗАНОС"], ["hop", "hop", "ПРЫЖОК машины"], ["roof", "roof", "КРЫША"]]:
			if not info.get(extra[1], false) or rows.any(func(r: String) -> bool: return r.begins_with("| %s |" % extra[2])):
				continue
			await _park(car, at, dir)
			var y0: float = car.global_position.y
			var roof: bool = car.extras.roof_up
			var got := 0.0
			match extra[0]:
				"nitro":
					got = await _press_touch("nitro", 0.5, func() -> float: return 1.0 if car.boosting_wanted else 0.0)
				"drift":
					got = await _press_touch("drift", 0.5, func() -> float: return 1.0 if car.drift else 0.0)
				"hop":
					got = 1.0 if await _press_touch("hop", 0.5, func() -> float: return car.global_position.y - y0) > 0.4 else 0.0
				"roof":
					await _press_touch("roof", 0.15, func() -> float: return 0.0)
					got = 1.0 if car.extras.roof_up != roof else 0.0
			_row(extra[2], got > 0.0, label)
		if kind == "police":
			var on: bool = car.extras.siren
			await _press_touch("siren", 0.15, func() -> float: return 0.0)
			_row("СИРЕНА", car.extras.siren != on, "%s -> %s" % [on, car.extras.siren])
		await _wait(0.5)
		car.linear_velocity = Vector3.ZERO
		await _press_touch("exit", 0.15, func() -> float: return 0.0)
		await _wait(2.0)
		if kind == "sedan":
			_row("ВЫЙТИ", _car() == null, "вышел %s" % (_car() == null))
		cars.remove(car)
	for wanted: String in ["НИТРО", "ЗАНОС", "ПРЫЖОК машины", "КРЫША"]:
		if not rows.any(func(r: String) -> bool: return r.begins_with("| %s |" % wanted)):
			_row(wanted, false, "машины с такой кнопкой в проверке не было, не проверено")


## нажать Button интерфейса пальцем (по подписи)
func _tap_button(from: Node, text: String) -> bool:
	for b: Button in from.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and b.text.begins_with(text):
			var at: Vector2 = b.get_global_transform_with_canvas() * (b.size / 2.0)
			_finger(at, true)
			await _wait(0.2)
			_finger(at, false)
			await _wait(0.6)
			return true
	return false


func _menus() -> void:
	var player: Node3D = game.sys("player")
	var menu: Node = game.sys("menu")
	var economy: Node = game.sys("economy")
	player.teleport(game.spawn_point())
	await _wait(2.0)
	await _press_touch("pause", 0.2, func() -> float: return 0.0)
	await _wait(0.6)
	_row("II (пауза)", menu.mode == "pause", "режим меню '%s'" % menu.mode)
	if menu.mode == "pause":
		await _shot(68, "пауза касанием")
		var found := await _tap_button(menu, "Настройки")
		_row("пауза: Настройки", found and menu._in_settings, "настройки открыты %s" % menu._in_settings)
		var lang: String = menu.settings.lang
		await _tap_button(menu, "Реплики")
		_row("настройки: Реплики", menu.settings.lang != lang, "%s -> %s" % [lang, menu.settings.lang])
		await _tap_button(menu, "Реплики")
		var quality: String = menu.settings.quality
		await _tap_button(menu, "Графика")
		_row("настройки: Графика", menu.settings.quality != quality, "%s -> %s" % [quality, menu.settings.quality])
		await _tap_button(menu, "Графика")
		for slider: HSlider in menu.find_children("*", "HSlider", true, false):
			var was: float = slider.value
			var at: Vector2 = slider.get_global_transform_with_canvas() * Vector2(slider.size.x * 0.25, slider.size.y / 2.0)
			_finger(at, true)
			await _wait(0.2)
			_finger(at, false)
			await _wait(0.4)
			if is_instance_valid(slider):
				_row("настройки: ползунок", slider.value != was, "%.2f -> %.2f" % [was, slider.value])
		await _tap_button(menu, "Назад")
		_row("настройки: Назад", not menu._in_settings, "вернулись в паузу")
		await _tap_button(menu, "Продолжить")
		_row("пауза: Продолжить", menu.mode == "" and not main.paused, "игра идёт")
		rows.append("| пауза: Выход из игры | не нажималась | иначе проверка закроется; кнопка на экране есть |")
	var shop: Node = null
	for node: Node in game.find_children("*", "CanvasLayer", true, false):
		if node.get_script() and node.get_script().resource_path.ends_with("shop_ui.gd"):
			shop = node
	if shop == null:
		_row("МАГАЗИН / БАНК", false, "окно не найдено")
		return
	economy.add(500000, "test")
	for spot: Array in [["shop", economy._shops, "МАГАЗИН"], ["bank", economy._atms, "БАНК"]]:
		player.teleport(spot[1][0] - Vector3.UP * 0.5)
		await _wait(2.0)
		var opened := await _tap_button(shop, spot[2])
		var panel: Control = shop._panel[spot[0]]
		_row(spot[2], opened and panel.visible, "окно открыто %s" % panel.visible)
		await _shot(69 if spot[0] == "shop" else 70, "окно %s" % spot[2])
		if spot[0] == "shop":
			for item: Dictionary in economy.ITEMS:
				var money: int = economy.money
				player.hp = 30.0 # сытому не продают; между покупками перерыв
				await _wait(1.0)
				await _tap_button(panel, item.name)
				_row("магазин: %s" % item.name, economy.money < money, "-%d" % (money - economy.money))
		else:
			for label: String in ["Положить 100", "Положить 500", "Положить всё", "Снять 100", "Снять 500", "Снять всё"]:
				if label.begins_with("Положить") and economy.money < 500000:
					economy.add(500000, "test")
				if label.begins_with("Снять") and economy.bank < 500000:
					economy.move_money("put", "all")
					economy.add(500000, "test")
					economy.move_money("put", "all")
				var bank: int = economy.bank
				await _tap_button(panel, label)
				_row("банк: %s" % label, economy.bank != bank, "в банке %d -> %d" % [bank, economy.bank])
		await _tap_button(panel, "ЗАКРЫТЬ")
		_row("%s: ЗАКРЫТЬ" % spot[2], not panel.visible, "окно закрыто")


func _main_menu() -> void:
	var menu: Node = game.sys("menu")
	game.sys("save").existed = true # чтобы появилась «Продолжить»
	menu.open_main()
	await _wait(2.0)
	await _shot(71, "главное меню")
	var found := await _tap_button(menu, "Настройки")
	_row("главное меню: Настройки", found and menu._in_settings, "настройки открыты %s" % menu._in_settings)
	await _tap_button(menu, "Назад")
	found = await _tap_button(menu, "Продолжить")
	if found:
		_row("главное меню: Продолжить", menu.mode == "", "игра идёт")
		menu.open_main()
		await _wait(1.0)
	else:
		rows.append("| главное меню: Продолжить | не проверено | кнопка есть только при сохранении |")
	await _tap_button(menu, "На место старта")
	found = await _tap_button(menu, "Точно?")
	_row("главное меню: На место старта", found and menu.mode == "", "режим '%s'" % menu.mode)
	rows.append("| главное меню: Выход | не нажималась | иначе проверка закроется |")
	await _wait(1.0)
	await _shot(72, "после «Играть»: кнопки пешком и пауза")


## снимки магазина при обоих качествах: качество меняем касанием в настройках паузы
func _map_check() -> void:
	var player: Node3D = game.sys("player")
	var menu: Node = game.sys("menu")
	var economy: Node = game.sys("economy")
	var shop: Node = null
	for node: Node in game.find_children("*", "CanvasLayer", true, false):
		if node.get_script() and node.get_script().resource_path.ends_with("shop_ui.gd"):
			shop = node
	var shot := 73
	for want: String in ["phone", "pc"]:
		player.teleport(game.spawn_point())
		await _wait(1.0)
		await _press_touch("pause", 0.2, func() -> float: return 0.0)
		await _tap_button(menu, "Настройки")
		for i in 2:
			if Game.quality != want:
				await _tap_button(menu, "Графика")
		await _tap_button(menu, "Назад")
		await _tap_button(menu, "Продолжить")
		player.teleport(economy._shops[0] - Vector3.UP * 0.5)
		await _wait(2.0)
		var opened := await _tap_button(shop, "МАГАЗИН")
		await _shot(shot, "магазин, качество %s" % want)
		_row("магазин, качество %s" % want, opened and Game.quality == want, "качество игры %s, раскладка телефона %s" % [Game.quality, game.sys("hud")._phone()])
		await _tap_button(shop._panel.shop, "ЗАКРЫТЬ")
		shot += 1

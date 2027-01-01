extends RefCounted
## Главное меню: есть сохранение, значит большая кнопка продолжает, а «Новая игра» сначала спрашивает.

const Menu := preload("res://scripts/game/menu.gd")
const Save := preload("res://scripts/game/save.gd")


func _buttons(menu: Node) -> Array:
	return menu._panel.find_children("*", "Button", true, false)


func test_main(t: Object) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var game := Game.new()
	var state: Node = load(Game.SYSTEMS.state).new()
	state.game = game
	var save := Save.new()
	save.game = game
	save.temp = true # на диск не пишем
	var menu: CanvasLayer = Menu.new()
	menu.game = game
	menu.set_process(false)
	var walker := Node3D.new()
	tree.root.add_child(walker)
	walker.position = Vector3(1, 2, 3)
	game._focus = walker
	game._systems = {state = state, save = save, menu = menu}
	game.is_ready = true
	tree.root.add_child(menu)
	menu.mode = "main"
	menu._build()
	t.ok(menu._play.text == "Играть" and menu._fresh == null, "первый запуск: «Играть»")
	save.existed = true
	save.data = {pos = [500.0, 1.0, 600.0]}
	menu._build()
	t.ok(menu._play.text == "Продолжить" and _buttons(menu).has(menu._play), "есть сохранение: большая кнопка продолжает, а не «%s»" % menu._play.text)
	t.ok(menu._fresh.custom_minimum_size.y < menu._play.custom_minimum_size.y, "старт заново мельче")
	menu._fresh.pressed.emit()
	t.ok(menu.mode == "main" and menu._fresh.text.begins_with("Точно?"), "сначала спрашивает")
	# автосохранение и выход прямо из меню место не затирают
	var testing := Game.testing
	Game.testing = false
	save._remember_player()
	t.ok(save.data.pos == [500.0, 1.0, 600.0], "в меню место затёрто: %s" % [save.data.pos])
	menu.play()
	t.ok(menu.mode == "" and save.data.played == true, "игра началась")
	save._remember_player()
	t.ok(save.data.pos == [1.0, 2.0, 3.0], "в игре место пишется")
	Game.testing = testing
	for n: Node in [menu, save, state, walker, game]:
		n.free()

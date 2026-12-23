extends RefCounted
## Меню возвращает игру такой, какой взяло (задача 52).

const Menu := preload("res://scripts/game/menu.gd")

class FakePlayer extends Node:
	var active := true

class FakeHud extends CanvasLayer:
	func visible_all(on: bool) -> void:
		visible = on


func test_restore(t: Object) -> void:
	var game := Game.new()
	var player := FakePlayer.new()
	var hud := FakeHud.new()
	var touch := CanvasLayer.new()
	game._systems = {player = player, hud = hud, touch = touch}
	var menu: Node = Menu.new()
	menu.game = game
	for was: bool in [false, true]:
		player.active = was
		hud.visible = was
		touch.visible = was
		menu._game_hidden(true)
		t.ok(not player.active and not hud.visible and not touch.visible, "под меню всё выключено")
		menu._game_hidden(false)
		t.ok(player.active == was and hud.visible == was and touch.visible == was, "вернулось как было: %s" % was)
	for n: Node in [menu, player, hud, touch, game]:
		n.free()

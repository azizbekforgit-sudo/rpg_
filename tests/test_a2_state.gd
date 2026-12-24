extends RefCounted
## Хозяин состояния: управление возвращается, только когда не осталось ни одной причины.

const State := preload("res://scripts/core/state.gd")

class FakePlayer extends Node:
	var active := true

class FakeEnter extends Node:
	var locked := false

class FakeHud extends CanvasLayer:
	func visible_all(on: bool) -> void:
		visible = on

class FakeTouch extends CanvasLayer:
	var on := true


func test_reasons(t: Object) -> void:
	var game := Game.new()
	var player := FakePlayer.new()
	var enter := FakeEnter.new()
	var hud := FakeHud.new()
	var touch := FakeTouch.new()
	var state: Node = State.new()
	state.game = game
	game._systems = {state = state, player = player, enter = enter, hud = hud, touch = touch}
	for show_: Array in [["video", "SHOW"], ["choice", "CHOICE"], ["arrest", "ARREST"], ["dead", "DEAD"]]:
		var why: String = show_[0]
		state.hold(why, show_[1], why in ["video", "choice"])
		t.ok(state.mode() == show_[1] and not player.active and enter.locked, why + ": управление выключено")
		state.hold("menu", "MENU", true)
		t.ok(state.mode() == "MENU" and state.stopped() and not hud.visible, why + ": меню поверх")
		state.release("menu")
		t.ok(state.mode() == show_[1] and not player.active and enter.locked, why + ": меню закрыли, держит дальше")
		t.ok(state.stopped() == (why in ["video", "choice"]), why + ": мир стоит как до меню")
		state.release(why)
		t.ok(state.playing() and player.active and not enter.locked and not state.stopped() and hud.visible and touch.visible, why + ": всё вернулось")
	state.hold("enter", "PLAY")
	t.ok(state.playing() and not player.active and not enter.locked, "садится в машину: игра идёт, ноги заняты")
	state.release("enter")
	state.release("нет такой")
	t.ok(player.active, "лишний release не мешает")
	for n: Node in [state, player, enter, hud, touch, game]:
		n.free()

extends RefCounted
## Пока этап забрал кнопку удара (пожар: она льёт воду), оружия в руках нет.

const W := preload("res://scripts/weapons/weapons.gd")

class FakeCombat extends Node:
	func _unhandled_input(_e: InputEvent) -> void:
		pass


func test_fire_hands(t: Object) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var game := Game.new()
	var gun: Node = W.new()
	var player: CharacterBody3D = preload("res://scripts/people/player.gd").new()
	var combat := FakeCombat.new()
	tree.root.add_child(combat)
	gun.game = game
	gun.combat = combat
	gun._player = player
	t.ok(gun._allowed(), "на улице оружие можно")
	combat.set_process_unhandled_input(false)
	t.ok(not gun._allowed(), "на пожаре нельзя")
	combat.set_process_unhandled_input(true)
	t.ok(gun._allowed(), "после пожара снова можно")
	for n: Node in [gun, player, combat, game]:
		n.free()

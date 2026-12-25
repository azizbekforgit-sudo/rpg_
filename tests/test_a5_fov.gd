extends RefCounted
## Угол обзора после сильного удара в драке: наезд на 3 градуса и назад, одинаково при любом FPS.

const Cam := preload("res://scripts/cars/game_camera.gd")
const Feel := preload("res://scripts/people/feel.gd")


class FakePlayer extends Node3D:
	var hp := 100.0
	var car := false
	func seated() -> bool:
		return car


class FakeGame extends RefCounted:
	var camera: Node
	func sys(n: String) -> Node:
		return camera if n == "camera" else null


class FakeCombat extends Node:
	var game := FakeGame.new()
	var time := 10.0
	var _player := FakePlayer.new()
	var _people: Node
	var aimed := {}
	signal effect(fx: Dictionary)
	func now() -> float:
		return time


func _run(t: Object, fps: int) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var combat := FakeCombat.new()
	tree.root.add_child(combat)
	combat.add_child(combat._player)
	var cam: Node3D = Cam.new()
	cam.set_process(false)
	tree.root.add_child(cam)
	cam.camera = Camera3D.new()
	cam.add_child(cam.camera)
	cam.camera.fov = Cam.FOV
	cam.camera.make_current()
	combat.game.camera = cam
	var feel: Node = Feel.new()
	feel.set_process(false)
	feel.combat = combat
	combat.add_child(feel)
	var dt := 1.0 / fps
	feel._fight_until = combat.time + 5.0
	feel._punch_until = combat.time + 0.1
	var low := 100.0
	var end := 0.0
	for i in fps * 2:
		combat.time += dt
		cam._fov(Cam.FOV, dt)
		feel._process(dt)
		cam._fov(Cam.FOV, 0.0)
		low = minf(low, cam.camera.fov)
		end = cam.camera.fov
	print("      %d FPS: самый узкий обзор %.1f, через 2 с %.1f" % [fps, low, end])
	t.near(low, Cam.FOV - 3.0, 0.2, "наезд при %d FPS" % fps)
	t.near(end, Cam.FOV, 0.1, "вернулась при %d FPS" % fps)
	# сел в машину посреди наезда: прибавка не остаётся
	feel._punch_until = combat.time + 0.1
	feel._process(dt)
	combat._player.car = true
	feel._process(dt)
	for i in fps * 2:
		cam._fov(Cam.FOV_FIRST, dt)
	t.near(cam.camera.fov, Cam.FOV_FIRST, 0.1, "за рулём обзор свой при %d FPS" % fps)
	combat.free()
	cam.free()


func test_punch(t: Object) -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	for fps: int in [30, 60, 144]:
		_run(t, fps)

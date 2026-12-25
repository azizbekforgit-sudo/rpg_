extends RefCounted
## Игрок: прыжок 1,1 м, ходьба 4.48 м/с, бордюр 15 см.

const PlayerScript := preload("res://scripts/people/player.gd")


func _box(root: Node, size: Vector3, at: Vector3) -> StaticBody3D:
	var b := StaticBody3D.new()
	var s := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	s.shape = box
	b.add_child(s)
	root.add_child(b)
	b.position = at
	return b


func _frames(n: int) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	for i in n:
		await tree.physics_frame


func _world() -> Array:
	var world := Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(world)
	_box(world, Vector3(60, 1, 60), Vector3(0, -0.5, 0))
	var p: CharacterBody3D = PlayerScript.new()
	world.add_child(p)
	p.position = Vector3(0, 0.05, 0)
	await _frames(30)
	return [world, p]


func test_jump_height(t: Object) -> void:
	var w := await _world()
	var p: CharacterBody3D = w[1]
	var ground := p.position.y
	var top := ground
	Input.action_press("jump")
	await _frames(3)
	Input.action_release("jump")
	for i in 40:
		await _frames(1)
		top = maxf(top, p.position.y)
	t.near(top - ground, 1.1, 0.06, "высота прыжка")
	w[0].free()


func test_one_jump_per_press(t: Object) -> void:
	var w := await _world()
	var p: CharacterBody3D = w[1]
	var jumps := [0]
	p.jumped.connect(func() -> void: jumps[0] += 1)
	Input.action_press("jump")
	await _frames(300)
	Input.action_release("jump")
	print("      пробел зажат 5 с: прыжков ", jumps[0])
	t.near(jumps[0], 1, 0, "прыжков за одно нажатие")
	await _frames(3)
	Input.action_press("jump")
	await _frames(3)
	Input.action_release("jump")
	t.near(jumps[0], 2, 0, "нажал снова: прыгнул")
	w[0].free()


func test_walk_second(t: Object) -> void:
	var w := await _world()
	var p: CharacterBody3D = w[1]
	Input.action_press("move_forward")
	await _frames(20) # разгон 0,1 с не считаем
	var z := p.position.z
	await _frames(60)
	# первую секунду забирает разгон: v² / (2 · START), около 0,22 м
	t.near(z - p.position.z, 4.48 - 4.48 * 4.48 / (2.0 * p.START), 0.1, "путь за первую секунду ходьбы")
	z = p.position.z
	await _frames(60)
	t.near(z - p.position.z, 4.48, 0.05, "путь за секунду ровной ходьбы")
	Input.action_release("move_forward")
	w[0].free()


func test_curb(t: Object) -> void:
	var w := await _world()
	var p: CharacterBody3D = w[1]
	_box(w[0], Vector3(6, 0.15, 6), Vector3(0, 0.075, -5))
	Input.action_press("move_forward")
	await _frames(60)
	Input.action_release("move_forward")
	await _frames(10)
	t.ok(p.position.z < -3.5, "бордюр не остановил: z=%s" % p.position.z)
	t.near(p.position.y, 0.15, 0.04, "стоит на бордюре")
	w[0].free()


func test_hurt_and_heal(t: Object) -> void:
	var w := await _world()
	var p: CharacterBody3D = w[1]
	p.hurt(30)
	t.near(p.hp, 70, 0.01, "урон")
	p.heal(50)
	t.near(p.hp, 100, 0.01, "лечение не выше 100")
	w[0].free()

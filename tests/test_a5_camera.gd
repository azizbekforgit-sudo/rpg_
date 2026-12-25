extends RefCounted
## Камера в настоящей машине: на заднем ходу не разворачивается сама. Ёлку не ищет каждый кадр.

const C := preload("res://scripts/cars/game_camera.gd")


func test_reverse(t: Object) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var car := Car.create("gentra")
	tree.root.add_child(car)
	car.linear_velocity = car.global_basis.z * 6.0 # назад, около 20 км/ч
	var cam: Node3D = C.new()
	cam.set_process(false)
	tree.root.add_child(cam)
	cam.camera = Camera3D.new()
	cam.add_child(cam.camera)
	cam._car = car
	cam._idle = 60.0
	var player := Node3D.new()
	tree.root.add_child(player)
	await tree.physics_frame
	for i in 180:
		cam._in_car(player, 1.0 / 60.0)
	var off := rad_to_deg((-cam.camera.global_basis.z).angle_to(-car.global_basis.z))
	print("      3 с задним ходом: камера смотрит в %d° от носа машины" % off)
	t.ok(off < 20.0, "камера сама развернулась на %d°" % off)
	for n: Node in [cam, player, car]:
		n.free()


## 8 тысяч узлов без ёлки: сколько стоит кадр камеры
func test_fir_search(t: Object) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var many := Node.new()
	for i in 8000:
		many.add_child(Node.new())
	tree.root.add_child(many)
	var cam: Node3D = C.new()
	cam.set_process(false)
	tree.root.add_child(cam)
	await tree.physics_frame
	var from := Time.get_ticks_usec()
	for i in 120:
		cam._clock += 1.0 / 60.0
		cam._free(Vector3.UP * 50.0, Vector3.BACK, 4.5, null, null)
	var each := (Time.get_ticks_usec() - from) / 120.0 / 1000.0
	print("      камера за кадр: %.3f мс" % each)
	t.ok(each < 0.1, "поиск ёлки тратит %.2f мс каждый кадр" % each)
	var fir := Node3D.new()
	fir.name = "Fir"
	tree.root.add_child(fir)
	cam._clock += C.FIR_WAIT
	cam._free(Vector3.UP * 50.0, Vector3.BACK, 4.5, null, null)
	t.ok(cam._fir == fir, "ёлку нашла")
	for n: Node in [cam, many, fir]:
		n.free()

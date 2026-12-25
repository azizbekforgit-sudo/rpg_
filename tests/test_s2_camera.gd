extends RefCounted
## Числа камеры как в CarCamera.


func test_camera(t: Object) -> void:
	var C: GDScript = load("res://scripts/cars/game_camera.gd")
	t.near(C.ease_dist(6.0, 2.0, 0.016), 2.0, 0.001, "к стене сразу")
	var out: float = C.ease_dist(2.0, 6.0, 0.25)
	t.ok(out > 4.4 and out < 4.6, "назад плавно")
	var r: Array = C.turn(0.0, 0.0, Vector2(100, -1000), 1.0)
	t.near(r[0], -0.5, 0.001, "поворот мышью")
	t.near(r[1], deg_to_rad(40), 0.001, "предел вверх")
	t.near(C.speed_t(80.0), 0.5, 0.001, "обзор от скорости")


func test_eyes(t: Object) -> void:
	for k: String in Car.KINDS:
		var p: Dictionary = Car.parts(k)
		if k != "gentra":
			t.ok(p.has("eye") and p.eye[1] > p.seats[0].pos[1] + 2.0, "глаза над креслом: " + k)


func test_look_up(t: Object) -> void:
	var C: GDScript = load("res://scripts/cars/game_camera.gd")
	var cam: Node3D = C.new()
	cam.game = Game.new()
	cam._rotate(Vector2(0, -5000))
	t.near(rad_to_deg(cam._foot_pitch), 60.0, 0.5, "пешком видно крыши")
	cam._rotate(Vector2(0, 5000))
	t.near(cam._foot_pitch, -0.6, 0.001, "вниз как раньше")
	t.near(C.IDLE, 3.0, 0.001, "камера ждёт 3 с без мыши")
	cam.game.free()
	cam.free()

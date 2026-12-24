extends RefCounted
## Камера пешком сама встаёт за спину (план 7, п. 15).


func test_behind(t: Object) -> void:
	var C: GDScript = load("res://scripts/cars/game_camera.gd")
	var yaw := 0.0
	for i in 600:
		yaw = C.behind(yaw, PI / 2, 1.0 / 60.0)
	t.near(yaw, PI / 2, 0.05, "за 10 с встала за спину")
	t.near(C.behind(0.0, PI, 0.1), 0.0, 0.001, "идёт на камеру: не крутится")

extends RefCounted
## Камера не заходит в крону ёлки.
const C := preload("res://scripts/cars/game_camera.gd")


func test_fir(t: Object) -> void:
	var from := Vector3(10, 3, 0)
	t.near(C.fir_free(from, Vector3.LEFT, 8.0, Vector3.ZERO), 3.8, 0.21, "останавливается у хвои")
	t.near(C.fir_free(from, Vector3.RIGHT, 8.0, Vector3.ZERO), 8.0, 0.001, "от ёлки: без помех")
	t.near(C.fir_free(Vector3(3, 1.0, 0), Vector3.LEFT, 2.0, Vector3.ZERO), 2.0, 0.001, "под ветками можно")
	t.ok(C.fir_free(Vector3(2, 1.5, 0), Vector3.UP, 4.0, Vector3.ZERO) < 0.5, "снизу в крону нельзя")
	t.near(C.under_fir(Vector3(2, 1.4, 0), Vector3(1, 1, 0).normalized(), Vector3.ZERO).y, 0.0, 0.001, "под кроной ровно")
	t.ok(C.under_fir(Vector3(20, 1.4, 0), Vector3(0, 0.6, 0.8), Vector3.ZERO).y > 0.5, "в стороне как обычно")

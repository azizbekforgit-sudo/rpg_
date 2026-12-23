class_name Streamed
extends Node3D
## Узлы только вокруг камеры. Каждый узел с MultiMesh это отдельный буфер видеокарты:
## все деревья города разом занимали 1 ГБ. Наследник отдаёт build(клетка, подробно) -> [дальние узлы, ближние узлы].

var city: City
var cell := 192.0 ## м, клетка подгрузки
var detail := 260.0 ## м до середины клетки: ближе строим подробные модели
var reach := 450.0 ## м до края клетки: дальше ничего не держим
var _cells := {} ## Vector2i -> данные клетки (заполняет наследник)
var _built := {} ## Vector2i -> {far: Array, near: Array, detail: bool}
var _first := true
var worst := 0.0 ## мс, самая долгая сборка клетки после старта


func _process(_dt: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var at := Vector2(camera.global_position.x, camera.global_position.z)
	var best := INF
	var next: Variant = null
	var next_detail := false
	for key: Vector2i in _cells:
		var corner := Vector2(key) * cell
		var edge := at.distance_to(at.clamp(corner, corner + Vector2.ONE * cell))
		var centre := at.distance_to(corner + Vector2.ONE * cell / 2)
		if edge > reach + 60.0:
			if _built.has(key):
				_drop(key)
			continue
		var want := centre < detail + 30.0
		if _built.has(key):
			var have: bool = _built[key].detail
			if have == want or (have and centre < detail + 90.0): # запас, чтобы не дёргалось на границе
				continue
		elif edge > reach:
			continue
		if _first:
			_make(key, want)
		elif edge < best:
			best = edge
			next = key
			next_detail = want
	_first = false
	if next != null:
		var t := Time.get_ticks_usec()
		_make(next, next_detail) # по клетке за кадр
		worst = maxf(worst, (Time.get_ticks_usec() - t) / 1000.0)


func _make(key: Vector2i, want: bool) -> void:
	if _built.has(key):
		_drop(key)
	var made := build(key, want)
	_built[key] = {far = made[0], near = made[1], detail = want}


func _drop(key: Vector2i) -> void:
	for node: Node in _built[key].near + _built[key].far:
		node.queue_free()
	_built.erase(key)


func build(_key: Vector2i, _detailed: bool) -> Array:
	return [[], []]

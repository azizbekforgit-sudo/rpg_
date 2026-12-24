class_name Streamed
extends Node3D
## Узлы только вокруг камеры. Каждый узел с MultiMesh это отдельный буфер видеокарты:
## все деревья города разом занимали 1 ГБ.
## Наследник или отдаёт build(клетка, подробно) -> [дальние узлы, ближние узлы] сразу,
## или ставит threaded и делит работу: prepare() считает данные в фоне, place() ставит узлы.

var city: City
var cell := 192.0 ## м, клетка подгрузки
var detail := 260.0 ## м до середины клетки: ближе строим подробные модели
var reach := 450.0 ## м до края клетки: дальше ничего не держим
var threaded := false ## есть prepare() и place()
var _cells := {} ## Vector2i -> данные клетки (заполняет наследник)
var _built := {} ## Vector2i -> {far: Array, near: Array, detail: bool}
var _first := true
var _again := {} ## построенные клетки, которые надо пересобрать: старый вид стоит, пока новый не готов
var _job := {} ## {key, detail, data}: клетка, которую считает фоновый поток
var _task := -1
var worst := 0.0 ## мс, самая долгая сборка клетки после старта


func _exit_tree() -> void:
	_settle()


func _process(_dt: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var at := Vector2(camera.global_position.x, camera.global_position.z)
	for key: Vector2i in _built.keys():
		if _edge(key, at) > reach + 60.0:
			_drop(key)
	if _task >= 0:
		if WorkerThreadPool.is_task_completed(_task):
			_take_job(at)
		return
	var best := INF
	var next: Variant = null
	var next_detail := false
	var middle := Vector2i((at / cell).floor())
	var r := ceili(reach / cell)
	for x in range(middle.x - r, middle.x + r + 1): # только соседние клетки, а не вся карта
		for y in range(middle.y - r, middle.y + r + 1):
			var key := Vector2i(x, y)
			if not _cells.has(key):
				continue
			var edge := _edge(key, at)
			var centre := at.distance_to(Vector2(key) * cell + Vector2.ONE * cell / 2)
			var want := centre < detail + 30.0
			if _built.has(key):
				var have: bool = _built[key].detail
				if not _again.has(key) and (have == want or (have and centre < detail + 90.0)): # запас, чтобы не дёргалось на границе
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
	if next == null:
		return
	if threaded:
		_job = {key = next, detail = next_detail, data = null}
		_task = WorkerThreadPool.add_task(_work.bind(_job))
		return
	var t := Time.get_ticks_usec()
	_make(next, next_detail) # по клетке за кадр
	worst = maxf(worst, (Time.get_ticks_usec() - t) / 1000.0)


func _edge(key: Vector2i, at: Vector2) -> float:
	var corner := Vector2(key) * cell
	return at.distance_to(at.clamp(corner, corner + Vector2.ONE * cell))


func _work(job: Dictionary) -> void:
	job.data = prepare(job.key, job.detail)


## дождаться фонового расчёта; если его ещё не забрали, он пропадает и начнётся заново. Звать перед тем, как менять данные, которые читает prepare()
func _settle() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _take_job(at: Vector2) -> void:
	_settle()
	if _edge(_job.key, at) > reach + 60.0:
		return
	var t := Time.get_ticks_usec()
	if _built.has(_job.key):
		_drop(_job.key)
	_keep(_job.key, _job.detail, place(_job.key, _job.detail, _job.data))
	worst = maxf(worst, (Time.get_ticks_usec() - t) / 1000.0)


## собрать клетку сразу, в этом кадре
func _make(key: Vector2i, want: bool) -> void:
	if _built.has(key):
		_drop(key)
	_keep(key, want, build(key, want))


## клетка изменилась (сбили фонарь): пересобрать в фоне, старый вид постоит несколько кадров
func remake(key: Vector2i) -> void:
	if threaded:
		_settle()
		if _built.has(key):
			_again[key] = true
	elif _built.has(key):
		_make(key, _built[key].detail)


func _keep(key: Vector2i, want: bool, made: Array) -> void:
	_built[key] = {far = made[0], near = made[1], detail = want}


func _drop(key: Vector2i) -> void:
	for node: Node in _built[key].near + _built[key].far:
		node.queue_free()
	_built.erase(key)
	_again.erase(key)


func build(key: Vector2i, detailed: bool) -> Array:
	return place(key, detailed, prepare(key, detailed))


## в фоновом потоке: только чтение, без узлов
func prepare(_key: Vector2i, _detailed: bool) -> Variant:
	return null


## в главном потоке: узлы из готовых данных
func place(_key: Vector2i, _detailed: bool, _data: Variant) -> Array:
	return [[], []]


## дописать место в буфер MultiMesh (12 чисел)
static func put(into: PackedFloat32Array, t: Transform3D) -> void:
	var b := t.basis
	into.append_array(PackedFloat32Array([b.x.x, b.y.x, b.z.x, t.origin.x, b.x.y, b.y.y, b.z.y, t.origin.y, b.x.z, b.y.z, b.z.z, t.origin.z]))

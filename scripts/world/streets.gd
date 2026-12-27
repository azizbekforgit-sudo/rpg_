class_name Streets
extends Node3D
## Улицы: проезжая часть, бордюры, тротуары, газоны, разметка. Куски 64 м из assets/streets/*.nvs (tools/port/streets_build.py).
## Рядом с city.target грузятся в потоке, столкновения одной сеткой на кусок.

const DIR := "res://assets/streets/"
const CHUNK := 64.0
const STEP := 8.0 ## м: через столько пути заново решаем, что грузить
var city: City
var _chunks := {}
var _live := {} ## имя -> {node, body, faces}
var _busy := {}
var _done: Array = []
var _lock := Mutex.new()
var _mat := ShaderMaterial.new()
var _at := Vector2.INF
var _want: Array = []
var _fine := 1.0 ## рельеф асфальта и плитки; на телефоне и «низкой» выключен


func _ready() -> void:
	if not FileAccess.file_exists(DIR + "index.json"):
		set_process(false)
		return
	_chunks = JSON.parse_string(FileAccess.get_file_as_string(DIR + "index.json")).chunks
	_mat.shader = preload("res://shaders/street.gdshader")
	_mat.set_shader_parameter("noise_tex", city.noise_tex)
	_mat.set_shader_parameter("bump_tex", city.bump_tex)


func _exit_tree() -> void:
	for t: int in _busy.values():
		WorkerThreadPool.wait_for_task_completion(t)
	for n: String in _live.keys():
		_drop(n)


## всё рядом загружено: ждёт экран загрузки (city.warm или game.gd)
func idle() -> bool:
	return _want.is_empty() and _busy.is_empty() and _at != Vector2.INF


func _process(_dt: float) -> void:
	var fine := 0.0 if Quality.weak() else 1.0
	if fine != _fine:
		_fine = fine
		_mat.set_shader_parameter("fine", fine)
	if city.target == null:
		return
	var p := city.target.global_position
	var at := Vector2(p.x, p.z)
	if at.distance_to(_at) > STEP:
		_at = at
		_plan()
	while _busy.size() < 4 and not _want.is_empty():
		var n: String = _want.pop_front()[1]
		_busy[n] = WorkerThreadPool.add_task(_load.bind(n))
	_lock.lock()
	var got := _done.slice(0, 2)
	_done = _done.slice(2)
	_lock.unlock()
	for g: Array in got:
		WorkerThreadPool.wait_for_task_completion(_busy[g[0]])
		_busy.erase(g[0])
		_accept(g[0], g[1], g[2])


func _gap(n: String) -> float:
	var s := n.split("_")
	var a := Vector2(s[0].to_int(), s[1].to_int()) * CHUNK
	return _at.distance_to(_at.clamp(a, a + Vector2.ONE * CHUNK))


func _plan() -> void:
	_want = []
	var r := ceili(city.far / CHUNK)
	var c := Vector2i((_at / CHUNK).floor())
	for x in range(c.x - r, c.x + r + 1):
		for z in range(c.y - r, c.y + r + 1):
			var n := "%d_%d" % [x, z]
			if _chunks.has(n) and not _live.has(n) and not _busy.has(n) and _gap(n) < city.far:
				_want.append([_gap(n), n])
	_want.sort()
	for n: String in _live.keys():
		var d := _gap(n)
		if d > city.far + CHUNK:
			_drop(n)
		else:
			_solid(n, d < city.solid)


func _load(n: String) -> void:
	var f := FileAccess.open(DIR + n + ".nvs", FileAccess.READ)
	f.get_32()
	var verts := f.get_32()
	var count := f.get_32()
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = f.get_buffer(verts * 12).to_vector3_array()
	a[Mesh.ARRAY_TEX_UV] = f.get_buffer(verts * 8).to_vector2_array()
	a[Mesh.ARRAY_CUSTOM0] = f.get_buffer(verts * 4)
	var ids := f.get_buffer(count * 4).to_int32_array()
	a[Mesh.ARRAY_INDEX] = ids
	var up := PackedVector3Array() # только для Godot; настоящую нормаль считает шейдер
	up.resize(verts)
	up.fill(Vector3.UP)
	a[Mesh.ARRAY_NORMAL] = up
	var faces := PackedVector3Array()
	faces.resize(ids.size())
	for i in ids.size():
		faces[i] = a[Mesh.ARRAY_VERTEX][ids[i]]
	_lock.lock()
	_done.append([n, a, faces])
	_lock.unlock()


func _accept(n: String, a: Array, faces: PackedVector3Array) -> void:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var s := n.split("_")
	mi.position = Vector3(s[0].to_int(), 0, s[1].to_int()) * CHUNK
	add_child(mi)
	_live[n] = {node = mi, body = null, faces = faces}
	_solid(n, _gap(n) < city.solid)


func _solid(n: String, on: bool) -> void:
	var c: Dictionary = _live[n]
	if on == (c.body != null):
		return
	if not on:
		c.body.queue_free()
		c.body = null
		return
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(c.faces)
	var hold := CollisionShape3D.new()
	hold.shape = shape
	c.body = StaticBody3D.new()
	c.body.collision_layer = Layers.CITY
	c.body.add_child(hold)
	c.node.add_child(c.body)


func _drop(n: String) -> void:
	_live[n].node.queue_free()
	_live.erase(n)

extends SceneTree
## Задача 59: сколько памяти берут все 92 модели жителей (сетки) и их виды.


func _initialize() -> void:
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0, 6, 14), Vector3(0, 1, 0))
	await create_timer(3.0).timeout
	var zero := await _mem("пусто")
	var made: Array = []
	for i in 92:
		var sk := PersonMesh.build(i + 1)
		sk.position = Vector3((i % 12) - 6, 0, -(i / 12) * 1.2)
		root.add_child(sk)
		made.append(sk)
	await create_timer(3.0).timeout
	var full := await _mem("92 модели")
	var bytes := 0
	var verts := 0
	for sk: Node in made:
		var mesh := (sk.get_child(0) as MeshInstance3D).mesh as ArrayMesh
		for s in mesh.get_surface_count():
			verts += mesh.surface_get_array_len(s)
	print("вершин всего ", verts, ", прирост процесса на 92 модели ", full - zero, " МБ")
	quit()


func _mem(label: String) -> int:
	await RenderingServer.frame_post_draw
	var out := []
	OS.execute("powershell", ["-NoProfile", "-Command", "(Get-Process -Id %d).WorkingSet64" % OS.get_process_id()], out)
	var mb := int(str(out[0]).strip_edges().to_int() / 1048576)
	print(label, ": процесс ", mb, " МБ, статика ", OS.get_static_memory_usage() / 1048576, ", видео ", int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576))
	return mb

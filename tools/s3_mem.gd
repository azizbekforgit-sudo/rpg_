extends SceneTree
## Задача 59: что занимает память. Системы поднимаются по одной, после каждой замер; потом город живёт с трафиком.
## Аргумент: сколько секунд жить после загрузки.


class Staged extends Game:
	var probe: Callable

	func _ready() -> void:
		for n: String in SYSTEMS:
			if not ResourceLoader.exists(SYSTEMS[n]):
				continue
			var node: Node = (load(SYSTEMS[n]) as GDScript).new()
			node.name = n.capitalize()
			if "game" in node:
				node.game = self
			_systems[n] = node
			_state[n] = "ok"
			add_child(node)
			if n == "city":
				node.target = _stand()
				node.ready_around.connect(func() -> void: is_ready = true, CONNECT_ONE_SHOT)
			if node.has_method("start"):
				node.start()
			if n == "city":
				while not is_ready:
					await get_tree().process_frame
				_focus.queue_free()
				_focus = null
			elif n == "player":
				sys("city").target = node
			await get_tree().create_timer(2.5).timeout
			await probe.call(n)
		started.emit()

	func _stand() -> Node3D:
		_focus = Node3D.new()
		add_child(_focus)
		_focus.position = SPAWN
		var cam := Camera3D.new()
		cam.far = 1500
		_focus.add_child(cam)
		cam.position = Vector3(0, 3, 8)
		cam.make_current()
		return _focus


var last := [0, 0, 0]


func _initialize() -> void:
	Game.testing = true
	seed(5)
	for a in InputMap.get_actions():
		InputMap.action_erase_events(a)
	await create_timer(3.0).timeout
	await _probe("пустой Godot")
	var game := Staged.new()
	game.probe = _probe
	root.add_child(game)
	await game.started
	var secs := float(OS.get_cmdline_user_args()[0])
	var player: Node3D = game.sys("player")
	var from := Time.get_ticks_msec()
	var minute := 1
	var hop := 0
	while (Time.get_ticks_msec() - from) / 1000.0 < secs:
		await create_timer(20.0).timeout
		hop += 1
		var node := 1 + (hop * 137) % (FootGraph.pos.size() - 1)
		player.teleport(FootGraph.pos[node] + Vector3.UP * 0.3, 0.0)
		if (Time.get_ticks_msec() - from) / 1000.0 >= minute * 60:
			await _probe("минута %d с переездами" % minute)
			minute += 1
	var cars: Node = game.sys("traffic")
	if cars:
		print("трафик: машин ", cars.core.cars.size(), ", в запасе ", cars._pool.values().map(func(a: Array) -> int: return a.size()), ", видов ", cars._views.size())
	_meshes(game)
	quit()


func _probe(label: String) -> void:
	await RenderingServer.frame_post_draw
	var out := []
	OS.execute("powershell", ["-NoProfile", "-Command", "$p = Get-Process -Id %d; '{0} {1}' -f $p.WorkingSet64, $p.PrivateMemorySize64" % OS.get_process_id()], out)
	var parts: PackedStringArray = str(out[0]).strip_edges().split(" ")
	var now := [int(parts[0].to_int() / 1048576), int(parts[-1].to_int() / 1048576), int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576)]
	print("ЗАМЕР %-24s процесс %4d (%+4d)  частная %4d (%+4d)  видео %4d (%+4d)  текстуры %d  буферы %d  статика %d  узлов %d" % [label, now[0], now[0] - last[0], now[1], now[1] - last[1], now[2], now[2] - last[2],
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576,
		OS.get_static_memory_usage() / 1048576, int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))])
	last = now


## сколько треугольников и сеток в дереве и вне его по верхним узлам
func _meshes(game: Node) -> void:
	for sys: Node in game.get_children():
		var seen := {}
		var tris := 0
		var stack: Array = [sys]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			stack.append_array(n.get_children())
			var mesh: Mesh = null
			if n is MeshInstance3D:
				mesh = n.mesh
			elif n is MultiMeshInstance3D and n.multimesh:
				mesh = n.multimesh.mesh
			if mesh and not seen.has(mesh):
				seen[mesh] = true
				if mesh is ArrayMesh:
					for i in mesh.get_surface_count():
						var idx: int = mesh.surface_get_array_index_len(i)
						tris += (idx if idx > 0 else mesh.surface_get_array_len(i)) / 3
		if seen.size() > 20:
			print("СЕТКИ ", sys.name, ": разных ", seen.size(), ", треугольников в них ", tris)

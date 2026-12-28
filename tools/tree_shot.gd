extends SceneTree
## Снимок одного или нескольких деревьев на сером фоне, без города. Печатает треугольники и время сборки модели.
## Запуск через очередь Godot:
##   python -c "import sys; sys.path.insert(0,'tools'); import godot; L=godot.Lock(); L.__enter__(); print(godot.run(['--windowed','--resolution','1280x720','-s','res://tools/tree_shot.gd','--','имя','0','0:1'],120)); L.__exit__()"
## Аргументы: имя снимка, даль (0 близко, 1 средняя, 2 издали), породы через запятую «порода:вариант» (номера TreeModel), [высота камеры, отход, куда смотреть по высоте].

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var lod := a[1].to_int()
	var look := WorldLook.new()
	root.add_child(look)
	await process_frame # небо и свет готовы, теперь серый фон
	var env: Environment = look.env
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.5, 0.5, 0.52)
	var trees := Trees.new() # только ради его функций места и оттенка: в сцену не ставим
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/tree.gdshader")
	var picture := (load("res://assets/trees/leaves.png") as Texture2D).get_image()
	picture.generate_mipmaps()
	material.set_shader_parameter("leaves", ImageTexture.create_from_image(picture))
	var far := TreeModel.build_far()
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(300, 300)
	ground.mesh = plane
	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color(0.45, 0.45, 0.45)
	ground.material_override = grey
	root.add_child(ground)
	var list := a[2].split(",")
	var x := 0.0
	for i in list.size():
		var kind := list[i].get_slice(":", 0).to_int()
		var variant := list[i].get_slice(":", 1).to_int()
		var t0 := Time.get_ticks_usec()
		var mesh := far if lod == 2 else TreeModel.build(kind, variant, lod)
		print("ДЕРЕВО ", kind, ":", variant, " даль ", lod, " треугольников ", TreeModel.triangles(mesh), " мс ", (Time.get_ticks_usec() - t0) / 1000.0, " размер ", mesh.get_aabb().size.snapped(Vector3.ONE * 0.01))
		x += TreeModel.WIDTH[kind] * 0.55
		var tone := Trees.tint(3, kind)
		tone.a = TreeModel.CELL[kind]
		var data := [PackedFloat32Array(), PackedInt32Array()]
		var row := PackedFloat64Array([0, x, 0, 0, 0, 1.0])
		var at := trees._place(row, kind, lod == 2)
		if lod != 2:
			at.basis = Basis.IDENTITY
		Trees._row(data, at, tone, 0)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = mesh
		mm.instance_count = 1
		mm.buffer = data[0]
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = material
		root.add_child(mi)
		x += TreeModel.WIDTH[kind] * 0.55
	trees.free()
	var up := a[3].to_float() if a.size() > 3 else 1.7
	var back := a[4].to_float() if a.size() > 4 else 11.0
	var aim := a[5].to_float() if a.size() > 5 else 5.5
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.fov = 50
	cam.look_at_from_position(Vector3(x / 2, up, back), Vector3(x / 2, aim, 0))
	cam.make_current()
	for i in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://docs/proof")
	root.get_texture().get_image().save_png("res://docs/proof/%s.png" % a[0])
	print("СНИМОК docs/proof/", a[0], ".png")
	quit()

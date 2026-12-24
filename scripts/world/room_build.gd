class_name RoomBuild
## Сборка заведения из assets/data/rooms (перенос server/Rooms/RoomBuilder.luau).
## Группа = узел (двери и звезда двигаются целиком), внутри по MultiMesh на форму и материал.

const MATERIAL := {"p": "plastic", "g": "glass", "n": "neon", "w": "wood", "m": "metal", "b": "stone", "f": "fabric", "c": "stone"}
const FAR_SIGNS := ["Farhod", "SportPalace", "SportSquare", "Tsum"]
const WATER := {"Farhod": [[64, 140, 156], [226, 240, 246]]} ## цвета деталей, которые текут: бассейн и струя
const MESH := {"Block": 0, "Cylinder": 1, "Sphere": 2, "Wedge": 3}


## участки мойки без деталей, но нужны как узлы (по ним вода, щётки и счёт); один раз, в начинке
static func keeps_empty(set_data: Variant, shell: bool) -> bool:
	return not shell and set_data is Dictionary and set_data.has("Station")


## половина заведения (shell = коробка, иначе начинка) в root; возвращает имя группы -> узел
static func half(data: Dictionary, place: Dictionary, city: City, root: Node3D, shell: bool) -> Dictionary:
	var made := {}
	var square: bool = place.kind == "NewYearSquare"
	for g: Dictionary in data.GROUPS:
		var pivot := Vector3(g.pivot[0], g.pivot[1], g.pivot[2])
		var moves: bool = g.set is Dictionary and (g.set.has("Slide") or g.set.has("Hinge"))
		var batches := {} ## [форма, материал] -> [[Transform3D, Color]]
		var solids: Array = [] ## [Transform3D, форма, размер]
		for d: Array in g.parts:
			if RoomLogic.shell(place.kind, g.name, d) != shell:
				continue
			if square and g.name == "Room" and old_fir(d):
				continue
			var k := RoomLogic.kind(d[7])
			var shape: String = k[0]
			var look: String = k[1]
			var size := Vector3(d[0], d[1], d[2])
			var small := maxf(size.x, maxf(size.y, size.z)) < 1.3
			var rgb: Array = data.COLORS[int(d[6]) - 1]
			var wet: bool = WATER.get(place.kind, []).any(func(c: Array) -> bool: return c[0] == int(rgb[0]) and c[1] == int(rgb[1]) and c[2] == int(rgb[2]))
			var paint := RoomText.paint(place.kind, int(place.palette), g.name, rgb, float(d[5]), look)
			if not paint.is_empty():
				rgb = paint
			var color := Color8(int(rgb[0]), int(rgb[1]), int(rgb[2]), 77 if look == "g" else 255).srgb_to_linear()
			var turn := Basis.IDENTITY
			if d.size() > 8:
				turn = Basis.from_euler(Vector3(deg_to_rad(d[8]), deg_to_rad(d[9]), deg_to_rad(d[10])), EULER_ORDER_XYZ)
			var at := (Vector3(d[3], d[4], d[5]) - pivot) * U.STUD
			var key := [MESH[shape], "water" if wet else MATERIAL[look], maxf(size.x, maxf(size.y, size.z)) >= 4.0] # тень только от крупного
			if not batches.has(key):
				batches[key] = []
			batches[key].append([Transform3D(turn * Basis.from_scale(size * U.STUD), at), color])
			if k[2] and not small:
				solids.append([Transform3D(turn, at), shape, size * U.STUD])
		if batches.is_empty() and not keeps_empty(g.set, shell):
			continue
		var node := Node3D.new()
		node.name = g.name
		var parent: Node3D = made.get(g.get("parent"), root)
		var parent_pivot: Vector3 = parent.get_meta("pivot", Vector3.ZERO)
		node.position = (pivot - parent_pivot) * U.STUD
		node.set_meta("pivot", pivot)
		if g.set is Dictionary:
			for key: String in g.set:
				node.set_meta(key, g.set[key])
		parent.add_child(node)
		made[g.name] = node
		for key: Array in batches:
			var batch := _batch(city, key[0], key[1], batches[key])
			if not key[2]:
				batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if shell and place.kind in FAR_SIGNS: # мелочь коробки дальше 150 м не рисуем
					batch.visibility_range_end = 150.0 + batch.multimesh.get_aabb().size.length() / 2
			node.add_child(batch)
		if not solids.is_empty():
			var body := StaticBody3D.new()
			body.name = "Solid"
			body.set_meta("door", moves)
			node.add_child(body)
			for s: Array in solids:
				body.add_child(_shape(s[0], s[1], s[2]))
	for d: Array in data.SIGNS:
		if shell:
			root.add_child(_sign(data, place, d))
	return made


static func _batch(city: City, mesh: int, material: String, rows: Array) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = city._meshes[mesh]
	mm.instance_count = rows.size()
	for i in rows.size():
		mm.set_instance_transform(i, rows[i][0])
		mm.set_instance_color(i, rows[i][1])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _water(city) if material == "water" else city._mats[city.classes.find(material)]
	if material in ["glass", "neon", "water"]:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static var _wet: ShaderMaterial


static func _water(city: City) -> ShaderMaterial:
	if _wet == null:
		_wet = ShaderMaterial.new()
		_wet.shader = load("res://assets/props/water.gdshader")
	if city.bump_tex: # новый город после перезапуска: своя текстура
		_wet.set_shader_parameter("bump_tex", city.bump_tex)
	return _wet


static func _shape(at: Transform3D, shape: String, size: Vector3) -> CollisionShape3D:
	var c := CollisionShape3D.new()
	c.transform = at
	if shape == "Cylinder": # цилиндр Roblox лежит вдоль X
		c.basis = c.basis * Basis(Vector3.BACK, PI / 2)
	c.shape = _solid(shape, size)
	return c


static var _solids := {} ## [форма, размер] -> Shape3D: одинаковые доски и стулья делят одну форму


static func _solid(shape: String, size: Vector3) -> Shape3D:
	var key := [shape, size.snapped(Vector3.ONE * 0.001)]
	if _solids.has(key):
		return _solids[key]
	var out: Shape3D
	match shape:
		"Cylinder":
			var s := CylinderShape3D.new()
			s.radius = minf(size.y, size.z) / 2
			s.height = size.x
			out = s
		"Sphere":
			var s := SphereShape3D.new()
			s.radius = minf(size.x, minf(size.y, size.z)) / 2
			out = s
		"Wedge":
			var s := ConvexPolygonShape3D.new()
			var points := PackedVector3Array()
			for q: Vector3 in City.WEDGE:
				points.append(q * size)
			s.points = points
			out = s
		_:
			var s := BoxShape3D.new()
			s.size = size
			out = s
	_solids[key] = out
	return out


## вывеска: [x, y, z, yaw, ширина, высота, текст, цвет, светится]
static func _sign(data: Dictionary, place: Dictionary, d: Array) -> Label3D:
	var label := Label3D.new()
	label.text = RoomText.sign_text(place.kind, d[6], place.get("name", ""))
	var lines := label.text.split("\n")
	var longest := 1
	for line in lines:
		longest = maxi(longest, line.length())
	var w := float(d[4]) * U.STUD * 0.92
	var h := float(d[5]) * U.STUD * 0.88
	label.font_size = 64
	label.outline_size = 0
	label.pixel_size = minf(w / (longest * 40.0), h / (lines.size() * 76.0))
	var rgb: Array = data.COLORS[int(d[7]) - 1]
	label.modulate = Color8(int(rgb[0]), int(rgb[1]), int(rgb[2]))
	label.shaded = not bool(d[8])
	label.double_sided = false
	label.visibility_range_end = 300.0 if place.kind in FAR_SIGNS else 120.0 # большие буквы видно с проспекта
	label.basis = Basis(Vector3.UP, deg_to_rad(float(d[3])) + PI) # лицо Roblox смотрит в -Z
	label.position = Vector3(d[0], d[1], d[2]) * U.STUD + label.basis.z * 0.04
	return label


## детали старой ёлки площади: хвоя в круге 25 studs у середины
static func old_fir(d: Array) -> bool:
	return int(d[6]) >= 20 and int(d[6]) <= 23 and Vector2(d[3], d[5]).length() < 25.0 and float(d[4]) > 6.0


## новая большая ёлка: 10 ярусов с рваным краем и снегом на кончиках. Радиус по гирляндам (studs: 20 внизу, 1 наверху)
static func fir() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2027
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	TreeMesh._tube(st, Color8(92, 68, 50), Vector3.ZERO, Vector3(0, 3.0, 0), 0.55, 0.45, 8)
	var dark := Color8(24, 70, 46)
	var light := Color8(48, 122, 76)
	var snow := Color8(236, 244, 250)
	var tiers := 10
	var sides := 22
	for i in tiers:
		var f := float(i) / tiers
		var y := lerpf(2.0, 18.0, f)
		var top := minf(19.6, y + 3.2)
		var radius := lerpf(5.9, 0.9, f)
		var turn := rng.randf() * TAU
		var rim: Array[Vector3] = []
		for s in sides:
			var a := turn + TAU * s / sides
			var out := radius * (1.0 if s % 2 == 0 else 0.72) * rng.randf_range(0.93, 1.05)
			rim.append(Vector3(cos(a) * out, y - (0.35 if s % 2 == 0 else 0.0), sin(a) * out))
		var apex := Vector3(0, top, 0)
		for s in sides:
			var a := rim[s]
			var b := rim[(s + 1) % sides]
			var mid := (a + b + apex) / 3.0
			var outward := Vector3(mid.x, radius * 0.6, mid.z)
			var shade := dark.lerp(light, clampf(f * 0.6 + outward.normalized().dot(TreeMesh.SUN.normalized()) * 0.45 + 0.25, 0.0, 1.0))
			TreeMesh._tri(st, a, b, apex, outward, shade, 1.0)
			TreeMesh._tri(st, a, b, Vector3(0, y + 0.3, 0), Vector3.DOWN, dark.darkened(0.35), 1.0)
		for s in range(0, sides, 2): # снег на длинных кончиках
			var tip := rim[s]
			var lift := Vector3.UP * 0.05
			var left := tip.lerp(rim[posmod(s - 1, sides)], 0.6)
			var right := tip.lerp(rim[(s + 1) % sides], 0.6)
			var back := tip.lerp(apex, 0.22)
			TreeMesh._tri(st, tip + lift, left + lift, back + lift, Vector3(tip.x, radius, tip.z), snow, 1.0)
			TreeMesh._tri(st, tip + lift, back + lift, right + lift, Vector3(tip.x, radius, tip.z), snow, 1.0)
	return st.commit()

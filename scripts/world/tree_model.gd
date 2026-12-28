class_name TreeModel
## Деревья Навои 2026. Лиственные: готовые модели assets/trees/models/<порода>_<0..2>_<near|mid>.glb (открытый генератор EZ-Tree, tools/trees_gen),
## ствол и ветви трёх порядков, листья сидят на веточках. Ель собирается здесь ярусами карточек.
## COLOR: цвет коры или цвет породы с тенью внутри кроны. UV2.x: 0 кора, 1 листва (её качает ветер), 2 дальняя модель.
## UV2.y у коры: 1 = побелка ниже метра. У листвы картинка: 0 leaf_oak, 1 leaf_ash, 2 leaf_aspen.

enum { CHINAR, KARAGACH, POPLAR, MULBERRY, SPRUCE, BUSH, CATALPA }
const HEIGHT := [10.5, 8.0, 12.5, 6.0, 6.0, 1.1, 7.5] ## м
const WIDTH := [8.4, 7.2, 3.0, 6.2, 2.8, 1.6, 6.6]
const TRUNK_R := [0.24, 0.17, 0.18, 0.15, 0.16, 0.0, 0.15]
const CELL := [0, 1, 3, 2, 1, 1, 2] ## столбец в атласе дальней модели
const MID := Color8(104, 132, 56)
const FILE := "res://assets/trees/models/%s_%d_%s.glb"
const NAME := ["chinara", "karagach", "topol", "tut", "", "kust", "katalpa"]
const LEAF := [0, 1, 2, 2, 1, 1, 0] ## картинка листьев
const SPRUCE_BARK := Color(0.62, 0.5, 0.4)
const NEEDLES := Color(0.62, 0.55, 1.0) ## цвет лап ели: умножается на картинку листа


## порода записана в green.json: 10 чинара, 11 карагач, 12 тополь, 13 шелковица, 14 катальпа, 1 ель, 2 куст
static func species(_id: int, kind: int, _street: float) -> int:
	match kind:
		1: return SPRUCE
		2: return BUSH
		10: return CHINAR
		12: return POPLAR
		13: return MULBERRY
		14: return CATALPA
	return KARAGACH


static func build(kind: int, variant: int, lod: int) -> ArrayMesh:
	if kind != SPRUCE:
		return _ready_made(kind, variant, lod)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 * (kind + 1) + variant * 31
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_spruce(st, rng, HEIGHT[kind], WIDTH[kind], lod)
	return st.commit()


## две сетки из glb (bark и leaves) в одну, чтобы дерево рисовалось за один вызов
static func _ready_made(kind: int, variant: int, lod: int) -> ArrayMesh:
	var scene: Node = (load(FILE % [NAME[kind], variant, "mid" if lod == 1 else "near"]) as PackedScene).instantiate()
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var index := PackedInt32Array()
	for part: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var a := part.mesh.surface_get_arrays(0)
		var from := points.size()
		var count: int = a[Mesh.ARRAY_VERTEX].size()
		points.append_array(a[Mesh.ARRAY_VERTEX])
		normals.append_array(a[Mesh.ARRAY_NORMAL])
		uv.append_array(a[Mesh.ARRAY_TEX_UV])
		var leaf := String(part.name).begins_with("leaves")
		var sort := PackedVector2Array()
		sort.resize(count)
		sort.fill(Vector2(1, LEAF[kind]) if leaf else Vector2(0, 0 if kind == BUSH else 1))
		uv2.append_array(sort)
		var shade: PackedColorArray = a[Mesh.ARRAY_COLOR]
		if leaf: # цвет породы записан цветом материала
			var own := (part.mesh.surface_get_material(0) as StandardMaterial3D).albedo_color.srgb_to_linear()
			for i in count:
				shade[i] *= own
		colors.append_array(shade)
		if a[Mesh.ARRAY_INDEX] == null:
			index.append_array(PackedInt32Array(range(from, from + count)))
		else:
			for i: int in a[Mesh.ARRAY_INDEX]:
				index.append(from + i)
	scene.free()
	var all := []
	all.resize(Mesh.ARRAY_MAX)
	all[Mesh.ARRAY_VERTEX] = points
	all[Mesh.ARRAY_NORMAL] = normals
	all[Mesh.ARRAY_COLOR] = colors
	all[Mesh.ARRAY_TEX_UV] = uv
	all[Mesh.ARRAY_TEX_UV2] = uv2
	all[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, all)
	if lod == 1:
		return mesh
	var st := SurfaceTool.new() # в glb у каждого треугольника свои вершины: общие вдвое разгружают видеокарту
	st.create_from(mesh, 0)
	st.deindex()
	st.index()
	return st.commit()


## ель: ярусы лап. Лапа это две карточки крест-накрест вдоль ветки, от ствола к кончику
static func _spruce(st: SurfaceTool, rng: RandomNumberGenerator, h: float, w: float, lod: int) -> void:
	_tube(st, SPRUCE_BARK, Vector3.ZERO, Vector3(0, h * 0.99, 0), TRUNK_R[SPRUCE], 0.01, [6, 3][lod])
	var tiers: int = [18, 10][lod]
	var arms: int = [10, 7][lod]
	for t in tiers:
		var f := float(t) / (tiers - 1)
		var y := h * (0.12 + f * 0.86)
		var long := w * 0.56 * (1.0 - f * 0.86)
		for i in arms:
			var a := TAU * (i + 0.5 * (t % 2)) / arms + rng.randf_range(-0.15, 0.15)
			var d := Vector3(cos(a), 0, sin(a))
			var tip := Vector3(0, y - long * 0.38, 0) + d * long
			var root := Vector3(0, y + long * 0.18, 0)
			var across := Vector3(-d.z, 0, d.x)
			var over := across.cross((tip - root).normalized())
			var tone := lerpf(0.5, 0.95, f) * rng.randf_range(0.85, 1.1)
			# низ картинки это голый стебель (v от 0,8 до 1): его не берём, иначе у ствола пусто
			for s: Vector3 in [across * long * (0.6 if lod == 0 else 0.8), over * long * 0.35]:
				for q: Array in [[root - s, 0, 0.8, 0.65], [tip - s, 0, 0, 1.15], [tip + s, 1, 0, 1.15], [root - s, 0, 0.8, 0.65], [tip + s, 1, 0, 1.15], [root + s, 1, 0.8, 0.65]]:
					var c := NEEDLES * tone * float(q[3])
					st.set_color(Color(c.r, c.g, c.b))
					st.set_uv(Vector2(q[1], q[2]))
					st.set_uv2(Vector2(1, LEAF[SPRUCE]))
					st.set_normal((d + Vector3.UP * 0.8).normalized())
					st.add_vertex(q[0])


## дальняя модель: две плоскости крест-накрест с целой кроной. Породу (столбец атласа) шейдер берёт из INSTANCE_CUSTOM.a
static func build_far() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_pictures()
	for a: float in [0.0, PI / 2]:
		var d := Vector3(cos(a), 0, sin(a)) * 0.5
		var p := [-d, d, d + Vector3.UP, -d + Vector3.UP]
		var uv := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.set_color(Color.WHITE)
			st.set_uv(uv[k])
			st.set_uv2(Vector2(2, 0)) # 2 = дальняя
			st.set_normal((p[k] - Vector3(0, 0.45, 0) + Vector3.UP * 0.3).normalized())
			st.add_vertex(p[k])
	return st.commit()


## картинки листьев и коры одни на все материалы деревьев, поэтому лежат в самом шейдере
static func _pictures() -> void:
	var shader: Shader = preload("res://shaders/tree.gdshader")
	for key: String in ["leaf_oak.png", "leaf_ash.png", "leaf_aspen.png", "bark.jpg"]:
		shader.set_default_texture_parameter(key.get_basename(), load("res://assets/trees/" + key))


static func triangles(mesh: ArrayMesh) -> int:
	var a := mesh.surface_get_arrays(0)
	return (a[Mesh.ARRAY_VERTEX].size() if a[Mesh.ARRAY_INDEX] == null else a[Mesh.ARRAY_INDEX].size()) / 3


static func _tube(st: SurfaceTool, color: Color, a: Vector3, b: Vector3, ra: float, rb: float, sides: int) -> void:
	var axis := (b - a).normalized()
	var x := axis.cross(Vector3.FORWARD).normalized()
	var y := axis.cross(x)
	for i in sides:
		var d0 := x * cos(TAU * i / sides) + y * sin(TAU * i / sides)
		var d1 := x * cos(TAU * (i + 1) / sides) + y * sin(TAU * (i + 1) / sides)
		for q: Array in [[a + d0 * ra, d0], [b + d1 * rb, d1], [a + d1 * ra, d1], [a + d0 * ra, d0], [b + d0 * rb, d0], [b + d1 * rb, d1]]:
			st.set_color(color)
			st.set_uv(Vector2(float(i) / sides, q[0].y / 2.0))
			st.set_uv2(Vector2.ZERO)
			st.set_normal(q[1])
			st.add_vertex(q[0])

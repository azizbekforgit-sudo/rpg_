class_name PersonMesh
## Житель из кубиков, как в Roblox: 15 частей + детали одной сеткой на 16 костях. Данные: assets/people/people.json.
## Один человек = 1 вызов отрисовки. Сетки общие для всех одинаковых людей.

const STUD := 1.0 / 3.571
const BASE_HEIGHT := 5.1
## общий размер всех людей (план 17): фигура прежняя, меняется только это число. 1 = как было
const SIZE := 0.95
const TALL := 6.0 * SIZE ## studs: рост героя, по нему сажают на сиденья
## часть: цвет, размер, центр, сустав, родитель, точка сустава (src/shared/Npc/Models/Rig.luau)
const RIG := [
	["LowerTorso", "torso", Vector3(2, .4, 1), Vector3(0, 2.2, 0), "Root", "", Vector3(0, 2, 0)],
	["UpperTorso", "torso", Vector3(2, 1.6, 1), Vector3(0, 3.2, 0), "Waist", "Root", Vector3(0, 2.4, 0)],
	["Head", "skin", Vector3(2, 1, 1), Vector3(0, 4.5, 0), "Neck", "Waist", Vector3(0, 4, 0)],
	["LeftUpperArm", "larm", Vector3(1, .85, 1), Vector3(-1.5, 3.575, 0), "LeftShoulder", "Waist", Vector3(-1, 3.5, 0)],
	["LeftLowerArm", "larm", Vector3(1, .8, 1), Vector3(-1.5, 2.75, 0), "LeftElbow", "LeftShoulder", Vector3(-1.5, 3.15, 0)],
	["LeftHand", "larm", Vector3(1, .35, 1), Vector3(-1.5, 2.175, 0), "LeftWrist", "LeftElbow", Vector3(-1.5, 2.35, 0)],
	["RightUpperArm", "rarm", Vector3(1, .85, 1), Vector3(1.5, 3.575, 0), "RightShoulder", "Waist", Vector3(1, 3.5, 0)],
	["RightLowerArm", "rarm", Vector3(1, .8, 1), Vector3(1.5, 2.75, 0), "RightElbow", "RightShoulder", Vector3(1.5, 3.15, 0)],
	["RightHand", "rarm", Vector3(1, .35, 1), Vector3(1.5, 2.175, 0), "RightWrist", "RightElbow", Vector3(1.5, 2.35, 0)],
	["LeftUpperLeg", "lleg", Vector3(1, .95, 1), Vector3(-.5, 1.525, 0), "LeftHip", "Root", Vector3(-.5, 2, 0)],
	["LeftLowerLeg", "lleg", Vector3(1, .73, 1), Vector3(-.5, .685, 0), "LeftKnee", "LeftHip", Vector3(-.5, 1.05, 0)],
	["LeftFoot", "lleg", Vector3(1, .32, 1), Vector3(-.5, .16, 0), "LeftAnkle", "LeftKnee", Vector3(-.5, .32, 0)],
	["RightUpperLeg", "rleg", Vector3(1, .95, 1), Vector3(.5, 1.525, 0), "RightHip", "Root", Vector3(.5, 2, 0)],
	["RightLowerLeg", "rleg", Vector3(1, .73, 1), Vector3(.5, .685, 0), "RightKnee", "RightHip", Vector3(.5, 1.05, 0)],
	["RightFoot", "rleg", Vector3(1, .32, 1), Vector3(.5, .16, 0), "RightAnkle", "RightKnee", Vector3(.5, .32, 0)],
]
## порядок частей в деталях (Rig.segments, счёт с 1)
const ORDER := ["UpperTorso", "LowerTorso", "Head", "LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "RightLowerArm", "RightHand",
	"LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot"]

## наряды людей главы (client/NpcView WEAR): цвет торса и рук, шарф, перекрашивать ли ноги
const WEAR := {
	black = {color = [32, 32, 36], scarf = [12, 12, 14], legs = true},
	red = {color = [110, 22, 40], scarf = [190, 24, 30], legs = false},
	shop_red = {color = [206, 28, 48], legs = false}, # супермаркет: зал и кассы, без шарфа
	shop_white = {color = [240, 240, 240], legs = false}, # пекарь и мясник
}

static var people := {}
static var _cache := {}
static var _prims := {} ## вершины простых форм: читать их из Mesh на каждую деталь дорого
static var _plain: StandardMaterial3D
static var _glow: StandardMaterial3D


static func data(id: int) -> Dictionary:
	if people.is_empty():
		people = JSON.parse_string(FileAccess.get_file_as_string("res://assets/people/people.json"))
	return people[str(id)]


## Skeleton3D с сеткой. Кости названы как суставы Roblox, ступни на y = 0, лицо в -Z
static func build(id: int, wear := "") -> Skeleton3D:
	var d := data(id)
	var sk := Skeleton3D.new()
	for r: Array in RIG:
		var b := sk.add_bone(r[4])
		var from := Vector3.ZERO
		if r[5] != "":
			sk.set_bone_parent(b, sk.find_bone(r[5]))
			from = _at(r[5])
		sk.set_bone_rest(b, Transform3D(Basis.IDENTITY, r[6] - from))
	sk.reset_bone_poses()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh_of(id, wear)
	sk.add_child(mi)
	mi.skin = sk.create_skin_from_rest_transforms()
	mi.skeleton = NodePath("..")
	sk.scale = Vector3.ONE * (float(d.height) / BASE_HEIGHT * STUD * SIZE)
	return sk


## сетка одна на всех одинаковых; первая сборка 7-15 мс, поэтому people.gd собирает их на экране загрузки
static func mesh_of(id: int, wear := "") -> ArrayMesh:
	var key := "%d%s" % [id, wear]
	if not _cache.has(key):
		_cache[key] = _mesh(data(id), wear)
	return _cache[key]


static func _at(joint: String) -> Vector3:
	for r: Array in RIG:
		if r[4] == joint:
			return r[6]
	return Vector3.ZERO


static func _mesh(d: Dictionary, wear := "") -> ArrayMesh:
	if _plain == null:
		_plain = StandardMaterial3D.new()
		_plain.vertex_color_use_as_albedo = true
		_plain.vertex_color_is_srgb = true
		_plain.roughness = 0.75
		_glow = _plain.duplicate()
		_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var st := [Part.new(), Part.new()] # обычные детали и светящиеся
	var used := [false, false]
	var center := {}
	for i in RIG.size():
		var r: Array = RIG[i]
		center[r[0]] = [i, r[3]]
		var head: bool = r[0] == "Head"
		_add(st[0], _prim("head" if head else "box"), Transform3D(Basis.from_scale(Vector3.ONE * 1.2 if head else r[2]), r[3]), _dressed(r[0], d[r[1]], wear), i)
		if head and WEAR.has(wear) and WEAR[wear].has("scarf"): # шарф на лице
			_add(st[0], _prim("scarf"), Transform3D(Basis.from_scale(Vector3(1.3, 0.45, 1.3)), r[3] + Vector3(0, -0.28, 0)), WEAR[wear].scarf, i)
		used[0] = true
	for q: Array in d.details:
		var host: Array = center[ORDER[int(q[0]) - 1]]
		var size := Vector3(q[2], q[3], q[4])
		var shape := "box"
		if int(q[1]) == 2:
			shape = "cylinder"
			size = Vector3(size.x, minf(size.y, size.z), minf(size.y, size.z))
		elif int(q[1]) == 3:
			shape = "sphere"
		var turn := Basis.IDENTITY
		if q.size() > 11 and q[9] != null:
			turn = Basis.from_euler(Vector3(q[9], q[10], q[11]) * PI / 180.0, EULER_ORDER_XYZ)
		var b := turn * Basis.from_scale(size)
		if int(q[1]) == 2: # цилиндр Roblox лежит вдоль X
			b = b * Basis(Vector3.BACK, PI / 2)
		var k := 1 if q.size() > 12 and q[12] == 1 else 0
		_add(st[k], _prim(shape), Transform3D(b, host[1] + Vector3(q[5], q[6], q[7])), _dressed(ORDER[int(q[0]) - 1], q[8], wear), host[0])
		used[k] = true
	var out := ArrayMesh.new()
	for k in 2:
		if used[k]:
			st[k].commit(out)
			out.surface_set_material(out.get_surface_count() - 1, _glow if k else _plain)
	return out


## цвет части в наряде: торс и руки (не кисти), у чёрного ещё ноги (не ступни)
static func _dressed(segment: String, rgb: Array, wear: String) -> Array:
	if not WEAR.has(wear):
		return rgb
	var look: Dictionary = WEAR[wear]
	if segment.contains("Torso") or segment.contains("Arm") or (look.legs and segment.contains("Leg")):
		return look.color
	return rgb


static func _prim(shape: String) -> Array:
	if not _prims.has(shape):
		var m: Mesh
		match shape:
			"box":
				m = BoxMesh.new()
			"head":
				m = _round_head()
			"sphere":
				var ball := SphereMesh.new()
				ball.radial_segments = 12
				ball.rings = 6
				m = ball
			_:
				var tube := CylinderMesh.new()
				tube.top_radius = 0.5
				tube.bottom_radius = 0.5
				tube.height = 1.0
				tube.radial_segments = 16 if shape == "scarf" else 12
				tube.rings = 0
				m = tube
		_prims[shape] = m.surface_get_arrays(0)
	return _prims[shape]


## вершины с номерами: общие углы не дублируются, сетка в полтора раза меньше
class Part:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var index := PackedInt32Array()

	func commit(mesh: ArrayMesh) -> void:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_COLOR] = c
		a[Mesh.ARRAY_BONES] = bones
		a[Mesh.ARRAY_WEIGHTS] = weights
		a[Mesh.ARRAY_INDEX] = index
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)


static func _add(st: Part, a: Array, t: Transform3D, rgb: Array, bone: int) -> void:
	var color := Color8(int(rgb[0]), int(rgb[1]), int(rgb[2]))
	var nb := t.basis.inverse().transposed()
	var base := st.v.size()
	var points: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	for i in points.size():
		st.v.append(t * points[i])
		st.n.append((nb * normals[i]).normalized())
		st.c.append(color)
		st.bones.append_array(PackedInt32Array([bone, 0, 0, 0]))
		st.weights.append_array(PackedFloat32Array([1, 0, 0, 0]))
	for i: int in a[Mesh.ARRAY_INDEX]:
		st.index.append(base + i)

## голова Roblox: цилиндр со скруглёнными краями
static func _round_head() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var line := [Vector2(0, -.5), Vector2(.36, -.5), Vector2(.46, -.46), Vector2(.5, -.36), Vector2(.5, .36), Vector2(.46, .46), Vector2(.36, .5), Vector2(0, .5)]
	const N := 16
	for i in line.size() - 1:
		for k in N:
			var a := TAU * k / N
			var b := TAU * (k + 1) / N
			var p: Array = []
			for q: Array in [[i, a], [i + 1, a], [i + 1, b], [i, b]]:
				p.append(Vector3(cos(q[1]) * line[q[0]].x, line[q[0]].y, sin(q[1]) * line[q[0]].x))
			for v: Vector3 in [p[0], p[2], p[1], p[0], p[3], p[2]]: # наружу, иначе сквозь затылок видно лицо
				st.add_vertex(v)
	st.index()
	st.generate_normals()
	return st.commit()

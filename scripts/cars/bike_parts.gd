extends RefCounted
## Модели двухколёсных (PLAN.md, пункт 16). Велосипед готовый (velosiped.glb), скутер, самокат и скейт
## из коробок и цилиндров. Начало: на земле посередине между колёсами, вперёд -Z. Красится только рама.
## Колёса отдельно: "WheelF", "WheelR" крутятся вокруг своей X. Руль "Steer" поворачивается вокруг Y.

## радиус колеса и половина базы, м
const SIZE := {
	bike = {radius = 0.326, half = 0.525},
	moped = {radius = 0.2, half = 0.6},
	kick = {radius = 0.1, half = 0.42},
	skate = {radius = 0.04, half = 0.27},
}
const STOCK := {bike = Color(0.15, 0.35, 0.6), moped = Color(0.7, 0.1, 0.1), kick = Color(0.1, 0.5, 0.4), skate = Color(0.85, 0.5, 0.1)}
const BICYCLE := "res://assets/props/new/velosiped.glb"

static var _meshes := {} ## "вид деталь" -> ArrayMesh
static var _materials := {} ## "dark" | "metal" | "lamp" | "blink" | цвет -> материал


static func _material(key: String) -> StandardMaterial3D:
	if not _materials.has(key):
		var m := StandardMaterial3D.new()
		m.roughness = 0.6
		match key:
			"dark":
				m.albedo_color = Color(0.05, 0.05, 0.06)
				m.roughness = 0.9
			"metal":
				m.albedo_color = Color(0.6, 0.62, 0.65)
				m.metallic = 0.6
				m.roughness = 0.35
			"lamp":
				m.albedo_color = Color(0.95, 0.95, 0.85)
				m.emission = Color(1.0, 0.95, 0.75)
				m.emission_energy_multiplier = 2.0
			"blink":
				m.albedo_color = Color(0.9, 0.5, 0.05)
				m.emission = Color(1.0, 0.55, 0.0)
				m.emission_energy_multiplier = 2.5
			_:
				m.albedo_color = Color.html(key)
		_materials[key] = m
	return _materials[key]


## свои копии фары и поворотника: горят у каждого по отдельности
static func own(key: String) -> StandardMaterial3D:
	return _material(key).duplicate()


static func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


static func _tube(radius: float, length: float, sides := 8) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = radius
	m.bottom_radius = radius
	m.height = length
	m.radial_segments = sides
	m.rings = 0
	return m


## палка от a до b
static func _rod(a: Vector3, b: Vector3, radius: float) -> Array:
	var d := b - a
	var turn := Basis(Quaternion(Vector3.UP, d.normalized()))
	return [_tube(radius, d.length(), 6), Transform3D(turn, (a + b) * 0.5)]


static func _at(mesh: Mesh, pos: Vector3, tilt := 0.0) -> Array:
	return [mesh, Transform3D(Basis(Vector3.RIGHT, tilt), pos)]


## list: {материал: [[mesh, transform], ...]} -> одна сетка, по поверхности на материал
static func _merge(id: String, list: Dictionary) -> ArrayMesh:
	if _meshes.has(id):
		return _meshes[id]
	var out := ArrayMesh.new()
	for key: String in list:
		var st := SurfaceTool.new()
		for item: Array in list[key]:
			st.append_from(item[0], 0, item[1])
		st.commit(out)
		var i := out.get_surface_count() - 1
		out.surface_set_name(i, key)
		if key != "paint":
			out.surface_set_material(i, _material(key))
	_meshes[id] = out
	return out


static func _wheel(kind: String) -> ArrayMesh:
	var r: float = SIZE[kind].radius
	var width: float = {moped = 0.1, kick = 0.045, skate = 0.05}[kind]
	var side := Basis(Vector3.BACK, PI / 2)
	var list := {dark = [[_tube(r, width, 12), Transform3D(side, Vector3.ZERO)]]}
	if kind == "skate": # две пары колёсиков на оси
		list.dark = [[_tube(r, width, 10), Transform3D(side, Vector3(-0.09, 0, 0))],
			[_tube(r, width, 10), Transform3D(side, Vector3(0.09, 0, 0))]]
		list.metal = [[_box(Vector3(0.18, 0.018, 0.018)), Transform3D.IDENTITY]]
	else: # ступица с полоской: видно, что крутится
		list.metal = [[_box(Vector3(width + 0.01, r * 1.1, r * 0.18)), Transform3D.IDENTITY]]
	return _merge(kind + " wheel", list)


static func _mesh(name_: String, mesh: Mesh, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = name_
	mi.mesh = mesh
	mi.position = at
	return mi


static func _pivot(name_: String, at: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = name_
	n.position = at
	return n


static func _moped(root: Node3D) -> void:
	var r: float = SIZE.moped.radius
	var h: float = SIZE.moped.half
	var body := {
		paint = [_at(_box(Vector3(0.3, 0.26, 0.55)), Vector3(0, 0.5, 0.32)), # под сиденьем
			_at(_box(Vector3(0.28, 0.07, 0.42)), Vector3(0, 0.3, -0.12)), # площадка для ног
			_at(_box(Vector3(0.32, 0.55, 0.09)), Vector3(0, 0.56, -0.36), 0.28), # щиток
			_at(_box(Vector3(0.14, 0.07, 0.34)), Vector3(0, r * 2 + 0.03, h))], # крыло
		dark = [_at(_box(Vector3(0.24, 0.09, 0.56)), Vector3(0, 0.72, 0.3)), # сиденье
			_at(_tube(0.045, 0.45), Vector3(0.13, 0.27, 0.48), PI / 2)], # глушитель
		lamp = [_at(_box(Vector3(0.1, 0.05, 0.03)), Vector3(0, 0.62, 0.61))],
	}
	root.add_child(_mesh("Body", _merge("moped body", body), Vector3.ZERO))
	var steer := _pivot("Steer", Vector3(0, 0.75, -0.45))
	var front := Vector3(0, r - 0.75, -h + 0.45)
	var bar := {
		metal = [_rod(Vector3(-0.07, 0, 0), front + Vector3(-0.07, 0, 0), 0.02),
			_rod(Vector3(0.07, 0, 0), front + Vector3(0.07, 0, 0), 0.02),
			_rod(Vector3(0, -0.05, 0), Vector3(0, 0.22, 0.03), 0.022)],
		paint = [_at(_box(Vector3(0.2, 0.17, 0.14)), Vector3(0, 0.18, 0)),
			_at(_box(Vector3(0.14, 0.06, 0.3)), front + Vector3(0, r + 0.02, 0))],
		dark = [_rod(Vector3(-0.3, 0.23, 0.03), Vector3(0.3, 0.23, 0.03), 0.022)],
	}
	steer.add_child(_mesh("Bar", _merge("moped bar", bar), Vector3.ZERO))
	steer.add_child(_mesh("Lamp", _merge("moped lamp", {lamp = [_at(_box(Vector3(0.12, 0.09, 0.03)), Vector3(0, 0.18, -0.08))]}), Vector3.ZERO))
	var blink := _merge("moped blink", {blink = [_at(_box(Vector3(0.06, 0.04, 0.04)), Vector3.ZERO)]})
	for side: int in [-1, 1]:
		var id := "BlinkL" if side < 0 else "BlinkR"
		steer.add_child(_mesh(id, blink, Vector3(side * 0.19, 0.15, -0.05)))
		root.add_child(_mesh(id + "Back", blink, Vector3(side * 0.13, 0.6, 0.6)))
	steer.add_child(_mesh("WheelF", _wheel("moped"), front))
	root.add_child(steer)
	root.add_child(_mesh("WheelR", _wheel("moped"), Vector3(0, r, h)))


static func _kick(root: Node3D) -> void:
	var r: float = SIZE.kick.radius
	var h: float = SIZE.kick.half
	var body := {
		paint = [_at(_box(Vector3(0.15, 0.035, 0.62)), Vector3(0, 0.13, 0.02)),
			_rod(Vector3(0, 0.14, -0.28), Vector3(0, 0.24, -0.36), 0.025)],
		dark = [_at(_box(Vector3(0.13, 0.008, 0.56)), Vector3(0, 0.151, 0.02)),
			_at(_box(Vector3(0.08, 0.025, 0.16)), Vector3(0, r * 2 + 0.01, h))],
	}
	root.add_child(_mesh("Body", _merge("kick body", body), Vector3.ZERO))
	var steer := _pivot("Steer", Vector3(0, 0.24, -0.36))
	var front := Vector3(0, r - 0.24, -h + 0.36)
	var bar := {
		metal = [_rod(front, Vector3.ZERO, 0.022), _rod(Vector3.ZERO, Vector3(0, 0.74, 0.07), 0.022)],
		dark = [_rod(Vector3(-0.22, 0.74, 0.07), Vector3(0.22, 0.74, 0.07), 0.022)],
	}
	steer.add_child(_mesh("Bar", _merge("kick bar", bar), Vector3.ZERO))
	steer.add_child(_mesh("WheelF", _wheel("kick"), front))
	root.add_child(steer)
	root.add_child(_mesh("WheelR", _wheel("kick"), Vector3(0, r, h)))


static func _skate(root: Node3D) -> void:
	var r: float = SIZE.skate.radius
	var h: float = SIZE.skate.half
	var body := {
		paint = [_at(_box(Vector3(0.21, 0.018, 0.62)), Vector3(0, 0.105, 0)),
			_at(_box(Vector3(0.21, 0.018, 0.11)), Vector3(0, 0.122, -0.355), 0.35),
			_at(_box(Vector3(0.21, 0.018, 0.11)), Vector3(0, 0.122, 0.355), -0.35)],
		dark = [_at(_box(Vector3(0.2, 0.004, 0.6)), Vector3(0, 0.116, 0))], # шкурка
		metal = [_at(_box(Vector3(0.07, 0.055, 0.05)), Vector3(0, 0.07, -h)),
			_at(_box(Vector3(0.07, 0.055, 0.05)), Vector3(0, 0.07, h))],
	}
	root.add_child(_mesh("Body", _merge("skate body", body), Vector3.ZERO))
	root.add_child(_mesh("WheelF", _wheel("skate"), Vector3(0, r, -h)))
	root.add_child(_mesh("WheelR", _wheel("skate"), Vector3(0, r, h)))


static func build(kind: String, color: Variant = null) -> Node3D:
	var root: Node3D
	if kind == "bike":
		root = (load(BICYCLE) as PackedScene).instantiate()
	else:
		root = Node3D.new()
		match kind:
			"moped": _moped(root)
			"kick": _kick(root)
			_: _skate(root)
	root.name = "Model"
	paint(root, color if color != null else STOCK[kind])
	return root


## красит только раму: поверхности "paint" своих моделей и материал Paint велосипеда
static func paint(root: Node3D, color: Color) -> void:
	var own_paint := _material(color.to_html())
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := mi.mesh as ArrayMesh
		if mesh == null:
			continue
		for i in mesh.get_surface_count():
			var m := mesh.surface_get_material(i)
			if mesh.surface_get_name(i) == "paint" or (m != null and m.resource_name == "Paint"):
				mi.set_surface_override_material(i, own_paint)

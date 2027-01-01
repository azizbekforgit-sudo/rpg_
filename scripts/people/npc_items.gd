class_name NpcItems
## Что прохожий несёт (план 21, задача 19): сумка, пакеты, портфель, рюкзак, лепёшки, цветы, телефон, зонт. Всё из кубиков кодом.
## Какая вещь, решает карточка NpcLife (life.item). put() вешает на кости скелета PersonMesh, hold() ставит руки после Pose.compute.
## Размеры в единицах фигуры: рост 5,1, кисть 1 × 0,35 × 1.

const KINDS := ["bag", "bags", "case", "pack", "bread", "flowers", "phone", "umbrella"]
const HIDE := ["Down", "Fall", "Fight", "HandsUp", "Cower", "Stagger", "Dodge"] ## тут руки заняты другим
const SEEN := 55.0 ## м: дальше вещь не рисуем
const HAND := Vector3(0, -0.175, 0) ## середина кисти от сустава
const BAGS := [Color8(206, 60, 48), Color8(58, 112, 178), Color8(232, 232, 226), Color8(74, 142, 82), Color8(226, 172, 60)]
const PACKS := [Color8(46, 58, 86), Color8(120, 44, 48), Color8(58, 82, 62), Color8(40, 40, 44)]
const SHADES := [Color8(196, 52, 84), Color8(72, 118, 170), Color8(238, 196, 92), Color8(120, 92, 150)]
const PETALS := [Color8(216, 40, 60), Color8(244, 214, 90), Color8(238, 236, 240), Color8(222, 120, 168)]

static var _meshes := {}
static var _busy := {} ## модель -> {L, R, back}: что занято деталями самой фигуры
static var _paint: StandardMaterial3D


const LUGGAGE := ["bag", "bags", "case"] ## можно поставить на землю
const CALLS := ["phone", "glance", "look", "photo"]


## что видно сейчас. "bag+phone": сумка в левой, телефон в правой; "bag|down": стоит у ног, "bag|sit": у ног сидящего
static func shown(npc: Variant, anim: String) -> String:
	if npc.seat >= 0 or npc.state in HIDE:
		return ""
	var item: String = npc.life.get("item", "")
	if anim in CALLS:
		if item == "pack" or (item in LUGGAGE and anim != "photo" and not busy(npc.model).L):
			return item + "+phone"
		return item + "|down+phone" if item in LUGGAGE else "phone"
	if anim == "" or item == "pack" or (anim == "watch" and item in LUGGAGE):
		return item
	if item in LUGGAGE: # сидит, ест, метёт: руки нужны
		return item + ("|sit" if anim == "sit" else "|down")
	return ""


## у модели уже нарисовано что-то в руке или на спине
static func busy(model: int) -> Dictionary:
	if not _busy.has(model):
		var out := {L = false, R = false, back = false}
		for q: Array in PersonMesh.data(model).details:
			var part: String = PersonMesh.ORDER[int(q[0]) - 1]
			var far := Vector3(absf(q[5]) + q[2] * 0.5, absf(q[6]) + q[3] * 0.5, absf(q[7]) + q[4] * 0.5)
			if part in ["LeftHand", "RightHand"] and (far.x > 0.7 or far.y > 0.45 or far.z > 0.7):
				out["L" if part == "LeftHand" else "R"] = true
			elif part == "UpperTorso" and q[7] > 0.55 and q[3] > 0.8 and q[2] > 0.8:
				out.back = true
		_busy[model] = out
	return _busy[model]


## в какой руке вещь: "R", "L" или "" (обе заняты)
static func side(item: String, model: int) -> String:
	var b := busy(model)
	if item == "phone": # поза звонка только для правой руки
		return "" if b.R else "R"
	var first := "L" if item == "bread" else "R"
	var other := "R" if first == "L" else "L"
	return first if not b[first] else (other if not b[other] else "")


## повесить вещь на скелет; возвращает узлы, их же потом снять через drop()
static func put(sk: Skeleton3D, item: String, model: int, tint: int) -> Array:
	if "+" in item:
		var all := []
		for part: String in item.split("+"):
			all.append_array(put(sk, part + "|left" if part in LUGGAGE else part, model, tint))
		return all
	var place := item.get_slice("|", 1) if "|" in item else ""
	item = item.get_slice("|", 0)
	if item not in KINDS:
		return []
	if place in ["down", "sit"]:
		return _stand(sk, "bag" if item == "bags" else item, BAGS[tint % BAGS.size()], Vector3(0.95, 1.65 if item != "case" else 1.2, -0.3) if place == "down" else Vector3(0.95, 1.3 if item != "case" else 0.85, -1.5))
	if item == "pack":
		return [] if busy(model).back else [_hang(sk, "Waist", _mesh("pack", PACKS[tint % PACKS.size()]), Transform3D(Basis.IDENTITY, Vector3(0, 0.85, 0.82)))]
	var hands: Array = ["R", "L"].filter(func(h: String) -> bool: return not busy(model)[h]) if item == "bags" else ["L" if place == "left" else side(item, model)]
	if place == "left":
		hands = ["L"]
	var out := []
	for h: String in hands:
		if h == "":
			continue
		var color: Color = BAGS[(tint + (1 if h == "L" else 0)) % BAGS.size()]
		match item:
			"flowers": color = PETALS[tint % PETALS.size()]
			"umbrella": color = SHADES[tint % SHADES.size()]
		var at := Transform3D(Basis.IDENTITY, HAND)
		if item in ["bread", "flowers", "umbrella"]: # рука согнута: вещь стоит прямо, хотя кисть наклонена
			var bent: Array = ARM[item]
			at.basis = Basis(Vector3.RIGHT, -deg_to_rad(bent[0] + bent[1]))
			if item == "umbrella": # чуть к голове
				at.basis = at.basis * Basis(Vector3.BACK, 0.2 if h == "R" else -0.2)
		out.append(_hang(sk, "RightWrist" if h == "R" else "LeftWrist", _mesh("bag" if item == "bags" else item, color), at))
	return out


## вещь стоит рядом с человеком; at в единицах фигуры, высота ручки
static func _stand(sk: Skeleton3D, item: String, color: Color, at: Vector3) -> Array:
	var m := MeshInstance3D.new()
	m.mesh = _mesh(item, color)
	m.position = at
	m.visibility_range_end = SEEN
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sk.add_child(m)
	return [m]


static func drop(nodes: Array) -> void:
	for n: Node in nodes:
		if is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.queue_free()


## плечо и локоть, градусы: вперёд
const ARM := {bread = [18, 72], flowers = [22, 78], umbrella = [30, 92]}


## руки под вещь; frame это поза из Pose.compute
static func hold(frame: Dictionary, item: String, model: int) -> void:
	if "|" in item: # стоит на земле
		return
	if "+" in item:
		if item.get_slice("+", 0) in LUGGAGE: # сумка в опущенной левой
			frame.LeftShoulder = frame.get("LeftShoulder", Vector3.ZERO) * 0.35
			frame.LeftElbow = Vector3(6, 0, 0)
		return
	match item:
		"", "pack", "phone":
			return
		"bags":
			for name: String in ["LeftShoulder", "RightShoulder"]:
				frame[name] = frame.get(name, Vector3.ZERO) * 0.35
			frame.LeftElbow = Vector3(6, 0, 0)
			frame.RightElbow = Vector3(6, 0, 0)
			return
	var h := side(item, model)
	if h == "":
		return
	var arm := "Right" if h == "R" else "Left"
	if ARM.has(item):
		frame[arm + "Shoulder"] = Vector3(ARM[item][0], 0, 0)
		frame[arm + "Elbow"] = Vector3(ARM[item][1], 0, 0)
	else: # сумка и портфель: рука почти не машет
		frame[arm + "Shoulder"] = frame.get(arm + "Shoulder", Vector3.ZERO) * 0.35
		frame[arm + "Elbow"] = Vector3(6, 0, 0)


static func _hang(sk: Skeleton3D, bone: String, mesh: Mesh, at: Transform3D) -> BoneAttachment3D:
	var b := BoneAttachment3D.new()
	b.bone_name = bone
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.transform = at
	m.visibility_range_end = SEEN
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.add_child(m)
	sk.add_child(b)
	return b


# ---------------------------------------------------------------- сетки: одна на вещь и цвет

static func _mesh(item: String, color: Color) -> ArrayMesh:
	var key := "%s%s" % [item, color.to_html(false)]
	if not _meshes.has(key):
		_meshes[key] = _build(item, color)
	return _meshes[key]


static func _build(item: String, color: Color) -> ArrayMesh:
	var b := Build.new()
	var dark := color.darkened(0.35)
	match item:
		"bag":
			for x: float in [-0.12, 0.12]: # ручки
				b.box(Vector3(x, -0.4, 0.28), Vector3(0.05, 0.6, 0.05), dark)
				b.box(Vector3(x, -0.4, -0.28), Vector3(0.05, 0.6, 0.05), dark)
			b.box(Vector3(0, -1.15, 0), Vector3(0.42, 1.0, 0.95), color)
			b.box(Vector3(0.02, -0.63, 0.1), Vector3(0.3, 0.14, 0.5), Color8(88, 148, 70)) # зелень сверху
		"case":
			var skin := Color8(78, 50, 34)
			b.box(Vector3(0, -0.28, 0), Vector3(0.12, 0.12, 0.42), Color8(40, 28, 22))
			b.box(Vector3(0, -0.76, 0), Vector3(0.36, 0.85, 1.25), skin)
			b.box(Vector3(0, -0.5, 0), Vector3(0.4, 0.08, 1.27), Color8(52, 34, 24))
			for z: float in [-0.35, 0.35]:
				b.box(Vector3(0, -0.55, z), Vector3(0.42, 0.16, 0.1), Color8(196, 168, 92))
		"pack":
			b.box(Vector3.ZERO, Vector3(1.45, 1.55, 0.6), color)
			b.box(Vector3(0, -0.3, 0.36), Vector3(1.1, 0.7, 0.2), dark)
			b.box(Vector3(0, 0.8, 0), Vector3(1.2, 0.12, 0.5), dark)
			for x: float in [-0.62, 0.62]: # лямки спереди
				b.box(Vector3(x, 0.05, -1.36), Vector3(0.22, 1.45, 0.05), dark)
				b.box(Vector3(x, 0.8, -0.82), Vector3(0.22, 0.05, 1.1), dark)
		"bread": # три лепёшки на ладони
			for i in 3:
				var y := 0.6 + i * 0.15
				b.tube(Vector3(0.03 * i, y, -0.35), 0.62, 0.62, 0.12, Color8(214, 158, 84), 12)
				b.tube(Vector3(0.03 * i, y + 0.065, -0.35), 0.3, 0.3, 0.02, Color8(176, 112, 52), 10)
		"flowers":
			b.tube(Vector3(0, 0.75, -0.2), 0.42, 0.1, 1.1, Color8(236, 232, 222), 8)
			for i in 7:
				var a := i * TAU / 6.0
				var out := Vector3(cos(a), 0, sin(a)) * 0.28 if i < 6 else Vector3.ZERO
				b.box(Vector3(0, 1.38 + (0.12 if i == 6 else 0.0), -0.2) + out, Vector3.ONE * 0.27, color if i % 3 else color.lightened(0.25))
				b.box(Vector3(0, 1.22, -0.2) + out * 1.2, Vector3(0.12, 0.14, 0.12), Color8(70, 128, 62))
		"phone":
			b.box(Vector3(0, -0.42, -0.2), Vector3(0.44, 0.86, 0.1), Color8(28, 30, 36))
			b.box(Vector3(0, -0.42, -0.26), Vector3(0.38, 0.74, 0.03), Color8(120, 170, 214))
		"umbrella":
			b.tube(Vector3(0, 1.2, 0), 0.05, 0.05, 2.9, Color8(60, 60, 64), 6)
			b.box(Vector3(0, -0.25, 0), Vector3(0.14, 0.3, 0.14), Color8(80, 52, 36))
			b.tube(Vector3(0, 2.55, 0), 0.06, 1.75, 0.62, color, 10)
			b.tube(Vector3(0, 2.2, 0), 1.75, 1.7, 0.08, dark, 10)
			b.tube(Vector3(0, 2.95, 0), 0.04, 0.04, 0.25, Color8(60, 60, 64), 6)
	return b.done()


class Build:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var index := PackedInt32Array()

	func add(mesh: PrimitiveMesh, at: Vector3, color: Color) -> void:
		var a := mesh.get_mesh_arrays()
		var base := v.size()
		for p: Vector3 in a[Mesh.ARRAY_VERTEX]:
			v.append(p + at)
			c.append(color)
		n.append_array(a[Mesh.ARRAY_NORMAL])
		for i: int in a[Mesh.ARRAY_INDEX]:
			index.append(base + i)

	func box(at: Vector3, size: Vector3, color: Color) -> void:
		var m := BoxMesh.new()
		m.size = size
		add(m, at, color)

	## цилиндр или конус вдоль Y: радиусы сверху и снизу
	func tube(at: Vector3, top: float, bottom: float, high: float, color: Color, sides: int) -> void:
		var m := CylinderMesh.new()
		m.top_radius = top
		m.bottom_radius = bottom
		m.height = high
		m.radial_segments = sides
		m.rings = 0
		add(m, at, color)

	func done() -> ArrayMesh:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_COLOR] = c
		a[Mesh.ARRAY_INDEX] = index
		var out := ArrayMesh.new()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		if NpcItems._paint == null:
			NpcItems._paint = StandardMaterial3D.new()
			NpcItems._paint.vertex_color_use_as_albedo = true
			NpcItems._paint.vertex_color_is_srgb = true
			NpcItems._paint.roughness = 0.9
			NpcItems._paint.cull_mode = BaseMaterial3D.CULL_DISABLED # купол зонта видно и снизу
		out.surface_set_material(0, NpcItems._paint)
		return out

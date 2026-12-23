class_name TreeMesh
## Модели деревьев Навои, строятся кодом (S1_GREEN, задача 7). Плоские грани, объём цветом вершин.
## UV.x = 1 у листвы: её красит оттенок экземпляра и качает ветер.

enum { CHINAR, KARAGACH, POPLAR, MULBERRY, SPRUCE, BUSH }
const HEIGHT := [10.5, 7.0, 12.5, 5.0, 6.0, 1.1] ## м, середина разброса из плана
const WIDTH := [6.4, 5.0, 2.4, 5.0, 2.8, 1.6]
const TRUNK_R := [0.28, 0.2, 0.2, 0.17, 0.18, 0.0]

const TOP := Color8(112, 140, 58)
const MID := Color8(78, 110, 44)
const LOW := Color8(48, 72, 34)
const BARK := [Color8(168, 156, 136), Color8(98, 74, 54), Color8(120, 108, 88), Color8(92, 68, 50), Color8(84, 62, 46), Color8(84, 62, 46)]
const WHITE := Color8(226, 224, 216)
const SUN := Vector3(-0.6, 0.5, 0.6)


## порода по виду из green.json, номеру и самому частому стволу куска (вдоль улицы одна порода)
static func species(id: int, kind: int, street: float) -> int:
	if kind == 1:
		return SPRUCE
	if kind == 2:
		return BUSH
	if street >= 1.45:
		return KARAGACH if id % 17 == 5 else CHINAR
	if id % 8 == 3:
		return POPLAR
	if street >= 1.15:
		return MULBERRY if id % 19 == 7 else KARAGACH
	return MULBERRY


static func build(kind: int, variant: int, lod: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 * (kind + 1) + variant
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h: float = HEIGHT[kind]
	var w: float = WIDTH[kind]
	if kind == BUSH:
		_blob(st, rng, Vector3(0, h * 0.5, 0), Vector3(w, h, w) * 0.5, 1 if lod == 0 else 0, 0.0, h)
	elif kind == SPRUCE:
		_trunk(st, rng, kind, h * 0.35, lod)
		var tiers: int = [5, 3, 2][lod]
		var sides: int = [12, 8, 5][lod]
		for i in tiers:
			var f := float(i) / tiers
			var y := h * (0.16 + f * 0.7)
			_cone(st, rng, y, minf(h, y + h * 0.95 / tiers + h * 0.1), w * 0.5 * (1.0 - f * 0.65), sides, h)
	else:
		var crown := h * 0.64
		var centre := Vector3(0, crown, 0)
		var trunk_top := h * (0.5 if kind != POPLAR else 0.2)
		_trunk(st, rng, kind, trunk_top, lod)
		var blobs: int = [[9, 8, 7], [7, 6, 6], [6, 5, 5], [6, 6, 5]][kind][variant % 3]
		if lod == 1:
			blobs = 3
		for i in blobs:
			var off := Vector3.ZERO
			var r := Vector3.ZERO
			if kind == POPLAR: # узкая свеча
				var f := float(i) / (blobs - 1)
				off.y = lerpf(h * 0.28, h * 0.86, f) - crown
				var thick := w * 0.5 * (0.55 + 0.45 * sin(PI * (0.15 + f * 0.75)))
				r = Vector3(thick, h * (0.3 if lod == 1 else 0.14), thick)
			else:
				var a := TAU * i / maxi(blobs - 1, 1) + rng.randf() * 0.5
				var out := 0.0 if i == 0 else w * (0.24 if lod == 0 else 0.2)
				var up := h * 0.14 if i == 0 else rng.randf_range(-0.09, 0.09) * h
				if kind == MULBERRY: # крона зонтом
					up *= 0.45
				off = Vector3(cos(a) * out, up, sin(a) * out)
				var size := w * rng.randf_range(0.24, 0.3) * (1.0 if lod == 0 else 1.3)
				r = Vector3(size, size * (0.55 if kind == MULBERRY else 0.8), size)
			_blob(st, rng, centre + off, r, 1, h * 0.38, h)
			if lod == 0 and kind != POPLAR and i >= 1 and i <= 4: # ветки уходят в крону
				_tube(st, BARK[kind], Vector3(0, trunk_top * 0.82, 0), centre + off * 0.8, TRUNK_R[kind] * 0.5, 0.04, 5)
	return st.commit()


## дальняя модель одна на всех: высота и ширина 1, породу задают масштаб и оттенок
static func build_far() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_tube(st, BARK[KARAGACH], Vector3.ZERO, Vector3(0, 0.45, 0), 0.04, 0.03, 3)
	_blob(st, rng, Vector3(0, 0.64, 0), Vector3(0.5, 0.36, 0.5), 0, 0.3, 1.0)
	return st.commit()


static func triangles(mesh: ArrayMesh) -> int:
	return (mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3, color: Color, leaf: float) -> void:
	var n := (c - a).cross(b - a)
	if n.dot(outward) < 0.0: # лицевая сторона в Godot идёт по часовой
		var swap := b
		b = c
		c = swap
		n = -n
	n = n.normalized()
	for v: Vector3 in [a, b, c]:
		st.set_color(color.srgb_to_linear())
		st.set_uv(Vector2(leaf, 0))
		st.set_normal(n)
		st.add_vertex(v)


## цвет грани листвы: низ и середина темнее, верх и сторона солнца светлее и теплее
static func _shade(point: Vector3, normal: Vector3, low: float, high: float) -> Color:
	var t := clampf((point.y - low) / maxf(high - low, 0.1) * 0.75 + normal.dot(SUN.normalized()) * 0.3 + 0.1, 0.0, 1.0)
	return LOW.lerp(MID, t * 2.0) if t < 0.5 else MID.lerp(TOP, t * 2.0 - 1.0)


## икосфера, сплющенная и искажённая шумом: split 0 = 20 граней, 1 = 80
static func _blob(st: SurfaceTool, rng: RandomNumberGenerator, at: Vector3, r: Vector3, split: int, low: float, high: float) -> void:
	var t := (1.0 + sqrt(5.0)) / 2.0
	var base: Array[Vector3] = []
	for v: Vector3 in [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0), Vector3(0, -1, t), Vector3(0, 1, t),
			Vector3(0, -1, -t), Vector3(0, 1, -t), Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]:
		base.append(v.normalized())
	var faces: Array = []
	for f: Array in [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
			[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]:
		var a := base[f[0]]
		var b := base[f[1]]
		var c := base[f[2]]
		if split == 0:
			faces.append([a, b, c])
			continue
		var ab := (a + b).normalized()
		var bc := (b + c).normalized()
		var ca := (c + a).normalized()
		faces.append_array([[a, ab, ca], [ab, b, bc], [ca, bc, c], [ab, bc, ca]])
	var phase := rng.randf() * 10.0
	for f: Array in faces:
		var p: Array[Vector3] = []
		for v: Vector3 in f: # шум по направлению: общие вершины смещаются одинаково
			p.append(at + v * r * (1.0 + 0.17 * sin(v.x * 5.1 + phase) * sin(v.y * 4.3 + phase * 2.0) + 0.09 * sin(v.z * 7.7 + phase)))
		var mid := (p[0] + p[1] + p[2]) / 3.0
		var out := mid - at
		_tri(st, p[0], p[1], p[2], out, _shade(mid, (out / r).normalized(), low, high), 1.0)


static func _cone(st: SurfaceTool, rng: RandomNumberGenerator, y: float, top: float, radius: float, sides: int, height: float) -> void:
	var rim: Array[Vector3] = []
	var turn := rng.randf() * TAU
	for i in sides: # рваный край: через один дальше и ниже
		var a := turn + TAU * i / sides
		var k := 1.0 if i % 2 == 0 else 0.74
		rim.append(Vector3(cos(a) * radius * k, y - (radius * 0.12 if i % 2 == 0 else 0.0), sin(a) * radius * k))
	var tip := Vector3(0, top, 0)
	for i in sides:
		var a := rim[i]
		var b := rim[(i + 1) % sides]
		var mid := (a + b + tip) / 3.0
		var out := Vector3(mid.x, radius * 0.5, mid.z)
		_tri(st, a, b, tip, out, _shade(mid, out.normalized(), 0.0, height).darkened(0.12), 1.0)
		_tri(st, a, b, Vector3(0, y + 0.1, 0), Vector3.DOWN, LOW.darkened(0.3), 1.0)


static func _trunk(st: SurfaceTool, rng: RandomNumberGenerator, kind: int, top: float, lod: int) -> void:
	var sides: int = [8, 4, 3][lod]
	var r: float = TRUNK_R[kind]
	var bend := Vector3(rng.randf_range(-0.15, 0.15), 0, rng.randf_range(-0.15, 0.15))
	var white := minf(1.2, top * 0.6)
	_tube(st, WHITE, Vector3.ZERO, Vector3(0, white, 0), r * 1.3, r, sides) # побелка
	var mid := Vector3(0, lerpf(white, top, 0.5), 0) + bend
	_tube(st, BARK[kind], Vector3(0, white, 0), mid, r, r * 0.85, sides)
	_tube(st, BARK[kind], mid, Vector3(0, top, 0), r * 0.85, r * 0.6, sides)


static func _tube(st: SurfaceTool, color: Color, a: Vector3, b: Vector3, ra: float, rb: float, sides: int) -> void:
	var axis := (b - a).normalized()
	var x := axis.cross(Vector3.FORWARD).normalized()
	var y := axis.cross(x)
	for i in sides:
		var d0 := x * cos(TAU * i / sides) + y * sin(TAU * i / sides)
		var d1 := x * cos(TAU * (i + 1) / sides) + y * sin(TAU * (i + 1) / sides)
		_tri(st, a + d0 * ra, a + d1 * ra, b + d1 * rb, d0 + d1, color, 0.0)
		_tri(st, a + d0 * ra, b + d1 * rb, b + d0 * rb, d0 + d1, color, 0.0)

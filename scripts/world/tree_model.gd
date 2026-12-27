class_name TreeModel
## Деревья Навои 2026: ствол и ветви из трубок, крона из карточек с листьями (assets/trees/leaves.png, рисует tools/port/leaves.py).
## Приём GTA V и большинства открытых миров: мало треугольников, силуэт рваный, нормали листвы от центра кроны, поэтому свет ложится мягко.
## COLOR: оттенок и затенение внутри кроны. UV2.x = 1 у листвы: её красит оттенок экземпляра и качает ветер.

enum { CHINAR, KARAGACH, POPLAR, MULBERRY, SPRUCE, BUSH, CATALPA }
const HEIGHT := [10.5, 8.0, 12.5, 6.0, 6.0, 1.1, 7.5] ## м
const WIDTH := [8.4, 7.2, 3.0, 6.2, 2.8, 1.6, 6.6]
const TRUNK_R := [0.24, 0.17, 0.18, 0.15, 0.16, 0.0, 0.15]
const CELL := [0, 1, 3, 2, 1, 1, 2] ## столбец в атласе
const CLEAR := [0.30, 0.28, 0.12, 0.30, 0.0, 0.0, 0.32] ## доля высоты, где начинается крона
const CARDS := [46, 46, 52, 40, 0, 9, 42] ## карточек вблизи; средняя модель берёт 16
const MID := Color8(104, 132, 56)
const BARK := [Color8(176, 164, 142), Color8(98, 78, 60), Color8(128, 116, 96), Color8(96, 74, 56), Color8(84, 62, 46), Color8(84, 62, 46), Color8(116, 98, 78)]
const WHITE := Color8(230, 228, 220)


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
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 * (kind + 1) + variant * 31
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h: float = HEIGHT[kind]
	var w: float = WIDTH[kind]
	if kind == SPRUCE:
		_spruce(st, rng, h, w, lod)
	elif kind == BUSH:
		for i in (int(CARDS[kind]) if lod == 0 else 4):
			var a: float = TAU * i / 5.0 + rng.randf()
			var at := Vector3(cos(a) * w * 0.2, h * (0.45 + 0.2 * (i % 3 - 1)), sin(a) * w * 0.2)
			_card(st, rng, kind, at, Vector3(0, h * 0.2, 0), Vector3(w, h, w) * 0.5, w * 0.72, 0.8)
	else:
		_broad(st, rng, kind, h, w, lod)
	return st.commit()


static func _broad(st: SurfaceTool, rng: RandomNumberGenerator, kind: int, h: float, w: float, lod: int) -> void:
	var low: float = h * CLEAR[kind]
	var r: float = TRUNK_R[kind]
	var sides: int = [8, 4][lod]
	var lean := Vector3(rng.randf_range(-0.25, 0.25), 0, rng.randf_range(-0.25, 0.25))
	var fork := Vector3(0, low * 1.15, 0) + lean
	_tube(st, WHITE, Vector3.ZERO, Vector3(0, 1.1, 0) + lean * 0.4, r * 1.35, r, sides) # побелка
	_tube(st, BARK[kind], Vector3(0, 1.1, 0) + lean * 0.4, fork, r, r * 0.8, sides)
	var mid := Vector3(0, (low + h) * 0.5, 0) + lean
	var half := Vector3(w * 0.5, (h - low) * 0.5, w * 0.5)
	var lobes: Array = [] ## [середина, радиус]: «подушки» на концах ветвей, между ними просветы
	if kind == POPLAR:
		_tube(st, BARK[kind], fork, Vector3(0, h * 0.9, 0) + lean, r * 0.8, 0.03, maxi(3, sides / 2))
		for i in 10:
			var f := i / 9.0
			var a := rng.randf() * TAU
			var thick := w * 0.42 * (0.5 + 0.5 * sin(PI * (0.15 + f * 0.72)))
			lobes.append([Vector3(cos(a) * w * 0.1, lerpf(h * 0.18, h * 0.93, f), sin(a) * w * 0.1) + lean, thick])
	else:
		var arms := 5 + variantless(rng)
		for i in arms:
			var a := TAU * i / arms + rng.randf_range(-0.3, 0.3)
			var up := rng.randf_range(-0.35, 0.35)
			var spread := 0.62 if kind != MULBERRY else 0.72
			var end := mid + Vector3(cos(a) * half.x * spread, half.y * up, sin(a) * half.z * spread)
			lobes.append([end, w * rng.randf_range(0.2, 0.27)])
			if lod == 0:
				var knee := fork.lerp(end, 0.45) + Vector3(0, half.y * 0.18, 0)
				_tube(st, BARK[kind], fork - Vector3(0, 0.15, 0), knee, r * 0.55, r * 0.36, 5)
				_tube(st, BARK[kind], knee, end, r * 0.36, 0.03, 4)
		lobes.append([mid + Vector3(0, half.y * 0.62, 0), w * 0.27])
		lobes.append([mid + Vector3(rng.randf_range(-0.5, 0.5), half.y * 0.15, rng.randf_range(-0.5, 0.5)), w * 0.25])
	var cards: int = CARDS[kind] if lod == 0 else (24 if kind == POPLAR else 16)
	var size: float = w * (0.36 if lod == 0 else 0.56) * (1.8 if kind == POPLAR else 1.0)
	for i in cards:
		var lobe: Array = lobes[i % lobes.size()]
		var dir := Vector3(rng.randfn(), rng.randfn() * 0.8 + 0.15, rng.randfn()).normalized()
		var at: Vector3 = lobe[0] + dir * float(lobe[1]) * rng.randf_range(0.3, 0.88)
		_card(st, rng, kind, at, mid - Vector3(0, half.y * 0.35, 0), half, size * rng.randf_range(0.85, 1.15), 1.0)


static func variantless(rng: RandomNumberGenerator) -> int:
	return rng.randi() % 2


## одна карточка ветки: смотрит наружу с разбросом, нормали вершин от центра кроны, тень внутри и снизу
static func _card(st: SurfaceTool, rng: RandomNumberGenerator, kind: int, at: Vector3, centre: Vector3, half: Vector3, size: float, bright: float) -> void:
	var out := (at - centre).normalized()
	var face := (out + Vector3(rng.randf_range(-0.8, 0.8), rng.randf_range(-0.3, 0.7), rng.randf_range(-0.8, 0.8))).normalized()
	var side := face.cross(Vector3.UP)
	side = Vector3.RIGHT if side.length() < 0.05 else side.normalized()
	var up := side.cross(face).rotated(face, rng.randf_range(-0.7, 0.7))
	side = up.cross(face).normalized()
	var u0: float = CELL[kind] * 0.25
	var corner: Array[Vector3] = [at + (-side - up) * size * 0.5, at + (side - up) * size * 0.5, at + (side + up) * size * 0.5, at + (-side + up) * size * 0.5]
	var uv: Array[Vector2] = [Vector2(u0 + 0.004, 0.496), Vector2(u0 + 0.246, 0.496), Vector2(u0 + 0.246, 0.004), Vector2(u0 + 0.004, 0.004)]
	var tone := rng.randf_range(0.88, 1.12) * bright
	for k: int in [0, 1, 2, 0, 2, 3]:
		var p := corner[k]
		var d := (p - centre) / half
		var deep := clampf(d.length(), 0.0, 1.0)
		var shade := lerpf(0.42, 1.0, deep) * lerpf(0.62, 1.12, clampf(d.y * 0.5 + 0.5, 0.0, 1.0)) * tone
		st.set_color(Color(shade, shade, shade))
		st.set_uv(uv[k])
		st.set_uv2(Vector2(1, 0))
		st.set_normal(((p - centre) / (half * half)).normalized().lerp(Vector3.UP, 0.25).normalized())
		st.add_vertex(p)


## ель: ярусы карточек-лап
static func _spruce(st: SurfaceTool, rng: RandomNumberGenerator, h: float, w: float, lod: int) -> void:
	_tube(st, BARK[SPRUCE], Vector3.ZERO, Vector3(0, h * 0.95, 0), TRUNK_R[SPRUCE], 0.02, [6, 3][lod])
	var tiers: int = [9, 5][lod]
	var arms: int = [7, 5][lod]
	for t in tiers:
		var f := float(t) / tiers
		var y := h * (0.12 + f * 0.8)
		var long := w * 0.56 * (1.0 - f * 0.86)
		for i in arms:
			var a := TAU * (i + 0.5 * (t % 2)) / arms + rng.randf_range(-0.15, 0.15)
			var d := Vector3(cos(a), 0, sin(a))
			var s := Vector3(-d.z, 0, d.x) * long * (0.42 if lod == 0 else 0.6)
			var tip := Vector3(0, y - long * 0.38, 0) + d * long
			var root := Vector3(0, y + long * 0.18, 0)
			var tone := lerpf(0.5, 0.95, f) * rng.randf_range(0.85, 1.1)
			for q: Array in [[root, 0.25], [tip - s, 1.0], [tip + s, 1.0]]:
				var c := Color(0.20, 0.32, 0.20) * tone * lerpf(0.65, 1.15, q[1])
				st.set_color(Color(c.r, c.g, c.b))
				st.set_uv(Vector2(-1, -1)) # без картинки
				st.set_uv2(Vector2(1, 0))
				st.set_normal((d + Vector3.UP * 0.8).normalized())
				st.add_vertex(q[0])


## дальняя модель: две плоскости крест-накрест с целой кроной. Породу (столбец атласа) шейдер берёт из INSTANCE_CUSTOM.a
static func build_far() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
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


static func triangles(mesh: ArrayMesh) -> int:
	return (mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3


static func _tube(st: SurfaceTool, color: Color, a: Vector3, b: Vector3, ra: float, rb: float, sides: int) -> void:
	var axis := (b - a).normalized()
	var x := axis.cross(Vector3.FORWARD).normalized()
	var y := axis.cross(x)
	var c := color.srgb_to_linear()
	for i in sides:
		var d0 := x * cos(TAU * i / sides) + y * sin(TAU * i / sides)
		var d1 := x * cos(TAU * (i + 1) / sides) + y * sin(TAU * (i + 1) / sides)
		for q: Array in [[a + d0 * ra, d0], [b + d1 * rb, d1], [a + d1 * ra, d1], [a + d0 * ra, d0], [b + d0 * rb, d0], [b + d1 * rb, d1]]:
			st.set_color(c)
			st.set_uv(Vector2(-1, -1))
			st.set_uv2(Vector2.ZERO)
			st.set_normal(q[1])
			st.add_vertex(q[0])

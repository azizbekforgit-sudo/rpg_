class_name LampMesh
## Фонари Навои (S1_GREEN, задача 8). +X смотрит на дорогу. UV.x = 1 у светящегося стекла.
## Высоты и вынос плафонов те же, что в tools/port/green.py (HEADS): туда ставится свет.

enum { DOUBLE, PALM, POST, TALL, FORGED } ## FORGED: кованый на проспектах, вместо DOUBLE (ставит Lamps)
const HEIGHT := [8.3, 10.3, 4.9, 11.4, 8.6]
const HEADS := [[Vector3(1.25, 8.1, 0), Vector3(-1.25, 8.1, 0)], [Vector3(0, 10.15, 0)], [Vector3(0, 4.5, 0)], [Vector3(0, 11.1, 0)], [Vector3(1.25, 8.1, 0), Vector3(-1.25, 8.1, 0)]]

const STEEL := Color8(205, 205, 200)
const DARK := Color8(48, 50, 54)
const GLASS := Color8(255, 240, 205)
const IRON := Color8(38, 40, 44)
const GOLD := Color8(196, 158, 72)


static func build(kind: int, lod: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var full := lod == 0
	var sides := 8 if full else 3
	match kind:
		DOUBLE:
			if full:
				TreeMesh._tube(st, STEEL, Vector3.ZERO, Vector3(0, 0.12, 0), 0.24, 0.22, 8) # фланец
				TreeMesh._tube(st, STEEL, Vector3(0, 0.12, 0), Vector3(0, 0.7, 0), 0.14, 0.1, 8)
			TreeMesh._tube(st, STEEL, Vector3.ZERO, Vector3(0, 7.7, 0), 0.08 if full else 0.1, 0.045, sides)
			for side: float in [-1.0, 1.0]:
				var bend := Vector3(side * 0.45, 8.15, 0)
				var tip := Vector3(side * 1.25, 8.2, 0)
				if full: # консоль дугой из двух кусков
					TreeMesh._tube(st, STEEL, Vector3(0, 7.65, 0), bend, 0.045, 0.04, 6)
					TreeMesh._tube(st, STEEL, bend, tip, 0.04, 0.035, 6)
				else:
					TreeMesh._tube(st, STEEL, Vector3(0, 7.65, 0), tip, 0.05, 0.04, 3)
				_box(st, STEEL, Vector3(side * 1.25, 8.18, 0), Vector3(0.7, 0.12, 0.3), 0.0)
				_box(st, GLASS, Vector3(side * 1.25, 8.09, 0), Vector3(0.52, 0.06, 0.22), 1.0)
		PALM:
			TreeMesh._tube(st, STEEL, Vector3.ZERO, Vector3(0, 10.0, 0), 0.16, 0.08, sides)
			if full:
				TreeMesh._tube(st, STEEL, Vector3.ZERO, Vector3(0, 0.5, 0), 0.28, 0.2, 8)
			var petals := 8 if full else 4
			for i in petals:
				var a := TAU * i / petals
				var out := Vector3(cos(a), 0, sin(a))
				var tip := Vector3(0, 10.0, 0) + out * 1.15 + Vector3.UP * 0.35
				if full:
					TreeMesh._tube(st, STEEL, Vector3(0, 9.95, 0), tip, 0.035, 0.025, 4)
				_leaf(st, GLASS, Vector3(0, 10.0, 0) + out * 0.45 + Vector3.UP * 0.1, tip, 0.16)
			_gem(st, GLASS, Vector3(0, 10.2, 0), 0.24)
		POST:
			TreeMesh._tube(st, DARK, Vector3.ZERO, Vector3(0, 4.2, 0), 0.07 if full else 0.09, 0.05, sides)
			if full:
				TreeMesh._tube(st, DARK, Vector3.ZERO, Vector3(0, 0.35, 0), 0.16, 0.11, 8)
				TreeMesh._tube(st, DARK, Vector3(0, 3.0, 0), Vector3(0, 3.12, 0), 0.11, 0.11, 8) # кольцо
				TreeMesh._tube(st, DARK, Vector3(0, 4.2, 0), Vector3(0, 4.3, 0), 0.1, 0.2, 8)
			_glow_tube(st, Vector3(0, 4.3, 0), Vector3(0, 4.72, 0), 0.17, 0.2, sides)
			TreeMesh._tube(st, DARK, Vector3(0, 4.72, 0), Vector3(0, 4.9, 0), 0.27, 0.02, sides) # крышка
		TALL:
			TreeMesh._tube(st, STEEL.darkened(0.15), Vector3.ZERO, Vector3(0, 11.2, 0), 0.18, 0.09, sides)
			for i in 5:
				var a := TAU * i / 5
				var out := Vector3(cos(a), 0, sin(a))
				var tip := Vector3(0, 11.3, 0) + out * 0.85
				TreeMesh._tube(st, STEEL.darkened(0.15), Vector3(0, 11.1, 0), tip, 0.04, 0.03, 3)
				if full:
					_box(st, STEEL.darkened(0.15), tip + out * 0.15 + Vector3.UP * 0.05, Vector3(0.3, 0.08, 0.3), 0.0)
				_leaf(st, GLASS, tip - out * 0.05, tip + out * 0.42, 0.15)
		FORGED:
			_forged(st, full)
	return st.commit()


## кованый фонарь Навои: тёмный столб с утолщением внизу, два золотистых завитка, два матовых плафона
static func _forged(st: SurfaceTool, full: bool) -> void:
	if full:
		TreeMesh._tube(st, IRON, Vector3.ZERO, Vector3(0, 0.14, 0), 0.27, 0.25, 8) # фланец
		TreeMesh._tube(st, IRON, Vector3(0, 0.14, 0), Vector3(0, 1.1, 0), 0.19, 0.15, 8) # утолщение
		TreeMesh._tube(st, GOLD, Vector3(0, 1.1, 0), Vector3(0, 1.2, 0), 0.17, 0.17, 8) # пояс
		TreeMesh._tube(st, IRON, Vector3(0, 1.2, 0), Vector3(0, 1.45, 0), 0.15, 0.085, 8)
		TreeMesh._tube(st, IRON, Vector3(0, 1.45, 0), Vector3(0, 8.3, 0), 0.085, 0.05, 8)
		TreeMesh._tube(st, GOLD, Vector3(0, 8.3, 0), Vector3(0, 8.6, 0), 0.08, 0.01, 8) # навершие
	else:
		TreeMesh._tube(st, IRON, Vector3.ZERO, Vector3(0, 8.4, 0), 0.13, 0.05, 3)
	for side: float in [-1.0, 1.0]:
		var bend := Vector3(side * 0.65, 8.55, 0)
		var tip := Vector3(side * 1.25, 8.45, 0)
		if full:
			TreeMesh._tube(st, IRON, Vector3(0, 7.75, 0), bend, 0.04, 0.035, 6)
			TreeMesh._tube(st, IRON, bend, tip, 0.035, 0.03, 6)
			TreeMesh._tube(st, IRON, tip, Vector3(side * 1.25, 8.34, 0), 0.02, 0.02, 4)
			TreeMesh._tube(st, IRON, Vector3(side * 1.25, 8.28, 0), Vector3(side * 1.25, 8.36, 0), 0.13, 0.03, 8) # крышка
			var last := Vector3(side * 0.05, 7.62, 0) # завиток: спираль под консолью
			for i in 14:
				var k := (i + 1) / 14.0
				var a := PI * 1.25 - k * TAU * 1.6
				var r := lerpf(0.36, 0.07, k)
				var next := Vector3(side * (0.42 + cos(a) * r), 7.95 + sin(a) * r, 0)
				TreeMesh._tube(st, GOLD, last, next, 0.022, 0.022, 4)
				last = next
			var x := side * 1.25
			_glow_tube(st, Vector3(x, 7.9, 0), Vector3(x, 8.0, 0), 0.07, 0.2, 8)
			_glow_tube(st, Vector3(x, 8.0, 0), Vector3(x, 8.18, 0), 0.2, 0.2, 8)
			_glow_tube(st, Vector3(x, 8.18, 0), Vector3(x, 8.29, 0), 0.2, 0.1, 8)
		else:
			TreeMesh._tube(st, IRON, Vector3(0, 7.75, 0), tip, 0.05, 0.04, 3)
			TreeMesh._tube(st, GOLD, Vector3(side * 0.1, 7.75, 0), Vector3(side * 0.6, 8.15, 0), 0.04, 0.03, 3)
			_glow_tube(st, Vector3(side * 1.25, 7.9, 0), Vector3(side * 1.25, 8.1, 0), 0.08, 0.22, 3)
			_glow_tube(st, Vector3(side * 1.25, 8.1, 0), Vector3(side * 1.25, 8.4, 0), 0.22, 0.04, 3)


static func _box(st: SurfaceTool, color: Color, at: Vector3, size: Vector3, glow: float) -> void:
	for axis in 3:
		for side: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = side
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = size[(axis + 1) % 3] / 2
			var v := Vector3.ZERO
			v[(axis + 2) % 3] = size[(axis + 2) % 3] / 2
			var c := at + n * size[axis] / 2
			TreeMesh._tri(st, c - u - v, c + u - v, c + u + v, n, color, glow)
			TreeMesh._tri(st, c - u - v, c + u + v, c - u + v, n, color, glow)


## плоский вытянутый лепесток-светильник: ромб, виден сверху и снизу
static func _leaf(st: SurfaceTool, color: Color, from: Vector3, to: Vector3, half: float) -> void:
	var across := (to - from).cross(Vector3.UP).normalized() * half
	var mid := from.lerp(to, 0.55)
	for up: float in [-1.0, 1.0]:
		var top := mid + Vector3.UP * 0.04 * up
		TreeMesh._tri(st, from, mid + across, top, Vector3(across.x, up, across.z), color, 1.0)
		TreeMesh._tri(st, from, mid - across, top, Vector3(-across.x, up, -across.z), color, 1.0)
		TreeMesh._tri(st, to, mid + across, top, Vector3(across.x, up, across.z), color, 1.0)
		TreeMesh._tri(st, to, mid - across, top, Vector3(-across.x, up, -across.z), color, 1.0)


static func _gem(st: SurfaceTool, color: Color, at: Vector3, r: float) -> void:
	var ring := [Vector3(r, 0, 0), Vector3(0, 0, r), Vector3(-r, 0, 0), Vector3(0, 0, -r)]
	for i in 4:
		for y: float in [-r, r]:
			var a: Vector3 = ring[i]
			var b: Vector3 = ring[(i + 1) % 4]
			TreeMesh._tri(st, at + a, at + b, at + Vector3(0, y, 0), a + b + Vector3(0, y, 0), color, 1.0)


static func _glow_tube(st: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float, sides: int) -> void:
	for i in sides:
		var d0 := Vector3(cos(TAU * i / sides), 0, sin(TAU * i / sides))
		var d1 := Vector3(cos(TAU * (i + 1) / sides), 0, sin(TAU * (i + 1) / sides))
		TreeMesh._tri(st, a + d0 * ra, a + d1 * ra, b + d1 * rb, d0 + d1, GLASS, 1.0)
		TreeMesh._tri(st, a + d0 * ra, b + d1 * rb, b + d0 * rb, d0 + d1, GLASS, 1.0)

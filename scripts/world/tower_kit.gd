class_name TowerKit
## Новостройки, тип N (план 18, задача 1): 6-10 этажей, гладкие светлые стены, большие окна, лоджии столбиком.
## Секции, подъезды, лестницы и столкновения те же, что у P5 (HouseKit), здесь только внешний вид.
## Зовётся из HouseKit.section. Цвет стен дома из places.json, шейдер его высветляет (HouseKit.SMOOTH).

const WIN_W := 2.0
const WIN_LOW := 0.65 ## м от пола этажа
const WIN_HIGH := 2.35
const LOGGIA_D := 0.9 ## как у балконов P5: столкновения первого этажа считает HouseKit.solids
const ACCENT := Color(0.62, 0.66, 0.72) ## пояса лоджий и цоколь темнее стен
const CANOPY := Color8(150, 205, 222)


static func section(floors: int, lod: int, part: String) -> ArrayMesh:
	var b := HouseKit.Build.new()
	match part:
		"mid", "mirror":
			b.mirrored = part == "mirror"
			b.stretch = 1.0 if b.mirrored else 0.5
			_section(b, floors, lod)
		"end":
			_end(b, floors, lod)
		_:
			return ArrayMesh.new()
	return b.commit()


static func _section(b: HouseKit.Build, floors: int, lod: int) -> void:
	var roof := HouseKit.LOW + HouseKit.H * floors
	var top := roof + HouseKit.PARAPET
	var w := HouseKit.WIDTH / 2
	var x0 := -HouseKit.SEC / 2
	var x1 := HouseKit.SEC / 2
	var sc := 1.0 if b.mirrored else -1.0 # середина лестницы
	var dc := sc + HouseKit.DOOR_OFF * (-1.0 if b.mirrored else 1.0)
	b.flat(x0, x1, -w, w, roof if lod < 2 else top - 0.1, Color.WHITE, HouseKit.ROOF)
	for side: int in [1, -1]:
		b.face(side, x0, x1, roof, top, 0, Color.WHITE, HouseKit.SMOOTH)
		b.face(side, x0, x1, roof, roof + 0.1, 0.03, HouseKit.LED, HouseKit.CORNICE)
		if lod < 2:
			b.flat(x0, x1, side * (w - 0.25), side * (w + 0.04), top, HouseKit.METAL, HouseKit.FIXED)
			b.face(-side, x0, x1, roof, top, 0, HouseKit.CONCRETE, HouseKit.FIXED, 0, -(w - 0.25))
	for bay in 6:
		var a: float = HouseKit.BOUNDS[bay]
		var z: float = HouseKit.BOUNDS[bay + 1]
		if b.mirrored:
			a = -HouseKit.BOUNDS[bay + 1]
			z = -HouseKit.BOUNDS[bay]
		var c := (a + z) / 2
		for side: int in [1, -1]:
			if side == 1 and bay == HouseKit.STAIR_BAY:
				continue
			var loggia: bool = side == 1 and bay in HouseKit.BALCONY_BAYS
			b.face(side, a, z, 0, HouseKit.LOW, 0, ACCENT, HouseKit.SMOOTH)
			if lod != 0 or loggia:
				b.face(side, a, z, HouseKit.LOW, roof, 0, Color.WHITE, HouseKit.SMOOTH)
			for f in floors:
				var y := HouseKit.LOW + HouseKit.H * f
				var slot := f * 16 + bay + (8 if side < 0 else 0)
				if loggia:
					_loggia(b, c, y, slot, lod)
				elif lod == 0:
					_window(b, side, a, z, y, c, slot)
				else:
					b.face(side, c - WIN_W / 2, c + WIN_W / 2, y + WIN_LOW, y + WIN_HIGH, 0.04, Color.WHITE, HouseKit.GLASS, slot)
		if bay in HouseKit.BALCONY_BAYS: # крышка над столбиком лоджий
			b.flat(c - 1.55, c + 1.55, w, w + LOGGIA_D, roof - 0.12, HouseKit.WHITE, HouseKit.FIXED)
	_stair_front(b, floors, sc, dc, lod)
	# стеклянный козырёк в железной раме
	var y := HouseKit.DOOR_H + 0.3
	b.box(Vector3(dc, y, w + 0.55), Vector3(1.7, 0.05, 1.05), CANOPY, HouseKit.FIXED)
	b.under(dc - 0.85, dc + 0.85, w, w + 1.075, y - 0.025, CANOPY, HouseKit.FIXED)
	if lod < 2:
		b.box(Vector3(dc, y, w + 1.11), Vector3(1.8, 0.09, 0.07), HouseKit.METAL, HouseKit.FIXED)
		for u: float in [-0.87, 0.87]:
			b.box(Vector3(dc + u, y, w + 0.55), Vector3(0.06, 0.09, 1.1), HouseKit.METAL, HouseKit.FIXED)
		HouseKit.entrance_mark(b, dc, HouseKit.DOOR_H + 0.11, dc + (0.83 if not b.mirrored else -0.83), 1.7)
	HouseKit._roof_things(b, roof, sc, lod)
	if lod == 0:
		YardKit.add(b, roof, sc, dc)


## стена пролёта на этаже с большим окном, утопленным на 0,12 м
static func _window(b: HouseKit.Build, side: int, a: float, z: float, y: float, c: float, slot: int) -> void:
	var u0 := c - WIN_W / 2
	var u1 := c + WIN_W / 2
	var v0 := y + WIN_LOW
	var v1 := y + WIN_HIGH
	b.face(side, a, u0, y, y + HouseKit.H, 0, Color.WHITE, HouseKit.SMOOTH)
	b.face(side, u1, z, y, y + HouseKit.H, 0, Color.WHITE, HouseKit.SMOOTH)
	b.face(side, u0, u1, y, v0, 0, Color.WHITE, HouseKit.SMOOTH)
	b.face(side, u0, u1, v1, y + HouseKit.H, 0, Color.WHITE, HouseKit.SMOOTH)
	b.reveal(side, u0, u1, v0, v1, 0.12, HouseKit.WHITE)
	b.face(side, u0, u1, v0, v1, -0.12, Color.WHITE, HouseKit.GLASS, slot)
	for u: float in [u0, c - 0.3, u1 - 0.05]:
		b.face(side, u, u + 0.05, v0, v1, -0.1, HouseKit.DARK, HouseKit.FIXED)
	b.face(side, u0, u1, v0, v0 + 0.05, -0.095, HouseKit.DARK, HouseKit.FIXED)


## застеклённая лоджия 3,1 x 0,9: пояс цветом темнее, выше стекло в тёмных переплётах
static func _loggia(b: HouseKit.Build, c: float, y: float, slot: int, lod: int) -> void:
	var u0 := c - 1.55
	var u1 := c + 1.55
	var w := HouseKit.WIDTH / 2
	var low := y - 0.12
	var mid := y + 0.95
	var high := y + HouseKit.H - 0.12
	b.face(1, u0, u1, low, mid, LOGGIA_D, ACCENT, HouseKit.SMOOTH)
	b.face(1, u0, u1, mid, high, LOGGIA_D, Color.WHITE, HouseKit.GLASS, slot)
	if lod == 2:
		return
	for u: float in [u0, u1]:
		var out := -1.0 if u == u0 else 1.0
		b.side(u, w, w + LOGGIA_D, low, mid, out, ACCENT, HouseKit.SMOOTH)
		b.side(u, w, w + LOGGIA_D, mid, high, out, Color.WHITE, HouseKit.GLASS, slot)
	b.face(1, u0, u1, low, low + 0.1, LOGGIA_D + 0.01, HouseKit.WHITE, HouseKit.FIXED)
	if y < HouseKit.LOW + 0.1: # дно нижней видно с земли
		b.under(u0, u1, w, w + LOGGIA_D, low, HouseKit.CONCRETE, HouseKit.FIXED)
	if lod != 0:
		return
	for i in 4:
		var u := u0 + i * (3.1 - 0.05) / 3.0
		b.face(1, u, u + 0.05, mid, high, LOGGIA_D + 0.01, HouseKit.DARK, HouseKit.FIXED)
	b.face(1, u0, u1, mid, mid + 0.06, LOGGIA_D + 0.01, HouseKit.DARK, HouseKit.FIXED)


## пролёт лестницы со двора: дверной проём и окна между этажами там же, где изнутри (HouseKit._floor)
static func _stair_front(b: HouseKit.Build, floors: int, sc: float, dc: float, lod: int) -> void:
	var a := sc - 1.3
	var z := sc + 1.3
	var roof := HouseKit.LOW + HouseKit.H * floors
	var d0 := dc - HouseKit.DOOR_W / 2
	var d1 := dc + HouseKit.DOOR_W / 2
	var u0 := sc - 0.65
	var u1 := sc + 0.65
	if lod != 0:
		b.face(1, a, z, 0, roof, 0, Color.WHITE, HouseKit.SMOOTH)
		b.face(1, d0, d1, 0, HouseKit.DOOR_H, 0.02, HouseKit.DARK, HouseKit.FIXED)
		for f in floors - 1:
			var v := HouseKit.LOW + HouseKit.H * f + 1.8
			b.face(1, u0, u1, v, v + 1.0, 0.04, Color.WHITE, HouseKit.STAIRGLASS, f * 16 + HouseKit.STAIR_BAY)
		return
	b.face(1, a, d0, 0, HouseKit.DOOR_H, 0, Color.WHITE, HouseKit.SMOOTH)
	b.face(1, d1, z, 0, HouseKit.DOOR_H, 0, Color.WHITE, HouseKit.SMOOTH)
	b.reveal(1, d0, d1, 0.0, HouseKit.DOOR_H, 0.25, HouseKit.CONCRETE)
	b.face(1, d0, d1, 0, HouseKit.DOOR_H, -0.12, HouseKit.DARK, HouseKit.FARDOOR)
	var from := HouseKit.DOOR_H
	for f in floors - 1:
		var v0 := HouseKit.LOW + HouseKit.H * f + 1.8
		var v1 := v0 + 1.0
		b.face(1, a, z, from, v0, 0, Color.WHITE, HouseKit.SMOOTH)
		b.face(1, a, u0, v0, v1, 0, Color.WHITE, HouseKit.SMOOTH)
		b.face(1, u1, z, v0, v1, 0, Color.WHITE, HouseKit.SMOOTH)
		b.reveal(1, u0, u1, v0, v1, 0.12, HouseKit.WHITE)
		b.face(1, u0, u1, v0, v1, -0.12, Color.WHITE, HouseKit.STAIRGLASS, f * 16 + HouseKit.STAIR_BAY)
		for u: float in [u0, sc - 0.03, u1 - 0.06]:
			b.face(1, u, u + 0.06, v0, v1, -0.1, HouseKit.DARK, HouseKit.FIXED)
		from = v1
	b.face(1, a, z, from, roof, 0, Color.WHITE, HouseKit.SMOOTH)


static func _end(b: HouseKit.Build, floors: int, lod: int) -> void:
	var roof := HouseKit.LOW + HouseKit.H * floors
	var top := roof + HouseKit.PARAPET
	var w := HouseKit.WIDTH / 2
	b.side(0, -w, w, 0, HouseKit.LOW, 1, ACCENT, HouseKit.SMOOTH)
	b.side(0, -w, w, HouseKit.LOW, top, 1, Color.WHITE, HouseKit.SMOOTH)
	b.side(0.03, -w, w, roof, roof + 0.1, 1, HouseKit.LED, HouseKit.CORNICE)
	if lod == 2:
		return
	b.side(-0.25, -w, w, roof, top, -1, HouseKit.CONCRETE, HouseKit.FIXED)
	b.flat(-0.25, 0.04, -w, w, top + 0.005, HouseKit.METAL, HouseKit.FIXED)

class_name YardKit
## Мелочи у типового дома и на крыше (план 16, задача 7): скамейка у подъезда под козырьком и провода между антеннами.
## Зовёт HouseKit._section при lod 0. Оси секции как там: +Z во двор, sc середина лестницы, dc середина двери.

const LEN := 1.15 ## м, скамейка
const GAP := 0.75 ## м от середины двери: проход перед дверью свободен
const WOOD := Color8(132, 86, 50)
const LEG := Color8(62, 62, 66)
const WIRE := Color8(34, 34, 38)


static func add(b: HouseKit.Build, roof: float, sc: float, dc: float) -> void:
	_bench(b, dc - GAP - LEN if b.mirrored else dc + GAP) # дверь зеркалится, скамейка тоже
	_wires(b, roof, sc)


## скамейка спиной к стене, в пределах лестничного пролёта (он не тянется)
static func _bench(b: HouseKit.Build, x: float) -> void:
	var w := HouseKit.WIDTH / 2
	var mid := x + LEN / 2
	for z: float in [0.35, 0.49]: # две доски сиденья
		b.box(Vector3(mid, 0.45, w + z), Vector3(LEN, 0.05, 0.12), WOOD, HouseKit.FIXED)
	for y: float in [0.68, 0.84]: # спинка
		b.box(Vector3(mid, y, w + 0.2), Vector3(LEN, 0.11, 0.04), WOOD, HouseKit.FIXED)
	for u: float in [x + 0.1, x + LEN - 0.1]:
		b.box(Vector3(u, 0.21, w + 0.42), Vector3(0.07, 0.42, 0.34), LEG, HouseKit.FIXED)
		b.box(Vector3(u, 0.45, w + 0.2), Vector3(0.06, 0.9, 0.05), LEG, HouseKit.FIXED)


## провисающие провода: от антенны к антенне и от антенны к бортику со двора
static func _wires(b: HouseKit.Build, roof: float, sc: float) -> void:
	var m := -1.0 if b.mirrored else 1.0
	var one := Vector3(-5.0 * m, roof + 2.15, -0.6) # верх антенн из HouseKit._roof_things
	var two := Vector3(6.8 * m, roof + 2.15, -0.6)
	_wire(b, one, two, 0.35)
	_wire(b, one, Vector3(sc, roof + HouseKit.PARAPET, HouseKit.WIDTH / 2 - 0.2), 0.2)


static func _wire(b: HouseKit.Build, a: Vector3, c: Vector3, sag: float) -> void:
	var from := a
	for i in range(1, 5):
		var t := i / 4.0
		var to := a.lerp(c, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
		var across := Vector3(to.z - from.z, 0, from.x - to.x).normalized()
		var h := Vector3(0, 0.02, 0)
		for turn: float in [1.0, -1.0]:
			b.quad(from, to, to + h, from + h, across * turn, WIRE, HouseKit.FIXED)
		from = to

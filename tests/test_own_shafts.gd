extends RefCounted
## Подъезды высоких домов (own_shafts.gd, план 21): дверь по договору с own_houses.py, стены клетки без щелей, два подъезда сразу.

const DATA := {cell = 192, cells = {"0_0": [{id = "a:0", x = 100.0, y = 0.1, z = 100.0, yaw = 0.0, length = 60.0, width = 13.0, floors = 7,
	shafts = [{x = -12.0, side = 1, mirror = false, floors = 7, no = 1}, {x = 0.0, side = 1, mirror = true, floors = 7, no = 2}, {x = 12.0, side = -1, mirror = false, floors = 6, no = 3}]}]}}


func test_place(t: Object) -> void:
	var own := OwnShafts.new()
	own.read(DATA)
	t.ok(own.shafts.size() == 3, "три подъезда")
	var face := 6.5 - OwnShafts.HINGE.z
	for v: Array in [[0, -12.0 - 0.61, face], [1, 0.61, face], [2, 12.0 + 0.61, -face]]: # x + side * (mirror ? 0.61 : -0.61)
		var at := OwnShafts.door_pos(own.shafts[v[0]]) - Vector3(100, 0.1, 100)
		t.ok(at.is_equal_approx(Vector3(v[1], 0, v[2])), "дверь %d: %s" % [v[0] + 1, at])
	t.ok(own.door_near(Vector3(88, 0, 110), 30.0).section == 0 and own.door_near(Vector3(112, 0, 90), 30.0).section == 2, "ближайшая дверь")
	own.free()


## точки сразу за стенами закрыты коробками, проём двери свободен
func test_walls(t: Object) -> void:
	for mirror: float in [1.0, -1.0]:
		var boxes := OwnShafts.solids(5, mirror)
		var top := OwnShafts.top(5)
		for y in range(1, int(top * 4.0)):
			for k in 21:
				var h := y / 4.0
				var z := lerpf(-2.6, 2.6, k / 20.0)
				var x := lerpf(-1.2, 1.2, k / 20.0)
				t.ok(_solid(boxes, Vector3(1.3, h, z)) and _solid(boxes, Vector3(-1.3, h, z)) and _solid(boxes, Vector3(x, h, -2.75)), "щель на высоте %.2f" % h)
				if h > HouseKit.DOOR_H:
					t.ok(_solid(boxes, Vector3(x, h, 2.75)), "щель над дверью %.2f" % h)
		t.ok(not _solid(boxes, Vector3(HouseKit.DOOR_OFF * mirror, 1.0, 2.75)), "проём свободен")
		t.ok(_solid(boxes, Vector3(0, top + 0.1, 0)), "потолок")


func _solid(boxes: Array, p: Vector3) -> bool:
	return boxes.any(func(b: Array) -> bool:
		var at: Vector3 = Basis(Vector3.RIGHT, b[2]).inverse() * (p - b[0])
		return absf(at.x) <= b[1].x / 2.0 and absf(at.y) <= b[1].y / 2.0 and absf(at.z) <= b[1].z / 2.0)

extends SceneTree
## Точки домов и школ для fire.json: godot --headless -s res://tools/work/fire/spots.gd  ->  .agents/work/spots.json (city не нужен)

func _initialize() -> void:
	var b := Blocks.new()
	b.read(JSON.parse_string(FileAccess.get_file_as_string("res://assets/blocks/places.json")))
	var out := {p5 = [], school = []}
	for h: Dictionary in b.houses:
		if h.type == "P5" and Vector2(h.pos.x + 476, h.pos.z - 1200).length() < 1500:
			var rows := []
			for part: Array in HouseKit.parts("P5", h.length, h.width, h.sections):
				if part[0] == "end":
					continue
				for bay: int in HouseKit.BALCONY_BAYS:
					var c: float = (HouseKit.BOUNDS[bay] + HouseKit.BOUNDS[bay + 1]) / 2.0 * (-1.0 if part[0] == "mirror" else 1.0)
					rows.append(_v(h.xf * ((part[1] as Transform3D) * Vector3(c, 0, HouseKit.DEPTH / 2.0 + 0.9))))
			out.p5.append({id = h.id, floors = h.floors, at = rows, out = _v(h.xf.basis.z)})
		if h.type == "S" and (String(h.id).begins_with("kino_maktab_13") or String(h.id).begins_with("buny_maktab_15")):
			var l := SchoolKit.layout(h.length, h.width)
			out.school.append({id = h.id, xf = [_v(h.xf.basis.x), _v(h.xf.basis.z), _v(h.pos)], length = h.length, width = h.width, floors = h.floors, front = str(h.front),
				zc = l.zc, zf = l.zf, back = l.back, deep = l.deep, x_in = l.x_in, rooms = SchoolKit.floor_rooms(l, 0, h.front), low = SchoolKit.floor_y(0), yard = SchoolKit.yard_door(h.front)})
	b.free()
	var f := FileAccess.open("res://.agents/work/spots.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	print("SPOTS_OK")
	quit()

func _v(p: Vector3) -> Array:
	return [snappedf(p.x, 0.001), snappedf(p.y, 0.001), snappedf(p.z, 0.001)]

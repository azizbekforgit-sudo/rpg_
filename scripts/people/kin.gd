class_name FightKin
## Перенос shared/Fight/Kin.luau: прямая кинематика по скелету PersonMesh.RIG, в единицах модели.
## Кватернионы и slerp берутся у Godot.

const ROOT := Vector3(0, 3, 0)


static func euler(x: float, y: float, z: float) -> Quaternion:
	return Quaternion(Basis.from_euler(Vector3(x, y, z) * PI / 180.0, EULER_ORDER_XYZ))


## поза → {часть: Transform3D}. base = [x, z, yawDeg]: куда поставить модель целиком
static func solve(pose: Dictionary, base := []) -> Dictionary:
	var centers := {"": ROOT}
	var frames := {"": Transform3D(Basis.IDENTITY, ROOT)}
	var segment := {"": ""} # сустав → часть, которую он держит
	for r: Array in PersonMesh.RIG:
		var name: String = r[0]
		var parent: String = segment[r[5]]
		segment[r[4]] = name
		centers[name] = r[3]
		var p: Transform3D = frames[parent]
		var a: Array = pose.get(r[4], [0, 0, 0, 0, 0, 0])
		var pivot: Vector3 = p.origin + p.basis * (r[6] - centers[parent] + Vector3(a[3], a[4], a[5]))
		var world := p.basis * Basis(euler(a[0], a[1], a[2]))
		frames[name] = Transform3D(world, pivot + world * (r[3] - r[6]))
	frames.erase("")
	if not base.is_empty():
		var turn := Basis(euler(0, base[2], 0))
		for k: String in frames:
			var f: Transform3D = frames[k]
			frames[k] = Transform3D(turn * f.basis, turn * f.origin + Vector3(base[0], 0, base[1]))
	return frames


static func point(frame: Transform3D, offset: Vector3) -> Vector3:
	return frame * offset


static func size_of(part: String) -> Vector3:
	for r: Array in PersonMesh.RIG:
		if r[0] == part:
			return r[2]
	return Vector3.ZERO


## центр тяжести по объёмам частей
static func mass(frames: Dictionary) -> Vector3:
	var sum := Vector3.ZERO
	var total := 0.0
	for r: Array in PersonMesh.RIG:
		var w: float = r[2].x * r[2].y * r[2].z
		sum += frames[r[0]].origin * w
		total += w
	return sum / total

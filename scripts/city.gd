extends RefCounted
## Город из assets/city (собирает tools/build_city.py). Всё уже в метрах.

const DIR := "res://assets/city/"


static func data() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(DIR + "city.json"))


static func build(root: Node3D, info: Dictionary) -> void:
	var city := Node3D.new()
	city.name = "City"
	root.add_child(city)
	var material := _material()
	var tile: float = info.tile
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for key: String in info.boxes:
		var cell := Vector2(int(key.get_slice("_", 0)), int(key.get_slice("_", 1)))
		low = low.min(cell * tile)
		high = high.max((cell + Vector2.ONE) * tile)
		var node: Node3D = (load(DIR + "tile_%s.glb" % key) as PackedScene).instantiate()
		for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			mesh.material_override = material
		node.add_child(_walls(info.boxes[key]))
		city.add_child(node)
	_ground(city, low, high, info.asphalt_y)


static func _material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.albedo_texture = load(DIR + "windows.png")
	material.roughness = 0.9
	return material


## boxes: [x, z, поворот, ширина, длина, высота]
static func _walls(boxes: Array) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Walls"
	for b: Array in boxes:
		var shape := BoxShape3D.new()
		shape.size = Vector3(b[3], b[5], b[4])
		var collision := CollisionShape3D.new()
		collision.shape = shape
		collision.position = Vector3(b[0], b[5] * 0.5, b[1])
		collision.rotation.y = b[2]
		body.add_child(collision)
	return body


## Город плоский: одна твёрдая плита по уровню асфальта и видимая земля чуть ниже.
static func _ground(city: Node3D, low: Vector2, high: Vector2, top: float) -> void:
	var size := high - low
	var center := (low + high) * 0.5
	var body := StaticBody3D.new()
	body.name = "Ground"
	var shape := BoxShape3D.new()
	shape.size = Vector3(size.x, 2.0, size.y)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3(center.x, top - 1.0, center.y)
	body.add_child(collision)
	var plane := PlaneMesh.new()
	plane.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#8d8a72")
	material.roughness = 1.0
	plane.material = material
	var mesh := MeshInstance3D.new()
	mesh.mesh = plane
	mesh.position = Vector3(center.x, 0.0, center.y)
	body.add_child(mesh)
	city.add_child(body)

extends RefCounted
## Строит мир: город Навои (scripts/city.gd), персонажа, машину, камеру и интерфейс.

const City := preload("res://scripts/city.gd")


static func build(root: Node3D) -> void:
	_environment(root)
	var info := City.data()
	City.build(root, info)
	# машина на ближайшей к центру дороге, персонаж слева от водительской двери
	var at := Vector3(info.spawn[0], info.asphalt_y + 0.2, info.spawn[1])
	var yaw: float = info.spawn[2]
	_car(root, at, yaw)
	_player(root, at + Vector3(-2.4, 0.0, 0.0).rotated(Vector3.UP, yaw), yaw)
	_camera(root)
	_ui(root)


static func _environment(root: Node3D) -> void:
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	var world := WorldEnvironment.new()
	world.environment = env
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.6, 0.0)
	sun.shadow_enabled = true
	root.add_child(sun)


static func _mesh(parent: Node3D, mesh: PrimitiveMesh, pos: Vector3, color: Color) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = pos
	parent.add_child(instance)
	return instance


static func _box(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_mesh(parent, mesh, pos, color)


static func _collision(parent: Node3D, shape: Shape3D, pos: Vector3) -> void:
	var collision := CollisionShape3D.new()
	collision.name = "Collision"
	collision.shape = shape
	collision.position = pos
	parent.add_child(collision)


static func _player(root: Node3D, at: Vector3, yaw: float) -> void:
	var player: CharacterBody3D = preload("res://scripts/player.gd").new()
	player.name = "Player"
	player.position = at
	player.rotation.y = yaw
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	_mesh(player, capsule, Vector3(0, 0.9, 0), Color("#2f6fd0"))
	_box(player, Vector3(0, 1.45, -0.33), Vector3(0.35, 0.12, 0.1), Color("#111111"))
	var shape := CapsuleShape3D.new()
	shape.radius = 0.35
	shape.height = 1.8
	_collision(player, shape, Vector3(0, 0.9, 0))
	root.add_child(player)


static func _car(root: Node3D, at: Vector3, yaw: float) -> void:
	var car: CharacterBody3D = preload("res://scripts/car.gd").new()
	car.name = "Car"
	car.position = at
	car.rotation.y = yaw
	_box(car, Vector3(0, 0.7, 0), Vector3(1.9, 0.6, 4.4), Color("#e8e8e8"))
	_box(car, Vector3(0, 1.25, 0.2), Vector3(1.7, 0.55, 2.2), Color("#33434f"))
	for x: float in [-0.95, 0.95]:
		for z: float in [-1.45, 1.45]:
			var wheel := CylinderMesh.new()
			wheel.top_radius = 0.38
			wheel.bottom_radius = 0.38
			wheel.height = 0.3
			_mesh(car, wheel, Vector3(x, 0.38, z), Color("#151515")).rotation.z = PI / 2.0
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.0, 1.4, 4.4)
	_collision(car, shape, Vector3(0, 0.75, 0))
	root.add_child(car)


static func _camera(root: Node3D) -> void:
	var rig: Node3D = preload("res://scripts/camera_rig.gd").new()
	rig.name = "CameraRig"
	var arm := SpringArm3D.new()
	arm.name = "Arm"
	arm.spring_length = 6.0
	arm.margin = 0.2
	var camera := Camera3D.new()
	camera.current = true
	arm.add_child(camera)
	rig.add_child(arm)
	root.add_child(rig)


static func _ui(root: Node3D) -> void:
	var ui := CanvasLayer.new()
	ui.name = "UI"
	var hint := Label.new()
	hint.name = "Hint"
	hint.position = Vector2(24, 20)
	ui.add_child(hint)
	var touch: Control = preload("res://scripts/touch_controls.gd").new()
	touch.name = "Touch"
	touch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(touch)
	root.add_child(ui)
	touch.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

extends Node3D
## Связывает персонажа, машину и камеру. E — сесть или выйти.

const WorldBuilder := preload("res://scripts/world_builder.gd")
const ENTER_DISTANCE := 3.5

var driving := false
var player: CharacterBody3D
var car: CharacterBody3D
var camera_rig: Node3D
var hint: Label


func _ready() -> void:
	WorldBuilder.build(self)
	player = $Player
	car = $Car
	camera_rig = $CameraRig
	hint = $UI/Hint
	player.camera_rig = camera_rig
	$UI/Touch.camera_rig = camera_rig
	camera_rig.target = player
	camera_rig.yaw = player.rotation.y
	camera_rig.global_position = player.global_position + Vector3.UP * 1.5
	camera_rig.get_node("Arm").add_excluded_object(player.get_rid())
	camera_rig.get_node("Arm").add_excluded_object(car.get_rid())


func _physics_process(delta: float) -> void:
	var near := driving or player.global_position.distance_to(car.global_position) <= ENTER_DISTANCE
	if near and Input.is_action_just_pressed("interact"):
		if driving:
			_leave_car()
		else:
			_enter_car()
	if driving and absf(car.speed) > 1.0:
		camera_rig.yaw = lerp_angle(camera_rig.yaw, car.rotation.y, delta * 2.5)
	if driving:
		hint.text = "%d км/ч   •   E — выйти" % roundi(absf(car.speed) * 3.6)
	else:
		hint.text = "E — сесть в машину" if near else "WASD — идти, Shift — бежать, правая кнопка мыши — камера"


func _enter_car() -> void:
	driving = true
	player.active = false
	player.visible = false
	player.get_node("Collision").disabled = true
	car.driven = true
	camera_rig.target = car


func _leave_car() -> void:
	if absf(car.speed) > 3.0:
		return
	driving = false
	car.driven = false
	player.global_position = car.global_position - car.global_transform.basis.x * 2.2 + Vector3.UP * 0.3
	player.velocity = Vector3.ZERO
	player.get_node("Collision").disabled = false
	player.visible = true
	player.active = true
	camera_rig.target = player

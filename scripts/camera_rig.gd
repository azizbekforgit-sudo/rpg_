extends Node3D
## Камера от третьего лица. Крутится правой кнопкой мыши или пальцем.

var target: Node3D
var yaw := 0.0
var pitch := -0.3

@onready var arm: SpringArm3D = $Arm


func rotate_by(delta_pixels: Vector2) -> void:
	yaw -= delta_pixels.x * 0.005
	pitch = clampf(pitch - delta_pixels.y * 0.005, -1.2, 0.3)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		rotate_by(event.relative)


func _physics_process(delta: float) -> void:
	if target == null:
		return
	var goal := target.global_position + Vector3.UP * 1.5
	global_position = global_position.lerp(goal, minf(1.0, delta * 12.0))
	rotation = Vector3(pitch, yaw, 0.0)

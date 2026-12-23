extends CharacterBody3D
## Простая аркадная езда. Перед машины смотрит в -Z.

const MAX_SPEED := 28.0
const MAX_REVERSE := 8.0
const ACCELERATION := 10.0
const BRAKING := 24.0
const FRICTION := 5.0
const TURN_SPEED := 1.8
const GRAVITY := 20.0

var driven := false
var speed := 0.0


func _physics_process(delta: float) -> void:
	var throttle := 0.0
	var steer := 0.0
	if driven:
		throttle = Input.get_axis("move_back", "move_forward")
		steer = Input.get_axis("move_right", "move_left")

	if throttle > 0.0:
		speed = move_toward(speed, MAX_SPEED * throttle, (BRAKING if speed < 0.0 else ACCELERATION) * delta)
	elif throttle < 0.0:
		speed = move_toward(speed, MAX_REVERSE * throttle, (BRAKING if speed > 0.0 else ACCELERATION) * delta)
	else:
		speed = move_toward(speed, 0.0, FRICTION * delta)
	if driven and Input.is_action_pressed("jump"):
		speed = move_toward(speed, 0.0, BRAKING * delta)

	rotate_y(steer * TURN_SPEED * clampf(speed / 8.0, -1.0, 1.0) * delta)
	var forward := -global_transform.basis.z
	velocity.x = forward.x * speed
	velocity.z = forward.z * speed
	velocity.y = 0.0 if is_on_floor() else velocity.y - GRAVITY * delta
	move_and_slide()
	# после удара скорость падает вместе с настоящей
	if get_slide_collision_count() > 0:
		speed = get_real_velocity().dot(forward)

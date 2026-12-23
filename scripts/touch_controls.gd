extends Control
## Кнопки для телефона: джойстик слева, действия справа, остальной экран крутит камеру.

const STICK_RADIUS := 90.0
const BUTTON_RADIUS := 55.0

var camera_rig: Node3D
var _stick_finger := -1
var _stick_offset := Vector2.ZERO
var _button_fingers := {}


func _ready() -> void:
	visible = DisplayServer.is_touchscreen_available()
	set_process_input(visible)
	resized.connect(queue_redraw)


func _stick_center() -> Vector2:
	return Vector2(160.0, size.y - 160.0)


func _buttons() -> Dictionary:
	return {
		"jump": size - Vector2(110.0, 110.0),
		"interact": size - Vector2(250.0, 110.0),
		"sprint": size - Vector2(110.0, 250.0),
	}


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var pos: Vector2 = make_input_local(event).position
		if event.pressed:
			_press(event.index, pos)
		else:
			_release(event.index)
	elif event is InputEventScreenDrag:
		if event.index == _stick_finger:
			_move_stick(make_input_local(event).position)
		elif not _button_fingers.has(event.index) and camera_rig:
			camera_rig.rotate_by(event.relative)


func _press(finger: int, pos: Vector2) -> void:
	var buttons := _buttons()
	for action in buttons:
		if pos.distance_to(buttons[action]) <= BUTTON_RADIUS:
			_button_fingers[finger] = action
			Input.action_press(action)
			return
	if pos.distance_to(_stick_center()) <= STICK_RADIUS * 1.6:
		_stick_finger = finger
		_move_stick(pos)


func _release(finger: int) -> void:
	if finger == _stick_finger:
		_stick_finger = -1
		_move_stick(_stick_center())
	elif _button_fingers.has(finger):
		Input.action_release(_button_fingers[finger])
		_button_fingers.erase(finger)


func _move_stick(pos: Vector2) -> void:
	_stick_offset = (pos - _stick_center()).limit_length(STICK_RADIUS)
	var value := _stick_offset / STICK_RADIUS
	_set_action("move_left", -value.x)
	_set_action("move_right", value.x)
	_set_action("move_forward", -value.y)
	_set_action("move_back", value.y)
	queue_redraw()


func _set_action(action: String, strength: float) -> void:
	if strength > 0.15:
		Input.action_press(action, minf(strength, 1.0))
	else:
		Input.action_release(action)


func _draw() -> void:
	draw_circle(_stick_center(), STICK_RADIUS, Color(1, 1, 1, 0.15))
	draw_circle(_stick_center() + _stick_offset, 40.0, Color(1, 1, 1, 0.5))
	var labels := {"jump": "Прыжок", "interact": "Машина", "sprint": "Бег"}
	var buttons := _buttons()
	for action in buttons:
		draw_circle(buttons[action], BUTTON_RADIUS, Color(1, 1, 1, 0.2))
		draw_string(ThemeDB.fallback_font, buttons[action] + Vector2(-BUTTON_RADIUS, 6.0), labels[action],
			HORIZONTAL_ALIGNMENT_CENTER, BUTTON_RADIUS * 2.0, 18)

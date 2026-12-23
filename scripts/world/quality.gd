class_name Quality
extends CanvasLayer
## Три уровня качества (из client/Quality). Только выключаем и убавляем, ничего не удаляем.
## Кнопка слева: Авто -> 1 -> 2 -> 3. Авто работает только на телефоне.

const LEVELS := [
	{anim = 30, lamps = 4, decor = 0.0, people = 12, traffic = 4},
	{anim = 60, lamps = 8, decor = 0.5, people = 30, traffic = 8},
	{anim = 120, lamps = 16, decor = 1.0, people = 30, traffic = 8},
]

static var level := 3 ## 1..3, читают night.gd (фонари), жители (anim, people) и машины (traffic)

var manual := 0 ## 0 = авто
var sun: DirectionalLight3D
var phone := false
var _button := Button.new()
var _frames := 0
var _window := 0.0
var _since_raise := 0.0


static func value(key: String) -> float:
	var out: float = LEVELS[level - 1][key]
	if key == "people" and Game.quality == "phone":
		return 12.0
	return out


## следующий уровень по среднему FPS за окно
static func auto(now: int, fps: float, since_raise: float) -> int:
	if fps < 28.0 and now > 1:
		return now - 1
	if fps > 50.0 and now < 3 and since_raise >= 60.0:
		return now + 1
	return now


func _ready() -> void:
	phone = Game.quality == "phone"
	level = 3
	_button.position = Vector2(16, 160 if phone else 320)
	_button.size = Vector2(150, 44 if phone else 30)
	_button.focus_mode = Control.FOCUS_NONE
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 100
	_button.visible = false # на игровом экране чисто: кнопка только на паузе
	_button.pressed.connect(func() -> void: choose((manual + 1) % 4))
	add_child(_button)
	choose(0)


func choose(value_: int) -> void:
	manual = value_
	_button.text = "Качество: " + (str(manual) if manual > 0 else "авто")
	_frames = 0
	_window = 0.0
	apply(manual if manual > 0 else 3)


## тени: 3 как есть, 2 ближе, 1 без теней
func apply(to: int) -> void:
	level = to
	if sun:
		sun.shadow_enabled = level > 1
		sun.directional_shadow_max_distance = (60.0 if phone else 120.0) * (1.0 if level == 3 else 0.6)


func _process(dt: float) -> void:
	_button.visible = get_tree().paused
	if manual > 0 or not phone or get_tree().paused:
		return
	_since_raise += dt
	_frames += 1
	_window += dt
	if _window < 10.0:
		return
	var next := auto(level, _frames / _window, _since_raise)
	_frames = 0
	_window = 0.0
	if next != level:
		_since_raise = 0.0
		apply(next)

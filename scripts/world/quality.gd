class_name Quality
extends CanvasLayer
## Три уровня качества (из client/Quality). Только выключаем и убавляем, ничего не удаляем.
## Кнопка слева: Авто -> 1 -> 2 -> 3. Авто работает только на телефоне.

const LEVELS := [
	{anim = 30, lamps = 4, decor = 0.0, people = 12, traffic = 4, fine = 0.0, grass = 0.0, detail = 0.0, rays = 0.0},
	{anim = 60, lamps = 8, decor = 0.5, people = 30, traffic = 8, fine = 0.5, grass = 0.5, detail = 0.5, rays = 0.5},
	{anim = 120, lamps = 16, decor = 1.0, people = 30, traffic = 8, fine = 1.0, grass = 1.0, detail = 1.0, rays = 1.0},
]
## fine: рисунок материалов, grass: трава и рельеф, detail: детали домов и дорог, rays: объёмный свет и мягкие тени в углах
const HEAVY := ["fine", "grass", "rays"] ## на телефоне выключено на любом уровне
const SHADOW_FAR := 160.0 ## м, тени от солнца на ПК
const SHADOW_FAR_PHONE := 60.0

static var level := 3 ## 1..3, читают night.gd (фонари), жители (anim, people) и машины (traffic)

var manual := 0 ## 0 = авто
var sun: DirectionalLight3D
var env: Environment
var phone := false
var _button := Button.new()
var _frames := 0
var _window := 0.0
var _since_raise := 0.0


static func value(key: String) -> float:
	var out: float = LEVELS[level - 1][key]
	if key == "people" and Game.quality == "phone":
		return 12.0
	if key in HEAVY and Game.quality == "phone":
		return 0.0
	return out


## частицы по доле decor: 1 все, 0.5 через одну, 0 никаких (из decor в client/Quality)
static func decor_on(index: int, share: float) -> bool:
	return share >= 1.0 or (share > 0.0 and index % 2 == 0)


## кнопка только в меню паузы: не поверх ролика, главного меню и игры
func _paused_menu() -> bool:
	var game: Variant = get_parent().get("game") if get_parent() else null
	var menu: Node = game.sys("menu") if game else null
	return menu != null and menu.mode == "pause"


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
	_button.set_anchors_preset(Control.PRESET_BOTTOM_LEFT) # ниже меню паузы
	_button.offset_left = 16
	_button.offset_right = 186
	_button.offset_top = -60 if phone else -46
	_button.offset_bottom = -16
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
	if env: # свечение (NavoiBloom старой карты) на уровнях 2 и 3
		env.glow_enabled = level >= 2
	if sun:
		sun.shadow_enabled = level > 1
		sun.directional_shadow_max_distance = (SHADOW_FAR_PHONE if phone else SHADOW_FAR) * (1.0 if level == 3 else 0.6)
		sun.directional_shadow_blend_splits = level == 3 and not phone
	if env and RenderingServer.get_current_rendering_method() == "forward_plus": # mobile этого не умеет
		env.volumetric_fog_enabled = value("rays") > 0.0
		env.volumetric_fog_length = 96.0 if level == 3 else 64.0
		env.ssao_enabled = value("rays") >= 1.0


func _process(dt: float) -> void:
	_button.visible = _paused_menu()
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

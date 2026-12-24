class_name Quality
extends Node
## Одна настройка графики: 0 авто, 1 низкая, 2 обычная, 3 красивая. Выбирают в меню, хранит save (menu.gd, settings.quality).
## Только выключаем и убавляем, ничего не удаляем. Авто на ПК: начинает с обычной и сама снижает, если медленно.

const NAMES := ["авто", "низкая", "обычная", "красивая"]
const LEVELS := [
	{anim = 30, lamps = 4, decor = 0.0, people = 12, traffic = 8, fine = 0.0, grass = 0.0, detail = 0.0, cones = 0.0, rays = 0.0},
	{anim = 60, lamps = 8, decor = 0.5, people = 30, traffic = 14, fine = 0.5, grass = 0.5, detail = 0.5, cones = 1.0, rays = 0.0},
	{anim = 120, lamps = 16, decor = 1.0, people = 30, traffic = 14, fine = 1.0, grass = 1.0, detail = 1.0, cones = 1.0, rays = 1.0},
]
## fine: рисунок материалов, grass: трава и рельеф, detail: детали домов и дорог, cones: конусы света у фонарей,
## rays: туман с лучами, SSAO и мягкие края теней
const HEAVY := ["fine", "grass", "cones", "rays"] ## на телефоне выключено на любом уровне
const SHADOW_FAR := [0.0, 100.0, 160.0] ## м, тени от солнца на ПК по уровням
const SHADOW_FAR_PHONE := [0.0, 36.0, 60.0]
const SUN_SIZE := 0.7 ## градусы: больше = тень мягче вдали от предмета. Только на «красивой»
const LOW_SCALE := 0.75 ## на «низкой» мир рисуется в этой доле разрешения, надписи остаются чёткими
const SLOW_PC := 45.0 ## FPS: медленнее этого в среднем за WINDOW авто на ПК снижает уровень
const WINDOW := 10.0 ## с

static var level := 2 ## 1..3, читают night.gd (фонари), жители (anim, people) и машины (traffic)

var manual := 0 ## 0 = авто
var sun: DirectionalLight3D
var env: Environment
var phone := false
var _frames := 0
var _window := 0.0
var _since_raise := 0.0


static func value(key: String) -> float:
	var out: float = LEVELS[level - 1][key]
	if key == "people" and Game.quality == "phone":
		return 12.0
	if key == "traffic" and Game.quality == "phone":
		return minf(out, 8.0)
	if key in HEAVY and Game.quality == "phone":
		return 0.0
	return out


## частицы по доле decor: 1 все, 0.5 через одну, 0 никаких (из decor в client/Quality)
static func decor_on(index: int, share: float) -> bool:
	return share >= 1.0 or (share > 0.0 and index % 2 == 0)


## следующий уровень по среднему FPS за окно. На ПК только вниз: иначе картинка прыгала бы туда и обратно
static func auto(now: int, fps: float, since_raise: float, on_phone := true) -> int:
	if fps < (28.0 if on_phone else SLOW_PC) and now > 1:
		return now - 1
	if on_phone and fps > 50.0 and now < 3 and since_raise >= 60.0:
		return now + 1
	return now


func _ready() -> void:
	phone = Game.quality == "phone"
	process_mode = Node.PROCESS_MODE_ALWAYS
	choose(manual)


## выбор игрока из меню
func choose(value_: int) -> void:
	manual = clampi(value_, 0, 3)
	_frames = 0
	_window = 0.0
	if is_inside_tree():
		apply(manual if manual > 0 else (3 if phone else 2))


## надпись для меню: «авто (обычная)»
func title() -> String:
	return NAMES[manual] if manual > 0 else "%s (%s)" % [NAMES[0], NAMES[level]]


func apply(to: int) -> void:
	level = to
	var full := level == 3 and not phone
	var view := get_viewport()
	view.scaling_3d_scale = LOW_SCALE if level == 1 else 1.0
	view.msaa_3d = Viewport.MSAA_DISABLED if phone or level == 1 else Viewport.MSAA_2X
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM if full else RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW)
	if sun:
		sun.shadow_enabled = level > 1
		sun.directional_shadow_max_distance = maxf(1.0, (SHADOW_FAR_PHONE if phone else SHADOW_FAR)[level - 1])
		sun.directional_shadow_blend_splits = full
		sun.light_angular_distance = SUN_SIZE if full else 0.0
	if env: # свечение (NavoiBloom старой карты) на уровнях 2 и 3
		env.glow_enabled = level >= 2
		if RenderingServer.get_current_rendering_method() == "forward_plus": # mobile этого не умеет
			env.volumetric_fog_enabled = value("rays") > 0.0
			env.volumetric_fog_length = 96.0
			env.ssao_enabled = value("rays") > 0.0


func _process(dt: float) -> void:
	if manual > 0 or Game.testing:
		return
	var game: Game = get_parent().game
	if game == null or not game.is_ready or not game.sys("state") or not game.sys("state").playing() or not DisplayServer.window_is_focused():
		_frames = 0 # загрузка, меню и ролик не показывают скорость игры
		_window = 0.0
		return
	_since_raise += dt
	_frames += 1
	_window += dt
	if _window < WINDOW:
		return
	var next := auto(level, _frames / _window, _since_raise, phone)
	_frames = 0
	_window = 0.0
	if next != level:
		_since_raise = 0.0
		apply(next)

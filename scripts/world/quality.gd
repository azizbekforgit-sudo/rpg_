class_name Quality
extends Node
## Одна настройка графики: 0 авто, 1 низкая, 2 обычная, 3 красивая. Выбирают в меню, хранит save (menu.gd, settings.quality).
## Только выключаем и убавляем, ничего не удаляем. Авто на ПК: начинает с обычной, снижает, если медленно, и возвращает, когда лаг прошёл.

const NAMES := ["авто", "низкая", "обычная", "красивая"]
const LEVELS := [
	{anim = 30, lamps = 4, decor = 0.0, people = 12, traffic = 8, fine = 0.0, grass = 0.0, detail = 0.0, cones = 0.0, rays = 0.0},
	{anim = 60, lamps = 8, decor = 0.5, people = 40, traffic = 24, fine = 0.5, grass = 0.5, detail = 0.5, cones = 1.0, rays = 0.0},
	{anim = 120, lamps = 16, decor = 1.0, people = 40, traffic = 24, fine = 1.0, grass = 1.0, detail = 1.0, cones = 1.0, rays = 1.0},
]
## fine: рисунок материалов, grass: трава и рельеф, detail: детали домов и дорог, cones: конусы света у фонарей,
## rays: туман с лучами, SSAO и мягкие края теней
const HEAVY := ["fine", "grass", "cones", "rays"] ## на телефоне выключено на любом уровне
const SHADOW_FAR := [0.0, 100.0, 160.0] ## м, тени от солнца на ПК по уровням. На телефоне их нет: остаются пятна под машинами и людьми (spots.gd)
const OCCLUSION := true ## не рисовать то, что за домами (коробки ставит blocks.gd). false: выключить
const SUN_SIZE := 0.7 ## градусы: больше = тень мягче вдали от предмета. Только на «красивой»
const LOW_SCALE := 0.75 ## на «низкой» мир рисуется в этой доле разрешения, надписи остаются чёткими
const SLOW_PC := 45.0 ## FPS: медленнее этого в среднем за WINDOW авто на ПК снижает уровень
const FAST_PC := 58.0 ## FPS: быстрее этого подряд WAIT секунд авто на ПК возвращает уровень
const WAIT := 60.0 ## с
const WAIT_MAX := 960.0 ## с: вернули и снова медленно, значит рано: каждый раз ждём вдвое дольше
const TOP_PC := 2 ## выше обычной авто на ПК не поднимает, «красивую» выбирает игрок
const TREE_CUT_PHONE := 25.0 ## м: телефон, ближе целое дерево, дальше четыре карточки (trees.gd)
const TREE_CUT_LOW := 45.0 ## м: то же на «низкой» у ПК
const CROWD := ["people", "traffic"] ## людей и машины авто на ПК убирает последними
const WINDOW := 10.0 ## с

static var level := 2 ## 1..3, читают night.gd (фонари), жители (anim, people) и машины (traffic)
static var crowded := false ## низкая картинка, но людей и машин ещё как на обычной

var manual := 0 ## 0 = авто
var sun: DirectionalLight3D
var env: Environment
var phone := false
var _frames := 0
var _window := 0.0
var _since_raise := 0.0
var _smooth := 0.0 ## ПК: с подряд быстро
var _wait := WAIT
var _raised := INF ## ПК: с после последнего возврата


static func value(key: String) -> float:
	var out: float = LEVELS[level - 1][key]
	if crowded and key in CROWD:
		out = maxf(out, LEVELS[1][key])
	if key == "people" and Game.quality == "phone":
		return 12.0
	if key == "traffic" and Game.quality == "phone":
		return minf(out, 8.0)
	if key in HEAVY and Game.quality == "phone":
		return 0.0
	return out


## телефон или «низкая» у ПК: бережём видеокарту (деревья, улицы, дома)
static func weak() -> bool:
	return Game.quality == "phone" or level == 1


## м, до которых дерево целое; 0: обычный вид, переключаются куски целиком
static func tree_cut() -> float:
	if Game.quality == "phone":
		return TREE_CUT_PHONE
	return TREE_CUT_LOW if level == 1 else 0.0


## частицы по доле decor: 1 все, 0.5 через одну, 0 никаких (из decor в client/Quality)
static func decor_on(index: int, share: float) -> bool:
	return share >= 1.0 or (share > 0.0 and index % 2 == 0)


## телефон: следующий уровень по среднему FPS за окно
static func auto(now: int, fps: float, since_raise: float) -> int:
	if fps < 28.0 and now > 1:
		return now - 1
	if fps > 50.0 and now < 3 and since_raise >= 60.0:
		return now + 1
	return now


## ПК: [уровень, толпа на месте]. Вниз: сначала тени, трава и детали, потом люди и машины. Вверх в обратном порядке.
## smooth: сколько секунд подряд быстро, wait: сколько нужно
static func auto_pc(now: int, crowd: bool, fps: float, smooth: float, wait: float) -> Array:
	if fps < SLOW_PC:
		if now > 1:
			return [now - 1, now == 2]
		return [now, false]
	if fps > FAST_PC and smooth >= wait:
		if now == 1 and not crowd:
			return [now, true]
		if now < TOP_PC:
			return [now + 1, false]
	return [now, crowd]


func _ready() -> void:
	phone = Game.quality == "phone"
	process_mode = Node.PROCESS_MODE_ALWAYS
	choose(manual)


## выбор игрока из меню
func choose(value_: int) -> void:
	manual = clampi(value_, 0, 3)
	_frames = 0
	_window = 0.0
	_smooth = 0.0
	_wait = WAIT
	_raised = INF
	crowded = false
	if is_inside_tree():
		apply(manual if manual > 0 else (3 if phone else 2))


## надпись для меню: «авто (обычная)»
func title() -> String:
	return NAMES[manual] if manual > 0 else "%s (%s)" % [NAMES[0], NAMES[level]]


func apply(to: int) -> void:
	level = to
	var full := level == 3 and not phone
	var view := get_viewport()
	view.use_occlusion_culling = OCCLUSION
	view.scaling_3d_scale = LOW_SCALE if level == 1 else 1.0
	view.msaa_3d = Viewport.MSAA_DISABLED if phone or level == 1 else Viewport.MSAA_2X
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM if full else RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW)
	light(full)


## тени, свечение и лучи под уровень
func light(full: bool) -> void:
	if sun:
		sun.shadow_enabled = level > 1 and not phone
		sun.directional_shadow_max_distance = maxf(1.0, SHADOW_FAR[level - 1])
		sun.directional_shadow_blend_splits = full
		sun.light_angular_distance = SUN_SIZE if full else 0.0
	if env: # свечение (NavoiBloom старой карты) на уровнях 2 и 3, на телефоне никогда
		env.glow_enabled = level >= 2 and not phone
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
	var fps := _frames / _window
	var took := _window
	_frames = 0
	_window = 0.0
	if not phone:
		_step_pc(fps, took)
		return
	var next := auto(level, fps, _since_raise)
	if next != level:
		_since_raise = 0.0
		apply(next)


## окно измерения на ПК кончилось
func _step_pc(fps: float, seconds: float) -> void:
	_raised += seconds
	_smooth = _smooth + seconds if fps > FAST_PC else 0.0
	var next := auto_pc(level, crowded, fps, _smooth, _wait)
	if next[0] == level and next[1] == crowded:
		return
	var up: bool = next[0] > level or (next[0] == level and next[1])
	if up:
		_raised = 0.0
	elif _raised < _wait * 2.0: # вернули зря
		_wait = minf(_wait * 2.0, WAIT_MAX)
	_smooth = 0.0
	crowded = next[1]
	if next[0] != level:
		apply(next[0])

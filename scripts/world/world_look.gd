class_name WorldLook
extends Node3D
## Свет и небо: тёплый вечер, как в референсе. Время как в карте Roblox: 16:36.

const SUN_SIZE := 0.7 ## градусы: больше = тень мягче вдали от предмета
const RAYS := 0.0016 ## густота воздуха для лучей солнца: больше 0.004 уже молоко
const CONTRAST := 1.05
const SATURATION := 1.08

var sun := DirectionalLight3D.new()
var env := Environment.new()
var _ramp := Gradient.new()
var game ## ставит Game: quality.gd спрашивает про меню


func _ready() -> void:
	var quality := Quality.new()
	quality.sun = sun
	quality.env = env
	add_child.call_deferred(quality) # после настройки солнца
	sun.rotation_degrees = Vector3(-27, 128, 0)
	sun.light_color = Color(1.0, 0.86, 0.66)
	sun.light_energy = 1.55
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = Quality.SHADOW_FAR
	sun.directional_shadow_split_1 = 0.07 # первый каскад 11 м: чётко у ног
	sun.directional_shadow_split_2 = 0.2
	sun.directional_shadow_split_3 = 0.48
	sun.directional_shadow_fade_start = 0.85
	sun.shadow_bias = 0.05
	sun.shadow_normal_bias = 1.2 # меньше: полосы на стенах, больше: тень отрывается от предмета
	sun.light_angular_distance = 0.0 if Game.quality == "phone" else SUN_SIZE
	sun.light_volumetric_fog_energy = 1.0
	if Game.quality == "phone": # два каскада и ближе: теней в кадре в разы меньше
		sun.directional_shadow_max_distance = Quality.SHADOW_FAR_PHONE
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(sun)
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color(0.2, 0.42, 0.72)
	sky.sky_horizon_color = Color(0.93, 0.8, 0.62)
	sky.ground_horizon_color = Color(0.93, 0.8, 0.62)
	sky.ground_bottom_color = Color(0.45, 0.4, 0.34)
	sky.sky_curve = 0.12
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.66, 0.68, 0.76)
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 1.6
	env.glow_intensity = 0.35
	env.glow_hdr_threshold = 1.7
	env.fog_enabled = true
	env.fog_light_color = Color(0.9, 0.78, 0.62)
	env.fog_mode = Environment.FOG_MODE_DEPTH # край загруженного города прячется в дымке
	var far := 230.0 if Game.quality == "phone" else 450.0 # как City.far
	env.fog_depth_begin = far * 0.15
	env.fog_depth_end = far * 1.05
	env.fog_depth_curve = 1.3
	env.fog_density = 1.0
	env.fog_sky_affect = 0.0
	env.volumetric_fog_density = RAYS
	env.volumetric_fog_albedo = Color(1.0, 0.93, 0.82)
	env.volumetric_fog_anisotropy = 0.6 # лучи видны против солнца, а не со всех сторон
	env.volumetric_fog_ambient_inject = 0.0
	env.volumetric_fog_sky_affect = 0.0
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.6
	env.ssao_power = 1.4
	env.adjustment_enabled = true
	env.adjustment_contrast = CONTRAST
	env.adjustment_saturation = SATURATION
	_ramp.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_LINEAR
	var ramp := GradientTexture1D.new()
	ramp.width = 256
	ramp.use_hdr = true
	ramp.gradient = _ramp
	env.adjustment_color_correction = ramp
	grade(0.0)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


## цвет кадра: днём тёплый свет и чуть синие тени, ночью (k = 1) холодный. Зовёт night.gd
func grade(k: float) -> void:
	_ramp.set_color(0, Color(0.0, 0.002, 0.012).lerp(Color(0.0, 0.004, 0.02), k))
	_ramp.set_color(1, Color(1.0, 0.985, 0.94).lerp(Color(0.94, 0.97, 1.0), k))
	env.adjustment_saturation = lerpf(SATURATION, 0.96, k)
	env.volumetric_fog_density = lerpf(RAYS, RAYS * 2.0, k) # ночью в воздухе видны фары
	env.glow_hdr_threshold = lerpf(1.7, 1.15, k)
	env.glow_intensity = lerpf(0.35, 0.5, k)

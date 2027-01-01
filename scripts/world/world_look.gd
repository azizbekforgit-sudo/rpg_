class_name WorldLook
extends Node3D
## Свет и небо: тёплый вечер, как в референсе. Время как в карте Roblox: 16:36.

const RAYS := 0.0016 ## густота воздуха для лучей солнца: больше 0.004 уже молоко
const CONTRAST := 1.05
const SATURATION := 1.08
const SEASON := "зима" ## время года: зимой ёлка и снеговики, листья не падают
const Spots := preload("res://scripts/world/spots.gd")
const HORIZON := Color(0.96, 0.8, 0.59) ## тёплый край неба днём
const HAZE := Color(0.76, 0.8, 0.88) ## дымка: дома вдали светлее и голубее, чем вблизи

static func winter() -> bool:
	return SEASON == "зима"


var sun := DirectionalLight3D.new()
var env := Environment.new()
var quality := Quality.new() ## настройка графики, её меняет menu.gd
var _ramp := Gradient.new()
var game ## ставит Game: quality.gd спрашивает, идёт ли игра


func _ready() -> void:
	sun.rotation_degrees = Vector3(-27, 128, 0)
	sun.light_color = Color(1.0, 0.86, 0.66)
	sun.light_energy = 1.55
	sun.shadow_enabled = true
	sun.directional_shadow_split_1 = 0.07 # первый каскад 11 м: чётко у ног
	sun.directional_shadow_split_2 = 0.2
	sun.directional_shadow_split_3 = 0.48
	sun.directional_shadow_fade_start = 0.85
	sun.shadow_bias = 0.05
	sun.shadow_normal_bias = 1.2 # меньше: полосы на стенах, больше: тень отрывается от предмета
	sun.light_volumetric_fog_energy = 1.0
	add_child(sun)
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color(0.2, 0.42, 0.72)
	sky.sky_horizon_color = HORIZON
	sky.ground_horizon_color = HORIZON
	sky.ground_bottom_color = Color(0.45, 0.4, 0.34)
	sky.sky_curve = 0.2 # тёплая полоса у горизонта шире, как в ролике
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
	env.fog_light_color = HAZE
	env.fog_aerial_perspective = 0.0 if Game.quality == "phone" else 0.4 # у самого края город растворяется в цвете неба
	env.fog_sun_scatter = 0.12 # против солнца дымка теплее
	env.fog_mode = Environment.FOG_MODE_DEPTH # край загруженного города прячется в дымке
	var far := 230.0 if Game.quality == "phone" else 450.0 # как City.far
	env.fog_depth_begin = far * 0.15
	env.fog_depth_end = far * 1.05
	env.fog_depth_curve = 1.1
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
	var spots := Spots.new() # тёмные пятна под машинами и людьми
	spots.look = self
	add_child(spots)
	quality.sun = sun
	quality.env = env
	add_child(quality) # последним: он настраивает тени, лучи и сглаживание под уровень


## цвет кадра: днём тёплый свет и чуть синие тени, ночью (k = 1) холодный. Зовёт night.gd
func grade(k: float) -> void:
	_ramp.set_color(0, Color(0.0, 0.002, 0.012).lerp(Color(0.0, 0.004, 0.02), k))
	_ramp.set_color(1, Color(1.0, 0.985, 0.94).lerp(Color(0.94, 0.97, 1.0), k))
	env.adjustment_saturation = lerpf(SATURATION, 0.96, k)
	env.volumetric_fog_density = lerpf(RAYS, RAYS * 2.0, k) # ночью в воздухе видны фары
	env.glow_hdr_threshold = lerpf(1.7, 1.15, k)
	env.glow_intensity = lerpf(0.35, 0.5, k)

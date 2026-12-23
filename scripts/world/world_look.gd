class_name WorldLook
extends Node3D
## Свет и небо: тёплый вечер, как в референсе. Время как в карте Roblox: 16:36.

var sun := DirectionalLight3D.new()
var env := Environment.new()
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
	sun.directional_shadow_max_distance = 120.0
	if Game.quality == "phone": # два каскада и ближе: теней в кадре в разы меньше
		sun.directional_shadow_max_distance = 60.0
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
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

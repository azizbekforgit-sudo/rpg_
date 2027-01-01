class_name Air
extends Node3D
## Частицы рядом с камерой: пылинки в вечернем свете, падающие листья у деревьев, пар из люков ночью,
## брызги у струи Фархода. Снег у ёлки уже есть в room_use.gd, искры и дым машин в car_extras.gd.

const DUST := 90 ## пылинок
const LEAVES := 16 ## листьев в воздухе
const STEAM := 2 ## люков с паром одновременно
const SPLASH := 70 ## брызг
const STEAM_NEAR := 32.0 ## м
const SPLASH_NEAR := 90.0 ## м
const JET := Vector3(8.2, 0.4, 52.8) ## куда падает струя, метры по осям дворца (room Farhod)

var city: City
var _dust: GPUParticles3D
var _leaves: GPUParticles3D
var _steam: Array[GPUParticles3D] = []
var _splash: GPUParticles3D
var _splash_at := Vector3.INF
var _wait := 0.0
var _share := -1.0


func _ready() -> void:
	if Game.quality == "phone":
		set_process(false)
		return
	_dust = _make(DUST, 9.0, Vector3(11, 3, 11), _dot(0.022, Color(1.0, 0.88, 0.66, 0.4), false))
	var p := _dust.process_material as ParticleProcessMaterial
	p.initial_velocity_max = 0.25
	p.gravity = Vector3(0.05, 0.01, 0.03)
	_leaves = _make(LEAVES, 7.0, Vector3(13, 1.5, 13), _leaf())
	p = _leaves.process_material
	p.initial_velocity_max = 0.6
	p.gravity = Vector3(0.12, -0.35, 0.08)
	p.turbulence_enabled = true
	p.turbulence_noise_strength = 0.7
	p.turbulence_noise_scale = 3.0
	p.color = Color(0.62, 0.36, 0.08)
	for i in STEAM:
		var steam := _make(14, 3.2, Vector3(0.2, 0.02, 0.2), _dot(0.9, Color(0.8, 0.83, 0.9, 0.1), false))
		p = steam.process_material
		p.direction = Vector3.UP
		p.spread = 12.0
		p.initial_velocity_min = 0.4
		p.initial_velocity_max = 0.8
		p.gravity = Vector3(0.1, 0.05, 0.0)
		p.scale_min = 0.6
		p.scale_max = 1.5
		_steam.append(steam)
	_splash = _make(SPLASH, 0.9, Vector3(1.4, 0.05, 1.0), _dot(0.07, Color(0.88, 0.95, 1.0, 0.7), true))
	p = _splash.process_material
	p.direction = Vector3.UP
	p.spread = 38.0
	p.initial_velocity_min = 1.2
	p.initial_velocity_max = 3.2
	p.gravity = Vector3(0, -9.0, 0)
	var list: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/places.json"))
	for place: Dictionary in (list if list is Array else list.places):
		if place.kind == "Farhod":
			_splash_at = U.p(place.x, place.y, place.z) + Basis(Vector3.UP, deg_to_rad(float(place.yaw))) * JET


func _process(dt: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var at := camera.global_position
	_dust.global_position = at
	_leaves.global_position = at + Vector3(0, 4.5, 0)
	_wait -= dt
	if _wait > 0.0:
		return
	_wait = 1.0
	var share := Quality.value("decor")
	if share != _share:
		_share = share
		for one: GPUParticles3D in [_dust, _leaves, _splash] + _steam:
			one.amount_ratio = share
	var roof := _under_roof(at)
	_dust.emitting = share > 0.0 and city.dark < 0.6 and not roof
	_leaves.emitting = share > 0.0 and not roof and not WorldLook.winter() and _tree_near(at)
	_splash.emitting = share > 0.0 and at.distance_to(_splash_at) < SPLASH_NEAR
	if _splash.emitting:
		_splash.global_position = _splash_at
	var holes: Array = []
	var details := city.get_node_or_null("Details") as Details
	if details and share > 0.0 and city.dark > 0.3:
		holes = details.near(Details.MANHOLE, at, STEAM_NEAR)
	for i in _steam.size():
		_steam[i].emitting = i < holes.size()
		if i < holes.size():
			_steam[i].global_position = holes[i]


func _under_roof(at: Vector3) -> bool:
	var meadow := city.get_node_or_null("Meadow") as Meadow
	return meadow != null and meadow.roof(at)


func _tree_near(at: Vector3) -> bool:
	var trees := city.get_node_or_null("Trees") as Trees
	if trees == null:
		return false
	for t: PackedFloat64Array in trees.chunks.get("%d_%d" % [floori(at.x / Trees.CHUNK), floori(at.z / Trees.CHUNK)], []):
		if int(t[6]) >= 10 and Vector2(t[1] - at.x, t[3] - at.z).length() < 16.0:
			return true
	return false


func _make(amount: int, life: float, half: Vector3, mesh: Mesh) -> GPUParticles3D:
	var out := GPUParticles3D.new()
	out.amount = amount
	out.lifetime = life
	out.emitting = false
	out.local_coords = false # облако идёт за камерой, а сами частицы остаются в мире
	out.draw_pass_1 = mesh
	out.visibility_aabb = AABB(Vector3(-20, -12, -20), Vector3(40, 24, 40))
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var how := ParticleProcessMaterial.new()
	how.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	how.emission_box_extents = half
	how.spread = 180.0
	var fade := Gradient.new() # появляется и тает
	fade.offsets = PackedFloat32Array([0.0, 0.2, 0.7, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	how.color_ramp = ramp
	out.process_material = how
	add_child(out)
	return out


## мягкая точка лицом к камере
func _dot(size: float, color: Color, lit: bool) -> Mesh:
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	var spot := GradientTexture2D.new()
	spot.gradient = fade
	spot.width = 32
	spot.height = 32
	spot.fill = GradientTexture2D.FILL_RADIAL
	spot.fill_from = Vector2(0.5, 0.5)
	spot.fill_to = Vector2(0.5, 0.0)
	var paint := StandardMaterial3D.new()
	paint.albedo_texture = spot
	paint.albedo_color = color
	paint.vertex_color_use_as_albedo = true
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX if lit else BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	quad.material = paint
	return quad


func _leaf() -> Mesh:
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	var quad := QuadMesh.new()
	quad.size = Vector2(0.09, 0.05)
	quad.material = paint
	return quad

extends Node3D
## Время суток (из CityClock: то же время, что у жителей, сутки 40 минут, шаг 2 с). Система "night".
## Вечером: солнце и небо темнеют, фонари и неон ярче, ближние фонари светят по-настоящему.

signal hour_changed(h: float)

const STEP := 2.0
const EVENING := 16.6 ## 16:36, с этого часа начинаются снимки и тесты
const TURN := 1.0 / 6.0 ## часа: столько солнце переезжает в луну и обратно
const MOON := Vector2(-40.0, 0.0)

var game
var hour := EVENING
var forced := -1.0 ## час вручную (снимки)
var _lights: Array[OmniLight3D] = []
var _pools := LampPools.new()
var _wait := 0.0
var _near := 0.0
var _clock := 0.0
var _shown := -1.0
var _was := Vector3.ZERO ## где был игрок прошлый раз: на скорости свет ставим с запасом вперёд
var _sun_at := Vector2.INF ## куда солнце идёт: поворот плавный, иначе тени прыгают каждые 2 с


## 0 днём, 1 ночью: сумерки 17:30-19:30, рассвет 5:30-7:00
static func dark(h: float) -> float:
	return maxf(smoothstep(17.5, 19.5, h), 1.0 - smoothstep(5.5, 7.0, h))


## наклон и поворот солнца, градусы. Солнце встаёт на востоке (+x, поворот 90), в полдень на юге, садится на западе (-90).
## Ночью это луна. У 6:00 и 19:00 солнце и луна меняются плавно, за 10 игровых минут
static func sun_angle(h: float) -> Vector2:
	var day := clampf(h, 6.0, 19.0)
	var sun := Vector2(-maxf(6.0, 50.0 * sin(PI * (day - 6.0) / 13.0)), 90.0 - (day - 6.0) * 180.0 / 13.0)
	var moon := maxf(smoothstep(19.0, 19.0 + TURN, h), 1.0 - smoothstep(6.0 - TURN, 6.0, h))
	return sun.lerp(MOON, moon)


func start() -> void:
	add_child(_pools)
	for i in (4 if Game.quality == "phone" else 12):
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.82, 0.55)
		light.omni_range = 22.0
		light.shadow_enabled = false
		light.light_volumetric_fog_energy = 0.3 # сам конус рисует lamp_pools.gd
		light.visible = false
		add_child(light)
		_lights.append(light)


func _process(dt: float) -> void:
	_clock += dt
	_wait -= dt
	_near -= dt
	if _wait <= 0.0 or (forced >= 0.0 and forced != hour):
		_wait = STEP
		var people: Node = game.sys("people")
		var h: float = forced if forced >= 0.0 else (EVENING if Game.testing else (people.hour() if people else NpcZones.hour_at(_clock)))
		if h != _shown:
			_shown = h
			hour = h
			apply(h)
			hour_changed.emit(h)
			_near = 0.0
	_turn_sun(dt)
	if _near <= 0.0:
		_near = 0.2
		_place()


func _turn_sun(dt: float) -> void:
	var look: Node = game.sys("look")
	if look == null or _sun_at == Vector2.INF:
		return
	var sun: DirectionalLight3D = look.sun
	var now := Vector2(sun.rotation_degrees.x, sun.rotation_degrees.y)
	var gap := Vector2(_sun_at.x - now.x, rad_to_deg(angle_difference(deg_to_rad(now.y), deg_to_rad(_sun_at.y))))
	if gap.length() < 0.005:
		return
	now += gap if gap.length() > 40.0 else gap * minf(1.0, dt / STEP) # прыжок часов: сразу
	sun.rotation_degrees = Vector3(now.x, now.y, 0)


func apply(h: float) -> void:
	var k := dark(h)
	var look: Node = game.sys("look")
	if look:
		var sun: DirectionalLight3D = look.sun
		_sun_at = sun_angle(h)
		sun.light_color = Color(1.0, 0.86, 0.66).lerp(Color(0.55, 0.65, 1.0), k)
		sun.light_energy = lerpf(1.55, 0.18, k)
		var env: Environment = look.env
		var sky := env.sky.sky_material as ProceduralSkyMaterial
		var horizon := WorldLook.HORIZON.lerp(Color(0.09, 0.1, 0.2), k)
		sky.sky_top_color = Color(0.2, 0.42, 0.72).lerp(Color(0.015, 0.025, 0.08), k)
		sky.sky_horizon_color = horizon
		sky.ground_horizon_color = horizon
		sky.ground_bottom_color = Color(0.45, 0.4, 0.34).lerp(Color(0.04, 0.04, 0.06), k)
		env.fog_light_color = WorldLook.HAZE.lerp(Color(0.08, 0.09, 0.17), k)
		env.ambient_light_color = Color(0.66, 0.68, 0.76).lerp(Color(0.28, 0.34, 0.6), k)
		env.ambient_light_energy = lerpf(0.75, 0.55, k)
		look.grade(k)
	var city: City = game.sys("city")
	if city:
		city.set_glow("neon", lerpf(0.35, 2.4, k)) # вывески, плафоны и гирлянды из неона
		city.set_night(k) # окна домов
		HouseKit.material().set_shader_parameter("hour", h) # по часам: окна и карниз типовых домов
		var lamps: Node = city.get_node_or_null("Lamps")
		if lamps:
			lamps.set_glow(lerpf(0.0, 2.5, k))
			_pools.lamps = lamps
			lamps.pools = _pools
		if city.pools == null:
			city.pools = _pools
	var film: Node = game.sys("film")
	if film:
		film.set_night(k)
	_pools.strength(k)


## ближние к игроку головы фонарей получают настоящий свет из пула
func _place() -> void:
	var k := dark(hour)
	var found: Array = [] ## [расстояние^2, где]
	var focus: Node3D = game.focus()
	if k > 0.05 and _pools.lamps and focus:
		var at := focus.global_position
		var lead := ((at - _was) * 3.0).limit_length(20.0) if at.distance_to(_was) < 30.0 else Vector3.ZERO
		_was = at
		at += lead
		var cx := floori(at.x / 64.0)
		var cz := floori(at.z / 64.0)
		for x in range(cx - 1, cx + 2):
			for z in range(cz - 1, cz + 2):
				for l: PackedFloat64Array in _pools.lamps.chunks.get("%d_%d" % [x, z], []):
					if _pools.lamps.hidden.has(int(l[0])):
						continue
					for head: Vector3 in LampMesh.HEADS[int(l[1])]:
						var p := Vector3(l[2], l[3], l[4]) + Basis(Vector3.UP, float(l[5])) * head
						found.append([at.distance_squared_to(p), p])
		var city: City = game.sys("city")
		if city:
			for p: Vector3 in city.heads_near(at):
				found.append([at.distance_squared_to(p), p])
		found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var allowed := mini(_lights.size(), int(Quality.value("lamps")))
	for i in _lights.size():
		var on := i < allowed and i < found.size()
		_lights[i].visible = on
		if on:
			_lights[i].global_position = (found[i][1] as Vector3) - Vector3(0, 0.4, 0)
			_lights[i].light_energy = 5.0 * k

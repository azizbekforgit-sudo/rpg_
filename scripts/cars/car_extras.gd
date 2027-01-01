class_name CarExtras
extends Node
## Свет, звук и особые функции одной машины. Старое: CarSounds, Extras, FleetService (фары, крыша,
## борт, стоп-сигналы), FleetClient (прыжок), ArcadeDrive.animate (крыло, мосты монстра).

const S := U.STUD
const K := 1.08 ## масштаб машин
const HOP_COOLDOWN := 1.2
# ===== звук: что можно крутить =====
const ENGINE := [0.45, 0.4] ## громкость мотора на холостых и прибавка от газа
const TYRE := 0.4 ## шины на полной скорости
const WIND := 0.6 ## ветер на полной скорости
const WIND_FROM := 18.0 ## м/с
const SIREN := 0.7
const CRASH_MID := 4.5 ## м/с: сила удара dv, с которой он средний
const CRASH_HEAVY := 10.0
const SCRAPE_TO := 6.0 ## м/с: слабее на ходу слышно ещё и скрежет
const GEARS := [0.0, 0.16, 0.34, 0.58, 1.0] ## доля наибольшей скорости, где включается передача
const HORN_WAIT := 3.0 ## с: столько водитель терпит игрока перед бампером
const Words := preload("res://scripts/game/words.gd")
## гудки на выбор: название, звук, [высота тона каждого голоса]. 0: заводской, по виду машины
const HORNS := [["Заводской", "", [1.0]], ["Звонкий", "horn_mini", [1.25]], ["Двойной", "horn_sedan", [1.0, 1.26]],
	["Грузовой", "horn_truck", [1.0]], ["Теплоход", "horn_truck", [0.7, 0.88]]]
const LIBRARY := "res://scripts/game/sounds.gd"
## мотор по кузову; остальные седаны
const MOTOR := {city = "mini", tiny_car = "mini", kichik_xetchbek = "mini", xetchbek = "mini", quticha = "mini", supercar = "sport", coupe = "sport",
	sport_sedan = "sport", beach = "sport", hill_suv = "suv", pickup = "suv", oila_jipi = "suv", krossover = "suv", kupe_krossover = "suv", monster = "suv",
	van = "suv", miniven = "suv", truck = "truck", fire = "truck", furgoncha = "truck", elektro = "electric"}
# ====================================
## крышки: деталь, ось петли в studs без масштаба, угол в градусах, что писать
const LIDS := {
	police = {part = "PoliceTrunk", hinge = Vector3(0, 1.582, 6.214), angle = -68.0, open = "Открыть багажник", close = "Закрыть багажник"},
	city = {part = "CityHatch", hinge = Vector3(0, 3.38, 5.714), angle = -78.0, open = "Открыть багажник", close = "Закрыть багажник"},
	coupe = {part = "CoupeHood", hinge = Vector3(0, 1.37, -3.34), angle = 52.0, open = "Открыть капот", close = "Закрыть капот"},
	truck = {part = "TruckTailgate", hinge = Vector3(0, 1.41, 15.0), angle = 172.0, open = "Открыть борт", close = "Закрыть борт"},
	fire = {part = "FireShutter", hinge = Vector3.ZERO, angle = 0.0, open = "Открыть ящик", close = "Закрыть ящик"},
}
const ROOF_HINGE := Vector3(0, 1.23, 4.04)

var car: Car
var lights := false
var horn_kind := 0 ## номер в HORNS
var siren := false
var siren_tone := 1.0 ## высота сирены: гудок служебной меняет (work.gd)
var _far := false ## фары светятся без лучей
static var _shines := {} ## цвет -> материал
var roof_up := false
var lid_open := false
var stopping := false
var _lid_amount := 0.0
var _roof_amount := 1.0 ## 1: сложена
var _pods := 0.0
var _wing := 0.0
var _hop_at := -10.0
var _clock := 0.0
var _flash := -1
var share := 2 ## сколько петель этой машине можно, раздаёт sounds.gd
var _loops := {} ## имя -> {player, now, want, pitch}
var _revs := 0.0
var _was_driver := ""
var _start_until := 0.0
var _crash_at := -10.0
var _gate := {}
var _moving := false
var _grass := false
var _look_at := 0.0
var _blocked := 0.0
var _turning := 0.0
var _smoke: CPUParticles3D ## единственный дым машины
var _smoke_now := 0
var _beams: Array = []
var _lamps: Array = []

static var all: Array[CarExtras] = []
static var sounds: Node ## система звука, пока игра идёт
static var _library: GDScript


# ===== чистые функции =====

## {engine, pitch, skid}: громкости 0..1; speed, side, max_speed в studs/с
static func sound(speed: float, side: float, max_speed: float, running: bool, heavy: bool) -> Dictionary:
	var revs := clampf(speed / maxf(max_speed, 1.0), 0.0, 1.0)
	return {engine = 0.25 + 0.35 * revs if running else 0.0, pitch = (0.7 + 1.1 * revs) * (0.75 if heavy else 1.0),
		skid = minf(0.5, (side - 8.0) / 40.0) if running and side > 8.0 else 0.0}


## какой маяк горит в момент t: 1 красный, 2 синий, 0 пауза; две вспышки на каждой стороне
static func flash_at(t: float) -> int:
	var cycle := fmod(t, 0.6)
	var side := 1 if cycle < 0.3 else 2
	return side if fmod(cycle, 0.15) < 0.09 else 0


static func heavy(kind: String) -> bool:
	return kind == "truck" or kind == "monster"


static func motor(kind: String) -> String:
	return MOTOR.get(kind, "sedan")


## обороты 0..1: на каждой передаче растут и падают; ratio: доля наибольшей скорости
static func revs(ratio: float, gas: float, electric: bool) -> float:
	ratio = clampf(ratio, 0.0, 1.0)
	if electric:
		return ratio
	for g in range(1, GEARS.size()):
		if ratio <= GEARS[g]:
			var part := inverse_lerp(GEARS[g - 1], GEARS[g], ratio)
			return clampf(lerpf(0.05 if g == 1 else 0.4, 0.92, part) + 0.08 * maxf(gas, 0.0), 0.0, 1.0)
	return 1.0


## доли холостых, средних и высоких оборотов и высота каждой записи
static func layers(r: float) -> Dictionary:
	return {idle = [1.0 - smoothstep(0.12, 0.38, r), 0.92 + r * 0.9], mid = [smoothstep(0.12, 0.38, r) * (1.0 - smoothstep(0.6, 0.85, r)), 0.72 + r * 0.6],
		high = [smoothstep(0.6, 0.85, r), 0.62 + r * 0.5]}


static func has_siren(kind: String) -> bool:
	return kind == "police" or kind == "fire"


# ===== сборка =====

func _ready() -> void:
	car = get_parent()
	all.append(self)
	car.crashed.connect(_on_crash)
	for part in ["SuperFlame", "MonsterFlame", "BeachTop"]:
		var n := _part(part)
		if n:
			n.visible = false


func _part(part: String) -> MeshInstance3D:
	return car.model.get_node_or_null(part) as MeshInstance3D


func _exit_tree() -> void:
	all.erase(self)


func _enter_tree() -> void:
	if car and not all.has(self): # вернули на сцену
		all.append(self)


## есть ли что слушать
func loud() -> bool:
	return is_inside_tree() and (car.driver != "" or siren)


func far_from(at: Vector3) -> float:
	return 0.0 if car.driver == "player" else car.global_position.distance_to(at)


func _say(name_: String, volume := 1.0, pitch := 1.0) -> void:
	if is_instance_valid(sounds) and car.is_inside_tree():
		sounds.play(name_, car.global_position + Vector3.UP * 0.6, volume, &"Cars", pitch)


func _once(key: String, sec: float) -> bool:
	if _clock - _gate.get(key, -INF) < sec:
		return false
	_gate[key] = _clock
	return true


## хлопок двери
func thud() -> void:
	var opened := car.doors.values().any(func(d: Dictionary) -> bool: return d.amount > 0.5)
	_say("door_close" if opened else "door_open", 0.8, 0.85 if heavy(car.kind) else 1.0)


## car.crashed: dv в м/с
func _on_crash(_car: Car, _other: Object, _zone: String, dv: float) -> void:
	if _clock - _crash_at < 0.15: # одно касание, два сигнала
		return
	_crash_at = _clock
	_say("crash_heavy" if dv >= CRASH_HEAVY else ("crash_mid" if dv >= CRASH_MID else "crash_light"), clampf(0.5 + dv / 20.0, 0.5, 1.2))
	if dv < SCRAPE_TO and car.linear_velocity.length() > 9.0 and _once("scrape", 1.5): # вскользь на ходу
		_say("scrape", 0.6)


func horn() -> void:
	if _once("horn", 0.6):
		var sound_: String = HORNS[horn_kind][1]
		if sound_ == "":
			sound_ = "horn_" + {mini = "mini", truck = "truck"}.get(motor(car.kind), "sedan")
		var tones: Array = HORNS[horn_kind][2]
		for pitch: float in tones:
			_say(sound_, 0.9 / sqrt(tones.size()), pitch)


## петля сама нарастает и стихает, поэтому без щелчка
func _loop(name_: String, volume: float, pitch: float) -> void:
	if not _loops.has(name_):
		if _library == null:
			_library = load(LIBRARY)
		var stream: AudioStream = _library.pick(name_)
		if stream == null:
			return
		var p := AudioStreamPlayer3D.new()
		p.stream = stream
		p.bus = &"Cars"
		p.unit_size = 40.0 * S if name_.begins_with("siren") else 14.0 * S
		p.max_distance = 700.0 * S if name_.begins_with("siren") else 320.0 * S
		car.add_child(p)
		_loops[name_] = {player = p, now = 0.0, want = 0.0, pitch = 1.0}
	_loops[name_].want = volume
	_loops[name_].pitch = pitch


func _hear(dt: float, manned: bool, speed: float, side: float) -> void:
	var ms := speed * S
	for l: Dictionary in _loops.values():
		l.want = 0.0
	_events(dt, manned, ms)
	var want: Array = [] ## [имя, громкость, высота], важное первым
	if siren:
		want.append([{fire = "siren_fire", police = "siren_police"}.get(car.kind, "siren_ambulance"), SIREN, siren_tone])
	if manned:
		var kind := motor(car.kind)
		var gas := absf(car.throttle)
		var r := 0.75 * gas if car.handbrake and ms < 1.0 else revs(speed * S / maxf(car.max_speed, 1.0), gas, kind == "electric")
		_revs = lerpf(_revs, r, 1.0 - exp(-7.0 * dt))
		var v := sound(speed, side, car.max_speed / S, true, false)
		var mix := layers(_revs)
		var names: Array = mix.keys()
		names.sort_custom(func(a: String, b: String) -> bool: return mix[a][0] > mix[b][0])
		var engine: float = (ENGINE[0] + ENGINE[1] * gas) * (1.0 if _clock > _start_until and car.engine() > 0.0 else 0.0)
		want.append(["engine_%s_%s" % [kind, names[0]], engine * sqrt(mix[names[0]][0]), mix[names[0]][1]])
		if car.physics.grounded() >= 2 and (v.skid > 0.0 or (car.handbrake and ms > 6.0)):
			want.append(["skid_grass" if _grass else "skid", maxf(v.skid * 1.4, 0.35 if car.handbrake and ms > 6.0 else 0.0), 0.9 + minf(ms, 30.0) * 0.007])
		want.append(["engine_%s_%s" % [kind, names[1]], engine * sqrt(mix[names[1]][0]), mix[names[1]][1]])
		if car.physics.grounded() >= 2:
			want.append(["tyre_grass" if _grass else "tyre_asphalt", TYRE * clampf(ms / 28.0, 0.0, 1.0), 0.8 + minf(ms, 40.0) * 0.012])
		want.append(["wind_car", WIND * clampf((ms - WIND_FROM) / 25.0, 0.0, 1.0), 0.9 + minf(ms, 60.0) * 0.004])
	want = want.filter(func(w: Array) -> bool: return w[1] > 0.03)
	for i in mini(want.size(), share):
		_loop(want[i][0], want[i][1], want[i][2])
	for l: Dictionary in _loops.values():
		l.now = move_toward(l.now, l.want, dt * 5.0)
		if l.now > 0.001:
			l.player.volume_db = linear_to_db(l.now)
			l.player.pitch_scale = l.pitch
			if not l.player.playing:
				l.player.play(randf() * l.player.stream.get_length())
		elif l.player.playing:
			l.player.stop()


## разовые звуки: запуск, тормоз, гудок, поворотник
func _events(dt: float, manned: bool, ms: float) -> void:
	if car.driver != _was_driver:
		if car.driver == "player":
			var kind := motor(car.kind)
			_say("start_" + (kind if kind in ["truck", "electric"] else "petrol"), 0.8)
			_start_until = _clock + 0.7
			_revs = 0.0
		_was_driver = car.driver
	if not manned or share == 0:
		return
	if _clock > _look_at:
		_look_at = _clock + 0.3
		if _library:
			_grass = _library.ground(car.global_position) == 2
	if car.throttle < 0.0 and car.speed > 9.0 and not _grass and car.physics.grounded() >= 2 and _once("brake", 2.5):
		_say("brake", clampf(ms / 25.0, 0.3, 0.8))
	if ms > 4.0:
		_moving = true
	elif ms < 0.4 and _moving:
		_moving = false
		if heavy(car.kind) or car.kind == "fire":
			_say("brake_air", 0.7)
	if car.driver == "player":
		if InputMap.has_action("horn") and Input.is_action_just_pressed("horn"):
			horn()
		_turning = _turning + dt if absf(car.steer) > 0.5 and ms > 0.5 and ms < 9.0 else 0.0 # медленно поворачивает: поворотник
		if _turning > 0.3 and _once("blinker", 1.5):
			_say("blinker", 0.4)
	elif car.driver != "story" and is_instance_valid(sounds) and sounds.game.focus():
		var to := car.to_local((sounds.game.focus() as Node3D).global_position)
		var ahead := ms < 0.5 and absf(to.x) < 2.0 and to.z < 0.0 and to.z > -car.half.z - 7.0
		_blocked = _blocked + dt if ahead else 0.0
		if _blocked > HORN_WAIT:
			_blocked = randf_range(-3.0, 0.0)
			horn()


## светящийся материал: один на все машины
static func _shine(color: Color) -> StandardMaterial3D:
	if not _shines.has(color):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = 2.0
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_shines[color] = m
	return _shines[color]


## свой материал поверх поверхностей с этим именем (Headlight, Taillight) или всей детали
func _glow(surface: String, color: Color, on: bool, part := "") -> void:
	for mi: MeshInstance3D in car.model.get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D):
		if part != "" and mi.name != part:
			continue
		for i in mi.mesh.get_surface_count():
			if part == "" and mi.mesh.surface_get_name(i) != surface:
				continue
			var m: StandardMaterial3D = null
			if on:
				m = _shine(color)
			mi.set_surface_override_material(i, m)


# ===== фары, стоп, сирена =====

## far: стёкла светятся, но дорогу не освещают (дальние машины потока: настоящий свет дорогой)
func set_lights(on: bool, far := false) -> void:
	if on == lights and (far == _far or not on):
		return
	lights = on
	_far = far
	if car.kind != "beach" or _pods == 1.0 and on: # у кабриолета сначала поднимаются фары
		_show_lights(on)
	elif not on:
		_show_lights(false)


func _show_lights(on: bool) -> void:
	_glow("Headlight", Color(1.0, 0.97, 0.85), on)
	if on and not _far and _beams.is_empty():
		for side: float in [-0.6, 0.6]:
			var beam := SpotLight3D.new()
			beam.position = Vector3(car.half.x * side, 0.8 * S, -car.half.z - 0.3 * S)
			beam.spot_range = 60.0 * S
			beam.spot_angle = 32.5
			beam.light_energy = 6.0
			beam.light_volumetric_fog_energy = 1.5 # просьба агента 3: ночью виден луч
			beam.light_color = Color(1.0, 0.96, 0.85)
			car.add_child(beam)
			_beams.append(beam)
	for i in _beams.size():
		(_beams[i] as SpotLight3D).visible = on and not _far


func set_stop(on: bool) -> void:
	if on != stopping:
		stopping = on
		_glow("Taillight", Color8(255, 40, 40), on)


## service: скорая. Её везёт обычный фургон, маяк на крыше появляется с сиреной
func set_siren(on: bool, service := false) -> void:
	siren = on and (service or has_siren(car.kind))


func _beacons(side: int) -> void:
	if side == _flash:
		return
	_flash = side
	var prefix := "Police" if car.kind == "police" else "Fire"
	_glow("", Color8(255, 40, 40), side == 1, prefix + "BarRed")
	_glow("", Color8(50, 110, 255), side == 2, prefix + "BarBlue")
	if _lamps.is_empty() and side > 0:
		for i in 2:
			var lamp := OmniLight3D.new()
			var bar := _part(prefix + ("BarRed" if i == 0 else "BarBlue"))
			lamp.position = (bar.mesh.get_aabb().get_center() if bar else Vector3(-0.3 if i == 0 else 0.3, car.half.y + 0.7, -0.4)) + Vector3.UP * 0.2
			if bar == null: # своей мигалки нет: цветной фонарь на крыше
				var bulb := MeshInstance3D.new()
				var ball := SphereMesh.new()
				ball.radius = 0.13
				ball.height = 0.26
				ball.material = glow(Color8(255, 40, 40) if i == 0 else Color8(50, 110, 255))
				bulb.mesh = ball
				lamp.add_child(bulb)
			lamp.light_color = Color8(255, 40, 40) if i == 0 else Color8(50, 110, 255)
			lamp.omni_range = 8.0
			car.add_child(lamp)
			_lamps.append(lamp)
	for i in _lamps.size():
		(_lamps[i] as OmniLight3D).visible = side == i + 1


# ===== дым =====

## 0 нет, 1 белый, 2 чёрный. Зовёт car.gd по здоровью
func set_smoke(level: int) -> void:
	if level == _smoke_now:
		return
	_smoke_now = level
	if _smoke:
		_smoke.queue_free()
		_smoke = null
	if level == 0:
		return
	_smoke = puffs(Color(0.92, 0.92, 0.92, 0.4) if level == 1 else Color(0.12, 0.12, 0.13, 0.55), 12 if level == 1 else 22, 2.2, 0.45, 2.0, false)
	_smoke.position = Vector3(0, 0.45, -car.half.z * 0.72)
	car.add_child(_smoke)


static func glow(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return mat


## клубы: дым или пламя из шариков. Берут и пожар, и казан
static func puffs(color: Color, amount: int, life: float, size: float, rise: float, shrink: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.gravity = Vector3(0, rise, 0)
	p.direction = Vector3.UP
	p.spread = 25.0
	p.initial_velocity_min = 0.4
	p.initial_velocity_max = 1.4
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = size * 0.8
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.2
	var curve := Curve.new()
	curve.max_value = 2.0
	curve.add_point(Vector2(0, 1.0 if shrink else 0.4))
	curve.add_point(Vector2(1, 0.1 if shrink else 1.6))
	p.scale_amount_curve = curve
	var ball := SphereMesh.new()
	ball.radius = size
	ball.height = size * 2.0
	ball.radial_segments = 8
	ball.rings = 4
	ball.material = glow(color)
	p.mesh = ball
	return p


# ===== крышки, крыша, прыжок =====

func toggle_roof() -> void:
	if car.kind == "beach":
		roof_up = not roof_up


## подсказка E у крышки: {dist, text, call}
func ask(pos: Vector3) -> Dictionary:
	if not LIDS.has(car.kind) or car.driver != "" or car.linear_velocity.length() > 5.0 * S:
		return {}
	var lid: Dictionary = LIDS[car.kind]
	var z := -car.half.z if car.kind == "coupe" else car.half.z
	var at := car.to_global(Vector3(0, 0, z))
	if car.kind == "fire":
		at = car.to_global(Vector3(signf(car.to_local(pos).x) * car.half.x, 0, car.half.z * 0.5))
	var d := at.distance_to(pos)
	if d > 8.0 * S:
		return {}
	return {dist = d, at = at, text = Words.t(lid.close if lid_open else lid.open), call = func() -> void: lid_open = not lid_open}


func hop() -> bool:
	if not Car.INFO[car.kind].get("hop", false) or _clock - _hop_at < HOP_COOLDOWN or car.physics.grounded() < 2:
		return false
	_hop_at = _clock
	car.toss(Vector3.UP * Car.HOP_POWER * S, car.angular_velocity)
	return true


## масштаб этой машины
func _k() -> float:
	return K * Car.SIZE[car.kind]


static func _about(hinge: Vector3, angle: float, k: float) -> Transform3D:
	var h := hinge * k * S
	return Transform3D(Basis(), h) * Transform3D(Basis(Vector3.RIGHT, angle), Vector3.ZERO) * Transform3D(Basis(), -h)


func _move_lid(dt: float) -> void:
	var want := 1.0 if lid_open else 0.0
	if _lid_amount == want:
		return
	_lid_amount = move_toward(_lid_amount, want, dt / 0.4)
	var t := smoothstep(0.0, 1.0, _lid_amount)
	var lid: Dictionary = LIDS[car.kind]
	if car.kind == "fire": # шторки едут вверх и прячутся в кузов
		for side in ["L", "R"]:
			var shutter := _part(lid.part + side)
			if shutter:
				shutter.position.y = 2.0 * _k() * S * t
				shutter.transparency = t
		return
	var part := _part(lid.part)
	if part:
		part.transform = _about(lid.hinge, deg_to_rad(lid.angle) * t, _k())


func _move_roof(dt: float) -> void:
	var want := 0.0 if roof_up else 1.0
	var top := _part("BeachTop")
	if _roof_amount == want or top == null:
		return
	_roof_amount = move_toward(_roof_amount, want, dt / 0.7)
	var t := smoothstep(0.0, 1.0, _roof_amount)
	top.transform = _about(ROOF_HINGE, deg_to_rad(78.0) * t, _k())
	top.transparency = clampf((t - 0.6) / 0.4, 0.0, 1.0)
	top.visible = t < 0.999


# ===== кадр =====

func _process(dt: float) -> void:
	_clock += dt
	var manned := car.driver != ""
	var speed := car.linear_velocity.length() / S
	var side := absf(car.linear_velocity.dot(car.global_basis.x)) / S
	# водитель ушёл: сирена и стоп гаснут
	if not manned:
		siren = false
	set_stop(manned and (car.handbrake or (car.throttle < 0.0 and car.speed > 2.0 * S)))
	if manned or siren or not _loops.is_empty():
		_hear(dt, manned, speed, side)
	if siren or _flash > 0:
		_beacons(flash_at(_clock) if siren else 0)
	for flame_name in ["SuperFlame", "MonsterFlame"]:
		var flame := _part(flame_name)
		if flame:
			flame.visible = car.boosting
			flame.transparency = randf_range(0.1, 0.5)
	if car.kind == "beach":
		var want := 1.0 if lights else 0.0
		if _pods != want:
			_pods = move_toward(_pods, want, dt / 0.27)
			for n in ["BeachPopL", "BeachPopR"]:
				var pod := _part(n)
				if pod:
					pod.position.y = 0.41 * _k() * S * _pods
			if _pods == 1.0:
				_show_lights(true)
	if LIDS.has(car.kind):
		_move_lid(dt)
	if car.kind == "beach":
		_move_roof(dt)
	_animate_parts(dt, speed)


## крыло суперкара и мосты монстра
func _animate_parts(dt: float, speed: float) -> void:
	var wing := _part("SuperWing")
	if wing:
		_wing = move_toward(_wing, clampf((speed - 45.0) / 60.0, 0.0, 1.0), 1.2 * dt)
		var tilt := 28.0 if stopping and speed > 40.0 else 7.0 * _wing
		var h := wing.mesh.get_aabb().get_center()
		wing.transform = Transform3D(Basis(), h + Vector3.UP * 0.39 * _wing * S) * Transform3D(Basis(Vector3.RIGHT, -deg_to_rad(tilt)), Vector3.ZERO) * Transform3D(Basis(), -h)
	for tag in ["F", "R"]:
		var axle := _part("MonsterAxle" + tag)
		if axle == null or not car.wheels.has(tag + "L"):
			continue
		var l: Dictionary = car.wheels[tag + "L"]
		var r: Dictionary = car.wheels[tag + "R"]
		var lift_l: float = l.pivot.position.y - l.base.y
		var lift_r: float = r.pivot.position.y - r.base.y
		var width := absf(r.base.x - l.base.x)
		var h := axle.mesh.get_aabb().get_center()
		axle.transform = Transform3D(Basis(), h + Vector3.UP * (lift_l + lift_r) / 2.0) * Transform3D(Basis(Vector3.BACK, atan((lift_r - lift_l) / width)), Vector3.ZERO) * Transform3D(Basis(), -h)

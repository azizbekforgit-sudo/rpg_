class_name CarExtras
extends Node
## Свет, звук и особые функции одной машины. Старое: CarSounds, Extras, FleetService (фары, крыша,
## борт, стоп-сигналы), FleetClient (прыжок), ArcadeDrive.animate (крыло, мосты монстра).

const S := U.STUD
const K := 1.08 ## масштаб машин
const HOP_COOLDOWN := 1.2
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
var broken: Array = [] ## разбитые фары "L" | "R"
var lights := false
var siren := false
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
var _engine: AudioStreamPlayer3D
var _skid: AudioStreamPlayer3D
var _siren_sound: AudioStreamPlayer3D
var _beams: Array = []
var _lamps: Array = []

static var _streams := {}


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


static func has_siren(kind: String) -> bool:
	return kind == "police" or kind == "fire"


# ===== сборка =====

func _ready() -> void:
	car = get_parent()
	for part in ["SuperFlame", "MonsterFlame", "BeachTop"]:
		var n := _part(part)
		if n:
			n.visible = false


func _part(part: String) -> MeshInstance3D:
	return car.model.get_node_or_null(part) as MeshInstance3D


static func _stream(file: String, loop: bool) -> AudioStreamWAV:
	if not _streams.has(file):
		var s := (load("res://assets/sounds/%s.wav" % file) as AudioStreamWAV).duplicate() as AudioStreamWAV
		if loop:
			s.loop_mode = AudioStreamWAV.LOOP_FORWARD
			s.loop_end = int(s.get_length() * s.mix_rate)
		_streams[file] = s
	return _streams[file]


func _player(file: String, loop := true) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = _stream(file, loop)
	p.unit_size = 12.0 * S
	p.max_distance = 160.0 * S
	car.add_child(p)
	return p


static func _set_sound(p: AudioStreamPlayer3D, volume: float, pitch: float) -> void:
	if volume > 0.0:
		p.volume_db = linear_to_db(volume)
		p.pitch_scale = pitch
		if not p.playing:
			p.play()
	elif p.playing:
		p.stop()


## стук двери, а ниже и громче: удар
func thud(volume := 1.0, pitch := 1.0) -> void:
	var p := _player("door", false)
	p.volume_db = linear_to_db(volume)
	p.pitch_scale = pitch
	p.finished.connect(p.queue_free)
	p.play()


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
				m = StandardMaterial3D.new()
				m.albedo_color = color
				m.emission_enabled = true
				m.emission = color
				m.emission_energy_multiplier = 2.0
				m.cull_mode = BaseMaterial3D.CULL_DISABLED
			mi.set_surface_override_material(i, m)


# ===== фары, стоп, сирена =====

func set_lights(on: bool) -> void:
	if on == lights:
		return
	lights = on
	if car.kind != "beach": # у кабриолета сначала поднимаются фары
		_show_lights(on)
	elif not on:
		_show_lights(false)


func _show_lights(on: bool) -> void:
	_glow("Headlight", Color(1.0, 0.97, 0.85), on)
	if on and _beams.is_empty():
		for side: float in [-0.6, 0.6]:
			var beam := SpotLight3D.new()
			beam.position = Vector3(car.half.x * side, 0.8 * S, -car.half.z - 0.3 * S)
			beam.spot_range = 60.0 * S
			beam.spot_angle = 32.5
			beam.light_energy = 6.0
			beam.light_color = Color(1.0, 0.96, 0.85)
			car.add_child(beam)
			_beams.append(beam)
	for i in _beams.size():
		(_beams[i] as SpotLight3D).visible = on and not broken.has(["L", "R"][i])


func set_stop(on: bool) -> void:
	if on != stopping:
		stopping = on
		_glow("Taillight", Color8(255, 40, 40), on)


func set_siren(on: bool) -> void:
	siren = on and has_siren(car.kind)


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
			lamp.position = (bar.mesh.get_aabb().get_center() if bar else Vector3.UP) + Vector3.UP * 0.2
			lamp.light_color = Color8(255, 40, 40) if i == 0 else Color8(50, 110, 255)
			lamp.omni_range = 8.0
			car.add_child(lamp)
			_lamps.append(lamp)
	for i in _lamps.size():
		(_lamps[i] as OmniLight3D).visible = side == i + 1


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
	return {dist = d, text = lid.close if lid_open else lid.open, call = func() -> void: lid_open = not lid_open}


func hop() -> bool:
	if not Car.INFO[car.kind].get("hop", false) or _clock - _hop_at < HOP_COOLDOWN or car.physics.grounded() < 2:
		return false
	_hop_at = _clock
	car.apply_central_impulse(Vector3.UP * car.mass * Car.HOP_POWER * S)
	return true


static func _about(hinge: Vector3, angle: float) -> Transform3D:
	var h := hinge * K * S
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
				shutter.position.y = 2.0 * K * S * t
				shutter.transparency = t
		return
	var part := _part(lid.part)
	if part:
		part.transform = _about(lid.hinge, deg_to_rad(lid.angle) * t)


func _move_roof(dt: float) -> void:
	var want := 0.0 if roof_up else 1.0
	var top := _part("BeachTop")
	if _roof_amount == want or top == null:
		return
	_roof_amount = move_toward(_roof_amount, want, dt / 0.7)
	var t := smoothstep(0.0, 1.0, _roof_amount)
	top.transform = _about(ROOF_HINGE, deg_to_rad(78.0) * t)
	top.transparency = clampf((t - 0.6) / 0.4, 0.0, 1.0)
	top.visible = t < 0.999


# ===== кадр =====

func _process(dt: float) -> void:
	_clock += dt
	var manned := car.driver != ""
	var speed := car.linear_velocity.length() / S
	var side := absf(car.linear_velocity.dot(car.global_basis.x)) / S
	if manned or (_engine and _engine.playing):
		if _engine == null:
			_engine = _player("engine")
			_skid = _player("skid")
		var v := sound(speed, side, car.max_speed / S, manned, heavy(car.kind))
		_set_sound(_engine, v.engine, v.pitch)
		_set_sound(_skid, v.skid, 1.0)
	# водитель ушёл: сирена и стоп гаснут
	if not manned:
		siren = false
	set_stop(manned and (car.handbrake or (car.throttle < 0.0 and car.speed > 2.0 * S)))
	if siren and _siren_sound == null:
		_siren_sound = _player("siren")
	if _siren_sound:
		_set_sound(_siren_sound, 0.5 if siren else 0.0, 1.0)
	if has_siren(car.kind) and (siren or _flash > 0):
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
					pod.position.y = 0.41 * K * S * _pods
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

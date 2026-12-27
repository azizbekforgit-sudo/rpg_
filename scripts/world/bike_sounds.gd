extends Node
## Звуки двухколёсных (PLAN.md, пункт 51): цепь, звонок на клавише гудка, колёса по асфальту и плитке,
## толчок, мотор скутера из engine_mini с высотой 1,5. Всё кроме мотора делается кодом. Узел у sounds.gd.

const RATE := 22050
const MOST := {pc = 4, phone = 2} ## петель сразу
const REACH := {bike = 14.0, moped = 60.0, kick = 18.0, skate = 30.0} ## м
const MOTOR_PITCH := 1.5
const STEP := 0.1 ## с между проверками петель

var sounds: Node ## система sounds
var _bikes: Array = []
var _loops := {} ## Bike -> {player, name}
var _wait := 0.0


func _ready() -> void:
	sounds._files["bike_bell"] = [_bell()]
	sounds._files["bike_push"] = [_noise(0.22, 0.25, 0.5, false)]
	sounds._files["bike_chain"] = [_chain()]
	sounds._files["bike_roll_asphalt"] = [_noise(1.0, 0.09, 0.8, true)]
	sounds._files["bike_roll_tile"] = [_noise(1.0, 0.09, 0.6, true, 0.16)]


func watch(bike: Bike) -> void:
	if bike in _bikes:
		return
	_bikes.append(bike)
	if bike.has_meta("sounds"):
		return
	bike.set_meta("sounds", true)
	var id := bike.get_instance_id()
	bike.kicked.connect(func() -> void: _short(id, "bike_push", 0.5))
	bike.jumped.connect(func() -> void: _short(id, "bike_push", 0.8))
	bike.bumped.connect(func(kmh: float) -> void: _short(id, "crash_light", clampf(kmh / 30.0, 0.2, 0.7)))


func _short(id: int, name_: String, volume: float) -> void:
	var bike := instance_from_id(id) as Bike
	if bike and bike.is_inside_tree():
		sounds.play(name_, bike.global_position + Vector3.UP * 0.3, volume)


func _process(dt: float) -> void:
	var game: Game = sounds.game
	if game == null or game.focus() == null:
		return
	if InputMap.has_action("horn") and Input.is_action_just_pressed("horn"):
		_ring(game.sys("player"))
	_wait -= dt
	if _wait > 0.0:
		return
	_wait = STEP
	_share(game.focus().global_position)


## гудок на своём двухколёсном
func _ring(player: Node) -> void:
	for bike: Variant in _bikes:
		if is_instance_valid(bike) and player and bike.rider == player:
			var at: Vector3 = bike.global_position + Vector3.UP
			if bike.kind == "moped":
				sounds.play("horn_mini", at, 0.7, &"Cars", 1.2)
			elif bike.kind != "skate":
				sounds.play("bike_bell", at, 0.8)
			return


## что должно звучать: [имя петли, громкость, высота] или []
func _voice(bike: Bike) -> Array:
	var v := absf(bike.speed)
	if bike.kind == "moped":
		if bike.rider == null and v < 0.5:
			return []
		return ["engine_mini_idle" if v < 2.0 else "engine_mini_mid", 0.45, MOTOR_PITCH * (0.85 + v / 40.0)]
	if v < 0.6:
		return []
	if bike.kind == "bike":
		return ["bike_chain", clampf(v / 8.0, 0.15, 0.5), clampf(v / 4.0, 0.6, 1.8)]
	var floor_: String = "tile" if sounds.surface(bike.global_position) in ["tile", "wood"] else "asphalt"
	var loud := clampf(v / 6.0, 0.2, 0.8) * (1.0 if bike.kind == "skate" else 0.45)
	return ["bike_roll_" + floor_, loud, clampf(0.7 + v / 12.0, 0.7, 1.4)]


## петли ближним двухколёсным
func _share(at: Vector3) -> void:
	var want := []
	for i in range(_bikes.size() - 1, -1, -1):
		if not is_instance_valid(_bikes[i]) or not _bikes[i].is_inside_tree():
			_bikes.remove_at(i)
			continue
		var bike: Bike = _bikes[i]
		var d := at.distance_to(bike.global_position)
		if d < REACH[bike.kind]:
			var v := _voice(bike)
			if not v.is_empty():
				want.append([d, bike, v])
	want.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	want.resize(mini(want.size(), MOST[Game.quality]))
	var keep := {}
	for row: Array in want:
		var bike: Bike = row[1]
		var v: Array = row[2]
		var stream: AudioStream = sounds.pick(v[0])
		if stream == null:
			continue
		if not _loops.has(bike):
			var p := AudioStreamPlayer3D.new()
			p.bus = &"Cars" if bike.kind == "moped" else &"World"
			p.unit_size = maxf(1.5, REACH[bike.kind] / 9.0)
			p.max_distance = REACH[bike.kind]
			add_child(p)
			_loops[bike] = {player = p, name = ""}
		var loop: Dictionary = _loops[bike]
		var player: AudioStreamPlayer3D = loop.player
		player.global_position = bike.global_position + Vector3.UP * 0.3
		player.volume_db = linear_to_db(v[1])
		player.pitch_scale = v[2]
		if loop.name != v[0]:
			loop.name = v[0]
			player.stream = stream
			player.play()
		keep[bike] = true
	for bike: Variant in _loops.keys():
		if not keep.has(bike):
			_loops[bike].player.queue_free()
			_loops.erase(bike)


static func _wav(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 30000.0))
	var out := AudioStreamWAV.new()
	out.format = AudioStreamWAV.FORMAT_16_BITS
	out.mix_rate = RATE
	out.data = data
	if loop:
		out.loop_mode = AudioStreamWAV.LOOP_FORWARD
		out.loop_end = samples.size()
	return out


## шум: smooth 0..1 (меньше: глуше), joint: раз во столько секунд стук о стык плитки
static func _noise(length: float, smooth: float, power: float, loop: bool, joint := 0.0) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var out := PackedFloat32Array()
	out.resize(int(length * RATE))
	var low := 0.0
	for i in out.size():
		low += (rng.randf_range(-1.0, 1.0) - low) * smooth
		var s := low * power * 2.0
		if joint > 0.0:
			var t := fmod(float(i) / RATE, joint)
			s = s * 0.6 + sin(TAU * 320.0 * t) * exp(-t * 90.0) * 0.5
		if not loop: # толчок: плавно нарастает и гаснет
			s *= sin(PI * i / out.size())
		out[i] = s
	return _wav(out, loop)


## цепь: короткие щелчки звеньев
static func _chain() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var out := PackedFloat32Array()
	out.resize(RATE / 2)
	var every := out.size() / 8
	for i in out.size():
		var t := float(i % every) / RATE
		out[i] = (rng.randf_range(-0.5, 0.5) + sin(TAU * 2600.0 * t) * 0.5) * exp(-t * 320.0) * 0.6
	return _wav(out, true)


## «дзынь-дзынь»
static func _bell() -> AudioStreamWAV:
	var out := PackedFloat32Array()
	out.resize(int(0.9 * RATE))
	for i in out.size():
		var s := 0.0
		for start: float in [0.0, 0.18]:
			var t := float(i) / RATE - start
			if t >= 0.0:
				s += (sin(TAU * 2100.0 * t) + 0.6 * sin(TAU * 3170.0 * t)) * exp(-t * 7.0) * minf(1.0, t / 0.002) * 0.25
		out[i] = s
	return _wav(out, false)

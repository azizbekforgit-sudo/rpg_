extends AudioStreamPlayer3D
## Дутар уличного музыканта: щипок струны считается кодом (Карплус-Стронг), файла и кредитов не надо.
## Своя простая мелодия, не чужая песня. Считается один раз на игру.

const RATE := 22050
const BEAT := 0.21 ## с: одна восьмая
const REACH := 40.0 ## м
const BASE := 146.8 ## Гц: нижняя струна (ре)
## ступени в полутонах от верхней струны; -99: пауза
const NOTES := [0, 0, 2, 3, 5, 5, 3, 2, 3, 3, 5, 7, 8, 7, 5, -99, 7, 7, 8, 10, 8, 7, 5, 3, 5, 3, 2, 3, 2, 0, 0, -99]

static var _made: AudioStreamWAV
static var _task := -1


func _ready() -> void:
	max_distance = REACH
	unit_size = 5.0
	if AudioServer.get_bus_index(&"World") >= 0:
		bus = &"World"
	if _made == null and _task < 0: # считается доли секунды: в стороне, чтобы кадр не встал
		_task = WorkerThreadPool.add_task(func() -> void: _made = make())


func _process(_dt: float) -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	if not playing and _made:
		stream = _made
		play()


static func make() -> AudioStreamWAV:
	var step := int(BEAT * RATE)
	var mix := PackedFloat32Array()
	mix.resize(step * NOTES.size())
	for i in NOTES.size():
		if NOTES[i] > -99:
			pluck(mix, i * step, BASE * 1.5 * pow(2.0, NOTES[i] / 12.0), 0.5)
		if i % 2 == 0: # нижняя струна гудит под мелодией
			pluck(mix, i * step, BASE, 0.28)
	var bytes := PackedByteArray()
	bytes.resize(mix.size() * 2)
	for i in mix.size():
		bytes.encode_s16(i * 2, int(clampf(mix[i], -1.0, 1.0) * 30000.0))
	var out := AudioStreamWAV.new()
	out.format = AudioStreamWAV.FORMAT_16_BITS
	out.mix_rate = RATE
	out.data = bytes
	out.loop_mode = AudioStreamWAV.LOOP_FORWARD
	out.loop_end = mix.size()
	return out


## одна нота; хвост заворачивается в начало, чтобы круг не щёлкал
static func pluck(mix: PackedFloat32Array, from: int, hz: float, power: float) -> void:
	var n := maxi(2, int(RATE / hz))
	var line := PackedFloat32Array()
	line.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = from + n
	for i in n:
		line[i] = rng.randf_range(-1.0, 1.0)
	var at := 0
	for i in int(RATE * 0.55):
		var next := (at + 1) % n
		var v := line[at]
		line[at] = (line[at] + line[next]) * 0.498
		at = next
		var k := (from + i) % mix.size()
		mix[k] += v * power

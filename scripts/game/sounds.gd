extends Node
## Звуки мира: шаги по скорости, удары, деньги, тихий гул города. Звуки машин у S2.
## Файлы делает tools/s4_sounds.py. Музыки нет.

const NAMES := ["step", "swing", "hit", "block", "money", "city"]
const STRIDE := 1.5 ## м между шагами шагом; бегом чуть длиннее
const CITY_DB := -24.0
const VOICES := 8

var game: Game

var _streams := {}
var _voices: Array[AudioStreamPlayer3D] = []
var _next := 0
var _walked := 0.0
var _last := Vector3.ZERO


static func stride(speed: float) -> float:
	return STRIDE + clampf(speed - 2.0, 0.0, 4.0) * 0.15


func _ready() -> void:
	for n: String in NAMES:
		var path := "res://assets/sounds/%s.wav" % n
		if ResourceLoader.exists(path):
			_streams[n] = load(path)
	for i in VOICES:
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 4.0
		p.max_distance = 40.0
		add_child(p)
		_voices.append(p)


func start() -> void:
	var combat := game.sys("combat")
	if combat:
		combat.effect.connect(_on_fight)
	if _streams.has("city"):
		var hum := AudioStreamPlayer.new()
		var s := (_streams.city as AudioStreamWAV).duplicate() as AudioStreamWAV
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = int(s.get_length() * s.mix_rate)
		hum.stream = s
		hum.volume_db = CITY_DB
		add_child(hum)
		hum.play()


func play(name_: String, pos: Vector3, volume := 1.0) -> void:
	if not _streams.has(name_) or volume <= 0.0:
		return
	var p := _voices[_next]
	_next = (_next + 1) % _voices.size()
	p.stream = _streams[name_]
	p.volume_db = linear_to_db(volume)
	p.pitch_scale = randf_range(0.92, 1.08)
	if p.is_inside_tree():
		p.global_position = pos
		p.play()


func _on_fight(fx: Dictionary) -> void:
	var name_ := ""
	if fx.get("what") == "swing":
		name_ = "swing"
	elif fx.get("what") == "react" and fx.get("damage", 0.0) > 0:
		name_ = "block" if str(fx.get("kind", "")) in ["block", "perfect"] else "hit"
	if name_ == "":
		return
	var combat := game.sys("combat")
	var body: Dictionary = combat.body(fx.key)
	play(name_, body.get("pos", game.focus().global_position), 0.8)


func _physics_process(dt: float) -> void:
	var player: Node3D = game.sys("player") if game else null
	if player == null or player.seated() or not player.is_on_floor():
		return
	var at := player.global_position
	var moved := Vector2(at.x - _last.x, at.z - _last.z).length()
	_last = at
	if moved > 1.0: # переставили, а не прошли
		return
	_walked += moved
	var speed := moved / dt
	if _walked >= stride(speed):
		_walked = 0.0
		play("step", at, clampf(0.25 + speed * 0.06, 0.25, 0.7))

extends Node3D
## Огни и вода пожарного: пушка машины, огнетушитель в руках, рукав с лестницы. Одна кнопка: держи attack, на телефоне «ВОДА».
## Узел берёт задача: own(Water.new()). Числа те же, что в миссии «Пожар» (firefight.gd).

const Props := preload("res://scripts/game/mission_props.gd")
# ===== что можно крутить =====
const CANNON := 38.0 ## м: у школы машина стоит за забором
const HAND := 5.0
const HOSE := 9.0 ## м: рукав с лестницы
const BY_CANNON := 24.0 ## огня в секунду из 100
const BY_HAND := 30.0
const BURN := 1.5 ## м: ближе жжёт
const HEAT := 7.0 ## здоровья в секунду
const BIG := 150.0 ## больше огонь не вырастет
const SMOKE_PACE := 0.55 ## шаг в дыму
const STOOP := {Waist = Vector3(-38, 0, 0), Neck = Vector3(26, 0, 0), LeftShoulder = Vector3(34, 0, 0), LeftElbow = Vector3(74, 0, 0)}
# ==============================

var game: Game
var ladder: Node ## ladder.gd, если задача с лестницей
var fires: Array = [] ## {node, left, out, at, size}: out значит достаёт пушка
var smoke: Array = [] ## [Vector3, радиус м]: здесь идём пригнувшись
var _jet: MultiMeshInstance3D
var _tool: Node3D
var _pour: AudioStreamPlayer3D
var _roar: AudioStreamPlayer3D
var _phase := 0.0
var _heat := 0.0
var _stoop := false
var _taken := false ## кнопка удара сейчас льёт воду


func _ready() -> void:
	_jet = _make_jet()
	add_child(_jet)
	_tool = Props.build("extinguisher")
	_tool.visible = false
	add_child(_tool)
	_pour = _voice("res://assets/sounds/water.ogg", 30.0)
	_roar = _voice("res://assets/sounds/fire.ogg", 45.0)


func _voice(file: String, reach: float) -> AudioStreamPlayer3D:
	var out := AudioStreamPlayer3D.new()
	if ResourceLoader.exists(file):
		out.stream = load(file)
	out.max_distance = reach
	out.unit_size = reach / 6.0
	if AudioServer.get_bus_index(&"World") >= 0:
		out.bus = &"World"
	add_child(out)
	return out


func _make_jet() -> MultiMeshInstance3D:
	var ball := SphereMesh.new()
	ball.radius = 0.13
	ball.height = 0.26
	ball.radial_segments = 6
	ball.rings = 3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.75, 0.9, 1.0, 0.75)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ball.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = ball
	mm.instance_count = 36
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.top_level = true
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = false
	return node


func _spray(from: Vector3, to: Vector3, wide: float) -> void:
	_jet.visible = true
	var n := _jet.multimesh.instance_count
	for i in n:
		var k := fposmod(float(i) / n + _phase * 1.6, 1.0)
		var at := from.lerp(to, k) + Vector3.UP * sin(k * PI) * from.distance_to(to) * 0.12
		at += Vector3(sin(i * 7.1), cos(i * 5.3), sin(i * 3.7)) * wide * k
		_jet.multimesh.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * (0.6 + k * 1.6 * wide * 4.0)), at))


# ---------- огни ----------

func add(pos: Vector3, out := true, size := 0.42, left := 100.0) -> Dictionary:
	var node := Props.fire(size)
	add_child(node)
	node.global_position = pos
	var f := {node = node, left = left, out = out, at = pos, size = size}
	fires.append(f)
	_scale(f)
	return f


func _scale(f: Dictionary) -> void:
	f.node.scale = Vector3.ONE * clampf(f.left / 100.0, 0.25, 1.5)


func alive(out: Variant = null) -> Array:
	return fires.filter(func(f: Dictionary) -> bool: return f.left > 0.0 and (out == null or f.out == out))


static func nearest(list: Array, pos: Vector3) -> Dictionary:
	var best := {}
	for f: Dictionary in list:
		if best.is_empty() or f.at.distance_to(pos) < best.at.distance_to(pos):
			best = f
	return best


## огонь, который никто не поливает, растёт
func grow(amount: float) -> void:
	for f: Dictionary in alive():
		f.left = minf(BIG, f.left + amount)
		_scale(f)


func soak(f: Dictionary, amount: float) -> void:
	if f.is_empty() or f.left <= 0.0:
		return
	f.left -= amount
	if f.left > 0.0:
		_scale(f)
		return
	f.node.queue_free()
	var steam: CPUParticles3D = CarExtras.puffs(Color(1, 1, 1, 0.35), 10, 1.4, 0.35, 1.2, false)
	add_child(steam)
	steam.global_position = f.at
	steam.one_shot = true
	steam.finished.connect(steam.queue_free)
	var sounds := game.sys("sounds") if game else null
	var hiss := "res://assets/work/fire/hiss.wav"
	if sounds and ResourceLoader.exists(hiss):
		sounds._shot(load(hiss), f.at, 30.0, 0.8, &"World", 1.0)


func buttons() -> Dictionary:
	return {} if alive().is_empty() else {water = "ВОДА"}


# ---------- ход ----------

func step(dt: float) -> void:
	var player := game.sys("player")
	if player == null:
		return
	_phase += dt
	var enter := game.sys("enter")
	var car: Car = enter.car_of_player() if enter else null
	var up: bool = ladder != null and ladder.on
	var here: bool = not alive().is_empty() and _near(player.global_position, CANNON + 15.0)
	_take_button(here)
	_jet.visible = false
	_tool.visible = here and car == null and not up and player.hp > 0
	_tool.global_position = player.global_position + Vector3.UP + Basis(Vector3.UP, player.yaw) * Vector3(0.42, 0, -0.35)
	var wet := false
	var state := game.sys("state")
	if here and player.hp > 0 and (state == null or state.playing()) and Input.is_action_pressed("attack"):
		var work := game.sys("work")
		if car == null:
			wet = _pour_from(_tool.global_position + Vector3.UP * 0.3, alive(), HOSE if up else HAND, BY_HAND * dt, 0.09 if up else 0.05)
		elif work and work.car() == car: # пушка есть только у служебной
			wet = _pour_from(car.global_transform * Vector3(0, car.half.y + 0.5, car.half.z * 0.6), alive(true), CANNON, BY_CANNON * dt, 0.12)
	_sound(_pour, wet, _tool.global_position)
	var close := nearest(alive(), player.global_position)
	_sound(_roar, not close.is_empty(), close.get("at", Vector3.ZERO))
	_burn(player, car != null, dt)
	_bend(player, car == null and player.hp > 0)


func _near(pos: Vector3, r: float) -> bool:
	return alive().any(func(f: Dictionary) -> bool: return f.at.distance_to(pos) < r)


func _pour_from(from: Vector3, list: Array, reach: float, amount: float, wide: float) -> bool:
	var f := nearest(list, from)
	if f.is_empty() or f.at.distance_to(from) > reach:
		return false
	_spray(from, f.at, wide)
	soak(f, amount)
	return true


func _sound(p: AudioStreamPlayer3D, on: bool, at: Vector3) -> void:
	if p.stream == null or Game.testing:
		return
	if on:
		p.global_position = at
		if not p.playing:
			p.play()
	elif p.playing:
		p.stop()


## та же кнопка здесь льёт воду, а не бьёт и не стреляет
func _take_button(on: bool) -> void:
	if on == _taken:
		return
	_taken = on
	var combat := game.sys("combat")
	if combat == null:
		return
	combat.set_process_unhandled_input(not on)
	if on and combat.weapons != null and combat.weapons.armed:
		combat.weapons.draw_gun(false)


func _burn(player: Node3D, inside: bool, dt: float) -> void:
	if inside:
		return
	for f: Dictionary in alive():
		var d: Vector3 = f.at - player.global_position
		if Vector2(d.x, d.z).length() < BURN and absf(d.y) < 2.2:
			_heat += HEAT * dt
	if _heat >= 3.0:
		player.hurt(_heat)
		_heat = 0.0


func _bend(player: Node3D, foot: bool) -> void:
	var on := foot and smoke.any(func(s: Array) -> bool: return (s[0] as Vector3).distance_to(player.global_position) < s[1])
	if on == _stoop:
		return
	_stoop = on
	player.gun_pace = SMOKE_PACE if on else 1.0
	var things := game.sys("things")
	if things and things.hands and things.hands.held == null:
		things.hands.arms(STOOP if on else {})


## зовёт задача в end(): кнопка, шаг и поза снова обычные
func close() -> void:
	smoke.clear()
	var player := game.sys("player")
	if player:
		_bend(player, false)
	_take_button(false)
	for f: Dictionary in fires:
		f.left = 0.0

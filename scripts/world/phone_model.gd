class_name PhoneModel
extends Node3D
## Телефон героя в левой руке (план 11, задача 48): 7×15×0,8 см, светящийся экран, трещина в углу.
## player.phone(on) зовёт PhoneModel.hold(person, on, game): появление, уборка и их звуки здесь.

# ===== что можно крутить =====
const SIZE := Vector3(0.07, 0.15, 0.008) ## м: ширина, длина, толщина
const SHOW_AFTER := 0.2 ## с: рука дошла до кармана (клип 0,25 с)
const HIDE_AFTER := 0.25 ## с: убирает за 0,3 с
const AT := Vector3(0.0, -0.42, -0.53) ## от запястья, в stud: у ладони со стороны большого пальца
const GLOW := 0.35 ## свет экрана на лицо ночью
# ==============================

var game: Game
var _light: OmniLight3D
var _wait: Tween


## person: скелет героя; on: достал или убрал. Второй телефон не создаётся
static func hold(person: Skeleton3D, on: bool, game_: Game = null) -> void:
	var hand: BoneAttachment3D = person.get_node_or_null("PhoneHand")
	if hand == null:
		if not on:
			return
		hand = BoneAttachment3D.new()
		hand.name = "PhoneHand"
		hand.bone_name = "LeftWrist"
		person.add_child(hand)
		var made := PhoneModel.new()
		made.name = "Phone"
		made.visible = false
		made.position = AT
		made.scale = Vector3.ONE / person.scale.x # кости в stud, телефон в метрах
		hand.add_child(made)
	var phone: PhoneModel = hand.get_node("Phone")
	phone.game = game_
	phone._switch(on)


func _switch(on: bool) -> void:
	if _wait:
		_wait.kill()
		_wait = null
	if visible == on:
		return
	var sounds := game.sys("sounds") if game else null
	if sounds:
		sounds.screen("phone_out" if on else "phone_in", 0.7)
	_wait = create_tween()
	_wait.tween_interval(SHOW_AFTER if on else HIDE_AFTER)
	_wait.tween_callback(set_visible.bind(on))


func _ready() -> void:
	var body := _paint(Color(0.04, 0.04, 0.05))
	body.roughness = 0.35
	_box(SIZE, Vector3.ZERO, body)
	# экран смотрит в -Z (вверх, когда предплечье поднято), верх телефона по -Y (от запястья вперёд)
	var face := -SIZE.z / 2.0 - 0.0002
	_box(Vector3(0.063, 0.138, 0.0004), Vector3(0, 0, face), _lit(Color(0.16, 0.34, 0.6)))
	var icons := [Color(0.3, 0.8, 0.4), Color(0.95, 0.75, 0.2), Color(0.85, 0.35, 0.3), Color(0.95, 0.85, 0.1)]
	for i in icons.size():
		_box(Vector3(0.016, 0.016, 0.0003), Vector3(-0.013 + 0.026 * (i % 2), -0.035 + 0.028 * (i / 2), face - 0.0004), _lit(icons[i]))
	# трещина из угла
	var crack := _lit(Color(0.85, 0.9, 1.0))
	var corner := Vector2(0.03, -0.066)
	for ray: Array in [[0.045, 1.95], [0.032, 2.45], [0.027, 1.55], [0.016, 3.0]]:
		var dir := Vector2.from_angle(ray[1])
		var mid: Vector2 = corner + dir * float(ray[0]) / 2.0
		var line := _box(Vector3(ray[0], 0.0006, 0.0002), Vector3(mid.x, mid.y, face - 0.0006), crack)
		line.rotation.z = ray[1]
	if Game.quality != "phone":
		_light = OmniLight3D.new()
		_light.position.z = -0.08
		_light.omni_range = 0.6
		_light.light_color = Color(0.6, 0.75, 1.0)
		_light.light_energy = 0.0
		add_child(_light)


func _process(_dt: float) -> void:
	if _light == null or not visible:
		return
	var night := game.sys("night") if game else null
	var hour: float = night.hour if night else 12.0
	_light.light_energy = GLOW * (1.0 - smoothstep(5.5, 7.5, hour) * (1.0 - smoothstep(18.0, 20.0, hour)))


func _box(size: Vector3, at: Vector3, paint: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = paint
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


static func _paint(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	return m


static func _lit(color: Color) -> StandardMaterial3D:
	var m := _paint(color)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m

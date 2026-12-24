extends CanvasLayer
## Чтобы удар чувствовался (client/Fight/Feel.client.luau): камера, пыль, вспышка, полоски, замедление. Только показ.

const FIGHT_HOLD := 5.0
const SHAKE := {jab = 0.08, cross = 0.15, hook = 0.15, heavy = 0.35, kick = 0.35, counter = 0.35}
const ALONE := 60.0

var combat: Node
var _fight_until := 0.0
var _shake_until := 0.0
var _shake := 0.0
var _punch_until := 0.0
var _enemies := {} ## ключ -> до какого времени деремся
var _hp := {} ## ключ -> {value, hide}
var _stamina := FightModel.STAMINA
var _act_at := 0.0
var _fov_off := 0.0
var _wrote := -1.0
var _base := 70.0
var _bars: Control
var _white: StandardMaterial3D
var _ring: MeshInstance3D ## метка под врагом, которого ударит кнопка


func _ready() -> void:
	layer = 5
	process_priority = 100 # после камеры
	_bars = Control.new()
	_bars.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bars.draw.connect(_draw_bars)
	add_child(_bars)
	_white = StandardMaterial3D.new()
	_white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_white.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_white.albedo_color = Color(1, 1, 1, 0.7)
	combat.effect.connect(_on_effect)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.42
	torus.outer_radius = 0.52
	var red := StandardMaterial3D.new()
	red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	red.albedo_color = Color8(230, 80, 60)
	torus.material = red
	_ring = MeshInstance3D.new()
	_ring.mesh = torus
	_ring.scale = Vector3(1, 0.3, 1)
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_ring.visible = false
	add_child(_ring)


func _skeleton(key: String) -> Skeleton3D:
	if key == "p1":
		return combat._player.person if combat._player else null
	var view: Node = combat._people.view if combat._people else null
	var s: Variant = view.shown(int(key.substr(1))) if view else null
	return s.skeleton if s else null


func _on_effect(fx: Dictionary) -> void:
	var t: float = combat.now()
	if fx.key == "p1":
		if fx.has("stamina"):
			_stamina = fx.stamina
			_act_at = t
		if fx.what != "block":
			_fight_until = t + FIGHT_HOLD
	if fx.what != "react":
		return
	var ours: bool = fx.get("by", "") == "p1"
	var on_us: bool = fx.key == "p1"
	if not ours and not on_us:
		return
	_fight_until = t + FIGHT_HOLD
	var landed: bool = fx.get("damage", 0.0) > 0
	if landed:
		_shake = SHAKE.get(fx.get("with", ""), 0.08)
		_shake_until = t + 0.15
		if _shake > 0.3:
			_punch_until = t + 0.1
		var cam_sys: Node = combat.game.sys("camera")
		if cam_sys and cam_sys.has_method("shake"):
			cam_sys.shake(_shake)
			_shake_until = 0.0
		var sk := _skeleton(fx.key)
		if sk:
			_dust(sk, fx.get("with", "") != "kick")
			_flash(sk)
	if ours:
		if landed:
			_hp[fx.key] = {value = fx.get("hp", 0.0), hide = t + 3.0}
		if fx.react == "down":
			_last_down(fx.key)
		else:
			_enemies[fx.key] = t + FIGHT_HOLD
	elif fx.has("by"):
		_enemies[fx.by] = t + FIGHT_HOLD


## вспышка белого на 0,06 с (в старой игре не было)
func _flash(sk: Skeleton3D) -> void:
	var mesh := sk.get_child(0) as MeshInstance3D
	mesh.material_overlay = _white
	get_tree().create_timer(0.06).timeout.connect(func() -> void:
		if is_instance_valid(mesh):
			mesh.material_overlay = null)


## пыль с одежды: 7 клубков
func _dust(sk: Skeleton3D, high: bool) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = 7
	p.lifetime = 0.3
	p.spread = 180.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 2.0 * U.STUD
	p.initial_velocity_max = 4.0 * U.STUD
	var ball := SphereMesh.new()
	ball.radius = 0.35 * U.STUD / 2
	ball.height = 0.35 * U.STUD
	ball.radial_segments = 6
	ball.rings = 3
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color8(196, 188, 172, 165)
	ball.material = m
	p.mesh = ball
	combat.add_child(p)
	p.global_position = sk.global_position + Vector3.UP * (1.45 if high else 1.0)
	p.emitting = true
	get_tree().create_timer(0.5).timeout.connect(p.queue_free)


## последний враг падает в замедлении
func _last_down(key: String) -> void:
	_enemies.erase(key)
	for until: float in _enemies.values():
		if until > combat.now():
			return
	ClipPlayer.slow()


func _draw_bars() -> void:
	var t: float = combat.now()
	var size := _bars.size
	var value := minf(FightModel.STAMINA, _stamina + maxf(0.0, t - _act_at - FightModel.REST) * FightModel.STAMINA_RATE)
	if value < FightModel.STAMINA - 0.5 and combat._player and combat._player.hp > 0:
		_bar(Rect2(size.x / 2 - 80, size.y - 27, 160, 5), value / FightModel.STAMINA, Color8(230, 200, 90))
	var cam := get_viewport().get_camera_3d()
	for key: String in _hp.keys():
		var item: Dictionary = _hp[key]
		var sk := _skeleton(key)
		if t > item.hide or not sk:
			_hp.erase(key)
			continue
		var at := sk.global_position + Vector3.UP * 1.93 # над головой на 1,6 stud
		if cam and not cam.is_position_behind(at) and cam.global_position.distance_to(at) < 80.0 * U.STUD:
			var p := cam.unproject_position(at)
			_bar(Rect2(p.x - 35, p.y - 3, 70, 6), clampf(item.value / FightModel.HP, 0, 1), Color8(230, 80, 60))


func _bar(r: Rect2, part: float, color: Color) -> void:
	_bars.draw_rect(r, Color(0.055, 0.063, 0.078, 0.65))
	_bars.draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(part, 0, 1), r.size.y)), color)


func _mark() -> void:
	var sk: Skeleton3D = _skeleton(combat.aimed.key) if combat.aimed.get("hostile", false) else null
	_ring.visible = sk != null
	if sk:
		_ring.global_position = sk.global_position + Vector3.UP * 0.05


func _process(dt: float) -> void:
	_mark()
	_bars.queue_redraw()
	var cam := get_viewport().get_camera_3d()
	if not cam or (combat._player and combat._player.seated()):
		return
	var t: float = combat.now()
	var fighting: bool = t <= _fight_until and combat._player != null and combat._player.hp > 0
	# сильный удар: короткий наезд поверх того, что ставит камера. Дальше отъезжает сама камера
	var k := 1.0 - exp(-6.0 * dt)
	var want := -3.0 if fighting and t < _punch_until else 0.0
	_fov_off = lerpf(_fov_off, want, 1.0 if t < _punch_until else k)
	if not is_equal_approx(cam.fov, _wrote):
		_base = cam.fov
	_wrote = _base + _fov_off
	cam.fov = _wrote
	var jitter := Vector2.ZERO
	if t < _shake_until:
		var amp := _shake * 0.3 * (_shake_until - t) / 0.15
		jitter = Vector2(randf() - 0.5, randf() - 0.5) * amp
	cam.h_offset = jitter.x
	cam.v_offset = jitter.y

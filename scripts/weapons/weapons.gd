extends Node3D
## Оружие игрока (inbox/guns_info/WEAPONS.md). Пока только burgut; остальные виды и магазин: задача 64.
## Узел создаёт combat.gd: он идёт после игрока, поэтому поза рук ложится поверх ходьбы.
## 1 достать и убрать, ЛКМ огонь, ПКМ прицел, G перезарядка. Жители, полиция, медики и животные урон не получают.

const Words := preload("res://scripts/game/words.gd")
const GUN := "burgut"
const DIR := "res://assets/weapons/"
const UPPER := ["Waist", "Neck", "LeftShoulder", "LeftElbow", "LeftWrist", "RightShoulder", "RightElbow", "RightWrist"]
const KICK_TIME := 0.22
const RAISED := 1.5 ## с после выстрела руки ещё подняты
const PERSON_R := 0.35
const HEAD_FROM := 1.35 ## м от ступней: выше голова
const PARTS_MAX := 60

var game: Game
var combat: Node
var armed := false
var aiming := false
var data := {}
var mag := 0
var spare := 0

var _player: CharacterBody3D
var _people: Node
var _camera: Node
var _poses := {}
var _hand: BoneAttachment3D
var _gun: Node3D
var _muzzle: Node3D
var _slide: Node3D
var _mag_node: Node3D
var _slide_z := 0.0
var _mag_y := 0.0
var _held := false
var _clock := 0.0
var _shot_at := -INF
var _reload_at := -INF
var _reloading := false
var _hit_at := -INF
var _hit_head := false
var _weight := 0.0 ## поза рук поверх ходьбы
var _over := 0.0 ## камера за правым плечом
var _zoom := 0.0 ## прицел
var _friend := false ## под прицелом тот, в кого стрелять нельзя
var _ui: Control
var _parts: Array = [] ## [{node, vel, left}]
var _font: Font = ThemeDB.fallback_font


## камера двигает себя в _process с приоритетом 100: сдвиг за плечо кладём после неё
class AfterCamera extends Node:
	var owner_: Node
	func _ready() -> void:
		process_priority = 101
	func _process(dt: float) -> void:
		owner_.after_camera(dt)


func start() -> void:
	_player = game.sys("player")
	_people = game.sys("people")
	if _player == null:
		return
	_action("gun", KEY_1)
	_action("reload", KEY_G)
	data = JSON.parse_string(FileAccess.get_file_as_string(DIR + GUN + ".json"))
	_poses = JSON.parse_string(FileAccess.get_file_as_string(DIR + "gun_poses.json"))
	mag = int(data.magazine)
	spare = int(data.spare_ammo_max)
	_attach()
	var after := AfterCamera.new()
	after.owner_ = self
	add_child(after)
	var layer := CanvasLayer.new()
	layer.layer = 6
	add_child(layer)
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.draw.connect(_paint)
	layer.add_child(_ui)


static func _action(name_: String, key: Key) -> void:
	if InputMap.has_action(name_):
		return
	InputMap.add_action(name_)
	var e := InputEventKey.new()
	e.physical_keycode = key
	InputMap.action_add_event(name_, e)


## пистолет в правой ладони: точка Grip в кисти, ствол туда же, куда пальцы
func _attach() -> void:
	var sk: Skeleton3D = _player.person
	_hand = BoneAttachment3D.new()
	_hand.bone_name = "RightWrist"
	sk.add_child(_hand)
	var scene := load(DIR + GUN + ".glb") as PackedScene
	if scene == null:
		push_warning("[weapons] нет модели, нужен godot.py import")
		return
	_gun = scene.instantiate()
	_hand.add_child(_gun)
	var grip := _gun.find_child("Grip", true, false) as Node3D
	_muzzle = _gun.find_child("Muzzle", true, false) as Node3D
	_slide = _gun.find_child("Slide", true, false) as Node3D
	_mag_node = _gun.find_child("Mag", true, false) as Node3D
	_slide_z = _slide.position.z if _slide else 0.0
	_mag_y = _mag_node.position.y if _mag_node else 0.0
	var k := 1.0 / sk.scale.x # кости в единицах модели, оружие в метрах
	var b := Basis(Vector3.RIGHT, -PI / 2).scaled(Vector3.ONE * k)
	var palm := Vector3(0, -0.175 - 0.04 * k, 0) # середина кисти и 4 см к пальцам
	_gun.transform = Transform3D(b, palm - b * (grip.position if grip else Vector3.ZERO))
	_gun.visible = false


# ---------- чистые функции ----------

## поза клипа в миг t: {сустав: Vector3 градусы}
static func sample(clip: Dictionary, t: float) -> Dictionary:
	var out := {}
	var keys: Dictionary = clip.get("keys", {})
	for joint: String in keys:
		var list: Array = keys[joint]
		var a: Array = list[0]
		var b: Array = list[0]
		for k: Array in list:
			b = k
			if k[0] >= t:
				break
			a = k
		var w := 0.0 if b[0] <= a[0] else smoothstep(0.0, 1.0, (t - a[0]) / (b[0] - a[0]))
		out[joint] = Vector3(a[1], a[2], a[3]).lerp(Vector3(b[1], b[2], b[3]), w)
	return out


## [в магазине, в запасе] после перезарядки
static func refill(in_mag: int, in_spare: int, size: int) -> Array:
	var n := mini(size - in_mag, in_spare)
	return [in_mag + n, in_spare - n]


## где луч from + dir * t проходит через стоящего человека с ногами в feet: {t, head}; {}: мимо
static func ray_person(from: Vector3, dir: Vector3, feet: Vector3) -> Dictionary:
	var flat := Vector2(dir.x, dir.z)
	if flat.length() < 0.001:
		return {}
	var t := Vector2(feet.x - from.x, feet.z - from.z).dot(flat) / flat.length_squared()
	if t <= 0.0:
		return {}
	var at := from + dir * t
	var h := at.y - feet.y
	if h < 0.0 or h > 1.75 or Vector2(at.x - feet.x, at.z - feet.z).length() > PERSON_R:
		return {}
	return {t = t, head = h > HEAD_FROM}


# ---------- когда можно ----------

func _allowed() -> bool:
	if _player == null or _player.hp <= 0 or _player.seated() or not _player.active:
		return false
	var story := game.sys("story")
	# глава 1 идёт на кулаках
	if story and story.has_method("busy") and story.busy() and str(story.data.get("id", "")) == Game.FIRST:
		return false
	var rooms := game.sys("rooms")
	return rooms == null or rooms.at(_player.global_position) == ""


func draw_gun(on: bool) -> void:
	if on == armed or (on and (not _allowed() or _gun == null)):
		return
	if on and combat:
		combat._set_block(false)
		combat.aimed = {}
	armed = on
	aiming = false
	_held = false
	_reloading = false # убрал: патроны не добавляются
	_shot_at = -INF
	_gun.visible = on


func reload() -> void:
	if armed and not _reloading and mag < int(data.magazine) and spare > 0:
		_reloading = true
		_reload_at = _clock


# ---------- ввод ----------

func _unhandled_input(event: InputEvent) -> void:
	if _player == null or (event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION):
		return
	if event.is_action_pressed("gun"):
		draw_gun(not armed)
		return
	if not armed:
		return
	var phone := event is InputEventAction # кнопки телефона
	if event.is_action_pressed("attack"):
		_held = true
		_fire()
	elif event.is_action_released("attack"):
		_held = false
	elif event.is_action_pressed("block"):
		aiming = not aiming if phone else true
	elif event.is_action_released("block") and not phone:
		aiming = false
	elif event.is_action_pressed("reload") or (phone and event.is_action_pressed("dodge")):
		reload()


# ---------- выстрел ----------

## под прицелом: {point, npc, enemy, head, wall}
func _look(spread_deg: float) -> Dictionary:
	var cam := get_viewport().get_camera_3d()
	var mid := get_viewport().get_visible_rect().size / 2.0
	var from := cam.project_ray_origin(mid)
	var dir := cam.project_ray_normal(mid)
	if spread_deg > 0.0:
		var side := dir.cross(Vector3.UP).normalized()
		dir = dir.rotated(side.rotated(dir, randf() * TAU), deg_to_rad(spread_deg) * sqrt(randf()))
	var skip := maxf(0.0, (_player.global_position + Vector3.UP * 1.4 - from).dot(dir)) # то, что между камерой и героем, не цель
	var reach := skip + float(data.range_m)
	var out := {point = from + dir * reach, npc = null, enemy = false, head = false, wall = false}
	var best := reach
	var q := PhysicsRayQueryParameters3D.create(from + dir * skip, from + dir * reach, Layers.SOLID_MASK)
	q.exclude = [_player.get_rid()]
	var got := get_world_3d().direct_space_state.intersect_ray(q)
	if not got.is_empty():
		best = from.distance_to(got.position)
		out.point = got.position
		out.wall = true
	if _people:
		for n: Variant in _people.near(_player.global_position, float(data.range_m)):
			if n.seat >= 0 or n.state == "Down":
				continue
			var hit := ray_person(from, dir, n.pos)
			if hit.is_empty() or hit.t < skip or hit.t >= best:
				continue
			best = hit.t
			out = {point = from + dir * best, npc = n, enemy = _enemy(n), head = hit.head, wall = false}
	return out


## только враг сюжета, который дерётся с игроком
func _enemy(n: Variant) -> bool:
	return n.story and not n.safe and combat != null and combat._hostile(n)


func _fire() -> void:
	if not armed or _reloading or _clock - _shot_at < 1.0 / float(data.shots_per_second):
		return
	if mag <= 0:
		reload()
		return
	if _look(0.0).npc != null and not _look(0.0).enemy:
		return # в мирных не стреляем
	var spread: float = data.spread_aim_deg if aiming else data.spread_hip_deg
	if Vector2(_player.velocity.x, _player.velocity.z).length() > U.STUD * 18.0:
		spread *= 1.5
	_face_camera()
	var aim := _look(spread)
	if game.quality == "phone":
		aim = _help(aim)
	_shot_at = _clock
	mag -= 1
	var start_ := _muzzle.global_position if _muzzle else _player.global_position + Vector3.UP * 1.3
	# второй луч от ствола: стена на пути забирает пулю
	var q := PhysicsRayQueryParameters3D.create(start_, start_.lerp(aim.point, 0.995), Layers.SOLID_MASK)
	q.exclude = [_player.get_rid()]
	var got := get_world_3d().direct_space_state.intersect_ray(q)
	if not got.is_empty():
		aim = {point = got.position, npc = null, enemy = false, head = false, wall = true}
	_flash(start_)
	_tracer(start_, aim.point)
	if aim.npc != null and aim.enemy:
		var dmg: float = data.damage * (data.head_multiplier if aim.head else 1.0)
		_people.hit(aim.npc.id, dmg, {kind = "player", id = 1})
		_hit_at = _clock
		_hit_head = aim.head
		_burst(aim.point, [Color(0.95, 0.95, 0.93), Color(0.97, 0.78, 0.27)])
	elif aim.wall:
		_burst(aim.point, [Color(0.6, 0.6, 0.62)])
	if _camera:
		_camera.shake(float(data.shake))
	if _people:
		_people.stimulus.emit("shot", _player.global_position, {source = {kind = "player", id = 1}})
	if mag <= 0:
		reload()


## на телефоне враг в 3° от середины считается целью
func _help(aim: Dictionary) -> Dictionary:
	if aim.enemy or _people == null:
		return aim
	var cam := get_viewport().get_camera_3d()
	var fwd := -cam.global_basis.z
	for n: Variant in _people.near(_player.global_position, float(data.range_m)):
		if n.seat >= 0 or n.state == "Down" or not _enemy(n):
			continue
		var chest: Vector3 = n.pos + Vector3.UP * 1.1
		if fwd.angle_to(chest - cam.global_position) <= deg_to_rad(3.0):
			return {point = chest, npc = n, enemy = true, head = false, wall = false}
	return aim


func _face_camera() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var f := -cam.global_basis.z
	_player.yaw = atan2(-f.x, -f.z)
	_player.rotation.y = _player.yaw


# ---------- вспышка, след, пыль ----------

func _bit(mesh: Mesh, color: Color, at: Vector3, vel: Vector3, life: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.top_level = true
	add_child(mi)
	mi.global_position = at
	_parts.append({node = mi, vel = vel, left = life})
	while _parts.size() > (PARTS_MAX / 2 if game.quality == "phone" else PARTS_MAX):
		_parts.pop_front().node.queue_free()
	return mi


func _flash(at: Vector3) -> void:
	var star := SphereMesh.new()
	star.radius = 0.07
	star.height = 0.14
	star.radial_segments = 5
	star.rings = 2
	_bit(star, Color(1.0, 0.85, 0.3), at, Vector3.ZERO, 0.04)


func _tracer(from: Vector3, to: Vector3) -> void:
	var length := from.distance_to(to)
	if length < 0.2:
		return
	var line := BoxMesh.new()
	line.size = Vector3(0.012, 0.012, length)
	var mi := _bit(line, Color(1.0, 0.95, 0.75), from.lerp(to, 0.5), Vector3.ZERO, 0.06)
	var up := Vector3.RIGHT if absf((to - from).normalized().y) > 0.99 else Vector3.UP
	mi.look_at(to, up)


func _burst(at: Vector3, colors: Array) -> void:
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE * 0.06
	for i in 5:
		var vel := Vector3(randf_range(-1.5, 1.5), randf_range(0.5, 2.5), randf_range(-1.5, 1.5))
		_bit(cube, colors[i % colors.size()], at, vel, 0.35)


# ---------- каждый кадр ----------

func _raised() -> bool:
	return armed and (aiming or _held or _clock - _shot_at < RAISED)


func _physics_process(dt: float) -> void:
	_clock += dt
	if _player == null or data.is_empty():
		return
	if armed and not _allowed():
		draw_gun(false)
	if _reloading and _clock - _reload_at >= float(data.reload_seconds):
		_reloading = false
		var r := refill(mag, spare, int(data.magazine))
		mag = r[0]
		spare = r[1]
	if armed and _held and data.automatic:
		_fire()
	_weight = move_toward(_weight, 1.0 if armed else 0.0, dt / 0.15)
	if _weight <= 0.0:
		return
	if _raised():
		_face_camera()
	_pose()
	_move_parts()


func _pose() -> void:
	var sk: Skeleton3D = _player.person
	var kind := "gun_%s_" % data.pose
	var got: Dictionary
	if _reloading:
		got = sample(_poses[kind + "reload"], (_clock - _reload_at) / float(data.reload_seconds))
	else:
		got = sample(_poses[kind + ("aim" if _raised() else "low")], 0.0)
		var since := _clock - _shot_at
		if since < KICK_TIME:
			var kick := sample(_poses[kind + "kick"], since)
			for joint: String in kick:
				got[joint] = got.get(joint, Vector3.ZERO) + kick[joint]
	var cam := get_viewport().get_camera_3d()
	if cam and _raised():
		var pitch := clampf(rad_to_deg(asin(clampf(-cam.global_basis.z.y, -1.0, 1.0))), -35.0, 35.0)
		got["Waist"] = got.get("Waist", Vector3.ZERO) + Vector3(pitch, 0, 0)
	for joint: String in UPPER:
		var b := sk.find_bone(joint)
		if b < 0 or not got.has(joint):
			continue
		var v: Vector3 = got[joint]
		sk.set_bone_pose_rotation(b, sk.get_bone_pose_rotation(b).slerp(FightKin.euler(v.x, v.y, v.z), _weight))


## затвор назад при выстреле, магазин вниз при перезарядке
func _move_parts() -> void:
	if _slide:
		var t := _clock - _shot_at
		var back := t / 0.04 if t < 0.04 else maxf(0.0, 1.0 - (t - 0.04) / 0.08)
		_slide.position.z = _slide_z + 0.07 * back
	if _mag_node:
		var t := (_clock - _reload_at) / float(data.reload_seconds) if _reloading else 0.0
		_mag_node.position.y = _mag_y - 0.25 * sin(PI * clampf(t, 0.0, 1.0))


## камера за правым плечом, ближе и уже в прицеле, отдача вверх
func after_camera(dt: float) -> void:
	_camera = game.sys("camera")
	_over = move_toward(_over, 1.0 if armed else 0.0, dt / 0.25)
	_zoom = move_toward(_zoom, 1.0 if armed and aiming else 0.0, dt / 0.15)
	if _over <= 0.0 or _camera == null or _camera.mode != "foot":
		return
	var cam: Camera3D = _camera.camera
	var from := cam.global_position
	var to := from + cam.global_basis.x * 0.6 * _over - cam.global_basis.z * 1.8 * _zoom
	var q := PhysicsRayQueryParameters3D.create(from, to + (to - from).normalized() * 0.2, Layers.CAMERA_MASK)
	var got := get_world_3d().direct_space_state.intersect_ray(q)
	if not got.is_empty():
		to = from.lerp(to, clampf((from.distance_to(got.position) - 0.2) / maxf(from.distance_to(to), 0.01), 0.0, 1.0))
	cam.global_position = to
	var since := _clock - _shot_at
	if since < 0.24:
		var k := since / 0.04 if since < 0.04 else 1.0 - (since - 0.04) / 0.2
		cam.rotate_object_local(Vector3.RIGHT, deg_to_rad(float(data.kick_deg)) * k)
	if _zoom > 0.0:
		cam.fov = lerpf(cam.fov, float(data.fov_aim), _zoom)


func _process(dt: float) -> void:
	if _ui == null:
		return
	for i in range(_parts.size() - 1, -1, -1):
		var p: Dictionary = _parts[i]
		p.left -= dt
		if p.left <= 0.0:
			p.node.queue_free()
			_parts.remove_at(i)
		elif p.vel != Vector3.ZERO:
			p.vel.y -= 9.0 * dt
			p.node.global_position += p.vel * dt
	var state := game.sys("state")
	_ui.visible = armed and (state == null or state.playing())
	if _ui.visible:
		_friend = false
		var got := _look(0.0)
		_friend = got.npc != null and not got.enemy
		_ui.queue_redraw()


func _paint() -> void:
	var mid := _ui.size / 2.0
	var color := Color(0.55, 0.55, 0.55, 0.8) if _friend else Color(1, 1, 1, 0.9)
	for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		_ui.draw_line(mid + d * 4.0, mid + d * 10.0, color, 2.0)
	if _clock - _hit_at < 0.2:
		var mark := Color(1.0, 0.82, 0.2) if _hit_head else Color.WHITE
		for d: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			_ui.draw_line(mid + d * 7.0, mid + d * 14.0, mark, 2.5)
	var text := "%s  %d / %d" % [data.name_uz if Words.uz else data.name_ru, mag, spare]
	if _reloading:
		text += "  …"
	var at := Vector2(_ui.size.x / 2.0, _ui.size.y - 40.0)
	var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	_ui.draw_string_outline(_font, at - Vector2(w / 2.0, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 6, Color(0, 0, 0, 0.7))
	_ui.draw_string(_font, at - Vector2(w / 2.0, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color.WHITE)

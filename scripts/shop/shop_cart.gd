class_name ShopCart
extends Node3D
## Тележка, корзинка или вещи в руках. Одна и та же у героя и у жителей.
## Поставь kind и добавь в дерево: сетку, тело и магазин найдёт сама. Начало: пол, середина; ручка тележки у +z.
## follow(sk) каждый кадр: тележка едет перед этим человеком, корзинка висит на левой руке, вещи лежат в ладонях.

const GAP := 1.04 ## м: середина тележки впереди человека
const SHOWN := 40 ## столько вещей видно
const ROOM := {cart = 60, basket = 14, hands = 2}
const CELL := 0.05
## дно внутри: от угла (x, z), размер, высота дна у переда и у ручки, м
const FLOOR := {
	cart = [Rect2(-0.2, -0.47, 0.4, 0.85), 0.475, 0.525],
	basket = [Rect2(-0.18, -0.125, 0.36, 0.25), 0.02, 0.02],
}
const HOOK := Vector3(0, 0.39, 0) ## ручка корзинки над её дном
const BOX := Vector3(0.62, 0.7, 1.16) ## м: тело тележки
const BOX_Y := 0.7
const FALL := 0.28 ## с: вещь летит внутрь
const LAG := 10.0 ## чем меньше, тем сильнее тележка отстаёт на повороте

var kind := "cart"
var items: Array = [] ## [{id, run}]
var shop: Node
var by_physics := false ## тележка героя: двигается в шаге физики
var body: AnimatableBody3D
var _slots: Array = [] ## рядом с items: {node, xf, from, t, rect: [x, z, w, d], top}
var _high := PackedFloat32Array() ## высота груды по клеткам
var _cols := 0
var _rows := 0
var _look: MeshInstance3D ## сетка тележки: покачивается отдельно
var _box: Node3D ## вещи, качаются вместе с сеткой
var _sk: Skeleton3D
var _placed := false
var _yaw := 0.0
var _was := Vector3.ZERO
var _tilt := 0.0
var _wheels: AudioStreamPlayer3D
var _speed := 0.0
var _clock := 0.0


func _init() -> void:
	process_priority = 110 # после движений рук
	process_physics_priority = 110


func _ready() -> void:
	var up := get_parent()
	while shop == null and up:
		if up is ShopHero or up.has_method("put_back"):
			shop = up if up.has_method("put_back") else up.shop
		up = up.get_parent()
	if not by_physics:
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if has_meta("row"): # только что из ряда: стоит там, пока её не повели
		global_transform = get_meta("row")
	_box = Node3D.new()
	add_child(_box)
	if FLOOR.has(kind):
		var size: Vector2 = FLOOR[kind][0].size
		_cols = roundi(size.x / CELL)
		_rows = roundi(size.y / CELL)
		_high.resize(_cols * _rows)
	if kind == "hands":
		return
	_look = MeshInstance3D.new()
	_look.mesh = shop.part(kind) if shop else null
	_look.visibility_range_end = 45.0
	_box.add_child(_look)
	if kind == "cart":
		body = AnimatableBody3D.new()
		body.sync_to_physics = false
		body.collision_layer = Layers.PROPS
		body.collision_mask = 0
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = BOX
		shape.shape = box
		shape.position.y = BOX_Y
		body.add_child(shape)
		add_child(body)


## сколько ещё влезет
func room() -> int:
	return maxi(0, int(ROOM.get(kind, 0)) - items.size())


# ===== вещи =====

## вещь летит из from (мир) и ложится внутрь. run: с какого участка полки, -1: ниоткуда
func add(id: String, run: int, from: Transform3D) -> void:
	items.append({id = id, run = run})
	var slot := {node = null, xf = Transform3D.IDENTITY, from = _box.global_transform.affine_inverse() * from, t = 0.0, rect = [], top = 0.0}
	var mesh: Mesh = shop.mesh(id) if shop else null
	if FLOOR.has(kind):
		_fit(slot, _size(id, mesh))
	if mesh and items.size() <= SHOWN:
		var m := MeshInstance3D.new()
		m.mesh = mesh
		m.visibility_range_end = 25.0
		_box.add_child(m)
		m.transform = slot.from
		m.reset_physics_interpolation()
		slot.node = m
	_slots.append(slot)
	sound("put", 0.7)


## последняя вещь: {id, run, from}; from: где она лежала (мир). Пусто: {}
func pop() -> Dictionary:
	return take_out(items.size() - 1)


## вынуть вещь по номеру
func take_out(i: int) -> Dictionary:
	if i < 0 or i >= items.size():
		return {}
	var item: Dictionary = items[i]
	var slot: Dictionary = _slots[i]
	var from: Transform3D = _box.global_transform * (slot.xf as Transform3D)
	if is_instance_valid(slot.node):
		from = slot.node.global_transform
		slot.node.queue_free()
	items.remove_at(i)
	_slots.remove_at(i)
	_high.fill(0.0)
	for s: Dictionary in _slots: # верхние не падают, но новая вещь ляжет на освободившееся место
		_raise(s)
	return {id = item.id, run = item.run, from = from}


## цена одной штуки, сум. Весовая штука считается за килограмм
static func price(goods: Dictionary) -> int:
	return int(goods.get("price", 0))


func total() -> int:
	var sum := 0
	for item: Dictionary in items:
		sum += price(shop.data.goods.get(item.id, {})) if shop else 0
	return sum


## номер последней такой вещи или -1
func find(id: String) -> int:
	for i in range(items.size() - 1, -1, -1):
		if items[i].id == id:
			return i
	return -1


## всё обратно на полки, откуда взято
func give_back() -> void:
	while not items.is_empty():
		var item := pop()
		if shop and item.run >= 0:
			shop.put_back(item.run)


func _size(id: String, mesh: Mesh) -> Vector3:
	if mesh:
		return mesh.get_aabb().size
	var s: Array = shop.data.goods.get(id, {}).get("size", [0.1, 0.1, 0.1]) if shop else [0.1, 0.1, 0.1]
	return Vector3(s[0], s[1], s[2])


## дно идёт вверх к ручке
func _ground(z: int) -> float:
	var f: Array = FLOOR[kind]
	return lerpf(f[1], f[2], float(z) / maxi(1, _rows - 1))


## самое низкое место для вещи: стоя или лёжа, прямо или боком
func _fit(slot: Dictionary, size: Vector3) -> void:
	var best := INF
	var area: Rect2 = FLOOR[kind][0]
	var middle := _cols / 2.0
	for way in 4:
		var flat := way >= 2 # лёжа: лицом вверх
		var turned := way % 2 == 1
		var tall := size.z if flat else size.y
		var foot := Vector2(size.x, size.y if flat else size.z)
		if turned:
			foot = Vector2(foot.y, foot.x)
		var w := clampi(ceili(foot.x / CELL - 0.3), 1, _cols)
		var d := clampi(ceili(foot.y / CELL - 0.3), 1, _rows)
		for z in _rows - d + 1:
			for x in _cols - w + 1:
				var low := _ground(z + d - 1)
				for i in d:
					for j in w:
						low = maxf(low, _high[(z + i) * _cols + x + j])
				# при равной высоте: плашмя, дальше от ручки, ближе к борту
				var cost := low + tall + z * 0.002 - absf(x + w / 2.0 - middle) * 0.001
				if cost < best:
					best = cost
					var turn := Basis(Vector3.UP, PI / 2 if turned else 0.0) * (Basis(Vector3.RIGHT, -PI / 2) if flat else Basis.IDENTITY)
					var center := Vector3(area.position.x + (x + w / 2.0) * CELL, low + tall / 2.0, area.position.y + (z + d / 2.0) * CELL)
					slot.xf = Transform3D(turn, center - turn * Vector3(0, size.y / 2.0, 0)) # начало модели: низ, середина
					slot.rect = [x, z, w, d]
					slot.top = low + tall
	_raise(slot)


func _raise(slot: Dictionary) -> void:
	if slot.rect.is_empty():
		return
	var r: Array = slot.rect
	for i in int(r[3]):
		for j in int(r[2]):
			var k := (int(r[1]) + i) * _cols + int(r[0]) + j
			_high[k] = maxf(_high[k], slot.top)


# ===== движение =====

## вести за человеком. Звать каждый кадр (житель) или шаг физики (герой)
func follow(sk: Skeleton3D) -> void:
	_sk = sk
	if kind == "cart" and is_instance_valid(sk):
		var dt := get_physics_process_delta_time() if Engine.is_in_physics_frame() else get_process_delta_time()
		var yaw := sk.global_basis.get_euler().y
		if not _placed or global_position.distance_to(sk.global_position) > 3.0:
			_yaw = yaw
		_yaw = lerp_angle(_yaw, yaw, 1.0 - exp(-LAG * dt))
		drive(sk.global_position, _yaw, dt)
		var clips: Variant = shop.get("clips") if shop else null
		if clips and clips.playing(sk) == "push_cart": # ладони точно на ручке
			clips.grip(sk, self)


## человек отпустил: стоит, где стояла; корзинка опускается на пол
func release() -> void:
	var sk := _sk
	_sk = null
	if kind == "basket" and is_instance_valid(sk):
		var turn := Basis(Vector3.UP, sk.global_basis.get_euler().y)
		var feet: Vector3 = (sk.get_parent() as Node3D).global_position if sk.get_parent() is Node3D else sk.global_position
		global_transform = Transform3D(turn, feet + turn * Vector3(-0.3, 0, -0.45))
		reset_physics_interpolation()
		sound("put", 0.8)
	if kind == "cart":
		_box.rotation = Vector3.ZERO


## где стоит тележка, если человек в man смотрит в сторону yaw
static func ahead(man: Vector3, yaw: float) -> Vector3:
	return man + Vector3(-sin(yaw), 0, -cos(yaw)) * GAP


## тележка перед человеком man, повёрнута на yaw
func drive(man: Vector3, yaw: float, dt: float) -> void:
	var at := ahead(man, yaw)
	var turned := angle_difference(global_rotation.y, yaw) if _placed else 0.0
	global_transform = Transform3D(Basis(Vector3.UP, yaw), at)
	_yaw = yaw
	if not _placed:
		_placed = true
		_was = at
		reset_physics_interpolation()
	var went := at.distance_to(_was) / maxf(dt, 0.001)
	_was = at
	_speed = lerpf(_speed, went if went < 12.0 else 0.0, 1.0 - exp(-8.0 * dt))
	_tilt = lerpf(_tilt, clampf(-turned / maxf(dt, 0.001) * 0.02, -0.05, 0.05), 1.0 - exp(-8.0 * dt))


func _physics_process(dt: float) -> void:
	if by_physics:
		_live(dt)


func _process(dt: float) -> void:
	if not by_physics:
		_live(dt)


func _live(dt: float) -> void:
	_clock += dt
	if _sk != null and not is_instance_valid(_sk):
		_sk = null
	if kind == "basket" and _sk:
		_hang(dt)
	for i in _slots.size():
		var s: Dictionary = _slots[i]
		if kind == "hands":
			if _sk and is_instance_valid(s.node):
				s.node.global_transform = ShopClips.palm(_sk, i == 1, s.node)
		elif s.t < 1.0 and is_instance_valid(s.node):
			s.t = minf(1.0, s.t + dt / FALL)
			var at: Transform3D = (s.from as Transform3D).interpolate_with(s.xf, s.t)
			at.origin.y += sin(s.t * PI) * 0.06
			s.node.transform = at
	if kind == "cart":
		if _sk == null and not _pushed():
			_speed = move_toward(_speed, 0.0, dt * 8.0)
			_tilt = move_toward(_tilt, 0.0, dt)
		var shake := sin(_clock * 31.0) * 0.0025 * clampf(_speed / 3.0, 0.0, 1.0) # мелкая плитка под колёсами
		_box.rotation = Vector3(shake, 0, _tilt + shake)
		_roll()


## едет ли тележку герой (drive зовут напрямую)
func _pushed() -> bool:
	return by_physics and shop and shop.get("hero") and shop.hero.pushing() == self


## корзинка под левой ладонью, прямо, чуть качается от шага
func _hang(dt: float) -> void:
	var wrist := _sk.find_bone("LeftWrist")
	var hand := _sk.global_transform * (_sk.get_bone_global_pose(wrist) * Vector3(0, -0.2, 0))
	var yaw := _sk.global_basis.get_euler().y
	if not _placed:
		_was = hand
	var went := (hand - _was) / maxf(dt, 0.001)
	_was = hand
	var side := (Basis(Vector3.UP, -yaw) * went).limit_length(3.0)
	_tilt = lerpf(_tilt, -side.z * 0.05, 1.0 - exp(-7.0 * dt))
	var turn := Basis(Vector3.UP, yaw + PI / 2) * Basis(Vector3.BACK, _tilt) # длинной стороной вдоль ноги
	global_transform = Transform3D(turn, hand - turn * HOOK)
	if not _placed:
		_placed = true
		reset_physics_interpolation()


# ===== звук =====

func sound(what: String, volume := 1.0) -> void:
	var talk: Variant = shop.get("talk") if shop else null
	if talk and is_inside_tree():
		talk.sound(what, global_position, volume)


## колёса: громче и выше от скорости
func _roll() -> void:
	if _speed < 0.25:
		if _wheels and _wheels.playing:
			_wheels.stop()
		return
	if _wheels == null:
		var path := "res://assets/korzinka/sounds/cart_roll.ogg"
		if not ResourceLoader.exists(path):
			return
		var stream: AudioStream = load(path).duplicate()
		if stream is AudioStreamOggVorbis:
			stream.loop = true
		_wheels = AudioStreamPlayer3D.new()
		_wheels.stream = stream
		_wheels.unit_size = 2.5
		_wheels.max_distance = 16.0
		if AudioServer.get_bus_index("World") >= 0:
			_wheels.bus = &"World"
		add_child(_wheels)
	if not _wheels.playing:
		_wheels.play(randf() * _wheels.stream.get_length())
	var k := clampf(_speed / 4.0, 0.0, 1.0)
	_wheels.volume_db = linear_to_db(0.12 + 0.5 * k)
	_wheels.pitch_scale = 0.8 + 0.4 * k

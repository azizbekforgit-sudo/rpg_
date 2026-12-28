extends SceneTree
## Проверка лестниц без игры и без окна, меньше минуты:  godot --headless --fixed-fps 60 --path . -s tools/blocks_walk.gd
## Капсула и шаг те же, что у scripts/people/player.gd. Печатает LESTNICA_OK или где застрял.
const STEP := 0.35
var world: Node3D


func _box(c: Vector3, s: Vector3, rx := 0.0) -> void:
	var b := StaticBody3D.new()
	var k := CollisionShape3D.new()
	var q := BoxShape3D.new()
	q.size = s
	k.shape = q
	b.add_child(k)
	b.position = c
	b.rotation.x = rx
	world.add_child(b)


func _initialize() -> void:
	RenderingServer.render_loop_enabled = false
	var bad := 0
	for v: Array in [[4, 2.8], [5, 2.8], [7, 2.8], [8, 2.8], [3, 3.3]]:
		world = Node3D.new()
		root.add_child(world)
		for s: Array in HouseStairs.solids(v[0], v[1]):
			_box(s[0], s[1], s[2])
		var top: float = HouseStairs.LOW + v[1] * v[0]
		for x: float in [-1.0, 1.0]:
			_box(Vector3(x * (HouseStairs.W / 2 + 0.1), top / 2, 0), Vector3(0.2, top + 2, HouseStairs.D))
			_box(Vector3(0, top / 2, x * (HouseStairs.D / 2 + 0.1)), Vector3(HouseStairs.W, top + 2, 0.2))
		var up := HouseStairs.path(v[0], v[1])
		var down := up.duplicate()
		down.reverse()
		for q: Array in [["шаг вверх", up, 4.48], ["бег вверх", up, 7.17], ["шаг вниз", down, 4.48], ["бег вниз", down, 7.17]]:
			var r := await _walk(q[1], q[2])
			bad += int(r[0] != "")
			print("этажей ", v[0], " ", q[0], ": ", r[0] if r[0] else "дошёл", ", в воздухе кадров ", r[1])
		world.free()
	for floors: int in [4, 5]:
		bad += await _house("P5", floors)
	for v: Array in [["G7", 10], ["K4", 4], ["D8", 9]]:
		for tower: int in [1, -1, 2, -2, 11, 111, 122]:
			bad += await _towered(v[0], v[1], tower)
	for v: Array in [[2, 36.0, 12.5], [4, 70.0, 12.0], [3, 15.0, 8.6], [4, 46.0, 22.3], [5, 72.0, 12.0]]:
		bad += await _school(v[0], v[1], v[2])
	print("LESTNICA_OK" if bad == 0 else "LESTNICA_BAD %d" % bad)
	quit(bad)


## дом целиком: коробки снаружи и лестницы те же, что в blocks.gd; от земли во дворе до двери квартиры наверху.
## Две секции: обычная и зеркальная
func _house(type: String, floors: int) -> int:
	var length := HouseKit.SEC * 2
	var width := HouseKit.WIDTH
	var bad := 0
	world = Node3D.new()
	root.add_child(world)
	_box(Vector3(0, -0.1, 0), Vector3(length + 10, 0.2, width + 10)) # земля
	for s: Array in HouseKit.solids(type, floors, length, width):
		_box(s[0], s[1], s[2])
	var at := HouseKit.stair_origins(type, length, width)
	for n in at.size():
		var side := -1.0 if n % 2 == 1 else 1.0
		for s: Array in HouseStairs.solids(floors):
			_box(at[n] + s[0] * Vector3(side, 1, 1), s[1], s[2])
	for n in at.size():
		var side := -1.0 if n % 2 == 1 else 1.0
		var way := HouseStairs.path(floors)
		way.push_front(Vector3(way[0].x, 0, HouseStairs.D / 2 + 1.5)) # во дворе перед дверью
		way.append(Vector3(-0.56, way[-1].y, -HouseStairs.D / 2 + 0.45)) # дверь квартиры
		for k in way.size():
			way[k] = at[n] + way[k] * Vector3(side, 1, 1)
		var r := await _walk(way, 4.48)
		bad += int(r[0] != "")
		print("дом ", type, " этажей ", floors, " подъезд ", n + 1, ": ", r[0] if r[0] else "дошёл")
	world.free()
	return bad


## дом с башней: те же коробки, что в blocks.gd; путь по галерее или коридору до двери на верхнем этаже
func _towered(type: String, floors: int, tower: int) -> int:
	var length := 48.0
	var width := HouseKit.WIDTH
	world = Node3D.new()
	root.add_child(world)
	_box(Vector3(0, -0.1, 0), Vector3(length + 30, 0.2, width + 30)) # земля
	for s: Array in HouseKit.solids(type, floors, length, width, 1, tower):
		_box(s[0], s[1], s[2])
	var at := HouseKit.stair_origins(type, length, width, 1, tower)
	var ways := GalleryKit.ways(tower)
	for n in at.size():
		var turn := Basis(Vector3.UP, PI) if ways[n] == 0 else Basis.IDENTITY
		for s: Array in HouseStairs.solids(floors, HouseKit.H, ways[n] != 0):
			_box(at[n] + turn * (s[0] * Vector3(-1 if ways[n] < 0 else 1, 1, 1)), s[1], -s[2] if ways[n] == 0 else s[2])
	var bad := 0
	for n in at.size():
		var r := await _walk(HouseKit.walk_path(type, floors, length, width, 1, tower, n), 4.48)
		bad += int(r[0] != "")
		print("дом ", type, " этажей ", floors, " входы ", tower, " вход ", n + 1, ": ", r[0] if r[0] else "дошёл")
	world.free()
	return bad


## школа: те же коробки, что снаружи и внутри в игре; со двора по крыльцу и лестнице в кабинет наверху
func _school(floors: int, length: float, width: float) -> int:
	world = Node3D.new()
	root.add_child(world)
	_box(Vector3(0, -0.1, 0), Vector3(length + 10, 0.2, width + 20)) # земля
	for s: Array in SchoolKit.solids("S", floors, length, width):
		_box(s[0], s[1], s[2])
	var r := await _walk(SchoolKit.walk_path("S", floors, length, width), 4.48)
	print("школа этажей ", floors, " ", length, " x ", width, ": ", r[0] if r[0] else "дошёл")
	world.free()
	return int(r[0] != "")


func _walk(way: Array, speed: float) -> Array:
	var b := CharacterBody3D.new()
	var k := CollisionShape3D.new()
	var c := CapsuleShape3D.new()
	c.radius = 0.33
	c.height = 1.68
	k.shape = c
	k.position.y = 0.84
	b.add_child(k)
	b.floor_snap_length = STEP
	world.add_child(b)
	b.position = way[0] + Vector3.UP * 0.05
	var dt := 1.0 / 60
	var air := 0
	for i in 3:
		await physics_frame
	for p: Vector3 in way.slice(1):
		var left := 6.0
		while Vector2(p.x - b.position.x, p.z - b.position.z).length() > 0.15:
			await physics_frame
			left -= dt
			if left < 0:
				var at := b.position
				b.queue_free()
				return ["ЗАСТРЯЛ x=%.2f y=%.2f z=%.2f" % [at.x, at.y, at.z], air]
			var to := Vector3(p.x - b.position.x, 0, p.z - b.position.z)
			var v := to.normalized() * minf(speed, to.length() / dt)
			b.velocity.x = v.x
			b.velocity.z = v.z
			if b.is_on_floor():
				_step(b, v * dt)
			else:
				b.velocity.y -= 9.8 * dt
				air += 1
			b.move_and_slide()
	var miss := absf(b.position.y - way[-1].y)
	b.queue_free()
	return ["" if miss < 0.1 else "высота не та: %.2f" % miss, air]


func _step(b: CharacterBody3D, m: Vector3) -> void:
	if m.length() < 0.001 or not b.test_move(b.global_transform, m) or b.test_move(b.global_transform, Vector3.UP * STEP):
		return
	var from := b.global_transform
	var ahead := m.normalized() * maxf(m.length(), 0.1)
	var raised := from.translated(Vector3.UP * STEP)
	if b.test_move(raised, ahead):
		return
	var col := KinematicCollision3D.new()
	if b.test_move(raised.translated(ahead), Vector3.DOWN * STEP, col):
		var y := raised.origin.y + col.get_travel().y
		if y > from.origin.y + 0.01:
			b.global_position = Vector3(from.origin.x + ahead.x, y, from.origin.z + ahead.z)

class_name Shop
extends Node3D
## Супермаркет из assets/korzinka. Система "shop": здание, стены, двери, калитки, пути, полка под взглядом.
## Зал и товары строит ShopHall, считает штуки ShopStock. Остальное дети: hero, till, folk, clips, talk (файла нет: null).
## Сам узел стоит в нуле мира, модели в осях магазина висят на `room`. Без game работает для тестов: at, path, take, left.

signal hall_built
signal hall_gone

const DIR := "res://assets/korzinka/"
const KIDS := {
	talk = "res://scripts/shop/shop_talk.gd",
	clips = "res://scripts/shop/shop_clips.gd",
	hero = "res://scripts/shop/shop_hero.gd",
	till = "res://scripts/shop/shop_till.gd",
	folk = "res://scripts/shop/shop_folk.gd",
}
# ===== что можно крутить =====
const DOOR_NEAR := 2.6 ## м: ближе дверь едет в сторону
const DOOR_TIME := 0.55 ## с
const GATE_NEAR := 1.7 ## м: ближе калитка распахивается внутрь
const GATE_TIME := 0.35 ## с
const OPEN_FROM := 8.0 ## часы работы: с 8 до 1 ночи
const OPEN_TO := 1.0
const REACH := 1.7 ## м: дальше до полки не достать
const EYE := 1.5 ## м над полом
const LOOK_WIDE := 32.0 ## градусов: полка дальше от взгляда не считается
const LOOK_DOWN := 1.6 ## камера за спиной вниз не дальше 34°, а нижняя полка под 50°: взгляд вниз усиливаем
# ==============================
const WALL_HIGH := 3.0 ## м: такое и выше для камеры стена, ниже предмет
const FLOOR_TOP := 0.5 ## м: что целиком ниже, это пол и ступени
const CELL := 2.0 ## м: клетки для поиска полки и пути

var game: Game
var data: Dictionary = {}
var xf := Transform3D.IDENTITY ## оси магазина -> мир
var floor_y := 0.45
var hero: Node ## ShopHero
var till: Node ## ShopTill
var folk: Node ## ShopFolk
var clips: Node ## ShopClips
var talk: Node ## ShopTalk
var stock: ShopStock
var hall: ShopHall
var room: Node3D
var aimed := -1 ## участок полки, на который смотрит герой

var _mats := {}
var _meshes := {} ## файл -> {имя: Mesh}
var _doors: Array = [] ## [{node, shape, at, slide}]
var _gates: Array = [] ## [{node, shape, yaw, open, k, mid}]
var _door_k := 0.0
var _door_want := false
var _look_left := 0.0
var _aim_left := 0.0
var _astar := AStar3D.new()
var _links: Array = [] ## [id от, id до, в обе ли стороны]
var _walls: Array = [] ## мебель и стены на высоте человека: [Transform2D обратный, половина размера]
var _shelves := {} ## Vector2i -> PackedInt32Array участков
var _tag: Label3D
var _glow: MeshInstance3D


func _init() -> void:
	var got: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + "shop.json"))
	data = got if got is Dictionary else {}
	if data.is_empty():
		return
	var place: Dictionary = data.place
	floor_y = data.floor
	xf = Transform3D(Basis(Vector3.UP, deg_to_rad(place.yaw)), Vector3(place.x, 0, place.z))
	stock = ShopStock.new()
	stock.shop = self
	_open_paths()
	_open_shelves()


func _ready() -> void:
	if data.is_empty():
		push_error("[Shop] нет shop.json")
		set_process(false)
		return
	room = Node3D.new()
	room.name = "Room"
	room.transform = xf
	add_child(room)
	var outside := MeshInstance3D.new()
	outside.name = "Outside"
	outside.mesh = _file("outside.glb").get("outside")
	room.add_child(outside)
	_build_solid()
	_build_doors()
	hall = ShopHall.new()
	hall.shop = self
	room.add_child(hall)
	add_child(stock)
	_build_tag()


## зовёт game.gd, когда все системы на месте
func start() -> void:
	if data.is_empty():
		return
	for n: String in KIDS:
		if get(n) != null or not ResourceLoader.exists(KIDS[n]):
			continue
		var script := load(KIDS[n]) as GDScript
		if script == null or not script.can_instantiate():
			push_error("[Shop] не открылся " + KIDS[n])
			continue
		var kid: Node = script.new()
		kid.name = n.capitalize()
		if "shop" in kid:
			kid.set("shop", self)
		if "game" in kid:
			kid.set("game", game)
		set(n, kid)
		add_child(kid)
	for kid: Node in kids():
		if kid.has_method("start"):
			kid.call("start")


func kids() -> Array[Node]:
	var out: Array[Node] = []
	for n: String in KIDS:
		var kid: Node = get(n)
		if kid != null and is_instance_valid(kid):
			out.append(kid)
	return out


# ===== где что =====

## точка магазина [x, y, z] или [x, z] (тогда y = пол) -> мир
func at(p: Array) -> Vector3:
	return xf * (Vector3(p[0], floor_y, p[1]) if p.size() == 2 else Vector3(p[0], p[1], p[2]))


## поворот магазина в градусах -> мир, радианы
func yaw(deg: float) -> float:
	return wrapf(xf.basis.get_euler().y + deg_to_rad(deg), -PI, PI)


## то же для человека: look = 0 в shop.json это лицом к +z, а у людей перёд -Z
func face(deg: float) -> float:
	return wrapf(yaw(deg) + PI, -PI, PI)


## под крышей зала (без крыльца)
func inside(pos: Vector3) -> bool:
	var p := xf.affine_inverse() * pos
	if p.y < floor_y - 0.6 or p.y > float(data.ceiling):
		return false
	if absf(p.x) < 15.4 and absf(p.z) < 14.95:
		return true
	if p.x < -19.2 or p.x > -3.6 or p.z < 2.75 or p.z > 18.85:
		return false
	return (Vector2(p.x, p.z) - _door_at()).dot(_door_out()) < 0.0


func built() -> bool:
	return hall != null and hall.ready_now


## с 8 до 1 ночи. На снимках и в тестах открыто всегда
func is_open() -> bool:
	var people := _sys("people")
	if Game.testing or people == null:
		return true
	var h: float = people.call("hour")
	return h >= OPEN_FROM or h < OPEN_TO


func _door_at() -> Vector2:
	return Vector2(data.entrance.at[0], data.entrance.at[1])


## наружу от двери, в осях магазина
func _door_out() -> Vector2:
	var out := Basis(Vector3.UP, deg_to_rad(data.entrance.yaw)) * Vector3.BACK
	return Vector2(out.x, out.z)


func _sys(n: String) -> Node:
	return game.sys(n) if game else null


## герой пешком или null
func _walker() -> Node3D:
	var player := _sys("player") as Node3D
	return player if player and game.focus() == player else null


# ===== модели =====

## сетка товара (подробная)
func mesh(id: String) -> Mesh:
	return _file("goods.glb").get(id)


func low_mesh(id: String) -> Mesh:
	return _file("goods_low.glb").get(id)


## cart, basket, bag, door, gate, belt, divider, selfpay, lane1…lane5
func part(id: String) -> Mesh:
	return _file("parts.glb").get(id)


func hall_meshes() -> Dictionary:
	return _file("inside.glb")


func _file(file: String) -> Dictionary:
	if _meshes.has(file):
		return _meshes[file]
	var out := {}
	var scene := load(DIR + file) as PackedScene
	if scene:
		var top := scene.instantiate()
		for n: MeshInstance3D in top.find_children("*", "MeshInstance3D", true, false):
			for s in n.mesh.get_surface_count():
				var old := n.mesh.surface_get_material(s)
				n.mesh.surface_set_material(s, material(old.resource_name if old else "store"))
			out[String(n.name)] = n.mesh
		top.free()
	else:
		push_error("[Shop] не открылся " + DIR + file)
	_meshes[file] = out
	return out


## материалы магазина: store, metal, glass, glow, floor
func material(n: String) -> StandardMaterial3D:
	if _mats.has(n):
		return _mats[n]
	var phone := Game.quality == "phone"
	var m := StandardMaterial3D.new()
	m.resource_name = n
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _picture("floor.png" if n == "floor" else "atlas.png")
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if phone else BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.roughness = 0.75
	match n:
		"floor":
			m.roughness = 0.35
		"metal":
			m.metallic = 0.45
			m.roughness = 0.35
		"glow":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		"glass":
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color = Color(1, 1, 1, 0.32)
			m.roughness = 0.08
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			if phone: # без отражений
				m.roughness = 1.0
				m.metallic_specular = 0.0
				m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	_mats[n] = m
	return m


## картинки импортированы без мипмапов, а вдали без них рябит
func _picture(file: String) -> Texture2D:
	if _mats.has(file):
		return _mats[file]
	var got := load(DIR + file) as Texture2D
	var image := got.get_image() if got else null
	if image != null and not image.is_empty():
		if image.is_compressed():
			image.decompress()
		image.generate_mipmaps()
		got = ImageTexture.create_from_image(image)
	_mats[file] = got
	return got


# ===== стены =====

func _build_solid() -> void:
	var walls := StaticBody3D.new()
	walls.name = "Walls"
	walls.collision_layer = Layers.CITY
	walls.collision_mask = 0
	var things := StaticBody3D.new()
	things.name = "Things"
	things.collision_layer = Layers.PROPS
	things.collision_mask = 0
	room.add_child(walls)
	room.add_child(things)
	for s: Array in data.solid:
		if _is_slab(s):
			# плита пола в shop.json прямоугольная и торчит за стены на 4 м невидимой ступенькой: кладём по контуру зала
			_box(walls, Vector3(0, s[1], 0), Vector3(31.2, s[4], 30.2), Basis.IDENTITY)
			_box(walls, Vector3(-11.4, s[1], 10.85), Vector3(15.8, s[4], 16.3), Basis.IDENTITY)
			continue
		var turn := Basis(Vector3.UP, deg_to_rad(s[6]))
		if s.size() > 7:
			turn *= Basis(Vector3.RIGHT, deg_to_rad(s[7]))
		_box(walls if _is_wall(s) else things, Vector3(s[0], s[1], s[2]), Vector3(s[3], s[4], s[5]), turn)
	# потолок: в solid только крыша на 9 м, без него камера вылетает над подвесным потолком
	var top := float(data.ceiling) + 0.1
	_box(walls, Vector3(0, top, 0), Vector3(31, 0.2, 30), Basis.IDENTITY)
	_box(walls, Vector3(-11.4, top, 10.8), Vector3(15.8, 0.2, 16.2), Basis.IDENTITY)
	# ряд тележек (сами тележки ставит ShopHero)
	var from := Vector2(INF, INF)
	var to := -from
	for c: Dictionary in data.carts:
		from = from.min(Vector2(c.at[0], c.at[2]))
		to = to.max(Vector2(c.at[0], c.at[2]))
	from -= Vector2(0.33, 0.58)
	to += Vector2(0.33, 0.4)
	_box(things, Vector3((from.x + to.x) / 2, floor_y + 0.5, (from.y + to.y) / 2), Vector3(to.x - from.x, 1.0, to.y - from.y), Basis.IDENTITY)


static func _is_slab(s: Array) -> bool:
	return s[3] > 30.0 and s[5] > 30.0 and s[1] + s[4] / 2.0 < FLOOR_TOP


## стена, потолок, колонна, пол или ступень: слой города. Остальное (полки, лари, кассы) предметы: камера их не замечает
static func _is_wall(s: Array) -> bool:
	return s[4] >= WALL_HIGH or s[1] - s[4] / 2.0 > WALL_HIGH or s[1] + s[4] / 2.0 < FLOOR_TOP


static func _box(body: StaticBody3D, pos: Vector3, size: Vector3, turn: Basis) -> CollisionShape3D:
	var out := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	out.shape = box
	out.transform = Transform3D(turn, pos)
	body.add_child(out)
	return out


# ===== двери и калитки =====

func _build_doors() -> void:
	for d: Dictionary in data.entrance.doors:
		var node := _moving("Door", part("door"), Layers.CITY)
		node.position = Vector3(d.at[0], d.at[1], d.at[2])
		node.rotation.y = deg_to_rad(data.entrance.yaw)
		var shape := _box(node.get_child(0), Vector3(0, 1.3, 0), Vector3(1.5, 2.6, 0.08), Basis.IDENTITY)
		_doors.append({node = node, shape = shape, at = node.position, slide = Vector3(d.slide[0], d.slide[1], d.slide[2])})
	for g: Dictionary in data.gate:
		var node := _moving("Gate", part("gate"), Layers.PROPS)
		node.position = Vector3(g.at[0], g.at[1], g.at[2])
		node.rotation.y = deg_to_rad(g.yaw)
		var shape := _box(node.get_child(0), Vector3(0.45, 0.55, 0), Vector3(0.93, 1.0, 0.07), Basis.IDENTITY)
		_gates.append({node = node, shape = shape, yaw = float(g.yaw), open = float(g.open), k = 0.0})


## створка: модель и тело, которое ездит вместе с ней
func _moving(title: String, look: Mesh, layer: int) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = title
	node.mesh = look
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	node.add_child(body)
	room.add_child(node, true)
	return node


func _process(dt: float) -> void:
	if game == null:
		return
	_look_left -= dt
	if _look_left <= 0.0:
		_look_left = 0.12
		_watch()
	_move_doors(dt)
	_aim_left -= dt
	if _aim_left <= 0.0:
		_aim_left = 0.08
		_show_aim()


## кто стоит у входа и у калитки
func _watch() -> void:
	var near := game.focus()
	var door := at(data.entrance.at)
	_door_want = false
	for g: Dictionary in _gates:
		g.want = false
	if near == null or near.global_position.distance_to(door) > 90.0:
		return
	var spots: Array[Vector3] = []
	var walker := _walker()
	if walker:
		spots.append(walker.global_position)
	var people := _sys("people")
	if people:
		for n: Object in people.call("near", door, 14.0):
			if n.get("seat") < 0:
				spots.append(n.get("pos"))
	var open := is_open()
	for p in spots:
		if Vector2(p.x - door.x, p.z - door.z).length() < DOOR_NEAR and absf(p.y - door.y) < 2.0 and (open or inside(p)):
			_door_want = true
		var q := xf.affine_inverse() * p
		if _gates.is_empty() or absf(q.y - floor_y) > 1.5:
			continue
		# распахивается только входящему; пока человек в створе, не закрывается
		var to := q.z - float(data.gate[0].at[2])
		var middle := (float(data.gate[0].at[0]) + float(data.gate[1].at[0])) / 2.0
		if absf(q.x - middle) < 1.3 and (to > 0.0 and to < GATE_NEAR or to <= 0.0 and to > -1.2 and _gates[0].k > 0.3):
			for g: Dictionary in _gates:
				g.want = true


func _move_doors(dt: float) -> void:
	var goal := 1.0 if _door_want else 0.0
	if _door_k != goal:
		if talk and (_door_k == 0.0 or _door_k == 1.0) and talk.has_method("sound"):
			talk.call("sound", "door", at(data.entrance.at) + Vector3.UP * 1.5)
		_door_k = move_toward(_door_k, goal, dt / DOOR_TIME)
		for d: Dictionary in _doors:
			d.node.position = d.at + d.slide * smoothstep(0.0, 1.0, _door_k)
			(d.shape as CollisionShape3D).disabled = _door_k > 0.3
	for g: Dictionary in _gates:
		var want := 1.0 if g.get("want", false) else 0.0
		if g.k == want:
			continue
		g.k = move_toward(g.k, want, dt / GATE_TIME)
		g.node.rotation.y = deg_to_rad(g.yaw + g.open * smoothstep(0.0, 1.0, g.k))
		(g.shape as CollisionShape3D).disabled = g.k > 0.2


# ===== пути =====

func _open_paths() -> void:
	var ids := {}
	for n: String in data.nodes:
		var id := ids.size()
		ids[n] = id
		var p: Array = data.nodes[n]
		_astar.add_point(id, Vector3(p[0], 0.0 if n == "street" else floor_y, p[1]))
	for l: Array in data.links:
		var both := not _one_way(l[0], l[1])
		_astar.connect_points(ids[l[0]], ids[l[1]], both)
		_links.append([ids[l[0]], ids[l[1]], both])
	for s: Array in data.solid:
		if s.size() > 7 or s[1] + s[4] / 2.0 < 0.9 or s[1] - s[4] / 2.0 > 1.7: # ступени, пол и крыша
			continue
		var turn := Basis(Vector3.UP, deg_to_rad(s[6]))
		var flat := Transform2D(Vector2(turn.x.x, turn.x.z), Vector2(turn.z.x, turn.z.z), Vector2(s[0], s[2]))
		_walls.append([flat.affine_inverse(), Vector2(s[3], s[5]) / 2.0])


## через кассу только на выход, через калитку только внутрь, как в настоящем магазине
static func _one_way(a: String, b: String) -> bool:
	if a == "gate_a" and b == "gate_b" or a == "sp_in" and b == "sp_out":
		return true
	return a.left(2) == b.left(2) and a.substr(2) in ["unload", "pay", "pack"] and b.substr(2) in ["pay", "pack", "leave"]


## между точками нет мебели и стен (оси магазина)
func _clear(a: Vector2, b: Vector2) -> bool:
	for w: Array in _walls:
		var p: Vector2 = (w[0] as Transform2D) * a
		var q: Vector2 = (w[0] as Transform2D) * b
		var half: Vector2 = w[1]
		var from := 0.0
		var to := 1.0
		for i in 2: # отрезок против коробки по двум осям
			var d := q[i] - p[i]
			if absf(d) < 0.0001:
				if absf(p[i]) > half[i]:
					to = -1.0
				continue
			var one := (-half[i] - p[i]) / d
			var two := (half[i] - p[i]) / d
			from = maxf(from, minf(one, two))
			to = minf(to, maxf(one, two))
		if from < to:
			return false
	return true


## ближайшее место на путях, куда от точки можно пройти прямо: [точка, номер связи]
func _join(p: Vector2) -> Array:
	var found: Array = []
	for i in _links.size():
		var a := _astar.get_point_position(_links[i][0])
		var b := _astar.get_point_position(_links[i][1])
		var q := Geometry2D.get_closest_point_to_segment(p, Vector2(a.x, a.z), Vector2(b.x, b.z))
		found.append([p.distance_to(q), q, i])
	found.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	for f: Array in found:
		if _clear(p, f[1]):
			return [f[1], f[2]]
	return [found[0][1], found[0][2]]


## точки мира от from до to по путям магазина. Последняя точка всегда to
func path(from: Vector3, to: Vector3) -> Array:
	var back := xf.affine_inverse()
	var a3 := back * from
	var b3 := back * to
	var a := Vector2(a3.x, a3.z)
	var b := Vector2(b3.x, b3.z)
	if a.distance_to(b) < 0.05:
		return [to]
	var one := _join(a)
	var two := _join(b)
	var best := INF
	var ids := PackedInt64Array()
	var start: Array = _links[one[1]]
	var end: Array = _links[two[1]]
	if one[1] == two[1]: # обе точки у одной дорожки
		var near := _flat(start[0]).distance_squared_to(one[0]) <= _flat(start[0]).distance_squared_to(two[0])
		if near or start[2]:
			best = (one[0] as Vector2).distance_to(two[0])
	for i: int in ([0, 1] if start[2] else [1]):
		for k: int in ([0, 1] if end[2] else [0]):
			var way := _astar.get_id_path(start[i], end[k])
			if way.is_empty():
				continue
			var long := (one[0] as Vector2).distance_to(_flat(start[i])) + _flat(end[k]).distance_to(two[0])
			for j in range(1, way.size()):
				long += _flat(way[j - 1]).distance_to(_flat(way[j]))
			if long < best - 0.001:
				best = long
				ids = way
	var out: Array = []
	var last := a
	for p: Vector3 in [_lift(one[0])] + Array(ids).map(func(id: int) -> Vector3: return _astar.get_point_position(id)) + [_lift(two[0])]:
		var q := Vector2(p.x, p.z)
		if q.distance_to(last) > 0.12 and q.distance_to(b) > 0.12:
			out.append(xf * p)
			last = q
	out.append(to)
	return out


func _flat(id: int) -> Vector2:
	var p := _astar.get_point_position(id)
	return Vector2(p.x, p.z)


## высота пола под точкой пути: на улице 0
func _lift(p: Vector2) -> Vector3:
	var out := (p - _door_at()).dot(_door_out())
	return Vector3(p.x, floor_y * (1.0 - smoothstep(2.6, 3.8, out)), p.y)


# ===== товар =====

func left(run: int) -> int:
	return stock.left(run)


## сколько штук на полном участке
func full(run: int) -> int:
	return stock.full(run)


func take(run: int) -> Dictionary:
	return stock.take(run)


func put_back(run: int) -> void:
	stock.put_back(run)


## наполнить участок
func fill(run: int) -> void:
	stock.fill(run)


func empty_runs() -> Array:
	return stock.empty_runs()


## где в мире стоит штука, которую отдаст take; пусто: где стояла последняя
func next(run: int) -> Transform3D:
	return stock.next(run)


func _open_shelves() -> void:
	for i in data.runs.size():
		var r: Dictionary = data.runs[i]
		var side := Basis(Vector3.UP, deg_to_rad(r.yaw)).x
		var long := (float(r.n) - 1.0) * float(r.step)
		for k in ceili(long) + 1:
			var p := Vector3(r.at[0], 0, r.at[2]) + side * minf(k, long)
			var key := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
			var list: PackedInt32Array = _shelves.get(key, PackedInt32Array())
			if not list.has(i):
				list.append(i)
				_shelves[key] = list


## участок полки перед человеком: pos это ступни, look куда смотрит (мир). -1: ничего
func aim(pos: Vector3, look: Vector3) -> int:
	if data.is_empty() or look.length_squared() < 0.0001:
		return -1
	var eye := xf.affine_inverse() * pos + Vector3.UP * EYE
	var see := (xf.basis.inverse() * look).normalized()
	if see.y < 0.0: # см. LOOK_DOWN
		var flat := Vector3(see.x, 0, see.z).normalized()
		var down := minf(-asin(clampf(see.y, -1.0, 1.0)) * LOOK_DOWN, 1.4)
		see = flat * cos(down) + Vector3.DOWN * sin(down)
	var best := -1
	var score := deg_to_rad(LOOK_WIDE)
	var middle := Vector2i(floori(eye.x / CELL), floori(eye.z / CELL))
	var seen := {}
	for cx in range(middle.x - 1, middle.x + 2):
		for cz in range(middle.y - 1, middle.y + 2):
			for i: int in _shelves.get(Vector2i(cx, cz), PackedInt32Array()):
				if seen.has(i):
					continue
				seen[i] = true
				var r: Dictionary = data.runs[i]
				var b := Basis(Vector3.UP, deg_to_rad(r.yaw))
				var from := eye - Vector3(r.at[0], r.at[1], r.at[2])
				var gap := from.dot(b.z) # перед полки смотрит в +z участка
				if gap < 0.05 or gap > REACH:
					continue
				var along := from.dot(b.x)
				var to := -see.dot(b.z)
				if to > 0.1:
					along += see.dot(b.x) * gap / to
				along = clampf(along, 0.0, (float(r.n) - 1.0) * float(r.step))
				var tall := float(data.goods[r.p].size[1]) if r.lay == 0 else float(data.goods[r.p].size[2])
				var p := Vector3(r.at[0], r.at[1] + tall * 0.5 + (float(r.hi) - 1.0) * float(r.up) * 0.5, r.at[2]) + b.x * along
				var d := p - eye
				if Vector2(d.x, d.z).length() > REACH:
					continue
				var off := see.angle_to(d)
				if stock.left(i) == 0: # пустую полку тоже можно выбрать: туда возвращают
					off += deg_to_rad(6.0)
				if off < score:
					score = off
					best = i
	return best


# ===== подсказки =====

## зовёт enter.gd: ближайший ответ детей (тележка, полка, касса, пакет)
func ask(pos: Vector3) -> Dictionary:
	var best := {}
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var look := -camera.global_basis.z if camera else Vector3.ZERO
	for kid in kids():
		if not kid.has_method("ask"):
			continue
		var got: Dictionary = kid.call("ask", pos)
		if not got.is_empty() and (best.is_empty() or Keys.rank(got, pos, look) < Keys.rank(best, pos, look)):
			best = got
	return best


## имя и цена над полкой, рамка у штуки, которую возьмёшь
func _build_tag() -> void:
	_tag = Label3D.new()
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.no_depth_test = true
	_tag.render_priority = 5
	_tag.outline_render_priority = 4
	_tag.font_size = 48
	_tag.outline_size = 14
	_tag.pixel_size = 0.0011
	_tag.outline_modulate = Color(0.08, 0.08, 0.1, 0.9)
	_tag.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_tag.visible = false
	add_child(_tag)
	_glow = MeshInstance3D.new()
	_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var light := StandardMaterial3D.new()
	light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	light.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	light.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	light.albedo_color = Color(1.0, 0.85, 0.35, 0.38)
	_glow.material_override = light
	_glow.visible = false
	add_child(_glow)


func _show_aim() -> void:
	var was := aimed
	aimed = -1
	var walker := _walker()
	var camera := get_viewport().get_camera_3d()
	if built() and walker and camera and walker.get("active") and inside(walker.global_position):
		var combat := _sys("combat")
		if combat == null or not combat.call("fighting"):
			aimed = aim(walker.global_position, -camera.global_basis.z)
	_tag.visible = aimed >= 0
	_glow.visible = aimed >= 0 and stock.left(aimed) > 0
	if aimed < 0:
		return
	var run: Dictionary = data.runs[aimed]
	var goods: Dictionary = data.goods[run.p]
	var spot := next(aimed)
	if aimed != was or not _glow.visible:
		_tag.text = tag_text(aimed)
		_tag.modulate = Color.WHITE if stock.left(aimed) > 0 else Color(0.75, 0.75, 0.75)
		_glow.mesh = mesh(run.p)
	_glow.global_transform = spot.scaled_local(Vector3.ONE * 1.05)
	var tall: float = goods.size[2] if run.lay > 0 else goods.size[1]
	_tag.global_position = spot.origin + Vector3.UP * (tall + 0.06)


## «Рис\n18 990 сум», у весового «за кг», у пустой полки «Закончилось»
func tag_text(run: int) -> String:
	var goods: Dictionary = data.goods[data.runs[run].p]
	var price := ShopWords.t("tag_price", [preload("res://scripts/game/economy.gd").format_sum(int(goods.price))])
	if goods.weight:
		price = ShopWords.t("tag_kilo", [price])
	if stock.left(run) == 0:
		price = ShopWords.t("tag_empty")
	return ShopWords.goods(goods) + "\n" + price

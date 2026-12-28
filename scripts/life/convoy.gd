extends RefCounted
## Свадебная колонна (план 20, задача 6): машины с лентами едут по дорогам друг за другом до двора, там праздник.
## Зовёт bricks_car.gd. Машины настоящие: их скорость ведёт pull(), поэтому удары, рессоры и объезд потоком обычные.
## Дорога в studs (как road_graph.gd), всё остальное в метрах.

const G := preload("res://scripts/cars/road_graph.gd")
const S := U.STUD
# ===== что можно крутить =====
const KINDS := ["biznes_sedan", "sedan", "oila_sedani", "city", "yumaloq_sedan", "universal"]
const COLORS := [Color(0.96, 0.96, 0.94), Color(0.12, 0.13, 0.16), Color(0.75, 0.77, 0.8), Color(0.93, 0.93, 0.9), Color(0.2, 0.28, 0.42), Color(0.6, 0.1, 0.12)]
const SPEED := 32.0 / 3.6 ## м/с: так едет колонна
const SLOW := 14.0 / 3.6 ## м/с: пока игрок решает и в крутых поворотах
const GAP := 4.5 ## м между бамперами
const FAR := [450.0, 1000.0] ## м по прямой до двора
const HONK := [0.8, 2.6] ## с между гудками колонны
const TAIL := 30.0 ## м за последней машиной: пристроился
const LOST := 160.0 ## м: отстал
const LOST_FOR := 12.0 ## с
const SHAKEN := 1.5 ## с после удара машина сама по себе
const STUCK := 30.0 ## с на месте: дорогу не освободили
const HAIRPIN := 1500.0 ## studs: на столько длиннее объезд, лишь бы не крутой разворот
const WAVE := 3.0 ## с машут игроку
const PARTY := 30.0 ## с праздника
const RIBBON := [Color(0.93, 0.2, 0.38), Color(1.0, 0.85, 0.3)]
# ==============================

var run: Variant
var game: Game
var cars: Array = [] ## Car по порядку, первая белая
var path := PackedVector3Array() ## м
var way := PackedFloat32Array() ## м от начала до каждой точки
var goal := Vector3.ZERO
var arrived := false
var broken := false ## дальше не поедет
var joined := false ## игрок в хвосте
var overtaken := false ## игрок обогнал первую
var wait_for := false ## притормозить: гость садится

var _at := 0.0 ## м: где первая машина
var _speed := 0.0
var _hurt := {} ## Car -> с: после удара
var _honk := 1.0
var _stuck := 0.0
var _behind := 0.0
var _party := 0.0
var _wave := 0.0 ## с: ещё машут
var _dance := 0.0
var _guests: Array = []
var _music: AudioStreamPlayer3D
var _props: Array = []


# ===== дорога: чистые функции =====

## связи от точки до точки: [[link, dir], ...]; [] пути нет. Без стен, дворы дороже
static func plan(from: Vector3, look: Vector3, to: Vector3) -> Array:
	var a: Dictionary = G.nearest_link(from)
	var b: Dictionary = G.nearest_link(to)
	if a.is_empty() or b.is_empty():
		return []
	var l: Dictionary = G.links[a.link]
	var dir := 1 if look.dot(G.nodes[l.b].pos - G.nodes[l.a].pos) >= 0.0 else -1
	if G.lane_count(a.link, dir) == 0:
		dir = -dir
	var first := [a.link, dir]
	var open := [[0.0, first]]
	var cost := {first: 0.0}
	var back := {}
	var done := {}
	while not open.is_empty():
		var cur: Array = open.pop_back()
		var key: Array = cur[1]
		if done.has(key):
			continue
		done[key] = true
		if key[0] == b.link:
			var out := [key]
			while back.has(key):
				key = back[key]
				out.push_front(key)
			return out
		var link: Dictionary = G.links[key[0]]
		var node: int = link.b if key[1] > 0 else link.a
		for e: Dictionary in G.open_exits(node, key[0]):
			var next := [e.link, e.dir]
			var o: Dictionary = G.links[e.link]
			var d: float = cost[key] + o.len * (1.6 if o.speed == 0 else 1.0)
			var u: Vector3 = (G.nodes[link.b].pos - G.nodes[link.a].pos) * key[1]
			if u.normalized().dot((G.nodes[o.b].pos - G.nodes[o.a].pos).normalized() * int(e.dir)) < -0.3:
				d += HAIRPIN
			if d < cost.get(next, INF):
				cost[next] = d
				back[next] = key
				var item := [d, next]
				open.insert(open.bsearch_custom(item, func(x: Array, y: Array) -> bool: return x[0] > y[0]), item)
	return []


## линия по полосам с плавными поворотами, м. from и to: где начать и кончить (studs)
static func line(links: Array, from: Vector3, to: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	var last := []
	for i in links.size():
		var id: int = links[i][0]
		var dir: int = links[i][1]
		var length: float = G.links[id].len
		var cut := minf(26.0, length * 0.4) / length
		var t0 := cut
		var t1 := 1.0 - cut
		if i == 0:
			t0 = _along(id, dir, from)
			t1 = maxf(t1, t0)
		if i == links.size() - 1:
			t1 = clampf(_along(id, dir, to), minf(t0, 0.97), 0.97)
			t0 = minf(t0, t1)
		var lane := dir * maxi(1, G.lane_count(id, dir))
		var p: Array = G.lane_point(id, lane, t0)
		var q: Array = G.lane_point(id, lane, t1)
		if not last.is_empty():
			var mid := _corner(last[0], last[1], p[0], p[1])
			for k in range(1, 8):
				var u := k / 8.0
				out.append((last[0] * (1.0 - u) * (1.0 - u) + mid * 2.0 * u * (1.0 - u) + p[0] * u * u) * S)
		var steps := maxi(1, ceili((q[0] as Vector3).distance_to(p[0]) * S / 8.0))
		for k in steps + 1:
			out.append((p[0] as Vector3).lerp(q[0], float(k) / steps) * S)
		last = q
	for k in 3: # на коротких дорогах между перекрёстками ряд меняется рывком: сгладить
		var was := out.duplicate()
		for i in range(1, out.size() - 1):
			out[i] = was[i] * 0.5 + (was[i - 1] + was[i + 1]) * 0.25
	return out


static func _along(link: int, dir: int, at: Vector3) -> float:
	var l: Dictionary = G.links[link]
	var a: Vector3 = G.nodes[l.a].pos
	var d: Vector3 = G.nodes[l.b].pos - a
	var t := clampf(Vector2(at.x - a.x, at.z - a.z).dot(Vector2(d.x, d.z)) / maxf(d.x * d.x + d.z * d.z, 0.01), 0.0, 1.0)
	return t if dir > 0 else 1.0 - t


## вершина дуги: где сходятся две прямые; не сходятся: середина
static func _corner(p: Vector3, u: Vector3, q: Vector3, v: Vector3) -> Vector3:
	var cross := u.x * v.z - u.z * v.x
	if absf(cross) > 0.2:
		var d := q - p
		var k := (d.x * v.z - d.z * v.x) / cross
		if k > 0.0 and k < 140.0 and (q - p - u * k).dot(v) > 0.0: # вершина до начала второй прямой, иначе петля
			return p + u * k
	return (p + q) * 0.5


static func lengths(points: PackedVector3Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var sum := 0.0
	for i in points.size():
		if i > 0:
			sum += points[i].distance_to(points[i - 1])
		out.append(sum)
	return out


## [точка, направление] в s метрах от начала; до начала и за концом линия продолжается прямо
static func point(points: PackedVector3Array, sums: PackedFloat32Array, s: float) -> Array:
	var i := clampi(sums.bsearch(s), 1, points.size() - 1)
	while i < points.size() - 1 and points[i].distance_to(points[i - 1]) < 0.01:
		i += 1
	var u := (points[i] - points[i - 1]).normalized()
	return [points[i - 1] + u * (s - sums[i - 1]), u]


## вести настоящую машину: want скорость (м/с, мир), look куда нос. Звать каждый шаг физики
static func pull(car: Car, want: Vector3, look: Vector3, power := 14.0) -> void:
	if car.freeze:
		car.wake()
	if car.driver == "":
		car.coast = 0.5 # без водителя машина иначе встаёт на ручник
	var push := (want - car.linear_velocity) * 5.0
	push.y = 0.0
	var turn := angle_difference(car.global_rotation.y, atan2(-look.x, -look.z))
	car.assist(push.limit_length(power), clampf(turn * 3.5, -1.6, 1.6))
	var ms := want.length()
	car.control(clampf(ms * 0.05, 0.0, 0.4), clampf(-turn * 1.5, -1.0, 1.0), false)


# ===== колонна =====

func setup(case_run: Variant) -> void:
	run = case_run
	game = run.game


## ставит машины на дорогу. false: не вышло
func begin(step: Dictionary) -> bool:
	var system := game.sys("cars")
	if system == null:
		return false
	var look := Vector3(-sin(run.yaw), 0.0, -cos(run.yaw))
	if not _find_way(run.spot, look, step.get("far", FAR)):
		return false
	way = lengths(path)
	var count: int = clampi(int(step.get("cars", 6)), 2, KINDS.size())
	var total := 0.0
	for i in count:
		total += Car.vec(Car.parts(KINDS[i]).chassis).z * S + GAP
	_at = minf(total, way[-1] * 0.5) # последняя стоит у начала линии
	for i in count:
		var p := point(path, way, _place_of(i))
		if not _clear(p[0]):
			break # место занято: колонна короче
		var car: Car = system.spawn(KINDS[i], p[0], atan2(-p[1].x, -p[1].z), {color = COLORS[i]})
		car.set_meta("story_locked", true)
		cars.append(car)
		var name_ := "convoy_%d" % i
		run.add_car(name_, car)
		dress(car, cars.size() == 1)
		car.crashed.connect(_on_crash)
		var people := game.sys("people")
		var id: int = people.seat(0, car) if people else 0
		if id:
			run.add_person(name_ + "_driver", id)
	if cars.size() < 2:
		return false
	_speed = SLOW
	return true


## двор впереди: точка «home» у дороги, куда есть путь
func _find_way(from: Vector3, look: Vector3, far: Array) -> bool:
	var homes: Array = Poi.find("home", from, far[1]).filter(func(p: Dictionary) -> bool: return p.pos.distance_to(from) >= far[0])
	homes.shuffle()
	homes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return (a.pos - from).normalized().dot(look) > 0.3 and (b.pos - from).normalized().dot(look) <= 0.3)
	for p: Dictionary in homes.slice(0, 6):
		var links := plan(from / S, look, p.pos / S)
		if links.size() < 2:
			continue
		path = line(links, from / S, p.pos / S)
		if path.size() > 4:
			goal = path[-1]
			return true
	return false


func _clear(at: Vector3) -> bool:
	var registry := game.sys("registry")
	return registry == null or registry.near(at, 3.5).is_empty()


## м от начала линии до середины i-й машины
func _place_of(i: int) -> float:
	var s := _at
	for k in i:
		s -= _half(k) + _half(k + 1) + GAP
	return s


func _half(i: int) -> float:
	return cars[i].half.z if i < cars.size() else Car.vec(Car.parts(KINDS[mini(i, KINDS.size() - 1)]).chassis).z * S / 2.0


func alive() -> bool:
	return cars.size() >= 2 and cars.all(func(c: Variant) -> bool: return is_instance_valid(c))


func middle() -> Vector3:
	return cars[cars.size() / 2].global_position


## каждый шаг физики
func move(dt: float) -> void:
	if broken or not alive():
		broken = true
		return
	var slow := wait_for or not _hurt.is_empty()
	var target := SPEED
	for ahead: float in [6.0, 14.0, 22.0]: # поворот впереди
		if (point(path, way, _at)[1] as Vector3).dot(point(path, way, _at + ahead)[1]) < 0.9:
			target = SLOW
	if slow:
		target = minf(target, SLOW * 0.5)
	target = minf(target, _room() * 0.6)
	target = minf(target, sqrt(maxf(0.0, way[-1] - _at) * 3.0)) # тормозит к концу
	_speed = move_toward(_speed, target, dt * (2.0 if target > _speed else 6.0))
	if way[-1] - _at < 1.0:
		arrived = true
		_speed = 0.0
	_stuck = _stuck + dt if _speed < 0.3 and not arrived and not wait_for else 0.0
	if _stuck > STUCK:
		broken = true
	_at += _speed * dt
	for i in cars.size():
		var car: Car = cars[i]
		if _hurt.has(car):
			_hurt[car] -= dt
			car.control(0.0, 0.0, true)
			if _hurt[car] <= 0.0:
				_hurt.erase(car)
			continue
		var p := point(path, way, _place_of(i))
		var off: Vector3 = p[0] - car.global_position
		off.y = 0.0
		if arrived and off.length() < 0.6:
			car.control(0.0, 0.0, true)
			continue
		pull(car, p[1] * _speed + (off * 1.2).limit_length(4.0), p[1])
	if not arrived:
		_horns(dt)
	if _wave > 0.0:
		_wave -= dt
		_drivers_pose("car_drive" if _wave <= 0.0 else ("car_wave_1" if fmod(_wave, 0.6) < 0.3 else "car_wave_2"))
	_watch_player(dt)
	run.spot = middle()


## м свободно перед первой машиной по её линии
func _room() -> float:
	var registry := game.sys("registry")
	if registry == null:
		return INF
	var first: Car = cars[0]
	var near: Array = registry.near(first.global_position, 26.0).filter(func(e: Dictionary) -> bool: return e.car not in cars)
	for k in range(1, 9):
		var d := k * 2.5
		var p: Vector3 = point(path, way, _at + first.half.z + d)[0]
		for e: Dictionary in near:
			if Vector2(e.pos.x - p.x, e.pos.z - p.z).length() < e.half.x + 1.4 + (e.half.z - e.half.x) * absf((e.look as Vector3).dot(point(path, way, _at + d)[1])):
				return maxf(0.0, d - 5.0)
	return INF


func _on_crash(car: Car, _other: Object, _zone: String, _dv: float) -> void:
	_hurt[car] = SHAKEN
	car.repair() # праздник не портим: дыма и поломок у колонны нет


func _horns(dt: float) -> void:
	_honk -= dt
	if _honk <= 0.0:
		_honk = randf_range(HONK[0], HONK[1])
		(cars.pick_random() as Car).extras.horn()


## игрок погудел: все гудят в ответ и машут из окон
func honk_all() -> void:
	_wave = WAVE
	for car: Car in cars:
		car.extras.horn()


func _drivers_pose(pose: String) -> void:
	var people := game.sys("people")
	for i in cars.size():
		var n: Variant = people.get_npc(run.person("convoy_%d_driver" % i)) if people else null
		if n != null and n.seat >= 0:
			n.anim = pose


## где игрок: в хвосте, впереди или отстал
func _watch_player(dt: float) -> void:
	var mine: Car = run.driven()
	var at: Vector3 = game.focus().global_position
	var last: Car = cars[-1]
	var first: Car = cars[0]
	joined = mine != null and last.global_position.distance_to(at) < TAIL and last.to_local(at).z > 0.0
	if mine and first.global_position.distance_to(at) < 40.0 and first.to_local(at).z < -first.half.z - 6.0:
		overtaken = true
	_behind = _behind + dt if middle().distance_to(at) > LOST else 0.0


func lost() -> bool:
	return _behind > LOST_FOR


# ===== украшения =====

## ленты буквой V на капоте, у первой ещё и кукла
static func dress(car: Car, doll: bool) -> void:
	var front := -car.half.z * 0.96
	var back := -car.half.z * 0.48
	var low := _top(car, -car.half.z, -car.half.z * 0.85) + 0.03
	var high := maxf(low, _top(car, -car.half.z * 0.75, -car.half.z * 0.6) + 0.03)
	var root := Node3D.new()
	root.name = "Wedding"
	car.model.add_child(root)
	for side: float in [-1.0, 1.0]:
		strip(root, Vector3(0, low, front), Vector3(side * car.half.x * 0.78, high, back), 0.09, RIBBON[0 if doll else 1])
	if not doll:
		return
	var dress_ := CylinderMesh.new()
	dress_.top_radius = 0.03
	dress_.bottom_radius = 0.17
	dress_.height = 0.32
	dress_.radial_segments = 8
	_add(root, dress_, Color(1, 1, 1), Vector3(0, high + 0.16, (front + back) / 2.0))
	var head := SphereMesh.new()
	head.radius = 0.075
	head.height = 0.15
	head.radial_segments = 8
	head.rings = 4
	_add(root, head, Color(0.95, 0.78, 0.64), Vector3(0, high + 0.38, (front + back) / 2.0))
	var bow := BoxMesh.new()
	bow.size = Vector3(0.16, 0.06, 0.06)
	_add(root, bow, RIBBON[0], Vector3(0, high + 0.47, (front + back) / 2.0))


## высота кузова между z0 и z1 (м, в осях машины)
static func _top(car: Car, z0: float, z1: float) -> float:
	var body := car.model.get_node_or_null("Body") as MeshInstance3D
	var out := -INF
	if body:
		for i in body.mesh.get_surface_count():
			for v: Vector3 in body.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
				if v.z >= z0 and v.z <= z1 and absf(v.x) < car.half.x * 0.8:
					out = maxf(out, v.y)
	return out if is_finite(out) else car.half.y


## полоска между двумя точками
static func strip(on: Node3D, a: Vector3, b: Vector3, width: float, color: Color) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = Vector3(width, 0.02, a.distance_to(b))
	var out := _add(on, box, color, (a + b) / 2.0)
	out.basis = Basis.looking_at(b - a, Vector3.UP)
	return out


static func _add(on: Node3D, mesh: PrimitiveMesh, color: Color, at: Vector3) -> MeshInstance3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.6
	mesh.material = m
	var out := MeshInstance3D.new()
	out.mesh = mesh
	out.position = at
	on.add_child(out)
	return out


# ===== праздник во дворе =====

## водители выходят, карнай и сурнай играют
func party_start() -> void:
	var people := game.sys("people")
	var brain := game.sys("brain")
	if people == null or not alive():
		return
	run.spot = goal
	var side := 1.0 # тротуар: движение правое
	var middle_: Vector3 = cars[0].to_global(Vector3(side * (cars[0].half.x + 4.5), -cars[0].height, 0))
	var index := 0
	for i in cars.size():
		var id: int = run.person("convoy_%d_driver" % i)
		var n: Variant = people.get_npc(id)
		if n == null:
			continue
		people.unseat(id, cars[i].to_global(Vector3(side * (cars[i].half.x + 0.5), -cars[i].height, 0)))
		n.keep = true
		if brain:
			brain.direct(id, true)
		cars[i].driver = ""
		people.move_to(id, [middle_ + Vector3.FORWARD.rotated(Vector3.UP, TAU * index / cars.size()) * 2.4], 2.0)
		_guests.append(id)
		index += 1
	for i in 2: # музыканты в стороне от круга
		var at: Vector3 = middle_ + cars[0].global_basis * Vector3(side * 3.4, 0, -1.2 + i * 2.4)
		var id: int = people.spawn([106, 117][i], at, {keep = true})
		if id == 0:
			continue
		run.add_person("music_%d" % i, id)
		if brain:
			brain.direct(id, true)
		people.face(id, middle_)
		people.play(id, "music")
		_hand_horn(at, middle_, 1.0 if i == 0 else 0.45)
	_music = AudioStreamPlayer3D.new()
	_music.stream = tune()
	_music.bus = &"World"
	_music.unit_size = 12.0
	_music.max_distance = 90.0
	run.life.add_child(_music)
	_music.global_position = middle_ + Vector3.UP * 1.5
	_music.play()
	_party = PARTY


## карнай (или сурнай поменьше) у рта музыканта, раструбом к гостям и вверх
func _hand_horn(at: Vector3, to: Vector3, size: float) -> void:
	var file := "res://assets/props/new/karnay.glb"
	if not ResourceLoader.exists(file):
		return
	var horn: Node3D = (load(file) as PackedScene).instantiate()
	run.life.add_child(horn)
	var look := (to - at).normalized()
	horn.global_transform = Transform3D(Basis.looking_at((look + Vector3.UP * 0.55).normalized()).scaled(Vector3.ONE * size), at + Vector3.UP * (1.45 + 0.35 * size) + look * (0.25 + 0.95 * size))
	_props.append(horn)


## true: натанцевались
func party(dt: float) -> bool:
	_party -= dt
	_dance -= dt
	var people := game.sys("people")
	if _dance <= 0.0 and people:
		_dance = 1.6
		for id: int in _guests:
			var n: Variant = people.get_npc(id)
			if n == null or people.moving(id) or n.seat >= 0:
				continue
			people.play(id, ["clap", "wave", "stretch", "clap"].pick_random())
			n.yaw = wrapf(n.yaw + randf_range(0.8, 2.2), -PI, PI)
	return _party <= 0.0


## 4 с по кругу: карнай тянет «ба-ка-банг», сурнай выводит мелодию, дойра бьёт
static func tune() -> AudioStreamWAV:
	const RATE := 11025
	const BEAT := 0.25
	const LOW := [110.0, 110.0, 0.0, 165.0, 110.0, 110.0, 165.0, 0.0, 110.0, 110.0, 0.0, 165.0, 220.0, 165.0, 110.0, 0.0]
	const HIGH := [587.0, 659.0, 698.0, 659.0, 587.0, 523.0, 587.0, 587.0, 698.0, 784.0, 880.0, 784.0, 698.0, 659.0, 587.0, 587.0]
	const DRUM := [1.0, 0.0, 0.6, 0.6, 1.0, 0.0, 0.8, 0.0, 1.0, 0.0, 0.6, 0.6, 1.0, 0.8, 0.8, 0.0]
	var per := int(RATE * BEAT)
	var data := PackedByteArray()
	data.resize(per * LOW.size() * 2)
	var noise := RandomNumberGenerator.new()
	noise.seed = 7
	for b in LOW.size():
		for i in per:
			var t := float(i) / RATE
			var soft := minf(1.0, minf(i, per - i) / 200.0)
			var v := 0.0
			if LOW[b] > 0.0:
				v += (fposmod(t * LOW[b], 1.0) - 0.5) * 0.5 * soft
			var trill: float = t * HIGH[b] + sin(t * 40.0) * 0.12
			v += (0.5 - absf(fposmod(trill, 1.0) - 0.5) * 2.0) * 0.32 * soft
			if DRUM[b] > 0.0:
				v += (sin(TAU * 95.0 * t) * 0.6 + noise.randf_range(-0.35, 0.35)) * DRUM[b] * exp(-t * 22.0)
			data.encode_s16((b * per + i) * 2, int(clampf(v, -1.0, 1.0) * 15000.0))
	var out := AudioStreamWAV.new()
	out.format = AudioStreamWAV.FORMAT_16_BITS
	out.mix_rate = RATE
	out.data = data
	out.loop_mode = AudioStreamWAV.LOOP_FORWARD
	out.loop_end = per * LOW.size()
	return out


## машины и людей уберёт двигатель, здесь только своё
func stop() -> void:
	if is_instance_valid(_music):
		_music.queue_free()
	for p: Variant in _props:
		if is_instance_valid(p):
			p.queue_free()
	_props.clear()
	for car: Variant in cars:
		if is_instance_valid(car):
			car.control(0.0, 0.0, true) # иначе последний газ останется нажатым
			if car.crashed.is_connected(_on_crash):
				car.crashed.disconnect(_on_crash)

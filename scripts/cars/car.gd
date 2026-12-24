class_name Car
extends RigidBody3D
## Одна машина: тело Chassis + кабина, модель внутри, колёса и двери отдельными узлами.
## Начало тела: центр старого Chassis, вперёд -Z. Стоящая машина заморожена (как Anchored).

signal repaired
signal crashed(car: Car, other: Object, zone: String, dv: float)

const SCALE := 1.08 ## FleetConfig.Scale
const CLEARANCE := 1.4 ## studs: низ кузова над дорогой, бордюры его не достают
const OLD_KINDS := ["sedan", "van", "beach", "supercar", "monster", "truck", "city", "coupe", "police", "fire",
	"taxi", "hill_suv", "pickup", "tiny_car", "gentra"]
## новые машины (inbox/cars, tools/port/new_cars.py) -> старая, у которой берём всё, чего нет в паспорте
const BASE := {biznes_sedan = "sedan", elektro = "sedan", eski_sedan = "sedan", furgoncha = "van",
	kichik_xetchbek = "tiny_car", krossover = "hill_suv", kupe_krossover = "hill_suv", miniven = "van",
	oila_jipi = "hill_suv", oila_sedani = "sedan", quticha = "tiny_car", sport_sedan = "coupe",
	universal = "sedan", xetchbek = "sedan", yumaloq_sedan = "sedan"}
const KINDS := OLD_KINDS + ["biznes_sedan", "elektro", "eski_sedan", "furgoncha", "kichik_xetchbek", "krossover",
	"kupe_krossover", "miniven", "oila_jipi", "oila_sedani", "quticha", "sport_sedan", "universal", "xetchbek",
	"yumaloq_sedan"]
## масса относительно Gentra (Handling.luau)
const MASS := {gentra = 1.0, sedan = 1.0, city = 0.8, van = 1.3, beach = 1.0, coupe = 0.95, supercar = 1.0,
	police = 1.1, monster = 2.2, truck = 3.5, fire = 4.0, taxi = 1.05, hill_suv = 1.45, pickup = 1.4, tiny_car = 0.6,
	biznes_sedan = 1.2, elektro = 1.4, eski_sedan = 0.9, furgoncha = 1.25, kichik_xetchbek = 0.85, krossover = 1.2,
	kupe_krossover = 1.3, miniven = 1.35, oila_jipi = 1.7, oila_sedani = 1.0, quticha = 0.7, sport_sedan = 1.15,
	universal = 1.1, xetchbek = 0.95, yumaloq_sedan = 0.95}
const MASS_KG := 1200.0
## FleetInfo.luau: наклон руля, камера, угол двери
const INFO := {
	gentra = {column = 22.0, cam = 6.2, angle = 62.0},
	sedan = {column = 22.0, cam = 6.2, angle = 62.0}, van = {column = 22.0, cam = 7.2, angle = 62.0},
	beach = {column = 24.0, cam = 6.2, angle = 62.0, drift = true, roof = true, hip = 0.45},
	supercar = {column = 20.0, cam = 6.2, angle = 66.0, drift = true, boost = true, hip = 0.5},
	monster = {column = 28.0, cam = 9.0, angle = 55.0, drift = true, boost = true, hop = true},
	truck = {column = 48.0, cam = 12.0, angle = 62.0}, city = {column = 22.0, cam = 6.2, angle = 62.0},
	coupe = {column = 20.0, cam = 6.2, angle = 66.0, drift = true, hip = 0.5},
	police = {column = 22.0, cam = 6.8, angle = 62.0, drift = true}, fire = {column = 48.0, cam = 12.0, angle = 62.0},
	taxi = {column = 22.0, cam = 6.8, angle = 62.0}, hill_suv = {column = 22.0, cam = 6.8, angle = 62.0},
	pickup = {column = 24.0, cam = 7.0, angle = 62.0, drift = true}, tiny_car = {column = 18.0, cam = 5.4, angle = 62.0},
	biznes_sedan = {column = 22.0, cam = 6.6, angle = 62.0, title = "Бизнес-седан"},
	elektro = {column = 22.0, cam = 6.4, angle = 62.0, title = "Электромобиль"},
	eski_sedan = {column = 24.0, cam = 6.2, angle = 62.0, title = "Старый седан"},
	furgoncha = {column = 24.0, cam = 6.8, angle = 62.0, title = "Фургончик"},
	kichik_xetchbek = {column = 18.0, cam = 5.6, angle = 62.0, title = "Малый хэтчбек"},
	krossover = {column = 22.0, cam = 6.6, angle = 62.0, title = "Кроссовер"},
	kupe_krossover = {column = 22.0, cam = 6.6, angle = 62.0, title = "Купе-кроссовер"},
	miniven = {column = 24.0, cam = 7.0, angle = 62.0, title = "Минивэн"},
	oila_jipi = {column = 22.0, cam = 7.2, angle = 62.0, title = "Семейный джип"},
	oila_sedani = {column = 22.0, cam = 6.2, angle = 62.0, title = "Семейный седан"},
	quticha = {column = 18.0, cam = 5.4, angle = 62.0, title = "Коробочка"},
	sport_sedan = {column = 20.0, cam = 6.4, angle = 62.0, title = "Спорт-седан", drift = true},
	universal = {column = 22.0, cam = 6.4, angle = 62.0, title = "Универсал"},
	xetchbek = {column = 22.0, cam = 6.0, angle = 62.0, title = "Хэтчбек"},
	yumaloq_sedan = {column = 22.0, cam = 6.2, angle = 62.0, title = "Круглый седан"},
}

const BOOST_POWER := {supercar = 55.0, monster = 40.0} ## studs/с², FleetConfig
const BOOST_SECONDS := 3.0
const HOP_POWER := 52.0
const FLIP := {monster = 8.0, truck = 7.0, fire = 7.0, tiny_car = 3.5}
const CONTACTS := 8 ## сколько касаний кузова физика отдаёт за шаг
const TOUCH_KEEP := 12 ## шагов физики помним касания: по ним crash.gd ставит вмятину
const GAS_TIME := 0.18 ## с: газ от нуля до полного
const BRAKE_TIME := 0.12 ## с: тормоз до полного, и сброс педали
const STEER_TIME := 0.12 ## с: руль от середины до упора
const ANIM_DIST := 34.0 ## м: дальше колёса не считаем (AnimDist 120 studs)

static var _parts := {}

var kind := "sedan"
var driver := "" ## "" | "player" | номер жителя
var health := 100.0
var hits: Array = []
var speed: float: ## м/с вперёд
	get: return linear_velocity.dot(-global_basis.z) if is_inside_tree() else 0.0
var max_speed: float: ## м/с, без нитро
	get: return CarPhysics.config(kind).maxSpeed * U.STUD
var throttle := 0.0
var steer := 0.0
var gas_now := 0.0 ## педаль и руль на самом деле: плавно идут к throttle и steer
var steer_now := 0.0
var handbrake := false
var drift := false
var boosting := false
var boosting_wanted := false ## клавиша нитро
var boost := 1.0 ## запас нитро 0..1
var coast := 0.0 ## с: толкнули стоящую, катится без ручника
var bent := {} ## сторона двери -> перекос после удара
var bailed := false ## выпрыгнули на ходу: катится без ручника
var ignore: Array[RID] = [] ## кого не видят лучи колёс
var physics: CarPhysics
var touched: Array = [] ## касания кузова: [шаг физики, точка в осях машины (м), нормаль в мире, сила]
var _calm := 0
var _parked_for := 0.0
var height := 0.0 ## м: центр тела над дорогой
var half := Vector3.ZERO ## м: половины коробки кузова
var model: Node3D
var wheels := {} ## "FL" -> {pivot, base: Vector3 (м), radius (м)}
var seats: Array = [] ## {driver: bool, pos: Vector3 (м)}
var doors := {} ## "L" | "R" | "2L" ... -> {pivot, at, size, amount, tween}
var steering: Node3D
var extras: CarExtras ## свет, звук, особенности
var _steering_basis := Basis()


static func parts(k: String) -> Dictionary:
	if _parts.is_empty():
		_parts = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/car_parts.json"))
	return _parts[k]


static func vec(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


## низ кузова не ниже CLEARANCE: режем ящик, а не поднимаем машину. center: высота центра, studs
static func clearance(center: float, box: float) -> float:
	return clampf(2.0 * (center - CLEARANCE), 0.6, box)


static func create(k: String, color: Variant = null) -> Car:
	var c := Car.new()
	c._build(k, color)
	return c


func _build(k: String, color: Variant) -> void:
	kind = k
	name = "Car_" + k
	var data := parts(k)
	mass = MASS[k] * MASS_KG
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3.ZERO
	freeze = true
	max_contacts_reported = CONTACTS
	var slip := PhysicsMaterial.new()
	slip.friction = 0.0
	slip.bounce = 0.0
	physics_material_override = slip

	var lows: Array = []
	for tag: String in data.wheels:
		var w: Dictionary = data.wheels[tag]
		lows.append(w.radius - w.pos[1])
		wheels[tag] = {base = vec(w.pos) * U.STUD, radius = float(w.radius) * U.STUD}
	lows.sort()
	var center: float = lows[lows.size() / 2]
	height = center * U.STUD
	var box := vec(data.chassis)
	half = box * 0.5 * U.STUD
	box.y = clearance(center, box.y)
	_add_box(box * U.STUD, Vector3.ZERO, "Chassis")
	for cab: Dictionary in data.cabin:
		_add_box(vec(cab.size) * U.STUD, vec(cab.pos) * U.STUD, "Cabin")
	for s: Dictionary in data.seats:
		seats.append({driver = s.driver, pos = vec(s.pos) * U.STUD})
	_add_model()
	extras = CarExtras.new()
	add_child(extras)
	inertia = Vector3(box.y * box.y + box.z * box.z, box.x * box.x + box.z * box.z, box.x * box.x + box.y * box.y) * U.STUD * U.STUD * mass / 12.0
	physics = CarPhysics.new(self)
	if color != null:
		paint(color)


func _add_box(size: Vector3, at: Vector3, label: String) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = at
	shape.name = label
	add_child(shape, true)


static func _xform(node: Node, root: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	while node != root:
		if node is Node3D:
			t = (node as Node3D).transform * t
		node = node.get_parent()
	return t


## Модель собирается один раз на вид: детали слиты в несколько сеток (меньше вызовов и памяти).
## Отдельными остаются колёса, двери, руль и то, что двигается (крышки, крыша, маяки).
static var _built := {}
static var _shared := {}

const MOVING := ["Trunk", "Hatch", "Hood", "Shutter", "Top", "Pop", "Wing", "Axle", "Flame", "Bar", "Ladder", "Sign", "Sig", "Tailgate"]
const KEEP := ["Paint", "Glass", "Headlight", "Taillight", "Neon", "Screen"] ## свои материалы: их меняют


static func _material(key: String, source: BaseMaterial3D) -> BaseMaterial3D:
	var colour := source.albedo_color if source else Color.WHITE
	var id := key if key == "solid" else "%s %s" % [key, colour.to_html()]
	if not _shared.has(id):
		var m: BaseMaterial3D = source.duplicate() if source and key != "solid" else StandardMaterial3D.new()
		m.resource_name = key
		if key == "solid":
			m.vertex_color_use_as_albedo = true
			m.vertex_color_is_srgb = true
			m.roughness = 0.7
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_shared[id] = m
	return _shared[id]


static func _merge(list: Array, origin: Vector3) -> ArrayMesh:
	var by := {} # ключ -> {material, v, n, c, i}
	for item: Array in list: # [mesh, surface, transform, key, material]
		var arrays: Array = (item[0] as Mesh).surface_get_arrays(item[1])
		var t: Transform3D = item[2]
		var turn := t.basis.orthonormalized()
		var g: Dictionary = by.get_or_add(item[3], {material = item[4], v = PackedVector3Array(),
			n = PackedVector3Array(), c = PackedColorArray(), i = PackedInt32Array()})
		var from: int = g.v.size()
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var colour: Color = (item[4] as BaseMaterial3D).albedo_color if item[3] != "solid" else item[5]
		for k in verts.size():
			g.v.append(t * verts[k] - origin)
			g.n.append(turn * normals[k])
			g.c.append(colour if item[3] == "solid" else Color.WHITE)
		var index: Variant = arrays[Mesh.ARRAY_INDEX]
		if index == null or (index as PackedInt32Array).is_empty():
			for k in verts.size():
				g.i.append(from + k)
		else:
			for k: int in index:
				g.i.append(from + k)
	var mesh := ArrayMesh.new()
	for key: String in by:
		var g: Dictionary = by[key]
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = g.v
		a[Mesh.ARRAY_NORMAL] = g.n
		a[Mesh.ARRAY_COLOR] = g.c
		a[Mesh.ARRAY_INDEX] = g.i
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		mesh.surface_set_material(mesh.get_surface_count() - 1, g.material)
		mesh.surface_set_name(mesh.get_surface_count() - 1, key)
	return mesh


## всё в осях тела машины
static func _read_model(k: String, want: Dictionary) -> Dictionary:
	var path := "res://assets/cars/%s.%s" % [k, "fbx" if k == "gentra" else "glb"]
	var scene: Node3D = (load(path) as PackedScene).instantiate()
	var wheel_re := RegEx.create_from_string("(?:Tyre|Rim|^Wheel)_([FRM][LR])$")
	var door_re := RegEx.create_from_string("Door(2L|2R|FL|FR|RL|RR|L|R)?_")
	var meshes := scene.find_children("*", "MeshInstance3D", true, false)

	var wheel_at := {} # тег -> центр в единицах модели
	for mi: MeshInstance3D in meshes:
		var m := wheel_re.search(mi.name)
		if m and want.has(m.get_string(1)) and not "Rim" in mi.name:
			wheel_at[m.get_string(1)] = _xform(mi, scene) * mi.get_aabb().get_center()
	# масштаб и место модели берём по колёсам: совпасть должны все 15 машин
	var front: Vector3 = wheel_at.FL
	var rear: Vector3 = wheel_at.RL
	var turn := Basis(Vector3.UP, PI) if front.z > rear.z else Basis()
	var scale: float = absf(want.RL.z - want.FL.z) / Vector2(rear.x - front.x, rear.z - front.z).length()
	var mine := Vector3.ZERO
	var theirs := Vector3.ZERO
	for tag: String in ["FL", "FR", "RL", "RR"]:
		mine += want[tag] / 4.0
		theirs += wheel_at[tag] / 4.0
	var place := Transform3D(turn.scaled(Vector3.ONE * scale), mine - turn * theirs * scale)

	var colours: Dictionary = parts(k).get("colours", {})
	var groups := {} # имя группы -> [[mesh, surface, transform, key, material, colour]]
	for mi: MeshInstance3D in meshes:
		var t := place * _xform(mi, scene)
		var group := "Body"
		var m := wheel_re.search(mi.name)
		if m and want.has(m.get_string(1)):
			group = "Wheel" + m.get_string(1)
		elif door_re.search(mi.name):
			var side := door_re.search(mi.name).get_string(1)
			side = {"": "L", "FL": "L", "FR": "R", "RL": "2L", "RR": "2R"}.get(side, side)
			group = "Door" + side
		elif "Steering" in mi.name:
			group = "Steering"
		else:
			for word: String in MOVING:
				var head := mi.name.get_slice("_", 0)
				if head.ends_with(word) or head.ends_with(word + "L") or head.ends_with(word + "R") \
						or head.ends_with(word + "Red") or head.ends_with(word + "Blue") or head.ends_with(word + "Top"):
					group = head
					break
		for i in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(i) as BaseMaterial3D
			var name_ := mat.resource_name if mat else ""
			if colours.has(String(mi.name)): # у gentra.fbx своих материалов нет
				var c: Array = colours[String(mi.name)]
				mat = StandardMaterial3D.new()
				mat.albedo_color = Color8(c[0], c[1], c[2], roundi(255 * (1.0 - c[3])))
				if c[3] > 0:
					mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				name_ = "Glass" if c[3] > 0 else ("Paint" if mi.name in [&"Body", &"Door_Body"] else "")
			var key := name_ if name_ in KEEP else "solid"
			groups.get_or_add(group, []).append([mi.mesh, i, t, key, _material(key, mat),
				mat.albedo_color if mat else Color.GRAY])

	var out := {groups = {}}
	for group: String in groups:
		var box := AABB()
		var first := true
		for item: Array in groups[group]:
			var b: AABB = (item[2] as Transform3D) * (item[0] as Mesh).get_aabb()
			box = b if first else box.merge(b)
			first = false
		var origin := Vector3.ZERO
		if group.begins_with("Wheel") or group == "Steering":
			origin = box.get_center()
		out.groups[group] = {mesh = _merge(groups[group], origin), origin = origin, box = box}
	scene.free()
	return out


func _add_model() -> void:
	var want := {}
	for tag: String in wheels:
		want[tag] = wheels[tag].base
	if not _built.has(kind):
		_built[kind] = _read_model(kind, want)
	model = Node3D.new()
	model.name = "Model"
	# колёса, руль, двери и крышки двигаются в кадре, а не в шаге физики: сглаживание двоило бы их.
	# Сама машина сглаживается, модель едет вместе с ней
	model.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(model)
	var groups: Dictionary = _built[kind].groups
	for group: String in groups:
		var g: Dictionary = groups[group]
		var mi := MeshInstance3D.new()
		mi.name = group
		mi.mesh = g.mesh
		mi.position = g.origin
		if group.begins_with("Wheel") and wheels.has(group.substr(5)):
			model.add_child(mi)
			wheels[group.substr(5)].pivot = mi
			wheels[group.substr(5)].base = g.origin
		elif group.begins_with("Door"):
			model.add_child(mi)
			var box: AABB = g.box
			doors[group.substr(4)] = {pivot = mi, at = box.get_center(), size = box.size, amount = 0.0, tween = null}
		else:
			model.add_child(mi)
			if group == "Steering":
				steering = mi
				_steering_basis = mi.basis


## перекрасить кузов (копия материала Paint, чужие машины не меняются)
func paint(color: Color) -> void:
	var copies := {}
	for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var m := mi.get_active_material(i) as BaseMaterial3D
			if m and m.resource_name == "Paint":
				if not copies.has(m):
					copies[m] = m.duplicate()
					copies[m].albedo_color = color
				mi.set_surface_override_material(i, copies[m])


func control(t: float, s: float, hand: bool) -> void:
	throttle = clampf(t, -1.0, 1.0)
	steer = clampf(s, -1.0, 1.0)
	handbrake = hand


## педаль: через ноль сразу, дальше за GAS_TIME или BRAKE_TIME
static func pedal(now: float, want: float, dt: float) -> float:
	if now * want < 0.0:
		now = 0.0
	return move_toward(now, want, dt / (GAS_TIME if want > now and want > 0.0 else BRAKE_TIME))


## разбудить стоящую машину (кто-то сел за руль или в неё врезались)
func wake() -> void:
	freeze = false
	can_sleep = false
	_calm = 0
	_parked_for = 0.0


## где кузов коснулся стены или столба. Пол не считаем
func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var now := Engine.get_physics_frames()
	while not touched.is_empty() and now - touched[0][0] > TOUCH_KEEP:
		touched.pop_front()
	var inv := state.transform.affine_inverse()
	for i in state.get_contact_count():
		var normal := state.get_contact_local_normal(i)
		if absf(normal.y) < 0.7:
			touched.append([now, inv * state.get_contact_local_position(i), normal, state.get_contact_impulse(i).length()])


func _physics_process(dt: float) -> void:
	if freeze:
		return
	var skip: Array[RID] = [get_rid()]
	skip.append_array(ignore)
	var driven := driver != ""
	gas_now = pedal(gas_now, throttle, dt) if driven else 0.0
	steer_now = move_toward(steer_now, steer if driven else 0.0, dt / STEER_TIME)
	var input := {throttle = gas_now, steer = steer_now, handbrake = handbrake, drift = drift, boost = 0.0, park = false}
	boosting = false
	if driven:
		_calm = 0
		_parked_for = 0.0
		bailed = false
		var info: Dictionary = INFO[kind]
		if info.get("boost", false):
			boosting = boosting_wanted and boost > 0.0 and throttle > 0.0
			if boosting:
				boost = maxf(0.0, boost - dt / BOOST_SECONDS)
				input.boost = BOOST_POWER[kind]
			else:
				boost = minf(1.0, boost + dt / 7.0)
		input.drift = drift and info.get("drift", false)
	else:
		# FleetService.park: ручник, пока не встанет; потом замирает
		coast = maxf(0.0, coast - dt)
		var hold := not bailed and coast <= 0.0
		input = {throttle = 0.0, steer = 0.0, handbrake = hold, park = hold}
		_calm = _calm + 1 if linear_velocity.length() < U.STUD else 0
		_parked_for += dt
		if (_calm > 15 or _parked_for > 8.0) and physics.grounded() > 0:
			freeze = true
			linear_velocity = Vector3.ZERO
			angular_velocity = Vector3.ZERO
			return
	physics.step(input, dt, skip)


func _process(dt: float) -> void:
	if freeze:
		return
	var cam := get_viewport().get_camera_3d()
	if cam and driver != "player" and cam.global_position.distance_to(global_position) > ANIM_DIST:
		return
	physics.animate(steer_now if driver != "" else 0.0, dt)


## R: поставить на колёса
func flip() -> bool:
	if global_basis.y.y > 0.5:
		return false
	var look := -global_basis.z
	look.y = 0.0
	if look.length() < 0.1:
		look = Vector3.FORWARD
	var rise: float = FLIP.get(kind, 4.0)
	var at := global_position + Vector3.UP * rise * U.STUD
	global_transform = Transform3D(Basis.looking_at(look.normalized()), at)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	reset_physics_interpolation()
	return true


## на сколько открыта дверь: 0..1. Числа и петли из FleetService.moveDoor
func door_transform(side: String, amount: float) -> Transform3D:
	var d: Dictionary = doors[side]
	var x := -1.0 if side.ends_with("L") else 1.0
	var at: Vector3 = d.at
	var k := U.STUD * SCALE
	var angle: float = deg_to_rad(INFO[kind].angle) * amount
	if kind == "van" and side.begins_with("2"): # сдвижная: сначала наружу, потом назад
		return Transform3D(Basis(), Vector3(x * 0.35 * k * minf(1.0, amount * 3.0), 0, 3.0 * k * amount)) * bent.get(side, Transform3D())
	var hinge := Vector3(at.x + x * d.size.x * 0.3, at.y, at.z - d.size.z / 2.0)
	var rot := Basis(Vector3.UP, x * angle)
	if kind == "beach":
		hinge = Vector3(x * 3.2, 0, -2.5) * k
	elif kind == "supercar": # двери-ножницы вверх
		hinge = Vector3(x * 2.95, 0.3, -2.0) * k
		rot = Basis(Vector3.BACK, -x * deg_to_rad(12) * amount) * Basis(Vector3.RIGHT, -angle)
	return Transform3D(Basis(), hinge) * Transform3D(rot, Vector3.ZERO) * Transform3D(Basis(), -hinge) * bent.get(side, Transform3D())


func door(side: String, open: bool) -> void:
	if extras and is_inside_tree() and doors.has(side):
		extras.thud()
	if not doors.has(side):
		return
	var d: Dictionary = doors[side]
	if d.tween:
		d.tween.kill()
	d.tween = create_tween()
	d.tween.tween_method(func(a: float) -> void:
		d.amount = a
		d.pivot.transform = door_transform(side, a), d.amount, 1.0 if open else 0.0, 0.3
		).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)


## колесо: высота от исходного места (м), поворот и вращение (рад), развал
func set_wheel(tag: String, lift: float, yaw: float, spin: float, camber := 0.0) -> void:
	var w: Dictionary = wheels[tag]
	if not w.has("pivot"):
		return
	w.pivot.position = w.base + Vector3(0, lift, 0)
	w.pivot.basis = Basis(Vector3.UP, -yaw) * Basis(Vector3.BACK, camber) * Basis(Vector3.RIGHT, spin)


## руль в салоне крутится вчетверо сильнее колёс
func set_steering(angle: float) -> void:
	if not steering:
		return
	var column := deg_to_rad(INFO[kind].column)
	# ось колонки в осях машины, переводим в оси родителя руля
	var axis := Vector3(0, -sin(column), -cos(column))
	steering.basis = Basis(axis.normalized(), angle * 4.0) * _steering_basis


func repair() -> void:
	health = 100.0
	hits.clear()
	repaired.emit()


## развал изменился, а машина стоит: переставить колёса
func set_wheels_dirty() -> void:
	for tag: String in wheels:
		set_wheel(tag, wheels[tag].pivot.position.y - wheels[tag].base.y, wheels[tag].get("yaw", 0.0), wheels[tag].get("spin", 0.0), wheels[tag].get("camber", 0.0))


## место на полу салона, в мире
func seat_position(i: int) -> Vector3:
	return to_global(seats[i].pos)


func driver_seat() -> int:
	for i in seats.size():
		if seats[i].driver:
			return i
	return 0

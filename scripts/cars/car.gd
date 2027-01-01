class_name Car
extends RigidBody3D
## Одна машина: тело Chassis + кабина, модель внутри, колёса и двери отдельными узлами.
## Начало тела: центр старого Chassis, вперёд -Z. Стоящая машина заморожена (как Anchored).
## Скорость, место и здоровье настоящей машины меняет только этот файл (и car_physics.gd, её часть).
## Остальные просят: hit, place, launch, halt, assist, toss, slide, hurt, repair.

signal crashed(car: Car, other: Object, zone: String, dv: float)
signal health_changed(car: Car, health: float)

const SCALE := 1.08 ## FleetConfig.Scale
## рост машин 1 к 1 с настоящими (план 17). 1 = как в старой игре, она была на 5-20 % крупнее жизни.
## Подобрано по длине и ширине похожей машины: sedan = Cobalt 4,48 x 1,74 м, taxi = Gentra, krossover = Tracker 4,27 x 1,79
const SIZE := {gentra = 1.0, sedan = 0.92, taxi = 0.87, city = 0.85, tiny_car = 0.88, van = 0.91, beach = 0.85, coupe = 0.92,
	supercar = 0.87, police = 0.87, monster = 0.9, truck = 0.89, fire = 0.87, hill_suv = 0.9, pickup = 0.9,
	biznes_sedan = 0.88, elektro = 0.9, eski_sedan = 0.89, furgoncha = 0.83, kichik_xetchbek = 0.85, krossover = 0.88,
	kupe_krossover = 0.91, miniven = 0.91, oila_jipi = 0.94, oila_sedani = 0.89, quticha = 0.88, sport_sedan = 0.92,
	universal = 0.89, xetchbek = 0.91, yumaloq_sedan = 0.91}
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
	gentra = {column = 22.0, cam = 6.2, angle = 62.0, drift = true},
	sedan = {column = 22.0, cam = 6.2, angle = 62.0, drift = true}, van = {column = 22.0, cam = 7.2, angle = 62.0, drift = true},
	beach = {column = 24.0, cam = 6.2, angle = 62.0, drift = true, roof = true, hip = 0.45},
	supercar = {column = 20.0, cam = 6.2, angle = 66.0, drift = true, boost = true, hip = 0.5},
	monster = {column = 28.0, cam = 9.0, angle = 55.0, drift = true, boost = true, hop = true},
	truck = {column = 48.0, cam = 12.0, angle = 62.0}, city = {column = 22.0, cam = 6.2, angle = 62.0, drift = true},
	coupe = {column = 20.0, cam = 6.2, angle = 66.0, drift = true, hip = 0.5},
	police = {column = 22.0, cam = 6.8, angle = 62.0, drift = true}, fire = {column = 48.0, cam = 12.0, angle = 62.0},
	taxi = {column = 22.0, cam = 6.8, angle = 62.0, drift = true}, hill_suv = {column = 22.0, cam = 6.8, angle = 62.0, drift = true},
	pickup = {column = 24.0, cam = 7.0, angle = 62.0, drift = true}, tiny_car = {column = 18.0, cam = 5.4, angle = 62.0, drift = true},
	biznes_sedan = {column = 22.0, cam = 6.6, angle = 62.0, title = "Бизнес-седан", drift = true},
	elektro = {column = 22.0, cam = 6.4, angle = 62.0, title = "Электромобиль", drift = true},
	eski_sedan = {column = 24.0, cam = 6.2, angle = 62.0, title = "Старый седан", drift = true},
	furgoncha = {column = 24.0, cam = 6.8, angle = 62.0, title = "Фургончик", drift = true},
	kichik_xetchbek = {column = 18.0, cam = 5.6, angle = 62.0, title = "Малый хэтчбек", drift = true},
	krossover = {column = 22.0, cam = 6.6, angle = 62.0, title = "Кроссовер", drift = true},
	kupe_krossover = {column = 22.0, cam = 6.6, angle = 62.0, title = "Купе-кроссовер", drift = true},
	miniven = {column = 24.0, cam = 7.0, angle = 62.0, title = "Минивэн", drift = true},
	oila_jipi = {column = 22.0, cam = 7.2, angle = 62.0, title = "Семейный джип", drift = true},
	oila_sedani = {column = 22.0, cam = 6.2, angle = 62.0, title = "Семейный седан", drift = true},
	quticha = {column = 18.0, cam = 5.4, angle = 62.0, title = "Коробочка", drift = true},
	sport_sedan = {column = 20.0, cam = 6.4, angle = 62.0, title = "Спорт-седан", drift = true},
	universal = {column = 22.0, cam = 6.4, angle = 62.0, title = "Универсал", drift = true},
	xetchbek = {column = 22.0, cam = 6.0, angle = 62.0, title = "Хэтчбек", drift = true},
	yumaloq_sedan = {column = 22.0, cam = 6.2, angle = 62.0, title = "Круглый седан", drift = true},
}

const BOOST_POWER := {supercar = 55.0, monster = 40.0} ## studs/с², FleetConfig
const BOOST_SECONDS := 3.0
const HOP_POWER := 52.0
const FLIP := {monster = 8.0, truck = 7.0, fire = 7.0, tiny_car = 3.5}
const CONTACTS := 8 ## сколько касаний кузова физика отдаёт за шаг
const TOUCH_KEEP := 12 ## шагов физики помним касания: по ним crash.gd узнаёт, куда пришёлся удар
const GAS_TIME := 0.18 ## с: газ от нуля до полного
const BRAKE_TIME := 0.12 ## с: тормоз до полного, и сброс педали
const STEER_TIME := 0.12 ## с: руль от середины до упора
const STEER_PLAYER := 0.07 ## с: то же у игрока
# ===== удар: что можно крутить =====
const SPIN := 1.6 ## рад/с: быстрее после удара машину не крутит
const TILT := 0.5 ## рад/с: сильнее после удара не кренит и не опрокидывает (нос при этом ходит меньше 10 см)
const HOP := 1.5 ## м/с: быстрее после удара от дороги не отрывается
const DROP := 0.8 ## м/с: быстрее после удара к дороге не прижимается
const SINK := 0.06 ## м: просела на столько: дальше вниз не идёт совсем
const STEADY := 0.7 ## с: столько после удара держим эти пределы
const CALM := 0.8 ## с: за сколько возвращается сцепление
const CALM_FROM := 30.0 ## км/ч: удар слабее сцепления не отнимает
const CALM_FULL := 80.0 ## км/ч: от такого удара пропадает доля CALM_MOST
const CALM_MOST := 0.45
const SCRAPE := 0.3 ## трение о стену: вдоль неё теряешь скорость. Больше 0.6 машина прилипает
const COAST := 1.5 ## с: толкнутая стоящая катится, потом ручник
const TURN_FORCE := 7.0 ## рад/с²: как быстро assist доводит поворот
# ===== здоровье =====
const WHITE_FROM := 50.0 ## здоровье не выше: белый дым
const BLACK_FROM := 25.0 ## не выше: чёрный дым и слабый мотор
const WEAK := 0.7 ## доля разгона при чёрном дыме
const LIMP := 0.45 ## доля разгона у разбитой, если за рулём игрок: доехать до ремонта
const LIMP_LEAST := 45.0 ## км/ч: столько разбитая едет всегда
const LIMP_SHARE := 0.4 ## доля наибольшей скорости у разбитой: суперкар 82 км/ч, купе 70, такси 56, грузовик 45
const WEAK_SPEED := 0.75 ## доля наибольшей скорости при чёрном дыме
# ====================================
const DRIFT_SMOKE := deg_to_rad(12.0) ## занос на такой угол и больше: дым из-под задних колёс
const ANIM_DIST := 34.0 ## м: дальше колёса не считаем (AnimDist 120 studs)

static var _parts := {}

var kind := "sedan"
var driver := "" ## "" | "player" | номер жителя
var tint: Variant = null ## цвет кузова, которым перекрашена; null: заводской
static var _paints := {} ## [материал модели, цвет] -> перекрашенный
const WATER_DEEP := 0.75 ## м: на столько машина уходит в воду
const WATER_STALL := 4.0 ## с
var sunk := 0.0 ## м: насколько кузов ниже из-за воды
var stalled := false ## мотор залило
var _wet := 0.0
var health := 100.0 ## 0..100, меняют только hurt и repair
var least_health := 0.0 ## ниже hurt не опускает (такси с пассажиром)
var toughness := 1.0 ## во сколько раз крепче обычной: на столько делится урон
var only_player := false ## машина сюжета: вредят ей только удары машины игрока
var ram := 0.0 ## км/ч: столько прибавляется к удару по машине сюжета (в погоне едут рядом, и таран сам по себе слабый)
var moved := false ## скорость или место сменили нарочно: crash.gd не примет рывок за удар о стену
var _steady := 0.0 ## с: ещё держим пределы SPIN, TILT, HOP
var _tyre_smoke: Array = [] ## дым задних колёс, делается при первом заносе
var _asked_smoke := 0 ## дым по сюжету: 0 нет, 1 белый, 2 чёрный
var speed: float: ## м/с вперёд
	get: return linear_velocity.dot(-global_basis.z) if is_inside_tree() else 0.0
var max_speed: float: ## м/с, без нитро
	get: return (physics.cfg if physics else CarPhysics.config(kind)).maxSpeed * U.STUD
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
		for name_: String in _parts:
			_resize(_parts[name_], SIZE.get(name_, 1.0))
	return _parts[k]


## все размеры вида сразу: модель берёт масштаб по колёсам, поэтому кузов, салон и столкновения меняются вместе
static func _resize(p: Dictionary, k: float) -> void:
	var lists: Array = [p.chassis]
	if p.has("eye"):
		lists.append(p.eye)
	for c: Dictionary in p.cabin:
		lists.append_array([c.size, c.pos])
	for s: Dictionary in p.seats:
		lists.append(s.pos)
	for tag: String in p.wheels:
		lists.append(p.wheels[tag].pos)
		p.wheels[tag].radius *= k
	for l: Array in lists:
		for i in l.size():
			l[i] *= k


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
	collision_layer = Layers.CARS
	collision_mask = Layers.CAR_MASK
	freeze = true
	max_contacts_reported = CONTACTS
	var slip := PhysicsMaterial.new()
	slip.friction = 0.0 # о стену трётся SCRAPE, о дорогу и край трамплина днище скользит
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
		elif key == "Paint": # краска: мягкий блик от солнца и неба
			m.roughness = 0.36
			m.metallic = 0.08
			m.metallic_specular = 0.6
			if Game.quality != "phone": # лак поверх краски
				m.clearcoat_enabled = true
				m.clearcoat = 0.45
				m.clearcoat_roughness = 0.22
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


## улучшение своей машины: "engine" | "brakes" | "tyres", ступень 0..3
func set_upgrade(upgrade: String, level: int) -> void:
	physics.set_upgrade(upgrade, level)


## гудок: номер в CarExtras.HORNS, 0 заводской
func set_horn(n: int) -> void:
	extras.horn_kind = clampi(n, 0, CarExtras.HORNS.size() - 1)


## перекрасить кузов (свой материал Paint на каждый цвет, общий для всех машин); null: вернуть заводской
func paint(color: Variant) -> void:
	tint = color
	for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i) as BaseMaterial3D
			if m == null or m.resource_name != "Paint":
				continue
			var own: BaseMaterial3D = null
			if color != null:
				var key := [m, color]
				if not _paints.has(key):
					_paints[key] = m.duplicate()
					_paints[key].albedo_color = color
				own = _paints[key]
			mi.set_surface_override_material(i, own)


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


# ===== движение: просят другие, меняет машина =====

## удар: change на сколько изменилась скорость (м/с), at куда пришёлся (точка мира).
## turn: 1 удар в лоб крутит полностью, 0 вдоль борта не крутит
func hit(change: Vector3, at: Vector3, turn := 1.0) -> void:
	if freeze:
		wake()
	if driver == "":
		coast = maxf(coast, COAST)
	var arm := at - global_position
	var inertia_y := (pow(2.0 * half.x, 2) + pow(2.0 * half.z, 2)) / 12.0
	var spin := angular_velocity.y + turn * (arm.z * change.x - arm.x * change.z) / inertia_y
	linear_velocity += change
	angular_velocity.y = clampf(spin, -SPIN, SPIN)
	moved = true
	settle(change.length())


## после удара силой dv (м/с): сцепление ненадолго слабеет, вращение и прыжок ограничены
func settle(dv: float) -> void:
	physics.calm(CALM, CALM_MOST * clampf(inverse_lerp(CALM_FROM, CALM_FULL, dv * 3.6), 0.0, 1.0))
	_steady = STEADY


func _keep_steady(dt: float) -> void:
	if _steady <= 0.0:
		return
	_steady -= dt
	var w := angular_velocity
	angular_velocity = Vector3(clampf(w.x, -TILT, TILT), clampf(w.y, -SPIN, SPIN), clampf(w.z, -TILT, TILT))
	if physics.grounded() < 2: # улетела с бордюра или моста: падать не мешаем
		linear_velocity.y = minf(linear_velocity.y, HOP)
		return
	# по нормали дороги, а не по вертикали: иначе на спуске машина висела бы в воздухе
	var road := physics.road_normal()
	var rise := linear_velocity.dot(road)
	linear_velocity += road * (clampf(rise, 0.0 if physics.sunk() > SINK else -DROP, HOP) - rise)


## поставить на место xform (начало: центр кузова, height над дорогой). Скорости нет. Замороженная так и стоит
func place(xform: Transform3D) -> void:
	global_transform = xform
	_still()
	physics.forget()
	if is_inside_tree():
		reset_physics_interpolation()


func _still() -> void:
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	gas_now = 0.0
	steer_now = 0.0
	coast = 0.0
	_steady = 0.0
	touched.clear()
	moved = true


## сразу едет вперёд с этой скоростью
func launch(kmh: float) -> void:
	wake()
	linear_velocity = -global_basis.z * kmh / 3.6
	angular_velocity = Vector3.ZERO
	moved = true


## встать на месте как вкопанная. Оживает от wake, launch или удара
func halt() -> void:
	_still()
	_smoke_tyres(false)
	freeze = true


## помощь водителю, звать каждый шаг физики: push ускорение (м/с²), yaw_rate куда довести поворот (рад/с, 0: не трогать)
func assist(push: Vector3, yaw_rate: float) -> void:
	if freeze:
		return
	var dt := get_physics_process_delta_time()
	linear_velocity += push * dt
	if yaw_rate != 0.0:
		angular_velocity.y = move_toward(angular_velocity.y, yaw_rate, TURN_FORCE * dt)


## подбросить без пределов удара: прыжок монстра, переворот в сюжете. change м/с, turn рад/с
func toss(change: Vector3, turn: Vector3) -> void:
	wake()
	linear_velocity += change
	angular_velocity = turn
	physics.tossed = true
	_steady = 0.0
	moved = true


## копия потока: каждый кадр едет за traffic.gd. Она заморожена, скорость нужна звуку и чужим расчётам
func follow(xform: Transform3D, vel: Vector3) -> void:
	global_transform = xform
	linear_velocity = vel


## подвинуть чуть-чуть до касания, скорость та же
func slide(by: Vector3) -> void:
	global_position += by


# ===== здоровье =====

func hurt(amount: float) -> void:
	if amount <= 0.0 or health <= 0.0:
		return
	_set_health(maxf(health - amount / maxf(toughness, 0.01), minf(health, least_health)))


func _set_health(value: float) -> void:
	value = clampf(value, 0.0, 100.0)
	var changed := value != health
	health = value
	physics.power(engine())
	_show_smoke()
	if changed:
		health_changed.emit(self, health)


## доля разгона. Разбитая под игроком ползёт, у остальных (враги погони, поток) мотор глохнет.
## Здоровье остаётся 0: миссия и такси по-прежнему считают её разбитой
func engine() -> float:
	if stalled:
		return 0.0
	if health <= 0.0:
		return LIMP if driver == "player" else 0.0
	return WEAK if health <= BLACK_FROM else 1.0


## быстрее этого побитая машина под игроком не едет, м/с; целая: INF
func top_by_health() -> float:
	if health <= 0.0:
		return limp_speed(kind) / 3.6
	return max_speed * WEAK_SPEED if health <= BLACK_FROM else INF


## предел разбитой машины, км/ч (в TABLE числа в studs/с, это почти те же км/ч)
static func limp_speed(k: String) -> float:
	return maxf(LIMP_LEAST, LIMP_SHARE * CarPhysics.TABLE[k][0])


## дым по здоровью: 0 нет, 1 белый, 2 чёрный
static func smoke_level(value: float) -> int:
	return 2 if value <= BLACK_FROM else (1 if value <= WHITE_FROM else 0)


## дым по сюжету у целой машины: 0 убрать, 1 белый, 2 чёрный. Дым всё равно один
func ask_smoke(level: int) -> void:
	_asked_smoke = level
	_show_smoke()


func _show_smoke() -> void:
	extras.set_smoke(maxi(smoke_level(health), _asked_smoke))


## где кузов коснулся стены или столба. Пол не считаем
func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var now := Engine.get_physics_frames()
	while not touched.is_empty() and now - touched[0][0] > TOUCH_KEEP:
		touched.pop_front()
	var inv := state.transform.affine_inverse()
	var press := 0.0
	for i in state.get_contact_count():
		var normal := state.get_contact_local_normal(i)
		if absf(normal.y) < 0.7:
			var power := state.get_contact_impulse(i).length()
			touched.append([now, inv * state.get_contact_local_position(i), normal, power])
			if not state.get_contact_collider_object(i) is RigidBody3D: # удары машин считает crash.gd
				press += power
	if press > 0.0:
		# тормозит всю машину, а не угол: нос о стену не цепляется
		var flat := Vector3(state.linear_velocity.x, 0.0, state.linear_velocity.z)
		state.linear_velocity -= flat.normalized() * minf(flat.length(), SCRAPE * press / mass)


func _physics_process(dt: float) -> void:
	if freeze:
		return
	_keep_steady(dt)
	var skip: Array[RID] = [get_rid()]
	skip.append_array(ignore)
	var driven := driver != ""
	gas_now = pedal(gas_now, throttle, dt) if driven else 0.0
	steer_now = move_toward(steer_now, steer if driven else 0.0, dt / (STEER_PLAYER if driver == "player" else STEER_TIME))
	var input := {throttle = gas_now, steer = steer_now, handbrake = handbrake, drift = drift, boost = 0.0, park = false}
	boosting = false
	if driven:
		_calm = 0
		_parked_for = 0.0
		bailed = false
		var info: Dictionary = INFO[kind]
		if info.get("boost", false):
			boosting = boosting_wanted and boost > 0.0 and throttle > 0.0 and health > 0.0
			if boosting:
				boost = maxf(0.0, boost - dt / BOOST_SECONDS)
				input.boost = BOOST_POWER[kind]
			else:
				boost = minf(1.0, boost + dt / 7.0)
		input.drift = drift and info.get("drift", false)
		if health <= 0.0:
			physics.power(engine()) # за руль сели или вышли уже после поломки
		if driver == "player":
			if gas_now * speed > 0.0 and absf(speed) > top_by_health():
				input.throttle = 0.0
			input.foot = CarPhysics.FOOT_BRAKE
			input.easy = true
	else:
		# FleetService.park: ручник, пока не встанет; потом замирает
		coast = maxf(0.0, coast - dt)
		var hold := not bailed and coast <= 0.0
		input = {throttle = 0.0, steer = 0.0, handbrake = hold, park = hold}
		_calm = _calm + 1 if linear_velocity.length() < U.STUD else 0
		_parked_for += dt
		if (_calm > 15 or _parked_for > 8.0) and physics.grounded() > 0:
			halt()
			return
	physics.step(input, dt, skip)


func _process(dt: float) -> void:
	if freeze:
		return
	_smoke_tyres(driver == "player" and physics.drifting() and physics.grounded() >= 3 and absf(physics.slip_angle()) > DRIFT_SMOKE)
	var cam := get_viewport().get_camera_3d()
	if cam and driver != "player" and cam.global_position.distance_to(global_position) > ANIM_DIST:
		return
	physics.animate(steer_now if driver != "" else 0.0, dt)


func _smoke_tyres(on: bool) -> void:
	if on and _tyre_smoke.is_empty():
		for tag: String in ["RL", "RR"]:
			var w: Dictionary = wheels[tag]
			var p := CarExtras.puffs(Color(0.9, 0.9, 0.9, 0.3), 14, 0.9, 0.28, 1.2, false)
			p.position = w.base + Vector3(0, -w.radius * 0.7, w.radius)
			add_child(p)
			_tyre_smoke.append(p)
	for p: CPUParticles3D in _tyre_smoke:
		if p.emitting != on:
			p.emitting = on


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
	place(Transform3D(Basis.looking_at(look.normalized()), at))
	return true


## на сколько открыта дверь: 0..1. Числа и петли из FleetService.moveDoor
func door_transform(side: String, amount: float) -> Transform3D:
	var d: Dictionary = doors[side]
	var x := -1.0 if side.ends_with("L") else 1.0
	var at: Vector3 = d.at
	var k: float = U.STUD * SCALE * SIZE[kind]
	var angle: float = deg_to_rad(INFO[kind].angle) * amount
	if kind == "van" and side.begins_with("2"): # сдвижная: сначала наружу, потом назад
		return Transform3D(Basis(), Vector3(x * 0.35 * k * minf(1.0, amount * 3.0), 0, 3.0 * k * amount))
	var hinge := Vector3(at.x + x * d.size.x * 0.3, at.y, at.z - d.size.z / 2.0)
	var rot := Basis(Vector3.UP, x * angle)
	if kind == "beach":
		hinge = Vector3(x * 3.2, 0, -2.5) * k
	elif kind == "supercar": # двери-ножницы вверх
		hinge = Vector3(x * 2.95, 0.3, -2.0) * k
		rot = Basis(Vector3.BACK, -x * deg_to_rad(12) * amount) * Basis(Vector3.RIGHT, -angle)
	return Transform3D(Basis(), hinge) * Transform3D(rot, Vector3.ZERO) * Transform3D(Basis(), -hinge)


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


## колесо: высота от исходного места (м), поворот и вращение (рад)
func set_wheel(tag: String, lift: float, yaw: float, spin: float) -> void:
	var w: Dictionary = wheels[tag]
	if not w.has("pivot"):
		return
	w.pivot.position = w.base + Vector3(0, lift, 0)
	w.pivot.basis = Basis(Vector3.UP, -yaw) * Basis(Vector3.RIGHT, spin)


## руль в салоне крутится вчетверо сильнее колёс
func set_steering(angle: float) -> void:
	if not steering:
		return
	var column := deg_to_rad(INFO[kind].column)
	# ось колонки в осях машины, переводим в оси родителя руля
	var axis := Vector3(0, -sin(column), -cos(column))
	steering.basis = Basis(axis.normalized(), angle * 4.0) * _steering_basis


func repair() -> void:
	_set_health(100.0)


## место на полу салона, в мире
func seat_position(i: int) -> Vector3:
	return to_global(seats[i].pos) + Vector3.DOWN * sunk


## в воде: depth 0..1. Кузов уходит вниз; глубже колёс мотор глохнет на WATER_STALL с, потом ползёт, чтобы выбраться.
## true: только что заглох
func wade(depth: float, dt: float) -> bool:
	var want := depth * WATER_DEEP
	if want == 0.0 and sunk == 0.0:
		return false
	sunk = move_toward(sunk, want, dt * 0.6)
	model.position.y = -sunk
	var deep: bool = sunk > wheels.FL.radius * 1.2
	_wet = _wet + dt if deep else 0.0
	var was := stalled
	stalled = deep and fmod(_wet, WATER_STALL * 2.0) < WATER_STALL
	if stalled != was:
		physics.power(engine())
	return stalled and not was and _wet < WATER_STALL


func driver_seat() -> int:
	for i in seats.size():
		if seats[i].driver:
			return i
	return 0

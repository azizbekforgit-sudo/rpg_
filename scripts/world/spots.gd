extends MultiMeshInstance3D
## Мягкие тёмные пятна на земле под машинами и людьми: предмет стоит на асфальте, даже когда теней нет.
## Все пятна одной сеткой, один вызов отрисовки. Ставит world_look.gd.

const MOST := 96 ## пятен разом
const CARS := 80.0 ## м: дальше пятен нет
const PEOPLE := 40.0
const BARE := 0.75 ## сила пятна, когда теней от солнца нет
const WITH_SHADOW := 0.5 ## когда тени есть
const BODY := 0.8 ## м: радиус пятна у человека
const HIGH := 1.6 ## м: прыгнул выше, пятна уже нет

var look: WorldLook
var _floor := 0.0 ## высота земли под игроком


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF # места уже сглажены
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3.ONE * -20000.0, Vector3.ONE * 40000.0) # размер не пересчитываем каждый кадр
	var plane := PlaneMesh.new()
	plane.size = Vector2(2, 2)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = plane
	multimesh.instance_count = MOST
	multimesh.visible_instance_count = 0
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/spot.gdshader")
	mat.render_priority = -1 # под дымом и стёклами
	material_override = mat


## сила пятна по расстоянию: к краю тает
static func fade(d: float, far: float) -> float:
	return 1.0 - smoothstep(far * 0.7, far, d)


## пятно под машиной: место тела, его половина размера и высота начала над дорогой
static func under_car(at: Transform3D, half: Vector3, height: float) -> Transform3D:
	var b := at.basis.orthonormalized()
	return Transform3D(b * Basis.from_scale(Vector3(half.x * 1.5, 1.0, half.z * 1.25)), at.origin - b.y * (height - 0.03))


func _process(_dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or look.game == null:
		return
	var from := cam.global_position
	var power := WITH_SHADOW if look.sun.shadow_enabled else BARE
	var n := 0
	var player: Node = look.game.sys("player")
	if player and player.is_visible_in_tree() and not player.seated():
		var at: Vector3 = player.get_global_transform_interpolated().origin
		if player.is_on_floor():
			_floor = at.y
		var up := absf(at.y - _floor)
		if up < HIGH:
			n = _put(n, _round(Vector3(at.x, _floor, at.z)), 0.0, power * (1.0 - up / HIGH))
	var registry: Node = look.game.sys("registry")
	if registry:
		for e: Dictionary in registry.all():
			if n >= MOST:
				break
			if not is_instance_valid(e.car):
				continue
			var car: Car = e.car
			var d := from.distance_to(e.pos)
			if d > CARS or not car.is_visible_in_tree() or (not car.freeze and car.physics.grounded() == 0): # летит
				continue
			n = _put(n, under_car(car.get_global_transform_interpolated(), car.half, car.height), 0.45, power * 1.25 * fade(d, CARS))
	var people: Node = look.game.sys("people")
	if people and people.view:
		for npc: Variant in people.all():
			if n >= MOST:
				break
			var s: Variant = people.view.shown(npc.id)
			if s == null or npc.seat >= 0 or not s.root.visible:
				continue
			var d := from.distance_to(s.root.position)
			if d < PEOPLE:
				n = _put(n, _round(s.root.position), 0.0, power * fade(d, PEOPLE))
	multimesh.visible_instance_count = n


static func _round(at: Vector3) -> Transform3D:
	return Transform3D(Basis.from_scale(Vector3(BODY, 1.0, BODY)), at + Vector3.UP * 0.03)


func _put(n: int, at: Transform3D, middle: float, power: float) -> int:
	multimesh.set_instance_transform(n, at)
	multimesh.set_instance_custom_data(n, Color(middle, power, 0.0))
	return n + 1

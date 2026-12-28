extends Node3D
## Улица из ролика главы 1 поверх настоящей улицы города: панельные дома вплотную, козырьки, чёрные фонари,
## и портал библиотеки. Данные: assets/data/film_street.json (tools/plan4_street.py). Дорогу и карту не меняет.

const FLOOR := 2.9
const STEP := 2.7 ## м между окнами
const SHOW := 420.0
const WALL := [Color8(234, 206, 146), Color8(158, 104, 66), Color8(214, 220, 226)]
const PANEL := [Color8(222, 190, 128), Color8(142, 90, 56), Color8(196, 204, 213)]
const BALCONY := [Color8(214, 178, 112), Color8(196, 140, 92), Color8(62, 152, 168)]
const AWNING := [Color8(206, 52, 44), Color8(240, 180, 48), Color8(48, 140, 82)]
const GLASS := Color8(38, 50, 80)
const LIT := Color8(250, 208, 112, 128) ## прозрачность 0.5: метка «горит ночью» для film.gdshader
const FRAME := Color8(246, 243, 234)
const ROOF := Color8(128, 112, 98)
const BLACK := Color8(30, 31, 36)

var game: Game
var _todo: Array = [] ## дома, которые ещё не построены
var _mat := ShaderMaterial.new()
var _wait := 0.0
var _lamp_list: Array = [] ## [x, z, поворот]; их сбивает машина, как все фонари города
var _lamp_mm: MultiMesh
var _lamp_shapes: Array = []


class Draw:
	var st := SurfaceTool.new()

	func _init() -> void:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

	func quad(at: Vector3, right: Vector3, up: Vector3, color: Color) -> void:
		st.set_color(color)
		st.set_normal(up.cross(right).normalized() * -1.0)
		var a := at - right - up
		var b := at + right - up
		var c := at + right + up
		var d := at - right + up
		for p: Vector3 in [a, c, b, a, d, c]:
			st.add_vertex(p)

	## size: полный размер
	func box(at: Vector3, size: Vector3, color: Color, turn := Basis()) -> void:
		var h := size / 2.0
		for n: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.UP, Vector3.DOWN, Vector3.FORWARD, Vector3.BACK]:
			var up := Vector3.UP if absf(n.y) < 0.5 else Vector3.FORWARD
			var right := up.cross(n)
			quad(at + turn * (n * h), turn * (right * h), turn * (up * h), color)


func _ready() -> void:
	_mat.shader = preload("res://shaders/film.gdshader")
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/film_street.json"))
	if not data is Dictionary:
		return
	for h: Array in data.houses:
		var body := StaticBody3D.new()
		var tall: float = h[5] * FLOOR + 1.2
		body.position = Vector3(h[0], 0, h[1])
		body.rotation.y = h[2]
		_solid(body, Vector3(h[3], tall, h[4]), Vector3(0, tall / 2, 0))
		add_child(body)
		_todo.append({node = body, make = _house.bind(h)})
	_lamps(data.lamps)
	var places: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/story_places.json"))
	if places is Dictionary and places.has("portal"):
		var body := StaticBody3D.new()
		body.position = Vector3(places.portal.x, places.portal.y, places.portal.z) * U.STUD
		body.rotation.y = places.portal.yaw
		_solid(body, Vector3(PORTAL.x, PORTAL.y, PORTAL.z), Vector3(0, PORTAL.y / 2, 0))
		add_child(body)
		_todo.append({node = body, make = _portal})


## 0 днём, 1 ночью: окна и плафоны горят (night.gd)
func set_night(k: float) -> void:
	_mat.set_shader_parameter("night", k)


func _solid(body: StaticBody3D, size: Vector3, at: Vector3) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = at
	body.add_child(shape)


## сетка дома строится, когда игрок ближе SHOW: по одной за кадр
func _process(dt: float) -> void:
	if _todo.is_empty():
		return
	_wait -= dt
	if _wait > 0.0:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	for item: Dictionary in _todo:
		if cam.global_position.distance_to(item.node.global_position) < SHOW + 80.0:
			var draw := Draw.new()
			item.make.call(draw)
			var mi := MeshInstance3D.new()
			mi.mesh = draw.st.commit()
			mi.material_override = _mat
			mi.visibility_range_end = SHOW
			item.node.add_child(mi)
			_todo.erase(item)
			return
	_wait = 0.5


func _house(d: Draw, h: Array) -> void:
	var rnd := RandomNumberGenerator.new()
	rnd.seed = int(h[7]) + 1
	var w: float = h[3]
	var deep: float = h[4]
	var floors := int(h[5])
	var style := int(h[6])
	var tall := floors * FLOOR + 0.6
	d.box(Vector3(0, tall / 2, 0), Vector3(w, tall, deep), WALL[style])
	d.box(Vector3(0, tall + 0.15, 0), Vector3(w + 0.9, 0.3, deep + 0.9), ROOF)
	d.box(Vector3(0, 0.3, 0), Vector3(w + 0.1, 0.6, deep + 0.1), Color8(120, 112, 104))
	for f in range(1, floors): # швы панелей
		d.box(Vector3(0, f * FLOOR + 0.5, 0), Vector3(w + 0.06, 0.12, deep + 0.06), PANEL[style])
	for side in 4:
		var turn := Basis(Vector3.UP, side * PI / 2)
		var length := w if side % 2 == 0 else deep
		var out := (deep if side % 2 == 0 else w) / 2.0
		var n := int(length / STEP)
		for f in floors:
			for i in n:
				var x := (i - (n - 1) / 2.0) * length / n
				var y := f * FLOOR + 2.0
				if side == 0 and f == 0:
					continue
				var at := Vector3(x, y, -out - 0.04)
				d.quad(turn * at, turn * Vector3(-0.72, 0, 0), Vector3(0, 0.82, 0), FRAME)
				d.quad(turn * (at + Vector3(0, 0, -0.02)), turn * Vector3(-0.6, 0, 0), Vector3(0, 0.7, 0), LIT if rnd.randf() < 0.3 else GLASS)
				d.quad(turn * (at + Vector3(0, 0, -0.04)), turn * Vector3(-0.05, 0, 0), Vector3(0, 0.7, 0), FRAME)
				if side % 2 == 0 and (i % 3 == 1 or style == 2 and i % 2 == 0):
					d.box(turn * (at + Vector3(0, -1.15, -0.3)), (turn * Vector3(1.7, 0.7, 0.7)).abs(), BALCONY[style])
	# низ с улицы: витрины, подъезды и козырьки
	var x0 := -w / 2 + 1.2
	while x0 + 3.4 < w / 2:
		var wide := minf(rnd.randf_range(3.4, 5.6), w / 2 - 0.6 - x0)
		var c := x0 + wide / 2
		if rnd.randf() < 0.3:
			d.quad(Vector3(c, 1.5, -deep / 2 - 0.08), Vector3(-0.8, 0, 0), Vector3(0, 1.1, 0), Color8(96, 62, 40))
			d.box(Vector3(c, 2.8, -deep / 2 - 0.6), Vector3(2.4, 0.14, 1.2), ROOF)
		else:
			d.quad(Vector3(c, 1.6, -deep / 2 - 0.07), Vector3(-wide / 2 + 0.1, 0, 0), Vector3(0, 1.1, 0), FRAME)
			d.quad(Vector3(c, 1.6, -deep / 2 - 0.09), Vector3(-wide / 2 + 0.25, 0, 0), Vector3(0, 0.95, 0), GLASS if rnd.randf() < 0.5 else LIT)
			d.box(Vector3(c, 2.95, -deep / 2 - 0.65), Vector3(wide, 0.12, 1.45), AWNING[rnd.randi() % 3], Basis(Vector3.RIGHT, -0.32))
		x0 += wide + 0.5


func _lamps(list: Array) -> void:
	var d := Draw.new()
	d.box(Vector3(0, 0.3, 0), Vector3(0.34, 0.6, 0.34), BLACK)
	d.box(Vector3(0, 3.7, 0), Vector3(0.15, 7.4, 0.15), BLACK)
	d.box(Vector3(0, 7.35, -0.95), Vector3(0.1, 0.1, 2.0), BLACK)
	d.box(Vector3(0, 7.3, -1.9), Vector3(0.34, 0.12, 0.8), BLACK)
	d.box(Vector3(0, 7.22, -1.9), Vector3(0.26, 0.06, 0.66), Color8(255, 244, 206, 128))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = d.st.commit()
	mm.instance_count = list.size()
	var body := StaticBody3D.new()
	body.collision_layer = Layers.PROPS
	add_child(body)
	_lamp_list = list
	_lamp_mm = mm
	for i in list.size():
		var at := Vector3(list[i][0], 0.15, list[i][1])
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, list[i][2]), at)) # плечо смотрит на дорогу
		_solid(body, Vector3(0.3, 7.0, 0.3), at + Vector3(0, 3.5, 0))
		_lamp_shapes.append(body.get_child(-1))
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = _mat
	add_child(node)


## стоящие фонари рядом как записи props.gd (at в studs)
func records(at: Vector2, radius: float) -> Array:
	var out: Array = []
	for i in _lamp_shapes.size():
		var pos := Vector3(_lamp_list[i][0], 0.15, _lamp_list[i][1])
		var flat := Vector2(pos.x, pos.z) / U.STUD
		if not _lamp_shapes[i].disabled and at.distance_to(flat) <= radius:
			out.append({id = -1000000 - i,kind = "lamp_post", at = flat, y = pos.y, yaw = float(_lamp_list[i][2]), trunk = 0.0, source = "Film", key = i, pos = pos, fall = "fall", from = 14.0, kg = 110.0, half = Vector2(0.6, 0.6)})
	return out


## фонарь снят с места: его вид с началом в основании
func take(i: int) -> Node3D:
	_show_lamp(i, false)
	var node := MeshInstance3D.new()
	node.mesh = _lamp_mm.mesh
	node.material_override = _mat
	node.rotation.y = _lamp_list[i][2]
	return node


func give_back(i: int) -> void:
	_show_lamp(i, true)


func _show_lamp(i: int, on: bool) -> void:
	_lamp_shapes[i].set_deferred("disabled", not on)
	var turn := Basis(Vector3.UP, _lamp_list[i][2]) if on else Basis.from_scale(Vector3.ONE * 0.0001)
	_lamp_mm.set_instance_transform(i, Transform3D(turn, Vector3(_lamp_list[i][0], 0.15, _lamp_list[i][1])))


# ---------- библиотека ----------

const PORTAL := Vector3(15.0, 9.5, 5.0) ## ширина, высота, глубина; лицо в -Z
const MAJOLICA := Color8(24, 104, 158)
const TEAL := Color8(38, 150, 170)


func _flower(d: Draw, at: Vector3, r: float) -> void:
	for k in 4:
		var t := Basis(Vector3.BACK, k * PI / 4)
		d.quad(at, t * Vector3(-r, 0, 0), t * Vector3(0, r * 0.32, 0), Color8(248, 248, 244))
	d.quad(at + Vector3(0, 0, -0.01), Vector3(-r * 0.3, 0, 0), Vector3(0, r * 0.3, 0), Color8(250, 196, 60))


func _portal(d: Draw) -> void:
	var beige := Color8(236, 212, 150)
	var z := -PORTAL.z / 2
	d.box(Vector3(0, 3.4, 0.4), Vector3(PORTAL.x, 6.8, PORTAL.z - 0.8), beige)
	d.box(Vector3(0, 6.95, 0.4), Vector3(PORTAL.x + 0.6, 0.3, PORTAL.z - 0.2), Color8(214, 186, 124))
	d.box(Vector3(0, PORTAL.y / 2, 0), Vector3(7.4, PORTAL.y, PORTAL.z), beige)
	d.box(Vector3(0, PORTAL.y - 0.2, 0), Vector3(7.9, 0.5, PORTAL.z + 0.5), TEAL)
	# рама и ниша: синяя майолика с белыми цветами
	d.quad(Vector3(0, 4.55, z - 0.03), Vector3(-3.3, 0, 0), Vector3(0, 4.3, 0), TEAL)
	for s: float in [-1.0, 1.0]:
		for i in 9:
			_flower(d, Vector3(s * 2.85, 0.8 + i * 0.92, z - 0.07), 0.3)
	for i in 13: # стрельчатая арка из полос
		var y := 0.35 + i * 0.58
		var k := clampf((y - 4.4) / 3.7, 0.0, 1.0)
		var half := 2.3 * sqrt(maxf(0.0, 1.0 - k * k * 0.96))
		d.quad(Vector3(0, y, z - 0.05), Vector3(-half, 0, 0), Vector3(0, 0.29, 0), MAJOLICA)
	for i in 5:
		for j in 9:
			var at := Vector3((i - 2) * 0.86 + (0.43 if j % 2 else 0.0), 0.8 + j * 0.8, z - 0.09)
			if absf(at.x) < 2.0 * sqrt(maxf(0.0, 1.0 - pow(clampf((at.y - 4.4) / 3.7, 0.0, 1.0), 2))) - 0.2 and (absf(at.x) > 1.15 or at.y > 3.6):
				_flower(d, at, 0.27)
	d.quad(Vector3(0, 1.75, z - 0.1), Vector3(-1.0, 0, 0), Vector3(0, 1.6, 0), Color8(110, 52, 34))
	d.quad(Vector3(0, 1.75, z - 0.12), Vector3(-0.04, 0, 0), Vector3(0, 1.6, 0), Color8(70, 32, 22))
	for s: float in [-1.0, 1.0]:
		d.box(Vector3(s * 4.3, 4.0, z + 0.2), Vector3(0.9, 8.0, 0.9), Color8(224, 196, 134))
		d.box(Vector3(s * 4.3, 8.2, z + 0.2), Vector3(1.2, 0.5, 1.2), TEAL)
		d.box(Vector3(s * 6.1, 3.2, -PORTAL.z / 2 + 0.78), Vector3(1.5, 3.4, 0.1), GLASS)
		d.box(Vector3(s * 6.1, 5.05, -PORTAL.z / 2 + 0.76), Vector3(1.9, 0.3, 0.2), TEAL)
	d.box(Vector3(0, 0.1, z - 1.2), Vector3(6.0, 0.2, 2.4), Color8(214, 204, 188))

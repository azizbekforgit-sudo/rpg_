extends RefCounted
## Простые фигуры миссий: лотки, радио, казан, свадьба, старый дом, собака, кот, щенок. Всё из коробок, метры, перёд = -Z.

const Draw := preload("res://scripts/world/film_street.gd").Draw
const WOOD := Color8(150, 104, 62)
const WHITE := Color8(244, 240, 230)
const HOME := Vector3(13.0, 3.1, 11.0) ## дом Зулфии-буви: ширина, высота, глубина
const DOOR := 1.7
const BACK := -2.2 ## z стены между коридором и комнатами


static func _mesh(d: Object, glow := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = d.st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.9
	if glow:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat
	return mi


static func _solid(root: Node3D, size: Vector3, at: Vector3, turn := Vector3.ZERO) -> void:
	var body := root.get_node_or_null("Body") as StaticBody3D
	if body == null:
		body = StaticBody3D.new()
		body.name = "Body"
		root.add_child(body)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = at
	shape.rotation = turn
	body.add_child(shape)


static func _sign(root: Node3D, text: String, at: Vector3, size := 64, color := Color.WHITE) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.008
	l.outline_size = 10
	l.modulate = color
	l.position = at
	l.rotation.y = PI # лицом на -Z
	root.add_child(l)


static func build(kind: String, text := "", what := "") -> Node3D:
	var root := Node3D.new()
	var d := Draw.new()
	match kind:
		"stall":
			_stall(root, d, text, what)
		"radio":
			_radio(root, d, text)
		"kazan":
			d.box(Vector3(0, 0.3, 0), Vector3(1.1, 0.6, 1.1), Color8(150, 78, 54))
			for i in 8:
				d.box(Vector3(0, 0.78, 0), Vector3(1.3, 0.42, 0.55), Color8(44, 44, 48), Basis(Vector3.UP, i * PI / 8))
				d.box(Vector3(0, 1.0, 0), Vector3(1.05, 0.12, 0.44), Color8(236, 178, 72), Basis(Vector3.UP, i * PI / 8))
			var steam: CPUParticles3D = CarExtras.puffs(Color(1, 1, 1, 0.22), 8, 1.8, 0.25, 0.8, false)
			steam.position.y = 1.15
			root.add_child(steam)
		"wedding":
			for i in 3: # дастархан и гирлянда
				d.box(Vector3(i * 2.6 - 2.6, 0.75, 1.0), Vector3(2.4, 0.08, 1.1), WHITE)
				d.box(Vector3(i * 2.6 - 2.6, 0.37, 1.0), Vector3(2.0, 0.7, 0.7), Color8(168, 40, 60))
				for k in 4:
					d.box(Vector3(i * 2.6 - 3.4 + k * 0.5, 0.86, 1.0), Vector3(0.26, 0.14, 0.26), [Color8(226, 90, 50), Color8(110, 170, 60), Color8(246, 196, 70)][(i + k) % 3])
			for x: float in [-3.4, -2.5, -1.6, 1.6, 2.5, 3.4]: # стулья гостей
				d.box(Vector3(x, 0.24, 2.1), Vector3(0.46, 0.48, 0.46), WOOD)
				d.box(Vector3(x, 0.7, 2.34), Vector3(0.46, 0.5, 0.06), WOOD)
			for s: float in [-1.0, 1.0]:
				d.box(Vector3(s * 4.4, 1.7, 0.0), Vector3(0.14, 3.4, 0.14), WOOD)
			for i in 15:
				var x := (i - 7) * 0.62
				d.box(Vector3(x, 3.3 - 0.35 * (1.0 - pow(x / 4.4, 2)), 0), Vector3(0.24, 0.3, 0.05), [Color8(232, 60, 60), Color8(250, 200, 60), Color8(60, 160, 210), Color8(80, 180, 90)][i % 4])
			_solid(root, Vector3(7.6, 0.9, 1.2), Vector3(0, 0.45, 1.0))
			_sign(root, text, Vector3(0, 3.8, 0), 110, Color8(255, 210, 80))
		"bouquet": # what: розы, тюльпаны, гвоздики; пусто: всё вместе
			for i in 7:
				d.box(Vector3(sin(i * 0.9) * 0.1, 0.1 + 0.03 * (i % 3), cos(i * 0.9) * 0.1), Vector3(0.09, 0.12, 0.09), [Color8(226, 50, 70), Color8(250, 200, 60), Color8(240, 120, 160)][i % 3 if what == "" else clampi(int(what), 0, 2)])
			d.box(Vector3(0, -0.08, 0), Vector3(0.1, 0.3, 0.1), Color8(70, 140, 60))
		"cake": # what: номер выбранного: шоколадный, фруктовый, медовый
			var n := clampi(int(what), 0, 2)
			d.box(Vector3(0, 0.02, 0), Vector3(0.44, 0.03, 0.44), WHITE)
			for i in 4:
				d.box(Vector3(0, 0.12, 0), Vector3(0.38, 0.18, 0.16), [Color8(92, 54, 34), Color8(248, 226, 196), Color8(224, 160, 62)][n], Basis(Vector3.UP, i * PI / 4))
				d.box(Vector3(0, 0.225, 0), Vector3(0.39, 0.04, 0.17), [Color8(60, 34, 24), Color8(236, 90, 110), Color8(250, 204, 96)][n], Basis(Vector3.UP, i * PI / 4))
			for i in 5:
				d.box(Vector3(sin(i * TAU / 5) * 0.12, 0.3, cos(i * TAU / 5) * 0.12), Vector3(0.02, 0.12, 0.02), Color8(240, 90, 90) if i % 2 else Color8(90, 150, 230))
		"gift": # синий платок, красная сумка, золотые часы
			match clampi(int(what), 0, 2):
				0:
					for i in 3:
						d.box(Vector3(0, 0.02 + i * 0.03, 0), Vector3(0.36 - i * 0.05, 0.03, 0.3 - i * 0.04), Color8(40, 90, 200) if i % 2 == 0 else Color8(78, 130, 230))
					d.box(Vector3(0.12, 0.05, 0.2), Vector3(0.12, 0.02, 0.16), Color8(40, 90, 200), Basis(Vector3.UP, 0.4))
				1:
					d.box(Vector3(0, 0.14, 0), Vector3(0.34, 0.26, 0.14), Color8(206, 40, 44))
					d.box(Vector3(0, 0.34, 0), Vector3(0.2, 0.03, 0.03), Color8(120, 20, 26))
					for s: float in [-1.0, 1.0]:
						d.box(Vector3(s * 0.09, 0.3, 0), Vector3(0.03, 0.1, 0.03), Color8(120, 20, 26))
				2:
					d.box(Vector3(0, 0.05, 0), Vector3(0.24, 0.1, 0.2), Color8(70, 30, 40))
					d.box(Vector3(0, 0.12, 0), Vector3(0.1, 0.04, 0.1), Color8(246, 200, 70))
		"home":
			_home(root, d)
		"dog", "puppy", "cat":
			return _beast(kind)
		"extinguisher":
			d.box(Vector3(0, 0, 0), Vector3(0.18, 0.5, 0.18), Color8(206, 40, 34))
			d.box(Vector3(0, 0.3, -0.06), Vector3(0.08, 0.12, 0.2), Color8(30, 30, 34))
	root.add_child(_mesh(d))
	return root


## радиостанция: одна комната за стеклом. Дверь открывается сама, когда подходят
static func _radio(root: Node3D, d: Object, text: String) -> void:
	var wall := Color8(222, 206, 170)
	var w := 6.0
	var h := 3.2
	var z := 2.1 ## половина глубины
	var part := func(at: Vector3, size: Vector3, color: Color) -> void:
		d.box(at, size, color)
		_solid(root, size, at)
	part.call(Vector3(0, 0.03, 0), Vector3(w, 0.12, z * 2), Color8(120, 96, 76))
	part.call(Vector3(0, h + 0.1, 0), Vector3(w + 0.4, 0.25, z * 2 + 0.4), Color8(52, 96, 150))
	part.call(Vector3(0, h / 2, z), Vector3(w, h, 0.2), wall)
	for s: float in [-1.0, 1.0]:
		part.call(Vector3(s * w / 2, h / 2, 0), Vector3(0.2, h, z * 2 + 0.2), wall)
		part.call(Vector3(s * 2.75, h / 2, -z), Vector3(0.5, h, 0.2), wall)
		part.call(Vector3(s * 0.75, h / 2, -z), Vector3(0.3, h, 0.2), wall)
		part.call(Vector3(s * 1.7, 0.4, -z), Vector3(1.6, 0.8, 0.2), wall) # под окном
		part.call(Vector3(s * 1.7, 2.75, -z), Vector3(1.6, 0.9, 0.2), wall)
	part.call(Vector3(0, 2.75, -z), Vector3(1.2, 0.9, 0.2), wall)
	# стол, пульт, микрофон, стул; справа полка с пластинками
	part.call(Vector3(-1.7, 0.72, -0.9), Vector3(1.9, 0.08, 0.8), WOOD)
	for s: float in [-1.0, 1.0]:
		d.box(Vector3(-1.7 + s * 0.85, 0.36, -0.9), Vector3(0.08, 0.7, 0.7), WOOD)
	d.box(Vector3(-2.1, 0.82, -0.9), Vector3(0.8, 0.12, 0.5), Color8(44, 46, 54), Basis(Vector3.RIGHT, 0.12))
	for i in 12:
		d.box(Vector3(-2.42 + (i % 6) * 0.13, 0.9, -1.02 + 0.2 * floorf(i / 6.0)), Vector3(0.05, 0.05, 0.05), [Color8(90, 220, 110), Color8(250, 190, 60), Color8(230, 60, 50)][i % 3])
	d.box(Vector3(-1.35, 0.95, -0.95), Vector3(0.03, 0.42, 0.03), Color8(60, 60, 66))
	d.box(Vector3(-1.45, 1.17, -0.85), Vector3(0.12, 0.12, 0.2), Color8(30, 30, 34))
	d.box(Vector3(-1.7, 0.24, 0.15), Vector3(0.5, 0.48, 0.46), Color8(60, 70, 96))
	d.box(Vector3(-1.7, 0.75, 0.4), Vector3(0.5, 0.56, 0.07), Color8(60, 70, 96))
	part.call(Vector3(2.55, 0.9, 1.0), Vector3(0.5, 1.8, 1.6), WOOD)
	for i in 14:
		d.box(Vector3(2.28, 0.65 + 0.75 * floorf(i / 7.0), 0.4 + (i % 7) * 0.2), Vector3(0.06, 0.42, 0.14), [Color8(200, 60, 60), Color8(60, 120, 190), Color8(240, 200, 90), Color8(70, 150, 90)][i % 4])
	for i in 9: # мачта
		d.box(Vector3(1.6, 3.9 + i, 0.6), Vector3(0.34 - i * 0.03, 1.0, 0.34 - i * 0.03), Color8(210, 60, 50) if i % 2 else WHITE)
	var glass := MeshInstance3D.new()
	var panes := Draw.new()
	for s: float in [-1.0, 1.0]:
		panes.box(Vector3(s * 1.7, 1.55, -z), Vector3(1.6, 1.5, 0.03), Color.WHITE)
	glass.mesh = panes.st.commit()
	var clear := StandardMaterial3D.new()
	clear.albedo_color = Color(0.7, 0.88, 0.95, 0.16)
	clear.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	clear.metallic_specular = 0.8
	clear.roughness = 0.1
	glass.material_override = clear
	root.add_child(glass)
	_solid(root, Vector3(1.6, 1.5, 0.06), Vector3(-1.7, 1.55, -z))
	_solid(root, Vector3(1.6, 1.5, 0.06), Vector3(1.7, 1.55, -z))
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(-0.6, 2.7, 0)
	lamp.omni_range = 5.0
	lamp.light_energy = 1.2
	lamp.light_color = Color(1.0, 0.88, 0.7)
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 50.0
	root.add_child(lamp)
	_sign(root, text, Vector3(0, 2.85, -z - 0.14), 72, Color8(255, 226, 120))
	var hinge := Node3D.new()
	hinge.position = Vector3(-0.6, 0.0, -z)
	var leaf := Draw.new()
	leaf.box(Vector3(0.6, 1.18, 0), Vector3(1.16, 2.24, 0.07), Color8(92, 58, 38))
	leaf.box(Vector3(1.05, 1.1, -0.07), Vector3(0.06, 0.2, 0.06), Color8(220, 200, 120))
	hinge.add_child(_mesh(leaf))
	root.add_child(hinge)
	var near := Area3D.new()
	near.collision_layer = 0
	near.collision_mask = Layers.PLAYER | Layers.PEOPLE
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.4, 2.4, 3.6)
	shape.shape = box
	near.position = Vector3(0, 1.2, -z)
	near.add_child(shape)
	root.add_child(near)
	var move := func(_body: Node) -> void:
		if hinge.is_inside_tree():
			var open := near.get_overlapping_bodies().size() > 0
			hinge.create_tween().tween_property(hinge, "rotation:y", 1.7 if open else 0.0, 0.45)
	near.body_entered.connect(move, CONNECT_DEFERRED)
	near.body_exited.connect(move, CONNECT_DEFERRED)


static func _stall(root: Node3D, d: Object, text: String, what: String) -> void:
	d.box(Vector3(0, 0.5, 0), Vector3(3.6, 1.0, 1.1), WOOD)
	d.box(Vector3(0, 1.03, 0), Vector3(3.8, 0.06, 1.3), WHITE)
	for s: float in [-1.0, 1.0]:
		d.box(Vector3(s * 1.75, 1.4, 0.45), Vector3(0.1, 2.8, 0.1), WOOD)
	for i in 6:
		d.box(Vector3((i - 2.5) * 0.64, 2.75, -0.1), Vector3(0.64, 0.08, 1.9), WHITE if i % 2 else Color8(206, 52, 44), Basis(Vector3.RIGHT, -0.25))
	for i in 10:
		var x := (i % 5 - 2) * 0.68
		var z := -0.3 + 0.55 * floorf(i / 5.0)
		match what:
			"flowers":
				d.box(Vector3(x, 1.16, z), Vector3(0.26, 0.24, 0.26), Color8(90, 130, 70))
				for k in 4:
					d.box(Vector3(x + (k % 2 - 0.5) * 0.18, 1.4 + 0.05 * (k % 3), z + (k / 2 - 0.5) * 0.18), Vector3(0.13, 0.16, 0.13), [Color8(226, 50, 70), Color8(250, 200, 60), Color8(240, 130, 170)][(i + k) % 3])
			"cakes":
				d.box(Vector3(x, 1.18, z), Vector3(0.42, 0.24, 0.42), [Color8(96, 56, 36), Color8(246, 190, 120), Color8(240, 214, 150)][i % 3])
				d.box(Vector3(x, 1.33, z), Vector3(0.44, 0.06, 0.44), [Color8(240, 230, 220), Color8(236, 90, 110), Color8(246, 170, 40)][i % 3])
			"gifts":
				d.box(Vector3(x, 1.24, z), Vector3(0.36, 0.36, 0.36), [Color8(40, 90, 190), Color8(200, 40, 50), Color8(236, 190, 70)][i % 3])
				d.box(Vector3(x, 1.24, z), Vector3(0.38, 0.38, 0.08), WHITE)
			_:
				d.box(Vector3(x, 1.12, z), Vector3(0.4, 0.1, 0.4), WHITE)
				d.box(Vector3(x, 1.2, z), Vector3(0.28, 0.1, 0.28), Color8(236, 178, 72))
	_solid(root, Vector3(3.6, 1.2, 1.2), Vector3(0, 0.6, 0))
	_sign(root, text, Vector3(0, 3.25, -0.6), 84, Color8(255, 226, 120))


## старый дом: коридор во всю ширину и три комнаты за ним. Войти можно, внутри четыре помещения
static func _home(root: Node3D, d: Object) -> void:
	var w := HOME.x
	var h := HOME.y
	var z0 := -HOME.z / 2
	var clay := Color8(222, 190, 142)
	var inner := Color8(232, 220, 196)
	var wall := func(a: Vector2, b: Vector2, color: Color) -> void:
		var size := Vector3(absf(b.x - a.x) + 0.25, h, absf(b.y - a.y) + 0.25)
		var at := Vector3((a.x + b.x) / 2, h / 2, (a.y + b.y) / 2)
		d.box(at, size, color)
		_solid(root, size, at)
	d.box(Vector3(0, 0.02, 0), Vector3(w, 0.1, HOME.z), Color8(140, 100, 66)) # пол
	_solid(root, Vector3(w, 0.3, HOME.z), Vector3(0, -0.08, 0))
	wall.call(Vector2(-w / 2, z0), Vector2(-w / 2, -z0), clay)
	wall.call(Vector2(w / 2, z0), Vector2(w / 2, -z0), clay)
	wall.call(Vector2(-w / 2, -z0), Vector2(w / 2, -z0), clay)
	wall.call(Vector2(-w / 2, z0), Vector2(-DOOR / 2 - 0.12, z0), clay)
	wall.call(Vector2(DOOR / 2 + 0.12, z0), Vector2(w / 2, z0), clay)
	d.box(Vector3(0, h - 0.35, z0), Vector3(DOOR + 0.3, 0.7, 0.25), clay)
	var room := w / 3
	for i in 3: # простенки с дверями посередине комнат
		var c := (i - 1) * room
		wall.call(Vector2(c - room / 2, BACK), Vector2(c - 0.95, BACK), inner)
		wall.call(Vector2(c + 0.95, BACK), Vector2(c + room / 2, BACK), inner)
		if i:
			wall.call(Vector2(c - room / 2, BACK), Vector2(c - room / 2, -z0), inner)
	d.box(Vector3(0, h + 0.05, 0), Vector3(w + 0.2, 0.1, HOME.z + 0.2), inner) # потолок
	_solid(root, Vector3(w, 0.12, HOME.z), Vector3(0, h + 0.06, 0))
	for s: float in [-1.0, 1.0]: # двускатная крыша
		var slope := Basis(Vector3.RIGHT, -s * 0.34)
		d.box(Vector3(0, h + 1.05, s * HOME.z * 0.26), Vector3(w + 1.2, 0.16, HOME.z * 0.6), Color8(150, 70, 52), slope)
	for s: float in [-1.0, 1.0]:
		for z: float in [z0 - 0.14]:
			d.box(Vector3(s * 4.0, 1.65, z), Vector3(1.9, 1.4, 0.06), Color8(60, 120, 150))
			d.box(Vector3(s * 4.0, 1.65, z - 0.02), Vector3(1.6, 1.1, 0.06), Color8(38, 50, 80))
	for i in 3: # кровать, стол, сундук
		var c := (i - 1) * room
		d.box(Vector3(c - 1.2, 0.35, 4.6), Vector3(1.2, 0.6, 1.4), [Color8(170, 50, 60), WOOD, Color8(60, 110, 90)][i])
	d.box(Vector3(0, 0.07, z0 - 0.6), Vector3(2.4, 0.08, 1.2), Color8(170, 160, 146), Basis(Vector3.RIGHT, 0.08))


## дом Зулфии-буви до миссии горит (дым виден издалека), после неё стены в саже
static func burning(home: Node3D, fire_: bool, soot: bool) -> void:
	var blaze := home.get_node_or_null("Blaze") as Node3D
	if blaze == null and fire_:
		blaze = Node3D.new()
		blaze.name = "Blaze"
		home.add_child(blaze)
		for at: Vector3 in [Vector3(-4.0, 1.7, -5.9), Vector3(4.0, 1.7, -5.9), Vector3(0.0, 3.2, -5.9), Vector3(-2.5, 4.3, -2.6)]: # те же места, что OUTSIDE в firefight.gd
			var f := fire()
			f.position = at
			blaze.add_child(f)
		var smoke: CPUParticles3D = CarExtras.puffs(Color(0.1, 0.1, 0.11, 0.5), 30, 7.0, 1.7, 0.6, false)
		smoke.initial_velocity_min = 2.0
		smoke.initial_velocity_max = 3.5
		smoke.position = Vector3(0, 4.5, 0)
		blaze.add_child(smoke)
	if blaze:
		blaze.visible = fire_
	var black := home.get_node_or_null("Soot") as Node3D
	if black == null and soot:
		var d := Draw.new()
		var z := -HOME.z / 2 - 0.15
		for s: float in [-1.0, 1.0]: # языки копоти над окнами и дверью
			for i in 4:
				d.box(Vector3(s * 4.0, 2.5 + i * 0.14, z), Vector3(2.0 - i * 0.35, 0.16, 0.03), Color8(34, 30, 28))
		for i in 4:
			d.box(Vector3(0, 2.5 + i * 0.16, z), Vector3(1.9 - i * 0.3, 0.17, 0.03), Color8(30, 27, 26))
		d.box(Vector3(-2.5, HOME.y + 1.3, -2.6), Vector3(2.4, 0.12, 2.0), Color8(28, 25, 24), Basis(Vector3.RIGHT, 0.34))
		black = _mesh(d)
		black.name = "Soot"
		home.add_child(black)
	if black:
		black.visible = soot


## зверь из коробок; ноги под именами leg_0..3 машут из wag()
static func _beast(kind: String) -> Node3D:
	var root := Node3D.new()
	var k: float = {dog = 1.0, puppy = 0.55, cat = 0.5}[kind]
	var fur: Color = {dog = Color8(150, 110, 70), puppy = Color8(214, 164, 96), cat = Color8(238, 140, 50)}[kind]
	var d := Draw.new()
	d.box(Vector3(0, 0.55, 0), Vector3(0.36, 0.36, 0.95), fur)
	d.box(Vector3(0, 0.86, -0.56), Vector3(0.36, 0.34, 0.36), fur)
	d.box(Vector3(0, 0.79, -0.8), Vector3(0.18, 0.16, 0.2), WHITE)
	d.box(Vector3(0, 0.84, -0.91), Vector3(0.09, 0.07, 0.04), Color8(30, 26, 26))
	for s: float in [-1.0, 1.0]:
		d.box(Vector3(s * 0.1, 0.92, -0.75), Vector3(0.06, 0.07, 0.03), Color8(20, 20, 22))
		d.box(Vector3(s * 0.14, 1.08, -0.52), Vector3(0.1, 0.18, 0.08), fur.darkened(0.25))
	d.box(Vector3(0, 0.78, 0.6), Vector3(0.09, 0.09, 0.4), fur.darkened(0.15), Basis(Vector3.RIGHT, 0.7))
	root.add_child(_mesh(d))
	for i in 4:
		var leg := Draw.new()
		leg.box(Vector3(0, -0.2, 0), Vector3(0.11, 0.4, 0.11), fur.darkened(0.1))
		var mi := _mesh(leg)
		mi.name = "leg_%d" % i
		mi.position = Vector3(0.12 if i % 2 else -0.12, 0.4, -0.36 if i < 2 else 0.36)
		root.add_child(mi)
	root.scale = Vector3.ONE * k
	return root


static func wag(beast: Node3D, phase: float, power: float) -> void:
	for i in 4:
		var leg := beast.get_node_or_null("leg_%d" % i) as Node3D
		if leg:
			leg.rotation.x = sin(phase + (PI if i in [1, 2] else 0.0)) * power


## огонь: пламя, дым, свет. size: радиус шариков
static func fire(size := 0.45) -> Node3D:
	var root := Node3D.new()
	root.add_child(CarExtras.puffs(Color(1.0, 0.5, 0.1, 0.85), 26, 0.75, size, 3.0, true))
	root.add_child(CarExtras.puffs(Color(1.0, 0.85, 0.3, 0.9), 14, 0.5, size * 0.6, 2.4, true))
	root.add_child(CarExtras.puffs(Color(0.12, 0.12, 0.13, 0.4), 12, 2.2, size * 1.1, 1.6, false))
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.25)
	light.omni_range = 7.0
	light.light_energy = 2.0
	root.add_child(light)
	return root

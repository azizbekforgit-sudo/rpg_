class_name Rooms
extends Node3D
## Все заведения из assets/data/places.json. Коробка стоит всегда, начинка строится вблизи и убирается вдали
## (server/Services/RoomService.luau). Кнопки и двери добавит задача 14.

const DATA := "res://assets/data/rooms/%s.json"

var game: Game
var places: Array = [] ## записи places.json, studs и градусы
var live: Array = [] ## [{place, data, node, inside, groups}]
var _blink: Array = [] ## группы гирлянд
var _spin: Array = [] ## [узел, град/с]
var _clock := 0.0
var _wait := 0.0


func start() -> void:
	var city: City = game.sys("city")
	var list: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/places.json"))
	places = list if list is Array else list.places
	var cache := {}
	for place: Dictionary in places:
		if not FileAccess.file_exists(DATA % place.kind):
			continue
		if not cache.has(place.kind):
			cache[place.kind] = JSON.parse_string(FileAccess.get_file_as_string(DATA % place.kind))
		var node := Node3D.new()
		node.name = place.id
		node.position = U.p(place.x, place.y, place.z)
		node.rotation.y = deg_to_rad(float(place.yaw))
		add_child(node)
		var groups := RoomBuild.half(cache[place.kind], place, city, node, true)
		_watch(groups)
		if place.kind == "NewYearSquare":
			_fir(node)
		live.append({place = place, data = cache[place.kind], node = node, inside = null})


func _process(dt: float) -> void:
	_clock += dt
	_spin = _spin.filter(func(s: Array) -> bool: return is_instance_valid(s[0])) # начинку могли убрать
	_blink = _blink.filter(func(n: Variant) -> bool: return is_instance_valid(n))
	for s: Array in _spin:
		(s[0] as Node3D).rotate_y(deg_to_rad(s[1]) * dt)
	for i in _blink.size(): # гирлянды мигают по группам
		(_blink[i] as Node3D).visible = (int(_clock * 2.5) + i) % 4 != 0
	_wait -= dt
	if _wait > 0 or game.focus() == null:
		return
	_wait = 0.25
	var at := game.focus().global_position / U.STUD
	for room: Dictionary in live:
		var dist := RoomLogic.gap(room.place, at.x, at.z)
		if room.inside == null and dist < RoomLogic.FURNISH_NEAR:
			_furnish(room)
			return # по зданию за раз
		elif room.inside != null and dist > RoomLogic.FURNISH_FAR:
			(room.inside as Node3D).queue_free()
			room.inside = null


func _furnish(room: Dictionary) -> void:
	var inside := Node3D.new()
	inside.name = "Inside"
	room.node.add_child(inside)
	_watch(RoomBuild.half(room.data, room.place, game.sys("city"), inside, false))
	var lights: Array = room.data.LIGHTS
	var most: int = RoomLogic.LIGHTS_BY.get(room.place.kind, RoomLogic.LIGHTS)
	if Game.quality == "phone":
		most = mini(most, 4)
	var every := maxi(1, ceili(float(lights.size()) / most))
	for i in range(0, lights.size(), every):
		var d: Array = lights[i]
		var light := OmniLight3D.new()
		light.position = Vector3(d[0], d[1], d[2]) * U.STUD
		light.omni_range = minf(60.0, float(d[3]) * 1.4) * U.STUD
		light.light_energy = float(d[4]) * 0.5
		var rgb: Array = room.data.COLORS[int(d[5]) - 1]
		light.light_color = Color8(int(rgb[0]), int(rgb[1]), int(rgb[2]))
		light.distance_fade_enabled = true
		light.distance_fade_begin = 60.0
		inside.add_child(light)
	room.inside = inside


## что крутится и мигает
func _watch(groups: Dictionary) -> void:
	for n: String in groups:
		var node: Node3D = groups[n]
		if node.has_meta("Spin") and node.get_meta("On", false):
			_spin.append([node, float(node.get_meta("Spin"))])
		if n.begins_with("Bulbs"):
			_blink.append(node)


func _fir(at: Node3D) -> void:
	var tree := MeshInstance3D.new()
	tree.name = "Fir"
	tree.mesh = RoomBuild.fir()
	var look := StandardMaterial3D.new()
	look.vertex_color_use_as_albedo = true
	look.roughness = 0.95
	tree.material_override = look
	at.add_child(tree)
	var body := StaticBody3D.new()
	var trunk := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.55
	shape.height = 4.0
	trunk.shape = shape
	trunk.position.y = 2.0
	body.add_child(trunk)
	at.add_child(body)
	var warm := OmniLight3D.new() # тёплый свет на земле
	warm.position = Vector3(0, 4.0, 0)
	warm.omni_range = 18.0
	warm.light_color = Color(1.0, 0.75, 0.45)
	warm.light_energy = 1.2
	at.add_child(warm)

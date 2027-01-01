class_name Rooms
extends Node3D
## Все заведения из assets/data/places.json. Коробка стоит всегда, начинка строится вблизи и убирается вдали
## (server/Services/RoomService.luau). Кнопки, двери и мойка в RoomUse. Система "rooms": ask, at, place.

const DATA := "res://assets/data/rooms/%s.json"

const FIR_LIGHT := 2.0 ## тёплый свет у ёлки

var game: Game
var places: Array = [] ## записи places.json, studs и градусы
var live: Array = [] ## [{place, data, node, inside, groups}]
var _blink: Array = [] ## группы гирлянд
var _use := RoomUse.new()
var _shop: CarShop ## окно автосалона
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
		if place.kind == "NewYearSquare" and WorldLook.winter():
			_fir(node)
		if place.kind == "Farhod":
			_monument(node)
		live.append({place = place, data = cache[place.kind], node = node, inside = null, shell = groups, furniture = {}, sprays = [], prompts = []})
	_use.rooms = self
	add_child(_use)
	_shop = CarShop.new()
	_shop.game = game
	add_child(_shop)


func ask(pos: Vector3) -> Dictionary:
	return _use.ask(pos)


## id места, внутри которого точка (метры), или ""
func at(pos: Vector3) -> String:
	return RoomLogic.at(places, pos.x / U.STUD, pos.y / U.STUD, pos.z / U.STUD)


## запись places.json и pos в метрах
func place(id: String) -> Dictionary:
	for p: Dictionary in places:
		if p.id == id:
			return p.merged({pos = U.p(p.x, p.y, p.z)})
	return {}


func say(at_: Vector3, text: String, sec := 3.0) -> void:
	_use.say(at_, text, sec)


## окно автосалона: page "buy" | "tune" | "garage". Машину выкатят на дорогу перед входом
func open_shop(room: Dictionary, page: String) -> void:
	var front := RoomLogic.HALF.CarShowroom.y + 14.0
	_shop.open(page, room.node.to_global(Vector3(0, 0, front) * U.STUD), room.node.global_position)


func groups(room: Dictionary) -> Array:
	return room.shell.values() + room.furniture.values()


func group(room: Dictionary, title: String) -> Node3D:
	return room.furniture.get(title, room.shell.get(title))


func sprays(room: Dictionary) -> Array:
	return room.sprays


func _process(dt: float) -> void:
	_clock += dt
	_blink = _blink.filter(func(n: Variant) -> bool: return is_instance_valid(n))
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
			room.furniture = {}
			room.sprays = []
			room.prompts = []


func _furnish(room: Dictionary) -> void:
	var inside := Node3D.new()
	inside.name = "Inside"
	room.node.add_child(inside)
	room.furniture = RoomBuild.half(room.data, room.place, game.sys("city"), inside, false)
	_watch(room.furniture)
	for d: Array in room.data.SPRAYS:
		var spray := RoomUse.spray(d)
		inside.add_child(spray)
		room.sprays.append(spray)
	room.prompts = RoomUse.prompts(room)
	if room.place.kind == "CarShowroom":
		_show_cars(room, inside)
	var lights: Array = room.data.LIGHTS
	var most: int = RoomLogic.LIGHTS_BY.get(room.place.kind, RoomLogic.LIGHTS)
	if Game.quality == "phone":
		most = mini(most, 4)
	var big: bool = room.place.kind in RoomBuild.FAR_SIGNS # новые большие дома: фойе светится и с проспекта
	most = mini(most, lights.size())
	for i in most:
		var d: Array = lights[i * lights.size() / most] # поровну по всему списку
		var light := OmniLight3D.new()
		light.position = Vector3(d[0], d[1], d[2]) * U.STUD
		light.omni_range = minf(60.0, float(d[3]) * 1.4) * U.STUD
		light.light_energy = float(d[4]) * 0.5
		var rgb: Array = room.data.COLORS[int(d[5]) - 1]
		light.light_color = Color8(int(rgb[0]), int(rgb[1]), int(rgb[2]))
		light.distance_fade_enabled = true
		light.distance_fade_begin = 150.0 if big else 60.0
		inside.add_child(light)
	room.inside = inside


## гирлянды
func _watch(made: Dictionary) -> void:
	for n: String in made:
		if n.begins_with("Bulbs"):
			_blink.append(made[n])


## копии машин в салоне: только вид, без руля и столкновений. В каждом салоне свои три из продажи
func _show_cars(room: Dictionary, inside: Node3D) -> void:
	var kinds: Array = CarShop.SALE.map(func(s: Dictionary) -> String: return s.kind)
	var rooms_ := live.filter(func(r: Dictionary) -> bool: return r.place.kind == "CarShowroom")
	var i := rooms_.find(room)
	for d: Array in room.data.CAR_PLACES:
		var car := Car.create(kinds[i % kinds.size()])
		i += maxi(rooms_.size(), 1) * 2
		car.collision_layer = 0
		car.collision_mask = 0
		car.process_mode = Node.PROCESS_MODE_DISABLED
		var holder: Node3D = room.furniture.get(d[5], inside)
		var where := Transform3D(Basis(Vector3.UP, deg_to_rad(float(d[4]))), Vector3(d[1], d[2], d[3]) * U.STUD + Vector3(0, car.height, 0))
		if holder != inside:
			where.origin -= holder.position
		car.transform = where
		holder.add_child(car)
		var cover: Node3D = room.furniture.get(d[0])
		if cover:
			cover.queue_free()
			room.furniture.erase(d[0])


## памятник Фарходу у бассейна (inbox/props/farhod_haykali, место из паспорта, метры здания)
func _monument(at: Node3D) -> void:
	var statue: Node3D = load("res://assets/props/farhod_haykali.glb").instantiate()
	statue.name = "Monument"
	statue.position = Vector3(24.2, 2.15, 54.0)
	statue.rotation.y = PI / 2 # перёд модели -Z: смотрит вдоль воды
	var body := StaticBody3D.new()
	var rock := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.2, 1.5, 2.8)
	rock.shape = box
	rock.position.y = 0.75
	body.add_child(rock)
	statue.add_child(body)
	at.add_child(statue)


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
	body.collision_layer = Layers.PROPS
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
	warm.light_energy = FIR_LIGHT
	at.add_child(warm)

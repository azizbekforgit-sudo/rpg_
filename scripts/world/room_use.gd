class_name RoomUse
extends Node3D
## Жизнь заведений (из server/Rooms/RoomServer и client/Rooms/RoomLook): кнопки, двери, барабаны и щётки,
## касса, стирка, мойка, вода, реплики и вещь в руке. Данные комнаты в studs.

const Words := preload("res://scripts/game/words.gd")
const TICK := 0.25
const DOOR_NEAR := 9.0 ## studs
const LAUNDRY := 12.0 ## с
const FOG := { ## [цвет, размер, скорость, в секунду, жизнь, падение] в studs
	foam = [Color8(255, 225, 240), 1.5, 5.0, 90, 1.6, -14.0], water = [Color8(190, 225, 255), 0.35, 16.0, 260, 0.8, -50.0],
	snow = [Color8(250, 252, 255), 0.3, 6.0, 60, 9.0, -0.5], wind = [Color8(240, 246, 250), 0.8, 26.0, 60, 0.5, -10.0],
}

## автосалон: что открывает каждая табличка: страница окна, кнопка
const DEALER := {"About this car": ["buy", "Купить машину"], "Paint colours": ["tune", "Улучшить и покрасить"],
	"Reception": ["garage", "Мой гараж"]}

var rooms: Rooms
var baskets := {}
var _washes := {} ## id комнаты -> что проехала машина
var _busy_wash := {} ## барабан -> сколько секунд ещё стирает
var _held: Node3D
var _chair: Node3D
var _wait := 0.0
var _uz := false ## на каком языке сейчас вывески


## подсказки начинки: мировые точки из PROMPTS (пожар и фейерверк это не заведения)
static func prompts(room: Dictionary) -> Array:
	var out: Array = []
	var chairs := 0
	for d: Array in room.data.PROMPTS:
		if d[3] in ["mission", "show", "fireworks"]:
			continue
		var p := {local = Vector3(d[0], d[1], d[2]) * U.STUD, kind = str(d[3]), action = str(d[4]), object = str(d[5]), arg = str(d[6]), dist = float(d[7]), yaw = 0.0}
		if p.kind == "sit":
			p.yaw = float(room.data.SEATS[chairs])
			chairs += 1
		if DEALER.has(p.object):
			p.kind = "dealer"
			p.arg = DEALER[p.object][0]
			p.action = DEALER[p.object][1]
			p.object = ""
		out.append(p)
	return out


func ask(pos: Vector3) -> Dictionary:
	var player: Node = rooms.game.sys("player")
	if player and is_instance_valid(_chair) and player.seated():
		return {dist = 0.0, text = Words.t("Встать"), call = _stand}
	var best := {}
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var look := -cam.global_basis.z if cam else Vector3.ZERO
	var near := INF
	var chest := pos + Vector3(0, 3.0 * U.STUD, 0) # в Roblox мерили от середины тела
	for room: Dictionary in rooms.live:
		if room.inside == null:
			continue
		for p: Dictionary in room.prompts:
			var at: Vector3 = room.node.global_transform * (p.local as Vector3)
			var dist := chest.distance_to(at)
			var rank := dist + Keys.aside(pos, at, look)
			if dist <= p.dist * U.STUD and rank < near:
				near = rank
				var object := RoomText.say(p.object)
				best = {dist = dist, at = at, text = RoomText.say(p.action) + ("" if object == "" else ": " + object), call = use.bind(room, p)}
	return best


func use(room: Dictionary, p: Dictionary) -> void:
	var at: Vector3 = room.node.global_transform * (p.local as Vector3)
	match p.kind:
		"sit":
			_sit(room, p)
		"toggle":
			var group: Node3D = rooms.group(room, p.arg)
			if group:
				set_open(group, not group.get_meta("Open", false))
		"toggle_on":
			var group: Node3D = rooms.group(room, p.arg)
			if group:
				group.set_meta("On", not group.get_meta("On", false))
		"gift": # подарок под ёлкой, бесплатный
			_give(room, "Sparkler")
			say(at, "Бенгальский огонь! Здоровья вашей семье.", 5.0)
		"dealer":
			if not _fighting():
				rooms.open_shop(room, p.arg)
		"say":
			say(at, RoomText.say(p.arg), 5.0)
		"tool":
			if _fighting():
				return
			var goods: Dictionary = RoomLogic.GOODS[p.arg]
			if not _spend(null, goods.price):
				say(at, Words.f("Не хватает денег: %s сум.", [_money(goods.price)]))
				return
			_give(room, p.arg)
			_heal(goods.heal)
			say(at, Words.f("%s, %s сум. Пожалуйста!", [Words.t(goods.name), _money(goods.price)]))
		"take":
			say(at, Words.f("В корзине: %d", [RoomLogic.take(baskets, room.place.id)]), 2.0)
		"pay":
			if _fighting():
				return
			var result := RoomLogic.pay(baskets, room.place.id, _spend)
			if result[0] == "empty":
				say(at, "Корзина пустая. Сначала возьми товар." if baskets.is_empty() else "Этот товар из другого магазина. Плати там.")
			elif result[0] == "paid":
				_heal(RoomLogic.PRODUCT_HEAL)
				say(at, Words.f("С вас %s сум. Спасибо, заходите ещё!", [_money(result[1])]), 4.0)
			else:
				say(at, Words.f("Не хватает денег: нужно %s сум.", [_money(result[1])]), 4.0)
		"laundry":
			_laundry(room, p.arg, at)


## в драке не покупают (services.busy в RoomService)
func _fighting() -> bool:
	var combat: Node = rooms.game.sys("combat")
	return combat != null and combat.busy()


func _spend(_who: Variant, amount: int) -> bool:
	var economy: Node = rooms.game.sys("economy")
	return economy != null and economy.spend(amount, "room")


func _heal(amount: float) -> void:
	var player: Node = rooms.game.sys("player")
	if player:
		player.heal(amount)


func _money(n: int) -> String:
	return preload("res://scripts/game/economy.gd").format_sum(n)


func _sit(room: Dictionary, p: Dictionary) -> void:
	var player: Node = rooms.game.sys("player")
	if player == null:
		return
	if is_instance_valid(_chair):
		_chair.queue_free()
	_chair = Node3D.new()
	_chair.position = (p.local as Vector3) + Vector3(0, 0.1 * U.STUD, 0)
	_chair.rotation.y = deg_to_rad(p.yaw)
	room.node.add_child(_chair)
	player.show_pose("sit")
	player.sit(room.node, _chair)


func _stand() -> void:
	var player: Node = rooms.game.sys("player")
	var up := _chair.global_position + Vector3(0, 3.2 * U.STUD, 0) # над стулом, чтобы не застрять в столе
	_chair.queue_free()
	_chair = null
	player.stand(up)


func _laundry(room: Dictionary, arg: String, at: Vector3) -> void:
	var door: Node3D = rooms.group(room, arg + "Door")
	var drum: Node3D = rooms.group(room, arg + "Drum")
	if door == null or drum == null:
		return
	if _busy_wash.has(drum):
		say(at, "Ещё стирает. Подожди.", 2.0)
		return
	set_open(door, false)
	drum.set_meta("On", true)
	_busy_wash[drum] = {left = LAUNDRY, door = door, at = at}
	say(at, "Запустил. 12 секунд.")


## сквозь открытую дверь можно пройти
static func set_open(group: Node3D, open: bool) -> void:
	if group.get_meta("Open", false) == open:
		return
	group.set_meta("Open", open)
	var body := group.get_node_or_null("Solid")
	if body:
		for shape: CollisionShape3D in body.get_children():
			shape.set_deferred("disabled", open)


## вещь из THINGS в правой руке (вместо Tool в рюкзаке)
func _give(room: Dictionary, title: String) -> void:
	var player: Node3D = rooms.game.sys("player")
	var things: Variant = room.data.THINGS
	if player == null or not (things is Dictionary) or not things.has(title):
		return
	if is_instance_valid(_held):
		_held.queue_free()
	_held = Node3D.new()
	_held.name = title
	for key: String in things[title]:
		if not key.is_valid_int():
			continue
		var d: Array = things[title][key]
		var mesh := MeshInstance3D.new()
		var size := Vector3(d[0], d[1], d[2]) * U.STUD
		if d.size() > 9 and d[9] == "C": # цилиндр Roblox вдоль X, в руке стоит
			var c := CylinderMesh.new()
			c.top_radius = size.y / 2
			c.bottom_radius = size.y / 2
			c.height = size.x
			mesh.mesh = c
		else:
			var b := BoxMesh.new()
			b.size = size
			mesh.mesh = b
		var paint := StandardMaterial3D.new()
		paint.albedo_color = Color8(int(d[6]), int(d[7]), int(d[8]))
		mesh.material_override = paint
		mesh.position = Vector3(-float(d[4]), float(d[3]), float(d[5])) * U.STUD
		_held.add_child(mesh)
	_held.position = Vector3(0.42, 0.85, -0.3)
	player.add_child(_held)


## белое облачко с репликой
func say(at: Vector3, text: String, sec := 3.0) -> void:
	var label := Label3D.new()
	label.text = Words.t(text) # реплики людей (RoomText.HELLO) переводятся здесь
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 48
	label.outline_size = 14
	label.pixel_size = 0.004
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.width = 620.0
	label.visibility_range_end = 40.0 * U.STUD
	add_child(label)
	label.global_position = at + Vector3(0, 2.6 * U.STUD, 0)
	get_tree().create_timer(sec).timeout.connect(label.queue_free)


## вывески коробок строятся раньше, чем меню читает язык из сохранения: переписываем при смене.
## Они первые Label3D у комнаты, по порядку SIGNS
func _relabel() -> void:
	for room: Dictionary in rooms.live:
		var signs: Array = (room.node as Node3D).get_children().filter(func(n: Node) -> bool: return n is Label3D)
		var rows: Array = room.data.SIGNS
		for i in mini(signs.size(), rows.size()):
			var fresh := RoomBuild._sign(room.data, room.place, rows[i])
			signs[i].text = fresh.text
			signs[i].pixel_size = fresh.pixel_size # длина строки другая
			fresh.free()


func _process(dt: float) -> void:
	if _uz != Words.uz:
		_uz = Words.uz
		_relabel()
	for drum: Variant in _busy_wash.keys():
		var w: Dictionary = _busy_wash[drum]
		w.left -= dt
		if w.left > 0.0:
			continue
		_busy_wash.erase(drum)
		if is_instance_valid(drum):
			(drum as Node3D).set_meta("On", false)
			set_open(w.door, true)
			say(w.at, "Готово: тёплое и чистое.", 4.0)
	for room: Dictionary in rooms.live:
		for group: Node3D in rooms.groups(room):
			_move(group, dt)
	_wait -= dt
	if _wait > 0.0 or rooms.game.focus() == null:
		return
	_wait = TICK
	var share := Quality.value("decor")
	var spray_index := 0
	for room: Dictionary in rooms.live:
		for spray: CPUParticles3D in rooms.sprays(room):
			spray.visible = Quality.decor_on(spray_index, share)
			spray_index += 1
	var focus: Vector3 = rooms.game.focus().global_position
	for room: Dictionary in rooms.live:
		if RoomLogic.gap(room.place, focus.x / U.STUD, focus.z / U.STUD) < RoomLogic.SLEEP:
			_doors(room, focus)
			_stations(room)


## двери и барабаны плавно (RoomLook)
func _move(group: Node3D, dt: float) -> void:
	if group.has_meta("Spin"):
		var most := float(group.get_meta("Spin"))
		var speed: float = move_toward(group.get_meta("speed", 0.0), most if group.get_meta("On", false) else 0.0, absf(most) * dt)
		group.set_meta("speed", speed)
		if speed != 0.0:
			var axis: String = group.get_meta("Axis", "Y")
			group.rotate_object_local(Vector3.RIGHT if axis == "X" else (Vector3.BACK if axis == "Z" else Vector3.UP), deg_to_rad(speed) * dt)
		return
	if not (group.has_meta("Slide") or group.has_meta("Hinge")):
		return
	var goal := 1.0 if group.get_meta("Open", false) else 0.0
	var now: float = group.get_meta("open", 0.0)
	if now == goal:
		return
	if not group.has_meta("home"):
		group.set_meta("home", group.transform)
	now = move_toward(now, goal, dt * 2.0)
	group.set_meta("open", now)
	var k := now * now * (3.0 - 2.0 * now)
	var home: Transform3D = group.get_meta("home")
	if group.has_meta("Slide"):
		var s: Array = group.get_meta("Slide") # ["Vector3.new", x, y, z]
		group.transform = home.translated_local(Vector3(s[1], s[2], s[3]) * U.STUD * k)
	else:
		group.transform = Transform3D(home.basis * Basis(Vector3.UP, deg_to_rad(float(group.get_meta("Hinge"))) * k), home.origin)


## двери открываются сами, когда рядом человек
func _doors(room: Dictionary, focus: Vector3) -> void:
	var doors: Array = rooms.groups(room).filter(func(g: Node3D) -> bool: return g.get_meta("Auto", false))
	if doors.is_empty():
		return
	var people: Node = rooms.game.sys("people")
	var near := false
	for door: Node3D in doors:
		var home: Transform3D = door.get_meta("home", door.transform)
		var at: Vector3 = (door.get_parent() as Node3D).global_transform * home.origin
		var reach := DOOR_NEAR * U.STUD
		if Vector2(focus.x - at.x, focus.z - at.z).length() < reach or (people and not people.near(at, reach).is_empty()):
			near = true
	for door: Node3D in doors:
		set_open(door, near)


## машина за рулём игрока
func _car() -> Node3D:
	var enter: Node = rooms.game.sys("enter")
	var car: Variant = enter.get("_car") if enter else null
	return car if car is Node3D else null


## автомойка: вода и щётки включаются у станции, после всех трёх моек счёт за ремонт
func _stations(room: Dictionary) -> void:
	var stations: Array = rooms.groups(room).filter(func(g: Node3D) -> bool: return g.has_meta("Station"))
	if stations.is_empty():
		return
	var car := _car()
	var player: Node3D = rooms.game.sys("player")
	var who: Node3D = car if car else player
	var busy := false
	for station: Node3D in stations:
		var near := who != null and in_station(station, who.global_position)
		busy = busy or near
		if station.get_meta("on", false) != near:
			station.set_meta("on", near)
			for group: Node3D in rooms.groups(room):
				if group.get_meta("Of", "") == station.name:
					group.set_meta("On", near)
			for spray: CPUParticles3D in rooms.sprays(room):
				if spray.get_meta("Station") == station.name:
					spray.emitting = near
		if near and car:
			var seen: Dictionary = _washes.get_or_add(room.place.id, {})
			if seen.is_empty() and car.health < 100.0:
				say(car.global_position, Words.f("Ремонт %s сум. Не нужно: выезжай назад.", [_money(_wash_price())]), 5.0)
			if RoomLogic.wash_step(seen, station.name):
				_wash(car)
	if car == null or car.global_position.distance_to(room.node.global_position) > 60.0 * U.STUD:
		_washes.erase(room.place.id) # отъехал далеко: следующая мойка считается заново
	_light(rooms.group(room, "LightStop"), Color8(255, 50, 44) if busy else Color8(90, 24, 24))
	_light(rooms.group(room, "LightGo"), Color8(20, 70, 34) if busy else Color8(70, 230, 110))


static func in_station(station: Node3D, at: Vector3) -> bool:
	var p := station.global_transform.affine_inverse() * at / U.STUD
	return absf(p.z) < float(station.get_meta("Station")) and absf(p.x) < 11.0 and absf(p.y) < 10.0


## знакомый мастер берёт дешевле (life)
func _wash_price() -> int:
	var life: Node = rooms.game.sys("life")
	return life.price(RoomLogic.WASH_PRICE, "repair") if life and life.has_method("price") else RoomLogic.WASH_PRICE


func _wash(car: Node3D) -> void:
	var dents := int(car.health < 100.0)
	var result := RoomLogic.wash(dents, _spend.bind(null, _wash_price()))
	if result == "clean":
		say(car.global_position, "Машина чистая!")
	elif result == "fixed":
		car.repair()
		say(car.global_position, Words.f("Чисто и починено. %s сум.", [_money(_wash_price())]), 4.0)
	else:
		say(car.global_position, Words.f("Помыли бесплатно. Ремонт: %s сум.", [_money(_wash_price())]), 4.0)


func _light(group: Node3D, color: Color) -> void:
	if group == null:
		return
	for mi in group.get_children():
		if mi is MultiMeshInstance3D:
			for i in mi.multimesh.instance_count:
				mi.multimesh.set_instance_color(i, color.srgb_to_linear())


## вода и пена из SPRAYS [x, y, z, вид, станция, sx, sy, sz]
static func spray(d: Array) -> CPUParticles3D:
	var f: Array = FOG[d[3]]
	var out := CPUParticles3D.new()
	out.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	out.emission_box_extents = Vector3(d[5], d[6], d[7]) * U.STUD / 2.0
	var side := Vector3.DOWN if float(d[5]) > 5.0 else (Vector3.RIGHT if float(d[0]) < 0.0 else Vector3.LEFT)
	out.direction = side
	out.spread = 25.0
	out.initial_velocity_min = f[2] * 0.6 * U.STUD
	out.initial_velocity_max = f[2] * U.STUD
	out.gravity = Vector3(0, f[5] * U.STUD, 0)
	out.lifetime = f[4]
	out.amount = int(f[3] * f[4])
	var drop := SphereMesh.new()
	drop.radius = f[1] * U.STUD / 3.0
	drop.height = drop.radius * 2.0
	drop.radial_segments = 4
	drop.rings = 2
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(f[0], 0.65)
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop.material = paint
	out.mesh = drop
	out.emitting = str(d[3]) == "snow" and WorldLook.winter() # мойку включает машина, снег идёт всегда
	out.set_meta("Station", str(d[4]))
	out.position = Vector3(d[0], d[1], d[2]) * U.STUD
	return out

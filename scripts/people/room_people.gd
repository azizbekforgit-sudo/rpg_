class_name RoomPeople
extends Node
## Работники и гости заведений (server/Rooms/RoomPeople.luau, shared/Rooms/Staff.luau). Дочерний узел people.

const S := U.STUD
const FLOOR := 0.4
const SPEED := 4.5 * U.STUD ## спокойный шаг
const TICK := 0.25
## точки [x, z] в осях комнаты, studs, вход = +Z. look: 0 = лицом к входу, 90 = к +X
const STAFF := {
	"FoodShop": {
		workers = [
			{at = [15.2, 15], look = 180, sit = true}, # кассир на табурете
			{at = [-18.5, -9], look = -90, anim = "arrange"},
		],
		guests = {count = [1, 3], route = [[0, 18], [-3.5, 8], [-3.5, -3], [-3.5, 8], [8.5, 8], [9.5, 13], [5, 17], [0, 19]], stops = [3, 6]},
	},
	"Cafe": {
		workers = [
			{at = [-6, -14], look = 0}, # бариста
			{at = [-4, -5.5], look = 0, round = [[-4, -5.5], [-14, -5], [7, -5.5], [7, 5], [-9, 5.5], [7, 5], [7, -5.5]]}, # официант
		],
		guests = {count = [2, 4], chairs = [1, 2, 3, 4, 5, 6, 7, 8]},
	},
	"Laundry": {
		workers = [{at = [-15.5, 11.5], look = 180}],
		guests = {count = [1, 2], spots = [{at = [-6, -9], look = 180}, {at = [4.5, -8], look = 180}, {at = [-15, 2], look = -90}]},
	},
	"CarWash": {workers = [{at = [18.5, 0], look = -90}], guests = {count = [0, 0]}},
	"CarShowroom": {
		workers = [{at = [-26, -23], look = 0}],
		guests = {count = [1, 2], spots = [{at = [-14.5, 12], look = 180}, {at = [21.5, 23.5], look = 180}, {at = [16, 4], look = -90}]},
	},
}

var game: Game
var people: Node
var crowds := {} ## id заведения -> {people, door, voice, line, greeted}
var _wait := 0.0


func _init(owner_game: Game = null, residents: Node = null) -> void:
	game = owner_game
	people = residents


static func frame(place: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(float(place.yaw))), U.p(place.x, place.y, place.z))


static func point(place: Dictionary, x: float, z: float) -> Vector3:
	return frame(place) * (Vector3(x, FLOOR, z) * S)


static func _ahead(place: Dictionary, look: float) -> Vector3:
	return frame(place).basis * Vector3(sin(deg_to_rad(look)), 0, cos(deg_to_rad(look)))


## стулья: кнопки "sit" по порядку, поворот из SEATS
static func chairs(place: Dictionary, data: Dictionary) -> Array:
	var out := []
	for d: Array in data.get("PROMPTS", []):
		if d[3] == "sit" and out.size() < data.SEATS.size():
			var yaw := deg_to_rad(float(data.SEATS[out.size()]))
			out.append({goal = point(place, d[0], d[2]), dir = frame(place).basis * (Basis(Vector3.UP, yaw) * Vector3.FORWARD)})
	return out


## кого поставить в заведение: [{worker, goal, dir?, anim?, route?, stops?}]
static func layout(place: Dictionary, data: Dictionary) -> Array:
	var plan: Dictionary = STAFF[place.kind]
	var out := []
	for w: Dictionary in plan.workers:
		var person := {worker = true, goal = point(place, w.at[0], w.at[1]), dir = _ahead(place, w.look), anim = "sit" if w.get("sit", false) else w.get("anim", "")}
		if w.has("round"):
			person.route = w.round.map(func(p: Array) -> Vector3: return point(place, p[0], p[1]))
			person.stops = []
		out.append(person)
	var guests: Dictionary = plan.guests
	var count := randi_range(guests.count[0], guests.count[1])
	var seats := chairs(place, data) if guests.has("chairs") else []
	var free: Array = guests.get("chairs", guests.get("spots", [])).duplicate()
	for i in count:
		var person := {}
		if guests.has("route"):
			var route: Array = guests.route.map(func(p: Array) -> Vector3: return point(place, p[0], p[1]))
			person = {goal = route[0], route = route, stops = guests.stops.map(func(k: int) -> int: return k - 1), wait = (i + 1) * 6.0} # по одному
		elif not free.is_empty():
			var pick: Variant = free.pop_at(randi_range(0, free.size() - 1))
			if guests.has("chairs"):
				if pick <= seats.size():
					person = {goal = seats[pick - 1].goal, dir = seats[pick - 1].dir, anim = "sit"}
			else:
				person = {goal = point(place, pick.at[0], pick.at[1]), dir = _ahead(place, pick.look)}
		if not person.is_empty():
			person.worker = false
			out.append(person)
	return out


func _spawn(person: Dictionary) -> void:
	var models: Array = people.service_models("seller") if person.worker else []
	var opts := {keep = true}
	if person.worker:
		opts.role = "seller"
	if person.has("dir"):
		opts.yaw = atan2(-person.dir.x, -person.dir.z)
	person.id = people.spawn(models.pick_random() if not models.is_empty() else 0, person.goal, opts)
	person.scared = false
	person.step = 0
	var brain: Node = game.sys("brain") if game else null
	if person.id and brain:
		brain.direct(person.id, true) # сам по тротуарам не уходит, но пугаться умеет


func populate(room: Dictionary) -> Dictionary:
	var half: Vector2 = RoomLogic.HALF[room.place.kind]
	var crowd := {people = layout(room.place, room.data), line = 0, greeted = false,
		door = [point(room.place, 0, half.y - 4), point(room.place, 0, half.y + 8)]}
	for person: Dictionary in crowd.people:
		_spawn(person)
	return crowd


func clear(id: String) -> void:
	var crowd: Dictionary = crowds.get(id, {})
	if crowd.is_empty():
		return
	for person: Dictionary in crowd.people:
		if person.id:
			people.despawn(person.id)
	crowds.erase(id)


func live(crowd: Dictionary, person: Dictionary, dt: float) -> void:
	var npc: Variant = people.get_npc(person.id) if person.id else null
	if npc == null or npc.hp <= 0:
		return
	var brain: Node = game.sys("brain") if game else null
	if npc.state != "Walk":
		if person.worker:
			# работник не дерётся и из дома не убегает: ловим ещё на «пошатнулся»
			if brain and (npc.state in ["Flee", "Fight"] or (npc.state == "Stagger" and npc.stat != "guard")):
				brain.force(npc, "Cower", {pos = npc.pos})
		elif npc.state == "Flee" and not person.scared:
			person.scared = true
			people.move_to(person.id, crowd.door, 14 * S) # гости выбегают через дверь
		return
	person.scared = false
	if people.moving(person.id):
		return
	var goal: Vector3 = person.route[person.step] if person.has("route") else person.goal
	if npc.pos.distance_to(goal) > 0.6 * S:
		people.move_to(person.id, [goal], SPEED)
	elif person.has("route"):
		person.wait = person.get("wait", 0.0) - dt
		if person.step in person.stops:
			people.play(person.id, "arrange")
		if person.wait <= 0:
			person.step = (person.step + 1) % person.route.size()
			person.wait = 6.0 if person.step in person.stops else (10.0 if person.step == 0 else 0.0)
			people.move_to(person.id, [person.route[person.step]], SPEED)
	else:
		people.face(person.id, npc.pos + person.dir * 4.0 * S)
		if person.get("anim", "") != "" and npc.anim != person.anim:
			people.play(person.id, person.anim)


## кто вошёл, того видят и приветствуют один раз за визит
func _greet(room: Dictionary, crowd: Dictionary, pos: Vector3) -> void:
	var first: Dictionary = crowd.people[0]
	var inside := RoomLogic.gap(room.place, pos.x / S, pos.z / S) == 0 and absf(pos.y / S - room.place.y) < 12
	if inside:
		if not crowd.greeted and first.id:
			crowd.greeted = true
			var lines: Array = RoomText.HELLO.get(room.place.kind, [])
			if not lines.is_empty():
				crowd.line = (crowd.line + 1) % lines.size()
				_bubble(first.goal + Vector3.UP * 2.2, lines[crowd.line])
	elif RoomLogic.gap(room.place, pos.x / S, pos.z / S) > 12:
		crowd.greeted = false
	if first.id:
		people.look_at_point(first.id, pos if inside else null)


func _bubble(at: Vector3, text: String) -> void:
	var label := Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.004
	label.font_size = 48
	label.outline_size = 16
	label.text = preload("res://scripts/game/words.gd").t(text)
	add_child(label)
	label.global_position = at
	get_tree().create_timer(3.5).timeout.connect(label.queue_free)


## rooms: [{place, data, inside}]
func tick(rooms: Array, pos: Vector3, dt: float) -> void:
	var list := []
	for room: Dictionary in rooms:
		var plan: Dictionary = STAFF.get(room.place.kind, {})
		if not plan.is_empty() and room.inside != null: # без мебели некуда садиться
			list.append({id = room.place.id, room = room, dist = RoomLogic.gap(room.place, pos.x / S, pos.z / S),
				size = plan.workers.size() + plan.guests.count[1], have = crowds.has(room.place.id)})
	var keep := RoomLogic.choose(list)
	for id: String in crowds.keys():
		if not keep.has(id):
			clear(id)
	for item: Dictionary in list:
		if not keep.has(item.id):
			continue
		if not crowds.has(item.id):
			crowds[item.id] = populate(item.room)
		for person: Dictionary in crowds[item.id].people:
			live(crowds[item.id], person, dt)
		_greet(item.room, crowds[item.id], pos)


func _physics_process(dt: float) -> void:
	_wait += dt
	if _wait < TICK or not game or not game.is_ready or game.focus() == null:
		return
	var rooms: Node = game.sys("rooms")
	if rooms:
		tick(rooms.live, game.focus().global_position, _wait)
	_wait = 0.0

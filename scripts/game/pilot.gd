extends Node
## Кто ведёт чужие машины главы: гонится за игроком или убегает. Старое: server/Story/Pilot.

const Logic := preload("res://scripts/game/drive_logic.gd")

var game: Game
var cars: Object ## story_cars.gd
var graph: Object ## scripts/cars/road_graph.gd (порт S2)
var drivers := {}


static func load_graph() -> Object:
	var path := "res://scripts/cars/road_graph.gd"
	return load(path).new() if ResourceLoader.exists(path) else null


func hunt(name_: String, speed: float) -> void:
	_add(name_, "hunt", speed)


func flee(name_: String, speed: float) -> void:
	_add(name_, "flee", speed)


func stop(name_: String) -> void:
	_add(name_, "stop", 0.0)


func clear() -> void:
	drivers.clear()


func _add(name_: String, mode: String, speed: float) -> void:
	var car: Object = cars.get_car(name_)
	drivers[name_] = {mode = mode, speed = speed, points = [], routed = 0.0, stuck = {slow = 0.0, back = 0.0},
		flipped = 0.0, link = 0, dir = 1, center = car.global_position / U.STUD if car else Vector3.ZERO}


## где сейчас игрок: [позиция (studs), взгляд]
func _target() -> Array:
	var node := game.focus()
	var taxi: Object = cars.get_car("taxi")
	if taxi and taxi.global_position.distance_to(node.global_position) < 12.0 * U.STUD:
		node = taxi
	return [node.global_position / U.STUD, -node.global_basis.z]


## место на дороге у pos лицом по ходу toward
func on_road(pos: Vector3, toward: Vector3) -> Dictionary:
	if graph == null:
		return {}
	var near: Dictionary = graph.nearest_link(pos)
	if near.is_empty():
		return {}
	var l: Variant = graph.links[near.link]
	var a: Vector3 = graph.nodes[l.a].pos
	var b: Vector3 = graph.nodes[l.b].pos
	var dir := Logic.heading(graph, near.link, toward)
	var from := a if dir > 0 else b
	var to := b if dir > 0 else a
	var t := clampf((pos - from).dot(to - from) / (to - from).length_squared(), 0.05, 0.95)
	var lane: Array = graph.lane_point(near.link, dir, t)
	return {pos = lane[0], yaw = atan2(-lane[1].x, -lane[1].z)}


func step(name_: String, d: Dictionary, dt: float) -> void:
	var car: Object = cars.get_car(name_)
	if car == null or car.freeze and d.mode != "stop":
		return
	if cars.broken(name_) or d.mode == "stop" or graph == null:
		car.driver = "" # ручник, пока не встанет
		return
	car.driver = "story"
	var pos: Vector3 = car.global_position / U.STUD
	var look: Vector3 = -car.global_basis.z
	var target: Array = _target()
	var at: Vector3 = target[0]
	var away := Vector2(at.x - pos.x, at.z - pos.z).length()
	var hunting: bool = d.mode == "hunt"
	# перевернулась или отстала: на дорогу (охотник за спиной игрока, не на глазах)
	d.flipped = d.flipped + dt if car.global_basis.y.y < 0.3 else 0.0
	if d.flipped > 1.5 or (hunting and away > Logic.LOST):
		var flat := Vector3(target[1].x, 0, target[1].z).normalized()
		var place := on_road(at - flat * 150.0, target[1]) if hunting else on_road(pos, look)
		if not place.is_empty():
			cars.move(name_, place)
			d.flipped = 0.0
			d.points = []
			d.link = 0
		return
	var goal := at
	if hunting:
		if away < Logic.NEAR:
			d.points = []
		else:
			d.routed -= dt
			if d.routed <= 0 or d.points.is_empty():
				d.routed = 1.0
				d.points = Logic.route(graph, pos, look, at)
			while d.points.size() > 1 and Logic.passed(pos, look, d.points[0]):
				d.points.pop_front()
			goal = d.points[0] if not d.points.is_empty() else at
	else:
		if d.link == 0:
			var near: Dictionary = graph.nearest_link(pos)
			if near.is_empty():
				return
			d.link = near.link
			d.dir = Logic.heading(graph, d.link, look)
			d.points = Logic.lanes(graph, d.link, d.dir)
		while not d.points.is_empty() and Logic.passed(pos, look, d.points[0]):
			d.points.pop_front()
		if d.points.is_empty():
			var exit := Logic.flee_exit(graph, d.link, d.dir, at, d.center)
			d.link = exit.link
			d.dir = exit.dir
			d.points = Logic.lanes(graph, d.link, d.dir)
		goal = d.points[0]
	var rel: Vector3 = car.global_transform.affine_inverse() * (goal * U.STUD) / U.STUD
	var out := Logic.drive(rel.x, rel.z, car.speed / U.STUD, d.speed)
	if Logic.stuck(d.stuck, car.linear_velocity.length() / U.STUD, dt):
		out = [-1.0, -out[1]]
		d.points = [] # после заднего хода маршрут заново
		d.link = 0
	car.control(out[0], out[1], false)


func _physics_process(dt: float) -> void:
	for name_: String in drivers:
		step(name_, drivers[name_], dt)

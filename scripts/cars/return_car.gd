class_name ReturnCar
extends RefCounted
## После участка и больницы машина героя ждёт рядом, целая (план 25, задача 14).
## Своей системы нет: enter.gd зовёт remember, wanted.gd и player.gd зовут bring.

const RoadGraph := preload("res://scripts/cars/road_graph.gd")
const S := U.STUD
const FRESH := 60.0 ## с: был в машине не раньше чем за столько до ареста или смерти
const SLACK := 15.0 ## с: bring зовут уже после темноты и загрузки, их в счёт не берём
const NEAR := 6.0 ## м: ближе к герою не ставим
const FAR := 25.0 ## м
const FARTHEST := 60.0 ## м: в 25 м дороги нет (двор, здание): ищем дальше
const STEP := 3.0 ## м: шаг мест вдоль дороги

static var _id := 0 ## последняя машина героя (instance id)
static var _at := 0 ## мс: когда он в ней был последний раз
static var _marked := false ## метку "mine" двухколёсному поставили мы


## герой сел за руль или слез: машина, велосипед, скутер (вертолёт не запоминаем)
static func remember(car: Node3D) -> void:
	if car == null:
		return
	if car.get_instance_id() != _id:
		var old := instance_from_id(_id) as Node
		if _marked and old:
			old.remove_meta("mine")
		_marked = car is Bike and not car.has_meta("mine")
		if _marked: # иначе брошенный вдали скутер уберут, пока герой едет в участок
			car.set_meta("mine", true)
		_id = car.get_instance_id()
	_at = Time.get_ticks_msec()


## pos, yaw: где появился герой. Ставит его машину на дорогу рядом, чинит и поворачивает героя к ней
static func bring(game: Game, pos: Vector3, yaw: float) -> void:
	var car := instance_from_id(_id) as Node3D
	if car == null or not car.is_inside_tree() or car.is_queued_for_deletion():
		return
	if Time.get_ticks_msec() - _at > (FRESH + SLACK) * 1000.0:
		return
	var story := game.sys("story")
	if story and story.busy():
		return
	var taxi := game.sys("taxi")
	if car.has_meta("story_locked") or (taxi and taxi.get("_shield") == car): # машина миссии, такси с заказом
		return
	var player := game.sys("player")
	var size: Vector3
	var skip: Array[RID] = [(car as CollisionObject3D).get_rid(), (player as CollisionObject3D).get_rid()]
	var enter := game.sys("enter")
	if enter and enter.car_of_player() == car: # арестовали, не высадив
		enter.eject()
		player.teleport(pos, yaw) # eject ставит героя у двери, а машина ещё на месте ареста
	if car is Car:
		if car.driver != "": # уже увели
			return
		size = car.half * 2.0
	else:
		if car.rider != null:
			return
		size = Vector3(0.6, 1.4, 2.0)
	var spot := _find(game, car, pos, size, skip, NEAR, FAR)
	if spot.is_empty():
		spot = _find(game, car, pos, size, skip, FAR, FARTHEST)
	if spot.is_empty():
		push_warning("[return_car] нет свободной дороги у %s" % pos)
		return
	var turn := Basis(Vector3.UP, spot.yaw)
	if car is Car:
		car.halt()
		car.place(Transform3D(turn, spot.pos + Vector3(0, car.height, 0)))
		car.control(0.0, 0.0, false)
		car.repair()
		car.wake()
	else:
		car.global_transform = Transform3D(turn, spot.pos)
		car.speed = 0.0
		car.lying = false
		car.reset_physics_interpolation()
	var to: Vector3 = spot.pos - player.global_position
	var face := atan2(-to.x, -to.z)
	player.teleport(player.global_position, face)
	var camera := game.sys("camera")
	if camera:
		camera.set("_foot_yaw", face)


## свободное место у края дороги в кольце from..to м: ближайшее, которое видно от героя, иначе просто ближайшее
static func _find(game: Game, car: Node3D, pos: Vector3, size: Vector3, skip: Array[RID], from: float, to: float) -> Dictionary:
	var flat := Vector2(pos.x, pos.z)
	var spots: Array = [] # [расстояние, точка (м), yaw]
	for id in range(1, RoadGraph.links.size()):
		var l: Variant = RoadGraph.links[id]
		if l == null or l.len <= 0.0:
			continue
		var a: Vector3 = RoadGraph.nodes[l.a].pos * S
		var b: Vector3 = RoadGraph.nodes[l.b].pos * S
		var close := Geometry2D.get_closest_point_to_segment(flat, Vector2(a.x, a.z), Vector2(b.x, b.z))
		if close.distance_to(flat) > to + 15.0: # 15 м: полоса в стороне от оси
			continue
		var count := int(ceil(a.distance_to(b) / STEP))
		for dir: int in [1, -1]:
			var lanes := RoadGraph.lane_count(id, dir)
			if lanes == 0:
				continue
			for i in range(1, count): # концы связи это перекрёсток
				var t := float(i) / count
				var lane: Array = RoadGraph.lane_point(id, dir * lanes, t) # крайняя правая полоса
				var at: Vector3 = lane[0] * S
				var far := Vector2(at.x, at.z).distance_to(flat)
				if far >= from and far <= to:
					spots.append([far, at, atan2(-lane[1].x, -lane[1].z)])
	spots.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	var space := car.get_world_3d().direct_space_state
	var registry := game.sys("registry")
	var box := BoxShape3D.new()
	box.size = Vector3(size.x, 1.4, size.z)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.collision_mask = Layers.SOLID_MASK
	q.exclude = skip
	var hidden := {}
	for s: Array in spots:
		var at: Vector3 = s[1]
		var down := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 3.0, at + Vector3.DOWN * 8.0, Layers.CITY)
		var ground := space.intersect_ray(down)
		if ground.is_empty() or absf(ground.position.y - at.y) > 1.5: # нет земли или это крыша, мост
			continue
		at.y = ground.position.y
		if registry and registry.near(at, size.z / 2.0 + 3.0).any(func(e: Dictionary) -> bool: return e.car != car):
			continue
		q.transform = Transform3D(Basis(Vector3.UP, s[2]), at + Vector3.UP * 1.1)
		if not space.intersect_shape(q, 1).is_empty():
			continue
		var spot := {pos = at, yaw = s[2]}
		var sight := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 1.5, at + Vector3.UP, Layers.CITY)
		if space.intersect_ray(sight).is_empty():
			return spot
		if hidden.is_empty():
			hidden = spot
	return hidden

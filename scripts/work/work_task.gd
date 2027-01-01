class_name WorkTask
extends Node
## Одна рабочая задача. Наследники (build, police, fire) пишут begin, step, end и по желанию ask, buttons, bot.
## Сторож живёт здесь: пределы шагов, пропавшие и застрявшие люди и машины, далеко от цели, уборка своего.
## Шаги для игрока: steps(4) в begin, потом step_to(1, "ключ") и сразу walk_zone(...) или park_zone(...).
## step_to убирает прошлое место и ставит stage_name = ключу. Встал ли герой: in_circle() и parked().
## Держать E: каждый шаг зови ring(0..1), вокруг кнопки бежит кольцо; в ответе ask() добавь hold = true.

# ===== что можно крутить =====
const STUCK := 20.0 ## с: должен идти, а стоит
const STILL := 0.6 ## м: меньше этого за секунду значит стоит
const FAR := 600.0 ## м до цели
const FAR_FOR := 60.0 ## с: столько можно быть далеко
const AHEAD := 6.0 ## м: застрявшего ставим дальше по пути
const LET_GO := 70.0 ## м: человек ближе этого не исчезает на глазах, а становится прохожим
const LIMIT := 300.0 ## с: предел шага, если задача его не назвала
const LOADED := 60.0 ## м до героя: здесь район уже загружен, пол настоящий
const PARK_TURN := 25.0 ## градусов: насколько криво можно поставить машину
const PARK_STILL := 0.5 ## м/с: стоит
const IDLE_FOR := 20.0 ## с без дела: начальник подсказывает этот шаг
const IDLE_MOVE := 2.0 ## м: сдвинулся дальше, значит при деле
const BODY := Vector2(0.31, 1.24) ## м: капсула героя без ног (0,36 м снизу он перешагнёт)
# ==============================

var work: Work
var game: Game
var data: Dictionary = {} ## выбранный вариант из json
var id := ""
var part := 0.0 ## 0..1: какая доля уже сделана; за неё платят, если сторож кончил задачу
var over := false
var stage_name := ""
var steps_of := 0 ## сколько шагов в задаче; 0: задача без шагов
var step_no := 0
var step_key := ""
var ground_zone := {} ## место на земле: {kind = "walk"|"park", pos, r | yaw, size, any_side, done}; рисует work_ui.gd
var ring_k := -1.0 ## 0..1 кольцо удержания; -1 нет
var hiding := false ## милиция ищет героя: время шага стоит

var _limit := LIMIT
var _time := 0.0 ## с в этом шаге
var _warned := false
var _nodes: Array = []
var _stays: Array = [] ## сделанное руками: не исчезает на глазах
var _npcs := {} ## id -> {model, opts, pos, still}
var _cars := {} ## Car -> {pos, still}
var _second := 0.0
var _far := 0.0
var _ending := false
var _to_floor: Array = [] ## [узел или номер жителя, м над полом, где мерить]: ждут, пока район загрузится
var _main_checked := false
var _ring_left := 0.0
var _idle_t := 0.0
var _idle_at := Vector3.INF


# ---------- пишет наследник ----------

## поставить людей, машины, вещи; work.aim(...)
func begin() -> void:
	pass


## каждый шаг физики
func step(_dt: float) -> void:
	pass


## вызывается всегда, при любом конце. Своё через own убирать не нужно
func end() -> void:
	pass


## подсказка E: {dist, at, text, call}; {} нечего. Пешком и ближе 2,5 м
func ask(_pos: Vector3) -> Dictionary:
	return {}


## кнопки телефона: {water = "ВОДА"}
func buttons() -> Dictionary:
	return {}


## только для тестов: «дошёл», «нажал», «победил»
func bot(_action: String) -> void:
	pass


## человек пропал и поставлен заново: вернуть ему позу или дело
func restored(_npc: int) -> void:
	pass


## своя машина задачи пропала совсем
func lost_car() -> void:
	fail("car_lost")


# ---------- берёт наследник ----------

func stage(name_: String, limit_sec: float) -> void:
	stage_name = name_
	_limit = maxf(1.0, limit_sec)
	_time = 0.0
	_warned = false


## сколько шагов в задаче: на экране «2 из 4 · …»
func steps(n: int) -> void:
	steps_of = n


## шаг i из n; key: строка из lines, она же stage_name; limit: предел для сторожа. Прошлое место на земле убирается
func step_to(i: int, key: String, limit := 180.0) -> void:
	step_no = i
	step_key = key
	ground_zone = {}
	ring_k = -1.0
	_idle_t = 0.0
	stage(key, limit)
	work.goal(key)


## жёлтый круг на земле и столб света: сюда идти пешком
func walk_zone(pos: Vector3, r := 1.5) -> void:
	ground_zone = {kind = "walk", pos = floor_at(pos), r = r, raw = pos, done = false}
	work.aim(ground_zone.pos)


## синий прямоугольник: сюда ставить служебную машину носом по yaw; any_side: можно и задом
func park_zone(pos: Vector3, yaw: float, size := Vector2(3.0, 8.0), any_side := false) -> void:
	ground_zone = {kind = "park", pos = floor_at(pos), yaw = yaw, size = size, any_side = any_side, raw = pos, done = false}
	work.aim(ground_zone.pos)


func no_zone() -> void:
	ground_zone = {}


## герой пешком стоит в жёлтом круге
func in_circle() -> bool:
	var player := game.sys("player") if game else null
	if ground_zone.get("kind") != "walk" or player == null or player.seated():
		return false
	var d: Vector3 = player.global_position - ground_zone.pos
	return Vector2(d.x, d.z).length() <= ground_zone.r and absf(d.y) < 1.5


## чья машина должна встать в прямоугольник. Своя машина задачи: переопредели
func parking_car() -> Car:
	return work.car()


## служебная машина внутри прямоугольника, почти прямо и стоит
func parked() -> bool:
	var car := parking_car()
	if ground_zone.get("kind") != "park" or car == null or car.linear_velocity.length() > PARK_STILL:
		return false
	return fits(car.global_transform, ground_zone)


## пора ставить машину, а герой не в ней и не рядом с местом: пешком или в чужой
func without_car() -> bool:
	var car := parking_car()
	var enter := game.sys("enter") if game else null
	return ground_zone.get("kind") == "park" and car != null and enter != null and enter.car_of_player() != car \
		and not near(ground_zone.pos, 12.0)


## середина машины у середины прямоугольника: на глаз машина внутри
static func fits(xf: Transform3D, z: Dictionary) -> bool:
	var local := Transform3D(Basis(Vector3.UP, z.yaw), z.pos).affine_inverse() * xf.origin
	if absf(local.x) > z.size.x * 0.4 or absf(local.z) > z.size.y * 0.25 or absf(local.y) > 3.0:
		return false
	var nose := -xf.basis.z
	var turn := absf(angle_difference(atan2(-nose.x, -nose.z), z.yaw))
	return turn <= deg_to_rad(PARK_TURN) or z.any_side and PI - turn <= deg_to_rad(PARK_TURN)


## настоящий пол или земля под точкой: луч вниз с 2 м над ней. Район не загружен: точка как есть
func floor_at(pos: Vector3) -> Vector3:
	var hit := _floor(pos)
	return hit.position if hit else pos


func _floor(pos: Vector3) -> Dictionary:
	var cars := game.sys("cars") as Node3D if game else null
	if cars == null or not cars.is_inside_tree():
		return {}
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 2.0, pos + Vector3.DOWN * 8.0, Layers.CITY)
	return cars.get_world_3d().direct_space_state.intersect_ray(q)


## в точке можно стоять: под ней пол, капсула героя не в стене. Далеко от героя город не загружен: верим
func reach(pos: Vector3) -> bool:
	if not near(pos, LOADED):
		return true
	var hit := _floor(pos)
	if not hit or hit.normal.y < 0.6:
		return false
	var body := CapsuleShape3D.new()
	body.radius = BODY.x
	body.height = BODY.y
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = body
	q.transform = Transform3D(Basis(), hit.position + Vector3.UP * (0.36 + BODY.y / 2.0))
	q.collision_mask = Layers.CITY | Layers.PROPS
	return (game.sys("cars") as Node3D).get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## к точке можно подойти: стоять можно в ней самой или рядом. Цель бывает и вещью: прилавок, машина
func reach_near(pos: Vector3) -> bool:
	if reach(pos):
		return true
	for r: float in [1.2, 2.4, 4.0]:
		for i in 8:
			if reach(pos + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 8.0) * r):
				return true
	return false


## вещь или человек встанет на настоящий пол: сейчас, а если район ещё не загружен, когда герой подъедет.
## probe: точка рядом, если под самой вещью луч упрётся в её же крышу
func on_ground(what: Variant, above := 0.0, probe := Vector3.INF) -> void:
	_to_floor.append([what, above, probe])


## кольцо удержания E, 0..1. Звать каждый шаг, пока держат: перестал звать, кольцо гаснет
func ring(k: float) -> void:
	ring_k = clampf(k, 0.0, 1.0)
	_ring_left = 0.15


func own(node: Node) -> Node:
	if node != null and node not in _nodes:
		_nodes.append(node)
		if node.get_parent() == null:
			add_child(node)
	return node


## своя вещь, которая после задачи остаётся, пока герой рядом
func stays(node: Node) -> Node:
	own(node)
	if node != null and node not in _stays:
		_stays.append(node)
	return node


func own_npc(npc: int) -> int:
	var people := game.sys("people") if game else null
	var n: Variant = people.get_npc(npc) if people else null
	if n != null:
		n.keep = true # уличная уборка его не трогает
		_npcs[npc] = {model = n.model, pos = n.pos, still = 0.0,
			opts = {role = n.role, stat = n.stat, keep = true, story = n.story, safe = n.safe, wear = n.wear, scale = n.scale, yaw = n.yaw}}
	return npc


## больше не наш: сторож его не ищет, end не убирает
func free_npc(npc: int) -> void:
	_npcs.erase(npc)


func own_car(car: Car) -> Car:
	if car != null:
		car.set_meta("work_task_car", true)
		_cars[car] = {pos = car.global_position if car.is_inside_tree() else car.position, still = 0.0}
	return car


func finish(k := 1.0, note := "") -> void:
	if not over:
		over = true
		work.task_over(self, true, k, note)


func fail(why: String) -> void:
	if not over:
		over = true
		work.task_over(self, false, 0.0, why)


## герой или его машина ближе r
func near(pos: Vector3, r: float) -> bool:
	var me := game.focus() if game else null
	return me != null and Vector2(me.global_position.x - pos.x, me.global_position.z - pos.z).length() <= r


## место из json: [x, z] или [x, y, z] в метрах -> точка на земле
func spot(p: Array) -> Vector3:
	return work.spot(p)


# ---------- зовёт work.gd ----------

func tick(dt: float) -> void:
	if over:
		return
	_settle()
	if over:
		return
	_ring_left -= dt
	if _ring_left <= 0.0:
		ring_k = -1.0
	step(dt)
	if over:
		return
	if ground_zone.get("kind") == "park":
		ground_zone.done = parked()
	_idle(dt)
	if not hiding:
		_time += dt
	if _time > _limit:
		_time = 0.0
		if _warned: # второй раз: конец миром, платим за сделанное
			over = true
			work.task_over(self, true, clampf(part, 0.0, 1.0), "timeout")
			return
		_warned = true
		work.hint()
	_second += dt
	if _second >= 1.0:
		_check(_second)
		_second = 0.0


## убрать всё своё. Двойной вызов не страшен
func clean() -> void:
	if _ending:
		return
	_ending = true
	end()
	var hands: Node = game.sys("things").get("hands") if game and game.sys("things") else null
	if hands and is_instance_valid(hands.held) and hands.held in _nodes:
		hands.drop()
	var me := game.focus() if game else null
	for node: Variant in _nodes:
		if not is_instance_valid(node):
			continue
		if node in _stays and node is Node3D and me != null and node.is_inside_tree() and not game.testing and node.visible \
				and me.global_position.distance_to(node.global_position) < Work.KEEP_NEAR:
			work.linger(node, id)
		else:
			node.queue_free()
	_nodes.clear()
	_stays.clear()
	for npc: int in _npcs.keys():
		_leave_npc(npc)
	_npcs.clear()
	for car: Variant in _cars.keys():
		if is_instance_valid(car):
			work.leave_car(car)
	_cars.clear()


# ---------- пол и простой ----------

## район загрузился: люди, вещи и место на земле встают на настоящий пол, главная точка проверяется один раз
func _settle() -> void:
	if ground_zone.has("raw") and near(ground_zone.raw, LOADED):
		var hit := _floor(ground_zone.raw)
		if hit:
			ground_zone.pos = hit.position
			ground_zone.erase("raw")
			work.aim(ground_zone.pos)
	for l: Array in _to_floor.duplicate():
		var n: Variant = game.sys("people").get_npc(l[0]) if l[0] is int else null
		var node: Node3D = l[0] if l[0] is Node3D and is_instance_valid(l[0]) else null
		if n == null and node == null:
			_to_floor.erase(l)
			continue
		var at: Vector3 = n.pos if n != null else (node.global_position if l[2] == Vector3.INF else l[2])
		if not near(at, LOADED):
			continue
		var hit := _floor(at)
		if not hit: # столкновения ещё строятся
			continue
		_to_floor.erase(l)
		if n != null:
			game.sys("people").place(l[0], hit.position, n.yaw)
		else:
			node.global_position.y = hit.position.y + l[1]
	if _main_checked or not data.get("at") is Array or data.at.size() < 2:
		return
	var main := spot(data.at)
	if not near(main, LOADED * 0.6) or not _floor(main):
		return
	_main_checked = true
	if not reach_near(main):
		work.bad_variant(self, main)


## стоит 20 с без дела: подсказка именно этого шага
func _idle(dt: float) -> void:
	var me := game.focus() if game else null
	if me == null or ring_k >= 0.0 or hiding or work.goal_at() == null:
		_idle_t = 0.0
		return
	if _idle_at == Vector3.INF or me.global_position.distance_to(_idle_at) > IDLE_MOVE:
		_idle_at = me.global_position
		_idle_t = 0.0
		return
	_idle_t += dt
	if _idle_t >= IDLE_FOR:
		_idle_t = -IDLE_FOR # второй раз не раньше чем через 40 с
		work.hint()


# ---------- сторож ----------

func _check(dt: float) -> void:
	var player := game.sys("player") if game else null
	if player and player.hp <= 0:
		fail("down")
		return
	var goal: Variant = work.goal_at()
	var me := game.focus() if game else null
	if goal != null and me != null:
		var d := Vector2(me.global_position.x - goal.x, me.global_position.z - goal.z).length()
		_far = _far + dt if d > maxf(FAR, work.goal_from + 200.0) else 0.0 # цель бывает и в 2 км: далеко значит уехал от неё
		if hiding: # уходит от милиции: не считаем
			_far = 0.0
		if _far >= FAR_FOR:
			fail("far")
			return
	for npc: int in _npcs.keys():
		_check_npc(npc, dt)
	for car: Variant in _cars.keys():
		if not is_instance_valid(car):
			_cars.erase(car)
			lost_car()
			return
		_check_car(car, dt)


func _check_npc(npc: int, dt: float) -> void:
	var people := game.sys("people")
	if people == null:
		return
	var had: Dictionary = _npcs[npc]
	var n: Variant = people.get_npc(npc)
	if n == null: # пропал: тот же человек под тем же номером на последнем месте
		var again: int = people.spawn(had.model, had.pos, had.opts)
		if again == 0:
			return
		n = people._npcs[again]
		people._npcs.erase(again)
		n.id = npc
		people._npcs[npc] = n
		restored(npc)
		return
	if n.hp <= 0 or n.seat >= 0:
		had.still = 0.0
		return
	if n.pos.y < -15.0:
		people.place(npc, _safe(had.pos), n.yaw)
		restored(npc)
		return
	var moved := Vector2(n.pos.x - had.pos.x, n.pos.z - had.pos.z).length()
	had.pos = n.pos
	had.still = had.still + dt if people.moving(npc) and moved < STILL * dt else 0.0
	if had.still >= STUCK:
		had.still = 0.0
		var rest: Array = n.path.slice(n.at)
		var speed: float = n.speed
		var to: Vector3 = rest[0]
		var way := Vector3(to.x - n.pos.x, 0, to.z - n.pos.z)
		var at: Vector3 = to if way.length() <= AHEAD else n.pos + way.normalized() * AHEAD
		people.place(npc, _safe(at), n.yaw)
		people.move_to(npc, rest, speed)


## машина с метой goes должна ехать: стоит, ставим на дорогу впереди
func _check_car(car: Car, dt: float) -> void:
	var had: Dictionary = _cars[car]
	var moved := car.global_position.distance_to(had.pos)
	had.pos = car.global_position
	had.still = had.still + dt if car.get_meta("goes", false) and moved < STILL * dt else 0.0
	if had.still < STUCK and car.global_position.y > -15.0:
		return
	had.still = 0.0
	var cars := game.sys("cars")
	if cars == null:
		return
	var road: Dictionary = cars.road_under(car.global_position - car.global_basis.z * AHEAD * 2.0)
	if not road.is_empty():
		car.halt()
		car.place(Transform3D(Basis(Vector3.UP, road.yaw), road.pos + Vector3(0, car.height, 0)))


## на земле и не под картой
func _safe(at: Vector3) -> Vector3:
	return work.ground(at) if at.y > -15.0 else work.ground(FootGraph.pos[FootGraph.nearest(at)])


func _leave_npc(npc: int) -> void:
	var people := game.sys("people") if game else null
	var brain := game.sys("brain") if game else null
	if brain:
		brain.release(npc)
	var n: Variant = people.get_npc(npc) if people else null
	if n == null:
		return
	var me := game.focus()
	if game.testing or n.hp <= 0 or n.wear != "" or me == null or me.global_position.distance_to(n.pos) > LET_GO:
		people.despawn(npc)
		return
	if n.seat >= 0:
		people.unseat(npc, n.ride.global_position + n.ride.global_basis.x * 2.0 if is_instance_valid(n.ride) else n.pos)
	n.anim = ""
	n.story = false
	n.safe = false
	n.keep = false

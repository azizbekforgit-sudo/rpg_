class_name WorkTask
extends Node
## Одна рабочая задача. Наследники (build, police, fire) пишут begin, step, end и по желанию ask, buttons, bot.
## Сторож живёт здесь: пределы шагов, пропавшие и застрявшие люди и машины, далеко от цели, уборка своего.

# ===== что можно крутить =====
const STUCK := 20.0 ## с: должен идти, а стоит
const STILL := 0.6 ## м: меньше этого за секунду значит стоит
const FAR := 600.0 ## м до цели
const FAR_FOR := 60.0 ## с: столько можно быть далеко
const AHEAD := 6.0 ## м: застрявшего ставим дальше по пути
const LET_GO := 70.0 ## м: человек ближе этого не исчезает на глазах, а становится прохожим
const LIMIT := 300.0 ## с: предел шага, если задача его не назвала
# ==============================

var work: Work
var game: Game
var data: Dictionary = {} ## выбранный вариант из json
var id := ""
var part := 0.0 ## 0..1: какая доля уже сделана; за неё платят, если сторож кончил задачу
var over := false
var stage_name := ""

var _limit := LIMIT
var _time := 0.0 ## с в этом шаге
var _warned := false
var _nodes: Array = []
var _npcs := {} ## id -> {model, opts, pos, still}
var _cars := {} ## Car -> {pos, still}
var _second := 0.0
var _far := 0.0
var _ending := false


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


func own(node: Node) -> Node:
	if node != null and node not in _nodes:
		_nodes.append(node)
		if node.get_parent() == null:
			add_child(node)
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
	step(dt)
	if over:
		return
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
	for node: Variant in _nodes:
		if is_instance_valid(node):
			node.queue_free()
	_nodes.clear()
	for npc: int in _npcs.keys():
		_leave_npc(npc)
	_npcs.clear()
	for car: Variant in _cars.keys():
		if is_instance_valid(car):
			work.leave_car(car)
	_cars.clear()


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

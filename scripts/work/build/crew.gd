extends BuildTask
## Бригада: микроавтобус, две остановки по двое рабочих, вернуться до начала работы.

# ===== что можно крутить =====
const STOP_AT := 16.0 ## м от рабочих: ближе они идут к машине
const SLOW := 0.8 ## м/с
const BOARD := 3.4 ## м до борта: сел
const PATIENCE := 12.0 ## с: дольше идти не заставляем
const PACE := 7.5 ## м/с: из неё время на дорогу
const SPARE := 70.0 ## с сверху
const CURVE := 1.35 ## дорога длиннее прямой
const LATE := 0.5 ## доля платы, если опоздал
const JOKE_IN := [14.0, 22.0] ## с
# ==============================
const LOOKS := [65, 72, 96, 131]

var van: Car
var stops: Array = [] ## точки двух остановок
var crew: Array = [] ## [{id, stop, aboard, wait}]
var phase := "get"
var late := false

var _joke := 10.0
var _jokes: Array = []
var _hat := 0.0
var _greeted := {}
var _shown := -2 ## что показывает место на земле: -1 дверь, 0–1 остановка, 2 стройка


func begin() -> void:
	site = find_site()
	where = site.pick(int(data.get("site", 0)))
	van = _spawn_van()
	for p: Array in data.get("stops", [])[where]:
		stops.append(spot(p))
	var people := game.sys("people")
	for i in 4:
		var s := i / 2
		var id: int = people.spawn(LOOKS[i], work.ground(stops[s] + Vector3(0.6 if i % 2 else -0.6, 0, 0.3 * (i % 2))), {keep = true, story = true, safe = true})
		if id == 0:
			continue
		own_npc(id)
		var brain := game.sys("brain")
		if brain:
			brain.hold(id)
		people.play(id, "wave")
		crew.append({id = id, stop = s, aboard = false, wait = 0.0})
	_jokes = range(1, 6)
	for i in int(data.get("joke", 0)):
		_jokes.push_back(_jokes.pop_front())
	var home := at("zone")
	var road: float = home.distance_to(stops[0]) + stops[0].distance_to(stops[1]) + stops[1].distance_to(home)
	work.clock(road * CURVE / PACE + SPARE)
	steps(4)
	_next()


## первое свободное место на площадке
func _spawn_van() -> Car:
	var cars := game.sys("cars")
	var place := at("zone")
	for p: Variant in ["zone", "truck", [-12.0, 0.1, 6.0]]:
		if cars.nearest(at(p), 7.0) == null:
			place = at(p)
			break
	var car: Car = cars.spawn("van", place, site.yaw(where, 90.0))
	return own_car(car)


func inside() -> int:
	return crew.filter(func(c: Dictionary) -> bool: return c.aboard).size()


## остановка, где ещё ждут; -1 все в машине
func _stop() -> int:
	for c: Dictionary in crew:
		if not c.aboard:
			return c.stop
	return -1


func _next() -> void:
	var s := _stop()
	part = 0.2 * inside()
	_shown = -2
	if s < 0:
		phase = "back"
	_guide()


func parking_car() -> Car:
	return van


func _aboard() -> bool:
	var enter := game.sys("enter")
	return enter == null or enter.car_of_player() == van


## шаг и место на земле: пешком к двери автобуса, за рулём к остановке или на стройку
func _guide() -> void:
	var want := -1 if not _aboard() else (2 if phase == "back" else _stop())
	if want == _shown:
		return
	_shown = want
	if want == -1:
		step_to(1, "sit_van", 420.0)
		walk_zone(work.ground(van.global_transform * Vector3(-van.half.x - 0.9, 0, van.seats[van.driver_seat()].pos.z)))
	elif want == 2:
		step_to(4, "back_crew", 420.0)
		park_here(where, "zone", van)
	else:
		step_to(2 + want, "pick_crew", 420.0)
		work.goal("pick_crew", inside(), crew.size())
		var road := PoliceTask.curb(stops[want])
		park_zone(road.pos if not road.is_empty() else stops[want], road.get("yaw", 0.0), room_for(van), true)


## E у автобуса сажает за руль: своя подсказка, чтобы не спорила с чужими машинами
func ask(pos: Vector3) -> Dictionary:
	if not is_instance_valid(van) or _aboard():
		return {}
	var door := van.global_transform * Vector3(-van.half.x - 0.9, 0, van.seats[van.driver_seat()].pos.z)
	return prompt(pos, door, "sit_van", func() -> void: game.sys("enter").enter(van))


func restored(npc: int) -> void:
	game.sys("people").play(npc, "wave")


func _free_seat() -> int:
	var people := game.sys("people")
	for i in van.seats.size():
		if not van.seats[i].driver and not people.seat_taken(van, i):
			return i
	return -1


func go(dt: float) -> void:
	if not is_instance_valid(van):
		return
	if not late and work.clock_left <= 0.0:
		late = true
		work.say("mason", "crew_late")
	_guide()
	_hat -= dt
	if _hat <= 0.0:
		_hat = 0.5
		for c: Dictionary in crew:
			site.put_hat(c.id, "helmet")
	if phase == "get":
		_board(dt)
	else:
		_home()
	if inside() > 0 and not over:
		_joke -= dt
		if _joke <= 0.0 and not _jokes.is_empty():
			_joke = randf_range(JOKE_IN[0], JOKE_IN[1])
			var n: int = _jokes.pop_front()
			work.say("mason" if n % 2 == 0 else "worker", "joke_%d" % n)


func _board(dt: float) -> void:
	var people := game.sys("people")
	var s := _stop()
	var near_ := van.global_position.distance_to(stops[s]) < STOP_AT
	if near_ and not _greeted.has(s):
		_greeted[s] = true
		work.say("worker", "crew_wait" if absf(van.speed) > SLOW else "crew_in")
	for c: Dictionary in crew:
		if c.aboard or c.stop != s:
			continue
		var n: Variant = people.get_npc(c.id)
		if n == null:
			continue
		if not near_ or absf(van.speed) > SLOW:
			if people.moving(c.id):
				people.stop(c.id)
				people.play(c.id, "wave")
			c.wait = 0.0
			continue
		var side: Vector3 = work.ground(van.global_transform * Vector3((1.0 if (van.global_transform.affine_inverse() * n.pos).x > 0.0 else -1.0) * (van.half.x + 0.8), 0, 0))
		if c.wait == 0.0:
			people.move_to(c.id, BuildDetour.path(n.pos, side, [BuildDetour.car_box(van)]), 2.6) # вокруг автобуса, а не сквозь
		c.wait += dt
		if Vector2(n.pos.x - van.global_position.x, n.pos.z - van.global_position.z).length() < BOARD or c.wait > PATIENCE:
			var seat := _free_seat()
			if seat < 0:
				continue
			people.ride(c.id, van, seat)
			c.aboard = true
			sound("land", van.global_position, 0.4)
			_next()


func _home() -> void:
	var l := site.local(where, van.global_position)
	if absf(l.x) > 21.0 or absf(l.z) > 21.0 or absf(van.speed) > SLOW:
		return
	var people := game.sys("people")
	for i in crew.size():
		people.unseat(crew[i].id, work.ground(van.global_transform * Vector3((van.half.x + 0.9) * (1.0 if i % 2 else -1.0), 0, -0.8 + (i / 2) * 1.4)))
	if not late:
		work.say("worker", "crew_end")
	var ids: Array = crew.map(func(c: Dictionary) -> int: return c.id)
	for id: int in ids: # остаются на стройке работать, а не расходятся по городу
		free_npc(id)
	site.hire(where, ids)
	crew.clear()
	site.add(where)
	finish(LATE if late else 1.0)


func stop() -> void:
	for c: Dictionary in crew:
		site.bare(c.id)


func bot(action: String) -> void:
	if action != "дошёл":
		return
	var to: Variant = work.goal_at()
	if to != null:
		van.global_position = to + Vector3(3, van.height, 0)
		game.sys("player").global_position = to + Vector3(6, 0, 0)

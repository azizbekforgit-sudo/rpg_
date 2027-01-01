extends Node
## Поводы заговорить (план 11, пункт 25): телефон, погода, свидетели, такси, проезд на красный.
## Болтовню пар ведёт npc_brain.gd, водителей после удара traffic.gd.

const Core := preload("res://scripts/cars/traffic_core.gd")
const Road := preload("res://scripts/cars/road_graph.gd")
const CALM := ["Walk", "Job", "Watch", "Talk"]
const SEE := 25.0 ## м: дальше события не видят
const SEE_GAP := 8.0 ## с между репликами об одном и том же
const WITNESSES := 6
const WATCH_TIME := 10.0 ## с смотрят и расходятся
const PHONE_GAP := 9.0 ## с: один человек по телефону не чаще
const TAXI_WAIT := 3.0
const TAXI_REACH := 10.0
const RED_GAP := 15.0
const CRASH_DV := 4.0 ## м/с: слабее не авария

var game: Game
var people: Node
const HORN_FAR := 25.0 ## м: дальше гудок не про них
const HORN_NEAR := 14.0

var _queue: Array = [] ## [{at, fn}]
var _next := {} ## повод -> не раньше этого времени
var _phoned := {} ## id -> когда можно снова
var _car: Car = null
var _stood := 0.0 ## с такси стоит
var _greeted := false
var _way := 0 ## связь * 2 + направление под машиной игрока
var _left := 0.0 ## м бампера до узла на прошлом шаге
var _tick := 0.0


func _init(owner_game: Game, residents: Node) -> void:
	game = owner_game
	people = residents


func _ready() -> void:
	var brain: Node = game.sys("brain")
	if brain:
		brain.bus.raw.connect(_on_event)
	var props: Node = game.sys("props")
	if props and props.has_signal("knocked"):
		props.knocked.connect(_on_knocked)
	_next.weather = people.now() + randf_range(40.0, 90.0)


func _on_event(s: Dictionary) -> void:
	match s.kind:
		"carHit":
			_crash(s.pos)
		"fight", "hit":
			_see("see_fight", s.pos)


func _on_knocked(kind: String, pos: Vector3, _kg: float, _speed: float) -> void:
	for word: String in ["signal", "sign", "light", "lamp", "post", "pole", "billboard"]:
		if word in kind:
			_see("see_pole", pos)
			return


func _on_car_crashed(car: Car, _other: Object, _zone: String, dv: float) -> void:
	if dv >= CRASH_DV:
		_crash(car.global_position)


## спокойные пешеходы у точки, ближние первыми
func _around(pos: Vector3, r: float) -> Array:
	var brain: Node = game.sys("brain")
	return people.near(pos, r).filter(func(n: Variant) -> bool:
		return n.seat < 0 and not n.story and n.hp > 0 and n.state in CALM and not _on_duty(n) and not (brain and brain.is_held(n)))


func _later(sec: float, fn: Callable) -> void:
	_queue.append({at = people.now() + sec, fn = fn})


## один-два человека рядом говорят об увиденном
func _see(reason: String, pos: Vector3) -> void:
	if people.now() < _next.get(reason, 0.0):
		return
	var list := _around(pos, SEE)
	if list.is_empty():
		return
	_next[reason] = people.now() + SEE_GAP
	var wait := 0.0
	for i in mini(list.size(), randi_range(1, 2)):
		var id: int = list[i].id
		wait += randf_range(0.5, 1.5) if i == 0 else 4.5
		_later(wait, func() -> void:
			if _calm(id):
				people.face(id, pos)
				people.speak(id, reason))


func _calm(id: int) -> bool:
	var n: Variant = people.get_npc(id)
	return n != null and n.seat < 0 and n.hp > 0 and n.state in CALM and not _on_duty(n)


## милиционер только что гнался или задерживал: не до разговоров
func _on_duty(n: Variant) -> bool:
	return n.stat == "cop" and n.afraid_until > people.now()


## авария: поворачиваются, каждый третий снимает на телефон, через 10 с расходятся
func _crash(pos: Vector3) -> void:
	if people.now() < _next.get("witness", 0.0):
		return
	_next.witness = people.now() + WATCH_TIME
	var brain: Node = game.sys("brain")
	var list := _around(pos, SEE).slice(0, WITNESSES)
	for i in list.size():
		var id: int = list[i].id
		var films := i % 3 == 2
		_later(randf_range(0.5, 1.5), func() -> void:
			if brain and _calm(id):
				brain.force(id, "Watch", {pos = pos, enemy = {}, duration = WATCH_TIME})
				if films:
					people.play(id, "photo"))
	_see("see_crash", pos)


func _physics_process(dt: float) -> void:
	if not game.is_ready:
		return
	var enter: Node = game.sys("enter")
	var car: Car = enter.car_of_player() if enter else null
	if car != _car:
		if is_instance_valid(_car) and _car.crashed.is_connected(_on_car_crashed):
			_car.crashed.disconnect(_on_car_crashed)
		_car = car
		_stood = 0.0
		_greeted = false
		_way = 0
		if car:
			car.crashed.connect(_on_car_crashed)
	if car:
		_red_run(car)
		if InputMap.has_action("horn") and Input.is_action_just_pressed("horn"):
			_horn(car)
	_tick += dt
	if _tick < 0.5:
		return
	var passed := _tick
	_tick = 0.0
	var now: float = people.now()
	var due := _queue.filter(func(q: Dictionary) -> bool: return q.at <= now)
	_queue = _queue.filter(func(q: Dictionary) -> bool: return q.at > now)
	for q: Dictionary in due:
		q.fn.call()
	var focus := game.focus()
	if not focus:
		return
	_on_phone(focus.global_position, now)
	_weather(focus.global_position, now)
	_taxi(car, passed, now)


## гудок: кто на дороге перед машиной, убегает на тротуар и ругается; кто рядом, оборачивается
func _horn(car: Car) -> void:
	var brain: Node = game.sys("brain")
	var at := car.global_position
	var look := -car.global_basis.z
	for n: Variant in _around(at, HORN_FAR):
		var to: Vector3 = n.pos - at
		if FootGraph.on_road(n.pos) and to.dot(look) > 0.0:
			if brain and not n.follows:
				brain.force(n.id, "Argue", {pos = at, enemy = {kind = "player", id = 1}, duration = 2.0})
		elif to.length() < HORN_NEAR and n.bench == null:
			var id: int = n.id
			people.look_at_point(id, at)
			_later(2.0, func() -> void: people.look_at_point(id))


## кто достал телефон без дела, тот по нему говорит
func _on_phone(pos: Vector3, now: float) -> void:
	for n: Variant in _around(pos, SEE):
		if n.state in ["Walk", "Job"] and n.shown_anim(now) == "phone" and now >= _phoned.get(n.id, 0.0):
			_phoned[n.id] = now + PHONE_GAP
			people.speak(n.id, "phone_talk")
			return


## n фразы по времени суток: 1 жара, 2 вечер, 3 ночь, 4 утро; 0: зимой днём и ночью такой фразы нет
static func sky(hour: float) -> int:
	if WorldLook.winter() and not (hour >= 5.0 and hour < 10.0) and not (hour >= 17.0 and hour < 21.0):
		return 0
	if hour >= 5.0 and hour < 10.0:
		return 4
	if hour >= 10.0 and hour < 17.0:
		return 1
	return 2 if hour >= 17.0 and hour < 21.0 else 3


func _weather(pos: Vector3, now: float) -> void:
	if now < _next.weather or sky(people.hour()) == 0:
		return
	var list := _around(pos, 15.0).filter(func(n: Variant) -> bool: return n.state != "Talk")
	if list.is_empty():
		return
	if people.speak(list.pick_random().id, "weather", sky(people.hour())):
		_next.weather = now + randf_range(40.0, 90.0)


## такси встало рядом с человеком
func _taxi(car: Car, dt: float, now: float) -> void:
	if not car or car.kind != "taxi":
		return
	if absf(car.speed) > 3.0:
		_greeted = false
	_stood = _stood + dt if absf(car.speed) < 0.5 else 0.0
	if _greeted or _stood < TAXI_WAIT or now < _next.get("hello_taxi", 0.0):
		return
	var fare: Node = game.sys("street_fare") # просит отвезти только тот, кого можно посадить
	var who: int = fare.waiting().get("id", 0) if fare else 0
	var list := _around(car.global_position, TAXI_REACH).filter(func(n: Variant) -> bool: return n.id == who)
	if list.is_empty():
		return
	if people.speak(list[0].id, "hello_taxi"):
		people.face(list[0].id, car.global_position)
		_greeted = true
		_next.hello_taxi = now + 30.0


## бампер игрока пересёк стоп-линию, когда его подъезду горел красный
func _red_run(car: Car) -> void:
	var signals: Node = game.sys("signals")
	if not signals or car.linear_velocity.length() < 2.0:
		return
	var bumper := car.global_position - car.global_basis.z * car.half.z
	var got := Road.nearest_link(bumper / U.STUD)
	if got.is_empty():
		_way = 0
		return
	var link: Dictionary = Road.links[got.link]
	var a: Vector3 = Road.nodes[link.a].pos * U.STUD
	var b: Vector3 = Road.nodes[link.b].pos * U.STUD
	var along := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
	var dir := 1 if car.linear_velocity.dot(along) > 0.0 else -1
	var ahead: Vector3 = b if dir > 0 else a
	var left := Vector3(ahead.x - bumper.x, 0, ahead.z - bumper.z).dot(along * dir)
	var way: int = got.link * 2 + (1 if dir > 0 else 0)
	var stop: float = signals.way_stop(got.link, dir)
	if way == _way and stop > 0.0 and _left > stop and left <= stop and signals.way_light(got.link, dir) == "red":
		var wanted: Node = game.sys("wanted")
		if wanted and wanted.has_method("red_light"): # штраф, если рядом патруль
			wanted.red_light(car.global_position)
		_shout_red(car)
	_way = way
	_left = left


## кричит ближний водитель, нет его: прохожий
func _shout_red(car: Car) -> void:
	var now: float = people.now()
	if now < _next.get("red_run", 0.0):
		return
	var drivers: Array = people.near(car.global_position, 30.0).filter(func(n: Variant) -> bool:
		return n.seat >= 0 and n.ride != car and is_instance_valid(n.ride) and n.ride.seats[n.seat].driver)
	var list := drivers if not drivers.is_empty() else _around(car.global_position, 20.0)
	if not list.is_empty() and people.speak(list[0].id, "red_run"):
		_next.red_run = now + RED_GAP

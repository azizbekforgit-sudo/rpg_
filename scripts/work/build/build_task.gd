class_name BuildTask
extends WorkTask
## Общее для задач стройки: площадка, руки, медленный шаг с грузом, «держи E», бот.

# ===== что можно крутить =====
const REACH := 2.5 ## м
const HEAVY := 0.6 ## шаг с грузом от обычного
# ==============================

var site: BuildSite
var where := 0 ## площадка, на которой работаем
var bag: Node3D ## что герой несёт для этой задачи

var _press := 0.0 ## бот держит E ещё столько секунд
var _slow := false


## здание работы; в проверке без города создаём сами
func find_site() -> BuildSite:
	var got: Variant = work.worlds.get("build")
	if got is BuildSite and is_instance_valid(got):
		return got
	var one := BuildSite.new()
	one.work = work
	one.game = game
	work.worlds["build"] = one
	work.add_child(one)
	one.start()
	return one


func at(p: Variant) -> Vector3:
	return site.at(where, p)


func show_text(text: String) -> void:
	work.line_goal = [text, -1, -1]


## строка E у точки или в жёлтом круге шага; далеко: {}
func prompt(pos: Vector3, p: Vector3, line: String, call: Callable, reach_ := REACH, hold := false) -> Dictionary:
	var d := Vector2(pos.x - p.x, pos.z - p.z).length()
	return {dist = d, at = p + Vector3.UP, text = work.text_of(line), call = call, hold = hold} if d <= reach_ or in_circle() else {}


## куда ставить машину: прямоугольник по её размеру, вдоль проезда площадки, любой стороной
func park_here(i: int, p: Variant, car: Car) -> void:
	park_zone(site.at(i, p), site.yaw(i, 90.0), room_for(car), true)


static func room_for(car: Car) -> Vector2:
	return Vector2(maxf(3.4, car.half.x * 2.0 + 1.2), car.half.z * 2.0 + 1.6)


func nothing() -> void:
	pass


## E или большая кнопка телефона нажата и держится
func holding() -> bool:
	return _press > 0.0 or Input.is_action_pressed("interact")


func hero() -> Vector3:
	return game.sys("player").global_position


## герой пешком и ближе r или в жёлтом круге шага
func beside(p: Vector3, r := REACH) -> bool:
	var h := hero()
	return not game.sys("player").seated() and (Vector2(h.x - p.x, h.z - p.z).length() <= r or in_circle())


func hands() -> Node:
	var things := game.sys("things")
	return things.hands if things else null


## взять в руки одну или несколько одинаковых вещей
func take(what: String, n := 1, lift := 0.2) -> void:
	bag = Node3D.new()
	own(bag)
	for i in n:
		var one := site.prop(what)
		one.position.y = i * lift
		bag.add_child(one)
	var h := hands()
	if h:
		h.carry(bag)


## несёт ли ещё; вещь могли отнять: сел в машину, упал
func carrying() -> bool:
	if bag == null:
		return false
	var h := hands()
	if not is_instance_valid(bag) or bag.is_queued_for_deletion() or h == null or h.held != bag or game.sys("player").seated():
		if h and is_instance_valid(bag) and h.held == bag:
			h.drop()
		bag = null
		return false
	return true


func put_away() -> void:
	var h := hands()
	if h and is_instance_valid(bag) and h.held == bag:
		h.drop()
	bag = null


## с грузом медленно, и бег не помогает
func slow(on: bool, k := HEAVY) -> void:
	var player := game.sys("player")
	if on:
		player.gun_pace = k / (player.SPRINT if Input.is_action_pressed("sprint") else 1.0)
	elif _slow:
		player.gun_pace = 1.0
	_slow = on


func sound(what: String, p: Vector3, volume := 0.7) -> void:
	var sounds := game.sys("sounds")
	if sounds:
		sounds.play(what, p, volume)


## ближний рабочий для реплики
func mate() -> String:
	var ids: Array = site.workers(where, 1)
	return "worker" if ids.is_empty() else str(ids[0])


func step(dt: float) -> void:
	_press = maxf(0.0, _press - dt)
	go(dt)


## шаг наследника
func go(_dt: float) -> void:
	pass


func end() -> void:
	if site == null:
		return
	slow(false)
	put_away()
	var h := hands()
	if h:
		h.arms({})
	stop()
	site.back_to_work(where)


## уборка наследника
func stop() -> void:
	pass


func bot(action: String) -> void:
	var player := game.sys("player")
	match action:
		"дошёл":
			var to: Variant = work.goal_at()
			if to != null:
				player.global_position = to
		"нажал":
			_press = 0.45
			var a := ask(player.global_position)
			if a.has("call"):
				a.call.call()
